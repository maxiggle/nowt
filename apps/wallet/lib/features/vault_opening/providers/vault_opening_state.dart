import 'package:kosmos_dart/kosmos_dart.dart';

/// Where opening the vault is: choosing its limit, reviewing it, or open.
sealed class VaultOpeningState {
  const VaultOpeningState();
}

class VaultLimitChoosing extends VaultOpeningState {
  const VaultLimitChoosing({
    this.isEstimating = false,
    this.errorMessage,
    this.isShortOfFunds = false,
  });

  final bool isEstimating;
  final String? errorMessage;

  /// Whether the wallet needs more GNOT before it can open the vault.
  final bool isShortOfFunds;
}

class VaultReviewing extends VaultOpeningState {
  const VaultReviewing(
    this.pendingVault, {
    this.isOpening = false,
    this.errorMessage,
  });

  final PendingVault pendingVault;
  final bool isOpening;
  final String? errorMessage;
}

class VaultOpened extends VaultOpeningState {
  const VaultOpened();
}

/// A checked vault waiting for the user's approval: what the preview shows
/// and the messages the signature commits to.
class PendingVault {
  const PendingVault({
    required this.ownerAddress,
    required this.guardianAddress,
    required this.dailyLimitInUgnot,
    required this.storageDepositInUgnot,
    required this.fee,
    required this.messages,
  });

  final String ownerAddress;

  /// Who approves what the daily limit does not allow.
  final String guardianAddress;
  final int dailyLimitInUgnot;

  /// What the chain locks from the wallet for the data the vault keeps.
  final int storageDepositInUgnot;

  final TransactionFee fee;
  final List<TransactionMessage> messages;
}
