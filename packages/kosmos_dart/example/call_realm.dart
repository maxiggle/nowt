// Examples print their output so readers can run them.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:kosmos_dart/kosmos_dart.dart';

import 'mnemonic_signer.dart';

/// Calls a realm function with a MsgCall, signed by the recovery phrase on
/// standard input, then prints the realm's Render output.
///
/// ```bash
/// dart run example/call_realm.dart gno.land/r/demo/counter Increment \
///   < test_phrase.txt
/// ```
///
/// Arguments after the function name are passed to it as strings. The RPC
/// URL comes from GNO_RPC_URL and defaults to a local gnodev. Use only test
/// phrases that hold no real funds.
Future<void> main(List<String> arguments) async {
  if (arguments.length < 2) {
    stderr.writeln(
      'usage: call_realm.dart <package path> <function> [arguments...]',
    );
    exitCode = 64;
    return;
  }
  final packagePath = arguments[0];
  final rpcClient = GnoRpcClient(
    Uri.parse(
      Platform.environment['GNO_RPC_URL'] ?? 'http://127.0.0.1:26657',
    ),
  );
  final signer = MnemonicSigner(await readMnemonicFromStandardInput());
  try {
    final confirmedTransaction = await signAndBroadcast(
      [
        MsgCall(
          callerAddress: signer.address,
          packagePath: packagePath,
          functionName: arguments[1],
          arguments: arguments.sublist(2),
        ),
      ],
      rpcClient: rpcClient,
      signer: signer,
    );
    print('called in block ${confirmedTransaction.blockHeight}');
    print(await rpcClient.renderRealm(packagePath));
  } on TransactionSimulationFailedException catch (exception) {
    // A realm's own panic message, such as "vault: balance is too low".
    stderr.writeln('not called: ${exception.reason}');
    exitCode = 1;
  } finally {
    signer.wipe();
    rpcClient.close();
  }
}
