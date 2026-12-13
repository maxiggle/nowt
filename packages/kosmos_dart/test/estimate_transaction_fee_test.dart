import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gas_price_test.dart' show gasPriceResponse, unsetGasPriceResponse;
import 'gno_rpc_client_test.dart' show rpcUrl;
import 'simulate_transaction_test.dart'
    show
        consensusParamsResponse,
        recipientAddress,
        senderAddress,
        senderPublicKey,
        simulationInsufficientFundsResponse,
        simulationSucceededResponse;

// Answers each request as onyx-1 did, simulating with [simulationResponse].
GnoRpcClient createClientEstimatingWith(
  String simulationResponse, {
  String gasPriceResponseBody = gasPriceResponse,
}) {
  final httpClient = MockClient((request) async {
    final requestBody = jsonDecode(request.body) as Map<String, Object?>;
    final parameters = requestBody['params']! as Map<String, Object?>;
    return http.Response(switch ((requestBody['method'], parameters['path'])) {
      ('consensus_params', _) => consensusParamsResponse,
      (_, 'auth/gasprice') => gasPriceResponseBody,
      _ => simulationResponse,
    }, 200);
  });
  return GnoRpcClient(rpcUrl, httpClient: httpClient);
}

const sendMessages = [
  MsgSend(
    fromAddress: senderAddress,
    toAddress: recipientAddress,
    amountInUgnot: 1000000,
  ),
];

void main() {
  group('estimateTransactionFee', () {
    test(
      'wants the simulated gas plus 5% and pays 10% over its price',
      () async {
        final client = createClientEstimatingWith(simulationSucceededResponse);

        final fee = await client.estimateTransactionFee(
          sendMessages,
          publicKey: senderPublicKey,
        );

        // 932,648 gas used + 46,633 = 979,281 gas, at 1 ugnot per 1,000 gas
        // is 980 ugnot, + 98 = 1,078 ugnot.
        expect(fee.gasWanted, 979281);
        expect(fee.gasFeeInUgnot, 1078);
      },
    );

    test('pays 1 ugnot when gas costs nothing', () async {
      final client = createClientEstimatingWith(
        simulationSucceededResponse,
        gasPriceResponseBody: unsetGasPriceResponse,
      );

      final fee = await client.estimateTransactionFee(
        sendMessages,
        publicKey: senderPublicKey,
      );

      expect(fee.gasFeeInUgnot, 1);
    });

    test('throws when the transaction would fail', () {
      final client = createClientEstimatingWith(
        simulationInsufficientFundsResponse,
      );

      expect(
        client.estimateTransactionFee(sendMessages, publicKey: senderPublicKey),
        throwsA(isA<TransactionSimulationFailedException>()),
      );
    });
  });
}
