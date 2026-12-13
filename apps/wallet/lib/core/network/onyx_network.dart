import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/config/env.dart';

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
