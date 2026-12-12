import 'package:gno_dart/gno_dart.dart';

/// Where a send is: filling it in, reviewing it, or confirmed.
sealed class SendState {
  const SendState();
}

class SendEditing extends SendState {
  const SendEditing({this.isEstimating = false, this.errorMessage});

  final bool isEstimating;
  final String? errorMessage;
}

class SendReviewing extends SendState {
  const SendReviewing(
    this.pendingSend, {
    this.isSending = false,
    this.errorMessage,
  });

  final PendingSend pendingSend;
  final bool isSending;
  final String? errorMessage;
}

class SendConfirmed extends SendState {
  const SendConfirmed(this.confirmedTransaction);

  final ConfirmedTransaction confirmedTransaction;
}

/// A checked send waiting for the user's approval: what the preview shows
/// and the messages the signature commits to.
class PendingSend {
  const PendingSend({
    required this.senderAddress,
    required this.recipientAddress,
    required this.amountInUgnot,
    required this.remainingDailyLimitInUgnot,
    required this.storageDepositInUgnot,
    required this.fee,
    required this.messages,
  });

  final String senderAddress;
  final String recipientAddress;
  final int amountInUgnot;

  /// What the vault's daily limit had left before this send.
  final int remainingDailyLimitInUgnot;

  /// What the chain locks from the wallet for the spend the vault records.
  final int storageDepositInUgnot;

  final TransactionFee fee;

  int get remainingDailyLimitAfterSendInUgnot =>
      remainingDailyLimitInUgnot - amountInUgnot;

  /// The vault's `Deposit` and `Withdraw` calls, each capped at its storage
  /// deposit.
  final List<TransactionMessage> messages;
}
