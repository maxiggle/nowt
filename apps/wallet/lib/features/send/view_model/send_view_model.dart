import 'package:flutter/foundation.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/services/hardware_wrapped_signer.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';
import 'package:wallet/shared/utilities/insufficient_funds_message.dart';

enum SendStage { editing, estimating, reviewing, sending, confirmed }

/// A checked send waiting for the user's approval: what the preview shows
/// and the messages the signature commits to.
class PendingSend {
  const PendingSend({
    required this.recipientAddress,
    required this.amountInUgnot,
    required this.remainingDailyLimitInUgnot,
    required this.storageDepositInUgnot,
    required this.messages,
  });

  final String recipientAddress;
  final int amountInUgnot;

  /// What the vault's daily limit had left before this send.
  final int remainingDailyLimitInUgnot;

  /// What the chain locks from the wallet for the spend the vault records.
  final int storageDepositInUgnot;

  int get remainingDailyLimitAfterSendInUgnot =>
      remainingDailyLimitInUgnot - amountInUgnot;

  /// The vault's `Deposit` and `Withdraw` calls, each capped at its storage
  /// deposit.
  final List<TransactionMessage> messages;
}

/// Sending ugnot: fill in, review the preview with its estimated fee,
/// approve with biometrics.
///
/// Every send passes through the wallet's vault in [Env.vaultPackagePath], so
/// the realm enforces the daily limit on chain.
class SendViewModel extends ChangeNotifier {
  SendViewModel({
    required this.publicKey,
    required GnowtStore seedStore,
    required GnoRpcClient rpcClient,
  }) : _seedStore = seedStore,
       _rpcClient = rpcClient;

  final Uint8List publicKey;
  final GnowtStore _seedStore;
  final GnoRpcClient _rpcClient;

  late final String senderAddress = deriveAddressFromPublicKey(publicKey);

  SendStage stage = SendStage.editing;
  String? errorMessage;
  PendingSend? pendingSend;
  TransactionFee? fee;
  ConfirmedTransaction? confirmedTransaction;

  /// Checks the send and estimates its fee, so the preview shows only a
  /// send the chain would accept.
  Future<void> reviewSend({
    required String recipientAddress,
    required String gnotAmountText,
  }) async {
    final trimmedRecipientAddress = recipientAddress.trim();
    final amountInUgnot = parseGnotAmountToUgnot(gnotAmountText);
    if (!isValidAddress(trimmedRecipientAddress)) {
      errorMessage =
          'That is not a valid gno.land address. Check it for typos.';
    } else if (amountInUgnot == null || amountInUgnot == 0) {
      errorMessage = 'Enter an amount in GNOT, such as 1.5.';
    } else {
      stage = SendStage.estimating;
      errorMessage = null;
      notifyListeners();
      try {
        pendingSend = await _checkSend(
          recipientAddress: trimmedRecipientAddress,
          amountInUgnot: amountInUgnot,
        );
        stage = SendStage.reviewing;
      } on Exception catch (exception) {
        errorMessage = _describeSendFailure(exception);
        stage = SendStage.editing;
      }
    }
    notifyListeners();
  }

  void editSend() {
    stage = SendStage.editing;
    errorMessage = null;
    notifyListeners();
  }

  /// Signs the reviewed send after a biometric prompt and broadcasts it.
  Future<void> approveAndSend() async {
    final send = pendingSend!;
    stage = SendStage.sending;
    errorMessage = null;
    notifyListeners();
    try {
      final transactionHash = await signAndSubmitTransaction(
        Transaction(messages: send.messages, fee: fee!),
        rpcClient: _rpcClient,
        seedStore: _seedStore,
        publicKey: publicKey,
        promptReason: 'Send ${formatUgnotAsGnot(send.amountInUgnot)} GNOT',
      );
      confirmedTransaction = await _waitForConfirmation(transactionHash);
      stage = SendStage.confirmed;
    } on Exception catch (exception) {
      errorMessage = _describeSendFailure(exception);
      stage = SendStage.reviewing;
    }
    notifyListeners();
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

  // Everything that can fail is checked here, before the preview, so the
  // biometric prompt is the last step and no gas is spent on a send the
  // chain or the vault would refuse.
  Future<PendingSend> _checkSend({
    required String recipientAddress,
    required int amountInUgnot,
  }) async {
    await ensureNodeServesOnyx(_rpcClient);
    await _rpcClient.fetchAccount(senderAddress);
    final vault = await _rpcClient.fetchVault(
      Env.vaultPackagePath,
      senderAddress,
    );
    if (vault == null) throw const _NoVaultException();
    if (amountInUgnot > vault.remainingDailyLimitInUgnot) {
      throw _DailyLimitExceededException(vault.remainingDailyLimitInUgnot);
    }
    final funded = await buildVaultSendCalls(
      packagePath: Env.vaultPackagePath,
      ownerAddress: senderAddress,
      recipientAddress: recipientAddress,
      amountInUgnot: amountInUgnot,
    ).estimateFundedTransaction(_rpcClient, publicKey: publicKey);
    fee = funded.fee;
    return PendingSend(
      recipientAddress: recipientAddress,
      amountInUgnot: amountInUgnot,
      remainingDailyLimitInUgnot: vault.remainingDailyLimitInUgnot,
      storageDepositInUgnot: funded.storageDepositInUgnot,
      messages: funded.messages,
    );
  }
}

const _rollingWindowExplanation =
    'The limit counts the last 24 hours, so it frees up as each earlier '
    'send passes 24 hours.';

String _describeSendFailure(Exception exception) => switch (exception) {
  BiometricCancelledException() =>
    'Not sent: the biometric approval was cancelled.',
  BiometricUnavailableException() =>
    'Not sent: set up a screen lock and Face ID or a fingerprint first.',
  SeedInvalidatedException() =>
    'Your biometrics changed, so this phone can no longer unlock the wallet. '
        'Remove it and import your recovery phrase again.',
  WrongNetworkException(:final chainId) =>
    'Not sent: the node serves $chainId, not ${Env.chainId}.',
  InsufficientFundsException() =>
    'Not sent: ${describeShortfall(exception, purpose: 'this send')}',
  _NoVaultException() => _noVaultMessage,
  _DailyLimitExceededException(:final remainingDailyLimitInUgnot)
      when remainingDailyLimitInUgnot == 0 =>
    "Not sent: you have used all of your vault's daily limit. "
        '$_rollingWindowExplanation',
  _DailyLimitExceededException(:final remainingDailyLimitInUgnot) =>
    "Not sent: your vault's daily limit lets you send "
        '${formatUgnotAsGnot(remainingDailyLimitInUgnot)} GNOT more right '
        'now. $_rollingWindowExplanation',
  AccountNotFoundException() =>
    'This address has no GNOT on onyx-1 yet. Fund it from the faucet first.',
  TransactionSimulationFailedException(:final isRealmPanic, :final reason) =>
    _describeVaultRefusal(isRealmPanic: isRealmPanic, reason: reason) ??
        'Not sent: onyx-1 would refuse this send. Check the address and '
            'amount, then try again.',
  _UnconfirmedSendException(:final transactionHash) =>
    'Your send may have gone through, but onyx-1 has not confirmed it. '
        'Before sending again, look up transaction '
        '${encodeHexUppercase(transactionHash)}.',
  // The limit can shrink between the preview and the approval, such as
  // after a send from another phone.
  TransactionRejectedException(:final isRealmPanic, :final reason) =>
    _describeVaultRefusal(isRealmPanic: isRealmPanic, reason: reason) ??
        'Not sent: onyx-1 rejected the transaction.',
  RpcRequestException() =>
    'Not sent: could not reach onyx-1 to check your vault. Check your '
        'connection and try again.',
  _ => 'Not sent: something went wrong. Try again.',
};

const _noVaultMessage =
    'This wallet has no vault, so it cannot send. Remove it from this phone '
    'and import it again to open one.';

String? _describeVaultRefusal({
  required bool isRealmPanic,
  required String reason,
}) {
  if (!isRealmPanic) return null;
  return switch (readVaultRefusal(reason)) {
    VaultRefusal.dailyLimitExceeded =>
      "Not sent: this is more than your vault's daily limit has left. "
          '$_rollingWindowExplanation',
    VaultRefusal.vaultNotFound => _noVaultMessage,
    _ => 'Not sent: your vault refused this send.',
  };
}

class _NoVaultException implements Exception {
  const _NoVaultException();
}

class _DailyLimitExceededException implements Exception {
  const _DailyLimitExceededException(this.remainingDailyLimitInUgnot);

  final int remainingDailyLimitInUgnot;
}

/// A signed send that may have reached onyx-1, with no block known to hold
/// it.
class _UnconfirmedSendException implements Exception {
  const _UnconfirmedSendException(this.transactionHash);

  final Uint8List transactionHash;
}
