import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show NotifierProviderFamily;
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/send/providers/send_state.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/services/hardware_wrapped_signer.dart';
import 'package:wallet/shared/utilities/biometric_messages.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';
import 'package:wallet/shared/utilities/insufficient_funds_message.dart';

final NotifierProviderFamily<SendNotifier, SendState, SendRoute> sendProvider =
    NotifierProvider.autoDispose.family<SendNotifier, SendState, SendRoute>(
      SendNotifier.new,
    );

/// Sending ugnot along [route]: fill in, review the preview with its
/// estimated fee, approve with biometrics.
///
/// The wallet pays anyone directly. The vault in [Env.vaultPackagePath] pays
/// from its own balance, and the realm enforces its daily limit on chain.
class SendNotifier extends Notifier<SendState> {
  SendNotifier(this.route);

  final SendRoute route;

  late WalletReady _wallet;
  late NowtStore _seedStore;
  late GnoRpcClient _rpcClient;

  // Read here, not while sending: a send goes on after its screen closes,
  // when the providers can no longer be read.
  @override
  SendState build() {
    _wallet = ref.watch(readyWalletProvider);
    _seedStore = ref.watch(seedStoreProvider);
    _rpcClient = ref.watch(rpcClientProvider);
    return const SendEditing();
  }

  /// Checks the send and estimates its fee, so the preview shows only a
  /// send the chain would accept.
  ///
  /// [recipientAddress] is not read when [route] leads to the vault. With
  /// [mayAskGuardian], a payment above the vault's daily limit becomes a
  /// request to its guardian instead of an error.
  Future<void> reviewSend({
    required String gnotAmountText,
    String recipientAddress = '',
    bool mayAskGuardian = false,
  }) async {
    final trimmedRecipientAddress = recipientAddress.trim();
    final amountInUgnot = parseGnotAmountToUgnot(gnotAmountText);
    if (route != SendRoute.walletToVault) {
      final recipientProblem = _describeRecipientProblem(
        trimmedRecipientAddress,
      );
      if (recipientProblem != null) {
        state = SendEditing(errorMessage: recipientProblem);
        return;
      }
    }
    if (amountInUgnot == null || amountInUgnot == 0) {
      state = const SendEditing(
        errorMessage: 'Enter an amount in GNOT, such as 1.5.',
      );
      return;
    }
    state = const SendEditing(isEstimating: true);
    try {
      _showIfOpen(
        SendReviewing(
          await _checkSend(
            recipientAddress: trimmedRecipientAddress,
            amountInUgnot: amountInUgnot,
            mayAskGuardian: mayAskGuardian,
          ),
        ),
      );
    } on Exception catch (exception) {
      _showIfOpen(
        SendEditing(
          errorMessage: _describeSendFailure(exception),
          canAskGuardian: exception is _DailyLimitExceededException,
        ),
      );
    }
  }

  void editSend() => state = const SendEditing();

  /// Signs the reviewed send after a biometric prompt and broadcasts it.
  Future<void> approveAndSend() async {
    final reviewed = state;
    // A second tap before the button is disabled must not send twice.
    if (reviewed is! SendReviewing || reviewed.isSending) return;
    final send = reviewed.pendingSend;
    state = SendReviewing(send, isSending: true);
    try {
      final transactionHash = await signAndSubmitTransaction(
        Transaction(messages: send.messages, fee: send.fee),
        rpcClient: _rpcClient,
        seedStore: _seedStore,
        publicKey: _wallet.publicKey,
        promptReason: _describePromptReason(send),
      );
      _showIfOpen(
        SendConfirmed(send, await _waitForConfirmation(transactionHash)),
      );
    } on _UnconfirmedSendException catch (exception) {
      _showIfOpen(
        SendReviewing(
          send,
          unconfirmedMessage:
              'This may have gone through, but onyx-1 has not confirmed it. '
              'Before trying again, look up transaction '
              '${encodeHexUppercase(exception.transactionHash)}.',
        ),
      );
    } on Exception catch (exception) {
      _showIfOpen(
        SendReviewing(send, errorMessage: _describeSendFailure(exception)),
      );
    }
  }

  void _showIfOpen(SendState nextState) {
    if (ref.mounted) state = nextState;
  }

  // Once the send is signed, no answer does not mean it was not sent.
  Future<ConfirmedTransaction> _waitForConfirmation(
    Uint8List transactionHash,
  ) async {
    try {
      return await _rpcClient.waitForTransaction(transactionHash);
    } on RpcRequestException {
      throw _UnconfirmedSendException(transactionHash);
    } on TransactionConfirmationTimeoutException {
      throw _UnconfirmedSendException(transactionHash);
    }
  }

  String _describePromptReason(PendingSend send) {
    final amount = '${formatUgnotAsGnot(send.amountInUgnot)} GNOT';
    if (send.guardianAddress != null) {
      return 'Ask your guardian to approve sending $amount';
    }
    return switch (route) {
      SendRoute.walletToRecipient => 'Send $amount',
      SendRoute.vaultToRecipient => 'Send $amount from your vault',
      SendRoute.walletToVault => 'Add $amount to your vault',
    };
  }

  // Everything that can fail is checked here, before the preview, so the
  // biometric prompt is the last step and no gas is spent on a send the
  // chain or the vault would refuse.
  Future<PendingSend> _checkSend({
    required String recipientAddress,
    required int amountInUgnot,
    required bool mayAskGuardian,
  }) async {
    await ensureNodeServesOnyx(_rpcClient);
    final walletAddress = _wallet.address;
    await _rpcClient.fetchAccount(walletAddress);
    int? remainingDailyLimitAfterSendInUgnot;
    String? guardianAddress;
    if (route != SendRoute.walletToRecipient) {
      final vault = await _rpcClient.fetchVault(
        Env.vaultPackagePath,
        walletAddress,
      );
      if (vault == null) throw const _NoVaultException();
      if (route == SendRoute.vaultToRecipient) {
        if (amountInUgnot > vault.balanceInUgnot) {
          throw _VaultBalanceExceededException(vault.balanceInUgnot);
        }
        if (amountInUgnot <= vault.remainingDailyLimitInUgnot) {
          remainingDailyLimitAfterSendInUgnot =
              vault.remainingDailyLimitInUgnot - amountInUgnot;
        } else {
          final guardianship = await _fetchGuardianship();
          if (!mayAskGuardian) {
            throw _DailyLimitExceededException(
              dailyLimitInUgnot: guardianship.dailyLimitInUgnot,
              remainingDailyLimitInUgnot: vault.remainingDailyLimitInUgnot,
            );
          }
          guardianAddress = guardianship.guardianAddress;
        }
      }
    }
    final funded = await [
      switch (route) {
        SendRoute.walletToRecipient => MsgSend(
          fromAddress: walletAddress,
          toAddress: recipientAddress,
          amountInUgnot: amountInUgnot,
        ),
        SendRoute.vaultToRecipient when guardianAddress != null =>
          buildVaultWithdrawalRequestCall(
            packagePath: Env.vaultPackagePath,
            ownerAddress: walletAddress,
            recipientAddress: recipientAddress,
            amountInUgnot: amountInUgnot,
          ),
        SendRoute.vaultToRecipient => buildVaultWithdrawCall(
          packagePath: Env.vaultPackagePath,
          ownerAddress: walletAddress,
          recipientAddress: recipientAddress,
          amountInUgnot: amountInUgnot,
        ),
        SendRoute.walletToVault => buildVaultDepositCall(
          packagePath: Env.vaultPackagePath,
          ownerAddress: walletAddress,
          amountInUgnot: amountInUgnot,
        ),
      },
    ].estimateFundedTransaction(_rpcClient, publicKey: _wallet.publicKey);
    return PendingSend(
      route: route,
      walletAddress: walletAddress,
      recipientAddress: route == SendRoute.walletToVault
          ? null
          : recipientAddress,
      amountInUgnot: amountInUgnot,
      guardianAddress: guardianAddress,
      remainingDailyLimitAfterSendInUgnot: remainingDailyLimitAfterSendInUgnot,
      storageDepositInUgnot: funded.storageDepositInUgnot,
      fee: funded.fee,
      messages: funded.messages,
    );
  }

  Future<VaultGuardianship> _fetchGuardianship() async {
    final guardianship = await _rpcClient.fetchVaultGuardianship(
      Env.vaultPackagePath,
      _wallet.address,
    );
    if (guardianship == null) throw const _NoVaultException();
    return guardianship;
  }
}

String? _describeRecipientProblem(String recipientAddress) {
  if (!isValidAddress(recipientAddress)) {
    return 'Enter a valid g1 address. Check it for typos.';
  }
  // GNOT sent there without calling the realm belongs to no vault, so
  // nobody could ever take it out.
  if (recipientAddress == Env.vaultRealmAddress) {
    return 'GNOT sent to this address is lost. To fill your vault, tap Add '
        'on its card.';
  }
  return null;
}

String _describeSendFailure(Exception exception) => switch (exception) {
  BiometricCancelledException() => 'Not sent. The approval was cancelled.',
  BiometricUnavailableException() => biometricsMissingMessage,
  SeedInvalidatedException() => seedInvalidatedMessage,
  WrongNetworkException(:final chainId) =>
    'Not sent. The app reached $chainId instead of ${Env.chainId}.',
  InsufficientFundsException() => describeShortfall(
    exception,
    purpose: 'to send this',
  ),
  _NoVaultException() => _noVaultMessage,
  _VaultBalanceExceededException(:final balanceInUgnot) =>
    'Your vault only holds ${formatUgnotAsGnot(balanceInUgnot)} GNOT. Add '
        'more first.',
  _DailyLimitExceededException() => _describeExceededLimit(exception),
  AccountNotFoundException() =>
    'Your wallet has no GNOT yet. Get some from the onyx-1 faucet first.',
  TransactionSimulationFailedException(:final isRealmPanic, :final reason) =>
    _describeVaultRefusal(isRealmPanic: isRealmPanic, reason: reason) ??
        'This send would fail. Check the address and the amount.',
  // The limit can shrink between the preview and the approval, such as
  // after a send from another phone.
  TransactionRejectedException(:final isRealmPanic, :final reason) =>
    _describeVaultRefusal(isRealmPanic: isRealmPanic, reason: reason) ??
        'Not sent. onyx-1 rejected it. Try again.',
  RpcRequestException() =>
    'Not sent. Could not reach onyx-1. Check your connection.',
  _ => 'Not sent. Something went wrong. Try again.',
};

const _noVaultMessage = 'You have no vault yet. Open one from the home screen.';

String _describeExceededLimit(_DailyLimitExceededException exception) {
  final _DailyLimitExceededException(
    :dailyLimitInUgnot,
    :remainingDailyLimitInUgnot,
  ) = exception;
  final dailyLimit = '${formatUgnotAsGnot(dailyLimitInUgnot)} GNOT';
  if (remainingDailyLimitInUgnot == 0) {
    return 'You have used your daily limit of $dailyLimit. Ask your guardian '
        'to approve this transfer?';
  }
  if (remainingDailyLimitInUgnot == dailyLimitInUgnot) {
    return 'You cannot send past your daily limit of $dailyLimit. Ask your '
        'guardian for a larger transfer?';
  }
  return 'You have ${formatUgnotAsGnot(remainingDailyLimitInUgnot)} GNOT left '
      'of your daily limit of $dailyLimit. Ask your guardian for a larger '
      'transfer?';
}

String? _describeVaultRefusal({
  required bool isRealmPanic,
  required String reason,
}) {
  if (!isRealmPanic) return null;
  return switch (readVaultRefusal(reason)) {
    VaultRefusal.dailyLimitExceeded =>
      'Not sent. This goes past your daily limit. Send a smaller amount.',
    VaultRefusal.vaultNotFound => _noVaultMessage,
    _ => 'Not sent. Your vault refused it.',
  };
}

class _NoVaultException implements Exception {
  const _NoVaultException();
}

class _VaultBalanceExceededException implements Exception {
  const _VaultBalanceExceededException(this.balanceInUgnot);

  final int balanceInUgnot;
}

class _DailyLimitExceededException implements Exception {
  const _DailyLimitExceededException({
    required this.dailyLimitInUgnot,
    required this.remainingDailyLimitInUgnot,
  });

  final int dailyLimitInUgnot;
  final int remainingDailyLimitInUgnot;
}

/// A signed send that may have reached onyx-1, with no block known to hold
/// it.
class _UnconfirmedSendException implements Exception {
  const _UnconfirmedSendException(this.transactionHash);

  final Uint8List transactionHash;
}
