// Examples print their output so readers can run them.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:kosmos_dart/kosmos_dart.dart';

import 'mnemonic_signer.dart';

/// Sends GNOT with a MsgSend, signed by the recovery phrase on standard
/// input.
///
/// ```bash
/// dart run example/send_gnot.dart <g1 address> 1.5 < test_phrase.txt
/// ```
///
/// The RPC URL comes from GNO_RPC_URL and defaults to a local gnodev, which
/// funds the public test1 phrase at genesis. Use only test phrases that
/// hold no real funds.
Future<void> main(List<String> arguments) async {
  if (arguments.length < 2 || !isValidAddress(arguments[0])) {
    stderr.writeln('usage: send_gnot.dart <g1 address> <gnot>');
    exitCode = 64;
    return;
  }
  final recipientAddress = arguments[0];
  final amountInUgnot = parseGnotAmountToUgnot(arguments[1]);
  if (amountInUgnot == null || amountInUgnot == 0) {
    stderr.writeln('error: ${arguments[1]} is not a GNOT amount');
    exitCode = 64;
    return;
  }
  final rpcClient = GnoRpcClient(
    Uri.parse(
      Platform.environment['GNO_RPC_URL'] ?? 'http://127.0.0.1:26657',
    ),
  );
  final signer = MnemonicSigner(await readMnemonicFromStandardInput());
  try {
    final confirmedTransaction = await signAndBroadcast(
      [
        MsgSend(
          fromAddress: signer.address,
          toAddress: recipientAddress,
          amountInUgnot: amountInUgnot,
        ),
      ],
      rpcClient: rpcClient,
      signer: signer,
    );
    print(
      'sent ${formatUgnotAsGnot(amountInUgnot)} GNOT in block '
      '${confirmedTransaction.blockHeight}',
    );
  } on TransactionSimulationFailedException catch (exception) {
    stderr.writeln('not sent: ${exception.reason}');
    exitCode = 1;
  } finally {
    signer.wipe();
    rpcClient.close();
  }
}
