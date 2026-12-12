import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/config/env.dart';

/// The daily limit of every vault the app opens: 10 GNOT in any 24 hours.
const vaultDailyLimitInUgnot = 10000000;

/// Throws [WrongNetworkException] unless the node serves [Env.chainId].
Future<void> ensureNodeServesOnyx(GnoRpcClient rpcClient) async {
  final nodeStatus = await rpcClient.fetchNodeStatus();
  if (nodeStatus.chainId != Env.chainId) {
    throw WrongNetworkException(nodeStatus.chainId);
  }
}

// A signature commits to one chain, so signing for the wrong one is useless.
class WrongNetworkException implements Exception {
  const WrongNetworkException(this.chainId);

  final String chainId;
}
