import 'package:kosmos_dart/kosmos_dart.dart';

/// Where opening the vault is: choosing its limit, reviewing it, or open.
sealed class VaultOpeningState {
  const VaultOpeningState();
}

class VaultLimitChoosing extends VaultOpeningState {
  const VaultLimitChoosing({this.isEstimating = false, this.errorMessage});

  final bool isEstimating;
  final String? errorMessage;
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
    required this.dailyLimitInUgnot,
    required this.storageDepositInUgnot,
    required this.fee,
    required this.messages,
  });

  final String ownerAddress;
  final int dailyLimitInUgnot;

  /// What the chain locks from the wallet for the data the vault keeps.
  final int storageDepositInUgnot;

  final TransactionFee fee;
  final List<TransactionMessage> messages;
}
