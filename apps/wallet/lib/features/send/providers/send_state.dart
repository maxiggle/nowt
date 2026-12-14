import 'package:kosmos_dart/kosmos_dart.dart';

/// Which way a send moves the user's GNOT.
enum SendRoute { walletToRecipient, vaultToRecipient, walletToVault }

/// Where a send is: filling it in, reviewing it, or confirmed.
sealed class SendState {
  const SendState();
}

class SendEditing extends SendState {
  const SendEditing({
    this.isEstimating = false,
    this.errorMessage,
    this.canAskGuardian = false,
  });

  final bool isEstimating;
  final String? errorMessage;

  /// Whether the vault's guardian could approve what its limit refused.
  final bool canAskGuardian;
}

class SendReviewing extends SendState {
  const SendReviewing(
    this.pendingSend, {
    this.isSending = false,
    this.errorMessage,
    this.unconfirmedMessage,
  });

  final PendingSend pendingSend;
  final bool isSending;
  final String? errorMessage;

  /// Names the transaction to look up when it may have gone through.
  final String? unconfirmedMessage;
}

class SendConfirmed extends SendState {
  const SendConfirmed(this.confirmedSend, this.confirmedTransaction);

  final PendingSend confirmedSend;
  final ConfirmedTransaction confirmedTransaction;
}

/// A checked send waiting for the user's approval: what the preview shows
/// and the messages the signature commits to.
class PendingSend {
  const PendingSend({
    required this.route,
    required this.walletAddress,
    required this.recipientAddress,
    required this.amountInUgnot,
    required this.remainingDailyLimitAfterSendInUgnot,
    required this.storageDepositInUgnot,
    required this.fee,
    required this.messages,
    this.guardianAddress,
  });

  final SendRoute route;

  /// The wallet that signs and pays the costs.
  final String walletAddress;

  /// Who is paid, or null when [route] is [SendRoute.walletToVault].
  final String? recipientAddress;
  final int amountInUgnot;

  /// Who has to approve before the vault pays, or null when it pays at once.
  final String? guardianAddress;

  /// What the vault's daily limit has left once this is sent, or null when
  /// the GNOT does not leave the vault or its guardian decides.
  final int? remainingDailyLimitAfterSendInUgnot;

  /// What the chain locks from the wallet for what the vault records, or 0
  /// when the send does not call the vault.
  final int storageDepositInUgnot;

  final TransactionFee fee;

  /// The most this send can take from the wallet. A vault pays the amount
  /// itself, but not the costs.
  int get walletTotalInUgnot {
    final costsInUgnot = fee.gasFeeInUgnot + storageDepositInUgnot;
    return route == SendRoute.vaultToRecipient
        ? costsInUgnot
        : amountInUgnot + costsInUgnot;
  }

  /// What the signature commits to, each vault call capped at its storage
  /// deposit.
  final List<TransactionMessage> messages;
}
