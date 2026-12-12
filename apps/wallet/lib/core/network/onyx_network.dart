import 'package:gno_dart/gno_dart.dart';

/// A public onyx-1 node run by Apollo Validator. The official node can fall
/// hours behind the chain, which shows old balances.
final Uri onyxRpcUrl = Uri.parse(
  'https://rpc.apollo-validator.eu/gnoland-onyx/',
);
const onyxChainId = 'onyx-1';

/// The vault realm v1 on onyx-1; see contracts/vault/README.md.
const vaultPackagePath =
    'gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1';

/// Guards every vault the app opens: it approves withdrawals over the
/// daily limit and changes to the vault's rules.
const vaultGuardianAddress = 'g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg';

/// The daily limit of every vault the app opens: 10 GNOT in any 24 hours.
const vaultDailyLimitInUgnot = 10000000;

/// Throws [WrongNetworkException] unless the node serves [onyxChainId].
Future<void> ensureNodeServesOnyx(GnoRpcClient rpcClient) async {
  final nodeStatus = await rpcClient.fetchNodeStatus();
  if (nodeStatus.chainId != onyxChainId) {
    throw WrongNetworkException(nodeStatus.chainId);
  }
}

// A signature commits to one chain, so signing for the wrong one is useless.
class WrongNetworkException implements Exception {
  const WrongNetworkException(this.chainId);

  final String chainId;
}
