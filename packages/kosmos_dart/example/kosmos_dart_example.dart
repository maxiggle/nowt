// Examples print their output so readers can run them.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:kosmos_dart/kosmos_dart.dart';

/// Reads an address's GNOT balance, and the chain and gas price the node
/// reports. No key is needed.
///
/// ```bash
/// dart run example/kosmos_dart_example.dart <g1 address>
/// ```
///
/// The RPC URL comes from GNO_RPC_URL and defaults to the onyx-1 testnet.
/// See send_gnot.dart and call_realm.dart to sign and broadcast
/// transactions.
Future<void> main(List<String> arguments) async {
  if (arguments.isEmpty || !isValidAddress(arguments.first)) {
    stderr.writeln('usage: kosmos_dart_example.dart <g1 address>');
    exitCode = 64;
    return;
  }
  final address = arguments.first;
  final rpcClient = GnoRpcClient(
    Uri.parse(
      Platform.environment['GNO_RPC_URL'] ??
          'https://rpc.onyx.testnets.gno.land:443',
    ),
  );
  try {
    final nodeStatus = await rpcClient.fetchNodeStatus();
    final gasPrice = await rpcClient.fetchGasPrice();
    final balances = await rpcClient.fetchBalances(address);
    final ugnotBalance = balances
        .where((coin) => coin.denomination == 'ugnot')
        .fold(BigInt.zero, (total, coin) => total + coin.amount);

    print('chain: ${nodeStatus.chainId}');
    print(
      'gas price: ${gasPrice.priceInUgnot} ugnot per ${gasPrice.gasAmount} '
      'gas',
    );
    print('balance: ${formatUgnotAsGnot(ugnotBalance.toInt())} GNOT');
  } finally {
    rpcClient.close();
  }
}
