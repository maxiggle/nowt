import 'package:kosmos_dart/kosmos_dart.dart';

/// A payment above its vault's daily limit that waits for the guardian.
class WithdrawalRequest {
  const WithdrawalRequest({
    required this.ownerAddress,
    required this.guardianAddress,
    required this.withdrawal,
  });

  final String ownerAddress;
  final String guardianAddress;
  final PendingVaultWithdrawal withdrawal;
}

/// The requests that wait in the vault of [ownerAddress], oldest first.
List<WithdrawalRequest> listWithdrawalRequests(
  VaultGuardianship? guardianship, {
  required String ownerAddress,
}) => [
  if (guardianship != null)
    for (final withdrawal in guardianship.pendingWithdrawals)
      WithdrawalRequest(
        ownerAddress: ownerAddress,
        guardianAddress: guardianship.guardianAddress,
        withdrawal: withdrawal,
      ),
];
