// Examples print their output so readers can run them.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:kosmos_dart/kosmos_dart.dart';

import 'mnemonic_signer.dart';

/// Buys a URL that answers HTTP 402 with an x402 price, signed by the
/// recovery phrase on standard input, and prints what it serves.
///
/// ```bash
/// dart run example/pay_x402.dart <url> <most gnot to pay> < test_phrase.txt
/// ```
///
/// The RPC URL comes from GNO_RPC_URL and defaults to a local gnodev. It
/// must serve the chain the seller takes payment on. Use only test phrases
/// that hold no real funds.
Future<void> main(List<String> arguments) async {
  final maxPriceInUgnot = arguments.length < 2
      ? null
      : parseGnotAmountToUgnot(arguments[1]);
  if (maxPriceInUgnot == null) {
    stderr.writeln('usage: pay_x402.dart <url> <most gnot to pay>');
    exitCode = 64;
    return;
  }
  final url = Uri.parse(arguments[0]);
  final rpcClient = GnoRpcClient(
    Uri.parse(
      Platform.environment['GNO_RPC_URL'] ?? 'http://127.0.0.1:26657',
    ),
  );
  final signer = MnemonicSigner(await readMnemonicFromStandardInput());
  try {
    final response = await http.get(url);
    final paymentRequiredHeader =
        response.headers[x402PaymentRequiredHeaderName];
    if (response.statusCode != 402 || paymentRequiredHeader == null) {
      print('nothing to pay: status ${response.statusCode}');
      return;
    }
    final payment = await rpcClient.prepareX402Payment(
      X402PaymentRequest.fromHeader(paymentRequiredHeader),
      publicKey: signer.publicKey,
    );
    print(
      'price: ${formatUgnotAsGnot(payment.amountInUgnot)} GNOT to '
      '${payment.payToAddress}, fee: '
      '${formatUgnotAsGnot(payment.transaction.fee.gasFeeInUgnot)} GNOT',
    );
    if (payment.amountInUgnot > maxPriceInUgnot) {
      stderr.writeln('not paid: the price is over ${arguments[1]} GNOT');
      exitCode = 1;
      return;
    }

    final paidResponse = await http.get(
      url,
      headers: {
        x402PaymentSignatureHeaderName: await payment.createSignatureHeader(
          signer,
        ),
      },
    );
    final settlementHeader =
        paidResponse.headers[x402PaymentResponseHeaderName];
    final settlement = settlementHeader == null
        ? null
        : X402Settlement.fromHeader(settlementHeader);
    if (settlement == null || !settlement.isSuccessful) {
      // A payment refused before it was settled is answered with a new 402.
      final refusalHeader = paidResponse.headers[x402PaymentRequiredHeaderName];
      final reason =
          settlement?.errorReason ??
          (refusalHeader == null
              ? 'status ${paidResponse.statusCode}'
              : X402PaymentRequest.fromHeader(refusalHeader).error);
      stderr.writeln(
        settlement?.isPending ?? false
            ? 'not confirmed yet; check the account before paying again'
            : 'not paid: $reason',
      );
      exitCode = 1;
      return;
    }
    final confirmedTransaction = await rpcClient.waitForTransaction(
      settlement.transactionHash!,
    );
    print('paid in block ${confirmedTransaction.blockHeight}');
    print(paidResponse.body);
  } on UnsupportedX402OffersException catch (exception) {
    stderr.writeln('not paid: no ugnot price on ${exception.chainId}');
    exitCode = 1;
  } on InsufficientFundsException catch (exception) {
    stderr.writeln('not paid: ${exception.shortfallInUgnot} ugnot short');
    exitCode = 1;
  } finally {
    signer.wipe();
    rpcClient.close();
  }
}
