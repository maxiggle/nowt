import 'package:kosmos_dart/src/address_derivation.dart';
import 'package:kosmos_dart/src/gno_rpc_client.dart';
import 'package:kosmos_dart/src/rpc_exceptions.dart';
import 'package:kosmos_dart/src/transaction.dart';

// vm/qeval writes an int64 result as its value and type, such as
// "(5000000 int64)".
final _int64ResultPattern = RegExp(r'^\((-?\d+) int64\)$');

// The realm has no function that returns the daily limit or lists the
// withdrawals waiting for a guardian, so they are read from the tables its
// Render writes. Deployed code cannot change, so neither can they.
final _guardianRowPattern = RegExp(
  r'^\| Guardian \| (g1[a-z0-9]+) \|$',
  multiLine: true,
);
final _dailyLimitRowPattern = RegExp(
  r'^\| Daily limit \| (\d+) ugnot \|$',
  multiLine: true,
);
final _pendingWithdrawalRowPattern = RegExp(
  r'^\| (\d+) \| (g1[a-z0-9]+) \| (\d+) ugnot \| (\S+) \|$',
  multiLine: true,
);
const _vaultNotFoundTitle = '# Vault not found';

/// An owner's vault in a vault realm, such as
/// `gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1`: ugnot
/// the owner withdraws up to a daily limit, counted over a rolling 24
/// hours.
///
/// ```dart
/// final vault = await rpcClient.fetchVault(vaultPackagePath, address);
/// print(vault?.remainingDailyLimitInUgnot);
/// ```
class Vault {
  /// Creates the state of a vault.
  const Vault({
    required this.balanceInUgnot,
    required this.remainingDailyLimitInUgnot,
  });

  /// What the vault holds.
  final int balanceInUgnot;

  /// What the owner can still withdraw without the guardian: the daily
  /// limit less what was withdrawn in the last 24 hours.
  final int remainingDailyLimitInUgnot;
}

/// Who guards a vault, the daily limit they guard, and the withdrawals that
/// wait for them.
///
/// ```dart
/// final guardianship = await rpcClient.fetchVaultGuardianship(
///   vaultPackagePath,
///   ownerAddress,
/// );
/// print(guardianship?.pendingWithdrawals.length);
/// ```
class VaultGuardianship {
  /// Creates the guardianship of a vault.
  const VaultGuardianship({
    required this.guardianAddress,
    required this.dailyLimitInUgnot,
    required this.pendingWithdrawals,
  });

  /// The address that approves what the daily limit does not allow.
  final String guardianAddress;

  /// What the owner can withdraw in any 24 hours without the guardian.
  /// [Vault.remainingDailyLimitInUgnot] says how much of it is left.
  final int dailyLimitInUgnot;

  /// The withdrawals the owner asked for, oldest first.
  final List<PendingVaultWithdrawal> pendingWithdrawals;
}

/// A withdrawal above the daily limit that waits for the vault's guardian.
///
/// ```dart
/// for (final withdrawal in guardianship.pendingWithdrawals) {
///   print('${withdrawal.amountInUgnot} to ${withdrawal.recipientAddress}');
/// }
/// ```
class PendingVaultWithdrawal {
  /// Creates a withdrawal that waits for the guardian.
  const PendingVaultWithdrawal({
    required this.id,
    required this.recipientAddress,
    required this.amountInUgnot,
    required this.requestedAt,
  });

  /// Names the withdrawal among all the owner ever asked for.
  final int id;

  /// Who is paid once the guardian approves.
  final String recipientAddress;

  /// What the recipient is paid.
  final int amountInUgnot;

  /// When the owner asked, in UTC.
  final DateTime requestedAt;
}

/// Why a vault realm refused a call, read from its panic message.
///
/// ```dart
/// on TransactionRejectedException catch (exception) {
///   if (exception.isRealmPanic &&
///       readVaultRefusal(exception.reason) ==
///           VaultRefusal.dailyLimitExceeded) {
///     print('Over the daily limit');
///   }
/// }
/// ```
enum VaultRefusal {
  /// The owner has no vault.
  vaultNotFound('vault: this address has no vault'),

  /// A withdrawal is above what the daily limit has left.
  dailyLimitExceeded(
    'vault: amount is above what the daily limit allows; '
    'request a guardian-approved withdrawal',
  ),

  /// The vault holds less than the withdrawal.
  insufficientBalance('vault: balance is too low'),

  /// No withdrawal with this id waits for the guardian, because it was
  /// approved, cancelled or never asked for.
  withdrawalNotFound('vault: no pending withdrawal with this id'),

  /// The caller is not the vault's guardian.
  notGuardian("vault: only the vault's guardian can approve")
  ;

  const VaultRefusal(this.reason);

  /// The realm's panic message, from its `errors.gno`.
  final String reason;
}

/// Returns the [VaultRefusal] a realm panic's [reason] names, or null for
/// any other reason.
///
/// ```dart
/// readVaultRefusal('vault: this address has no vault'); // vaultNotFound
/// ```
VaultRefusal? readVaultRefusal(String reason) {
  for (final refusal in VaultRefusal.values) {
    if (refusal.reason == reason) return refusal;
  }
  return null;
}

/// Reads vaults from a vault realm.
extension VaultQueries on GnoRpcClient {
  /// Fetches the vault [ownerAddress] holds in the vault realm at
  /// [packagePath], or null if it has none.
  ///
  /// ```dart
  /// final vault = await rpcClient.fetchVault(
  ///   'gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1',
  ///   'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
  /// );
  /// if (vault == null) print('No vault yet');
  /// ```
  ///
  /// Throws [InvalidAddressException] for a malformed [ownerAddress],
  /// [QueryRejectedException] if the node rejects a query for another
  /// reason, and [RpcRequestException] if a request fails.
  Future<Vault?> fetchVault(String packagePath, String ownerAddress) async {
    // Checked so the address is safe to write into a Gno string literal.
    decodeAddress(ownerAddress);
    try {
      final [balanceResult, remainingDailyLimitResult] = await Future.wait([
        evaluateRealmExpression(packagePath, 'BalanceInUgnot("$ownerAddress")'),
        evaluateRealmExpression(
          packagePath,
          'RemainingDailyLimitInUgnot("$ownerAddress")',
        ),
      ]);
      return Vault(
        balanceInUgnot: _readInt64Result(balanceResult),
        remainingDailyLimitInUgnot: _readInt64Result(remainingDailyLimitResult),
      );
    } on QueryRejectedException catch (exception) {
      if (exception.isRealmPanic &&
          readVaultRefusal(exception.reason) == VaultRefusal.vaultNotFound) {
        return null;
      }
      rethrow;
    }
  }

  /// Fetches who guards the vault [ownerAddress] holds in the vault realm at
  /// [packagePath], its daily limit and the withdrawals waiting for the
  /// guardian, or null if it has no vault.
  ///
  /// ```dart
  /// final guardianship = await rpcClient.fetchVaultGuardianship(
  ///   'gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1',
  ///   'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
  /// );
  /// print(guardianship?.guardianAddress);
  /// ```
  ///
  /// Throws [InvalidAddressException] for a malformed [ownerAddress],
  /// [FormatException] if the realm does not describe a vault as
  /// `contracts/vault` does, [QueryRejectedException] if the node rejects
  /// the query, and [RpcRequestException] if the request fails.
  Future<VaultGuardianship?> fetchVaultGuardianship(
    String packagePath,
    String ownerAddress,
  ) async {
    decodeAddress(ownerAddress);
    final markdown = await renderRealm(packagePath, path: ownerAddress);
    if (markdown.startsWith(_vaultNotFoundTitle)) return null;
    final guardianRow = _guardianRowPattern.firstMatch(markdown);
    if (guardianRow == null) {
      throw FormatException('The realm shows no vault guardian', markdown);
    }
    final dailyLimitRow = _dailyLimitRowPattern.firstMatch(markdown);
    if (dailyLimitRow == null) {
      throw FormatException('The realm shows no daily limit', markdown);
    }
    return VaultGuardianship(
      guardianAddress: guardianRow.group(1)!,
      dailyLimitInUgnot: int.parse(dailyLimitRow.group(1)!),
      pendingWithdrawals: [
        for (final row in _pendingWithdrawalRowPattern.allMatches(markdown))
          PendingVaultWithdrawal(
            id: int.parse(row.group(1)!),
            recipientAddress: row.group(2)!,
            amountInUgnot: int.parse(row.group(3)!),
            requestedAt: DateTime.parse(row.group(4)!),
          ),
      ],
    );
  }
}

/// Builds the `MsgCall` that opens a vault for [ownerAddress] in the vault
/// realm at [packagePath], guarded by [guardianAddress], with a daily limit
/// of [dailyLimitInUgnot].
///
/// ```dart
/// final openVault = buildOpenVaultCall(
///   packagePath: vaultPackagePath,
///   ownerAddress: address,
///   guardianAddress: 'g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg',
///   dailyLimitInUgnot: 10000000,
/// );
/// ```
MsgCall buildOpenVaultCall({
  required String packagePath,
  required String ownerAddress,
  required String guardianAddress,
  required int dailyLimitInUgnot,
}) => MsgCall(
  callerAddress: ownerAddress,
  packagePath: packagePath,
  functionName: 'OpenVault',
  arguments: [guardianAddress, '$dailyLimitInUgnot'],
);

/// Builds the `MsgCall` that moves [amountInUgnot] from [ownerAddress]'s
/// wallet into its vault in the realm at [packagePath].
///
/// ```dart
/// final deposit = buildVaultDepositCall(
///   packagePath: vaultPackagePath,
///   ownerAddress: address,
///   amountInUgnot: 5000000,
/// );
/// ```
MsgCall buildVaultDepositCall({
  required String packagePath,
  required String ownerAddress,
  required int amountInUgnot,
}) => MsgCall(
  callerAddress: ownerAddress,
  packagePath: packagePath,
  functionName: 'Deposit',
  sendInUgnot: amountInUgnot,
);

/// Builds the `MsgCall` that pays [amountInUgnot] to [recipientAddress] from
/// [ownerAddress]'s vault in the realm at [packagePath].
///
/// The realm refuses an amount above the vault's balance or above what its
/// daily limit has left.
///
/// ```dart
/// final withdraw = buildVaultWithdrawCall(
///   packagePath: vaultPackagePath,
///   ownerAddress: address,
///   recipientAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj',
///   amountInUgnot: 1500000,
/// );
/// ```
MsgCall buildVaultWithdrawCall({
  required String packagePath,
  required String ownerAddress,
  required String recipientAddress,
  required int amountInUgnot,
}) => MsgCall(
  callerAddress: ownerAddress,
  packagePath: packagePath,
  functionName: 'Withdraw',
  arguments: [recipientAddress, '$amountInUgnot'],
);

/// Builds the `MsgCall` that asks the guardian of [ownerAddress]'s vault in
/// the realm at [packagePath] to approve paying [amountInUgnot] to
/// [recipientAddress].
///
/// Once approved, the withdrawal does not count against the daily limit.
/// The realm refuses an amount above the vault's balance.
///
/// ```dart
/// final request = buildVaultWithdrawalRequestCall(
///   packagePath: vaultPackagePath,
///   ownerAddress: address,
///   recipientAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj',
///   amountInUgnot: 50000000,
/// );
/// ```
MsgCall buildVaultWithdrawalRequestCall({
  required String packagePath,
  required String ownerAddress,
  required String recipientAddress,
  required int amountInUgnot,
}) => MsgCall(
  callerAddress: ownerAddress,
  packagePath: packagePath,
  functionName: 'RequestWithdrawal',
  arguments: [recipientAddress, '$amountInUgnot'],
);

/// Builds the `MsgCall` with which [ownerAddress] takes back the withdrawal
/// [withdrawalId] that waits for the guardian of its vault in the realm at
/// [packagePath].
///
/// ```dart
/// final cancellation = buildVaultWithdrawalCancellationCall(
///   packagePath: vaultPackagePath,
///   ownerAddress: address,
///   withdrawalId: withdrawal.id,
/// );
/// ```
MsgCall buildVaultWithdrawalCancellationCall({
  required String packagePath,
  required String ownerAddress,
  required int withdrawalId,
}) => MsgCall(
  callerAddress: ownerAddress,
  packagePath: packagePath,
  functionName: 'CancelWithdrawal',
  arguments: ['$withdrawalId'],
);

/// Builds the `MsgCall` with which [guardianAddress] approves the withdrawal
/// [withdrawalId] from [ownerAddress]'s vault in the realm at [packagePath],
/// which pays it at once.
///
/// The call names the withdrawal only by its id, so show the user what
/// [VaultQueries.fetchVaultGuardianship] says it pays. The realm never
/// changes a withdrawal or uses its id again.
///
/// ```dart
/// final approval = buildVaultWithdrawalApprovalCall(
///   packagePath: vaultPackagePath,
///   guardianAddress: address,
///   ownerAddress: ownerAddress,
///   withdrawalId: withdrawal.id,
/// );
/// ```
MsgCall buildVaultWithdrawalApprovalCall({
  required String packagePath,
  required String guardianAddress,
  required String ownerAddress,
  required int withdrawalId,
}) => MsgCall(
  callerAddress: guardianAddress,
  packagePath: packagePath,
  functionName: 'ApproveWithdrawal',
  arguments: [ownerAddress, '$withdrawalId'],
);

/// Builds the two `MsgCall`s that send [amountInUgnot] from
/// [ownerAddress]'s wallet to [recipientAddress] through its vault in the
/// realm at [packagePath]: `Deposit` of the amount, then `Withdraw` of it.
///
/// In one transaction they spend the wallet's ugnot under the vault's daily
/// limit: a `Withdraw` over the limit fails the transaction, and the chain
/// reverts the `Deposit` with it.
///
/// ```dart
/// final messages = buildVaultSendCalls(
///   packagePath: vaultPackagePath,
///   ownerAddress: address,
///   recipientAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj',
///   amountInUgnot: 1500000,
/// );
/// final funded = await messages.estimateFundedTransaction(
///   rpcClient,
///   publicKey: publicKey,
/// );
/// ```
List<MsgCall> buildVaultSendCalls({
  required String packagePath,
  required String ownerAddress,
  required String recipientAddress,
  required int amountInUgnot,
}) => [
  buildVaultDepositCall(
    packagePath: packagePath,
    ownerAddress: ownerAddress,
    amountInUgnot: amountInUgnot,
  ),
  buildVaultWithdrawCall(
    packagePath: packagePath,
    ownerAddress: ownerAddress,
    recipientAddress: recipientAddress,
    amountInUgnot: amountInUgnot,
  ),
];

int _readInt64Result(String result) =>
    int.parse(_int64ResultPattern.firstMatch(result.trim())!.group(1)!);
