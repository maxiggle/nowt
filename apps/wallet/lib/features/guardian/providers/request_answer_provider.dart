import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show NotifierProviderFamily;
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/guardian/models/withdrawal_request.dart';
import 'package:wallet/features/guardian/providers/request_answer_state.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/services/hardware_wrapped_signer.dart';
import 'package:wallet/shared/utilities/biometric_messages.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';
import 'package:wallet/shared/utilities/insufficient_funds_message.dart';

final NotifierProviderFamily<
  RequestAnswerNotifier,
  RequestAnswerState,
  AnsweredRequest
>
requestAnswerProvider = NotifierProvider.autoDispose
    .family<RequestAnswerNotifier, RequestAnswerState, AnsweredRequest>(
      RequestAnswerNotifier.new,
    );

/// Answering one request of a vault: read it from the realm, review the
/// preview with its estimated fee, approve with biometrics.
class RequestAnswerNotifier extends Notifier<RequestAnswerState> {
  RequestAnswerNotifier(this.answeredRequest);

  final AnsweredRequest answeredRequest;

  late WalletReady _wallet;
  late NowtStore _seedStore;
  late GnoRpcClient _rpcClient;

  // Read here, not while answering: answering goes on after its screen
  // closes, when the providers can no longer be read.
  @override
  RequestAnswerState build() {
    _wallet = ref.watch(readyWalletProvider);
    _seedStore = ref.watch(seedStoreProvider);
    _rpcClient = ref.watch(rpcClientProvider);
    unawaited(Future(checkRequest));
    return const RequestChecking();
  }

  /// Reads the request from the realm again and estimates what answering it
  /// costs, so the preview shows only what the chain accepts.
  Future<void> checkRequest() async {
    _showIfOpen(const RequestChecking());
    try {
      _showIfOpen(RequestReviewing(await _checkAnswer()));
    } on Exception catch (exception) {
      _showIfOpen(RequestCheckFailed(_describeAnswerFailure(exception)));
    }
  }

  /// Signs the reviewed answer after a biometric prompt and broadcasts it.
  Future<void> approveAndSubmit() async {
    final reviewed = state;
    // A second tap before the button is disabled must not sign twice.
    if (reviewed is! RequestReviewing || reviewed.isSubmitting) return;
    final pendingAnswer = reviewed.pendingAnswer;
    state = RequestReviewing(pendingAnswer, isSubmitting: true);
    try {
      final transactionHash = await signAndSubmitTransaction(
        Transaction(messages: pendingAnswer.messages, fee: pendingAnswer.fee),
        rpcClient: _rpcClient,
        seedStore: _seedStore,
        publicKey: _wallet.publicKey,
        promptReason: _describePromptReason(pendingAnswer.request),
      );
      _showIfOpen(
        RequestAnswered(
          pendingAnswer.request,
          await _waitForConfirmation(transactionHash),
        ),
      );
    } on Exception catch (exception) {
      _showIfOpen(
        RequestReviewing(
          pendingAnswer,
          errorMessage: _describeAnswerFailure(exception),
        ),
      );
    }
  }

  void _showIfOpen(RequestAnswerState nextState) {
    if (ref.mounted) state = nextState;
  }

  // Once the answer is signed, no reply does not mean it did not count.
  Future<ConfirmedTransaction> _waitForConfirmation(
    Uint8List transactionHash,
  ) async {
    try {
      return await _rpcClient.waitForTransaction(transactionHash);
    } on RpcRequestException {
      throw _UnconfirmedAnswerException(transactionHash);
    } on TransactionConfirmationTimeoutException {
      throw _UnconfirmedAnswerException(transactionHash);
    }
  }

  String _describePromptReason(WithdrawalRequest request) {
    final amount = formatUgnotAsGnot(request.withdrawal.amountInUgnot);
    return switch (answeredRequest.answer) {
      RequestAnswer.approve => "Approve $amount GNOT from someone else's vault",
      RequestAnswer.cancel => 'Cancel your request to send $amount GNOT',
    };
  }

  Future<PendingAnswer> _checkAnswer() async {
    await ensureNodeServesOnyx(_rpcClient);
    final request = await _fetchRequest();
    final walletAddress = _wallet.address;
    if (answeredRequest.answer == RequestAnswer.approve &&
        request.guardianAddress != walletAddress) {
      throw const _NotGuardianException();
    }
    await _rpcClient.fetchAccount(walletAddress);
    final funded = await [
      switch (answeredRequest.answer) {
        RequestAnswer.approve => buildVaultWithdrawalApprovalCall(
          packagePath: Env.vaultPackagePath,
          guardianAddress: walletAddress,
          ownerAddress: request.ownerAddress,
          withdrawalId: request.withdrawal.id,
        ),
        RequestAnswer.cancel => buildVaultWithdrawalCancellationCall(
          packagePath: Env.vaultPackagePath,
          ownerAddress: walletAddress,
          withdrawalId: request.withdrawal.id,
        ),
      },
    ].estimateFundedTransaction(_rpcClient, publicKey: _wallet.publicKey);
    return PendingAnswer(
      request: request,
      storageDepositInUgnot: funded.storageDepositInUgnot,
      fee: funded.fee,
      messages: funded.messages,
    );
  }

  // The signature names the request only by its id, so what the preview
  // shows comes straight from the realm.
  Future<WithdrawalRequest> _fetchRequest() async {
    final (:ownerAddress, :withdrawalId, answer: _) = answeredRequest;
    final requests = listWithdrawalRequests(
      await _rpcClient.fetchVaultGuardianship(
        Env.vaultPackagePath,
        ownerAddress,
      ),
      ownerAddress: ownerAddress,
    );
    for (final request in requests) {
      if (request.withdrawal.id == withdrawalId) return request;
    }
    throw const _RequestGoneException();
  }
}

const _requestGoneMessage =
    'This request no longer waits: it was already approved or cancelled.';
const _notGuardianMessage =
    'You are no longer the guardian of this vault, so you cannot approve '
    'this.';
const _vaultTooLowMessage =
    'The vault holds less than this payment now. Its owner has to add GNOT '
    'or cancel the request.';

String _describeAnswerFailure(Exception exception) => switch (exception) {
  _RequestGoneException() => _requestGoneMessage,
  _NotGuardianException() => _notGuardianMessage,
  BiometricCancelledException() =>
    'Nothing was sent: the biometric approval was cancelled.',
  BiometricUnavailableException() => biometricsMissingMessage,
  SeedInvalidatedException() => seedInvalidatedMessage,
  WrongNetworkException(:final chainId) =>
    'The node serves $chainId, not ${Env.chainId}, so nothing was sent.',
  InsufficientFundsException() =>
    '${describeShortfall(exception, purpose: 'Answering this request')} Add '
        'GNOT to your wallet, then try again.',
  AccountNotFoundException() =>
    'Your wallet has no GNOT on onyx-1 yet, and answering costs a small '
        'network fee. Add some, then try again.',
  TransactionSimulationFailedException(:final isRealmPanic, :final reason) ||
  TransactionRejectedException(
    :final isRealmPanic,
    :final reason,
  ) => switch (isRealmPanic ? readVaultRefusal(reason) : null) {
    VaultRefusal.withdrawalNotFound => _requestGoneMessage,
    VaultRefusal.notGuardian => _notGuardianMessage,
    VaultRefusal.insufficientBalance => _vaultTooLowMessage,
    _ => 'onyx-1 refused this. Try again in a minute.',
  },
  _UnconfirmedAnswerException(:final transactionHash) =>
    'This may have gone through, but onyx-1 has not confirmed it. Before '
        'trying again, look up transaction '
        '${encodeHexUppercase(transactionHash)}.',
  RpcRequestException() =>
    'Could not reach onyx-1. Check your connection, then try again.',
  _ => 'Something went wrong. Try again.',
};

class _RequestGoneException implements Exception {
  const _RequestGoneException();
}

class _NotGuardianException implements Exception {
  const _NotGuardianException();
}

/// A signed answer that may have reached onyx-1, with no block known to
/// hold it.
class _UnconfirmedAnswerException implements Exception {
  const _UnconfirmedAnswerException(this.transactionHash);

  final Uint8List transactionHash;
}
