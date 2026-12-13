import 'package:kosmos_dart/src/address_derivation.dart';
import 'package:kosmos_dart/src/gno_rpc_client.dart';
import 'package:kosmos_dart/src/rpc_exceptions.dart';
import 'package:kosmos_dart/src/transaction.dart';

// vm/qeval writes an int64 result as its value and type, such as
// "(5000000 int64)".
final _int64ResultPattern = RegExp(r'^\((-?\d+) int64\)$');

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
  )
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
