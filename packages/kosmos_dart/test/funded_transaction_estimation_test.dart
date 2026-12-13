import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gas_price_test.dart' show gasPriceResponse;
import 'gno_rpc_client_test.dart' show rpcUrl;
import 'simulate_transaction_test.dart'
    show
        consensusParamsResponse,
        recipientAddress,
        senderAddress,
        senderPublicKey,
        simulationRealmPanicResponse,
        simulationSucceededResponse;
import 'vault_realm_responses.dart';

const vaultPackagePath =
    'gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1';

// The balances response onyx-1 gives, holding [balanceInUgnot].
String balancesResponseHolding(int balanceInUgnot) => jsonEncode({
  'jsonrpc': '2.0',
  'id': 1,
  'result': {
    'response': {
      'ResponseBase': {
        'Error': null,
        'Data': base64.encode(utf8.encode('"${balanceInUgnot}ugnot"')),
        'Events': null,
        'Log': '',
        'Info': '',
      },
      'Key': null,
      'Value': null,
      'Proof': null,
      'Height': '0',
    },
  },
});

// Answers as onyx-1 did, for a signer holding [balanceInUgnot], giving
// [simulationResponses] to the simulations in turn. Records the messages
// of each simulation.
(GnoRpcClient, List<String>) createClientHolding(
  int balanceInUgnot, {
  List<String> simulationResponses = const [simulationSucceededResponse],
}) {
  final simulatedTransactions = <String>[];
  final httpClient = MockClient((request) async {
    final requestBody = jsonDecode(request.body) as Map<String, Object?>;
    final parameters = requestBody['params']! as Map<String, Object?>;
    final path = '${parameters['path'] ?? requestBody['method']}';
    if (path == '.app/simulate') {
      simulatedTransactions.add(parameters['data']! as String);
    }
    return http.Response(switch (path) {
      'consensus_params' => consensusParamsResponse,
      'auth/gasprice' => gasPriceResponse,
      '.app/simulate' => simulationResponses[simulatedTransactions.length - 1],
      _ => balancesResponseHolding(balanceInUgnot),
    }, 200);
  });
  return (GnoRpcClient(rpcUrl, httpClient: httpClient), simulatedTransactions);
}

const sendMessages = [
  MsgSend(
    fromAddress: senderAddress,
    toAddress: recipientAddress,
    amountInUgnot: 1000000,
  ),
];

final List<MsgCall> vaultSendMessages = buildVaultSendCalls(
  packagePath: vaultPackagePath,
  ownerAddress: senderAddress,
  recipientAddress: recipientAddress,
  amountInUgnot: 1,
);

void main() {
  group('estimateFundedTransaction', () {
    test('returns the fee when the balance covers it', () async {
      final (client, _) = createClientHolding(1001078);

      final funded = await sendMessages.estimateFundedTransaction(
        client,
        publicKey: senderPublicKey,
      );

      expect(funded.fee.gasFeeInUgnot, 1078);
      expect(funded.storageDepositInUgnot, 0);
      expect(funded.messages.single, same(sendMessages.single));
    });

    test('caps each call at the storage deposit the chain asks for', () async {
      final (client, simulatedTransactions) = createClientHolding(
        1000000,
        simulationResponses: [
          sendCappedAt1Response,
          sendCappedAsRequiredResponse,
        ],
      );

      final funded = await vaultSendMessages.estimateFundedTransaction(
        client,
        publicKey: senderPublicKey,
      );

      expect(simulatedTransactions, hasLength(2));
      final [deposit, withdraw] = funded.messages.cast<MsgCall>();
      expect(deposit.maxDepositInUgnot, 1);
      expect(withdraw.maxDepositInUgnot, 103700);
      expect(withdraw.arguments, [recipientAddress, '1']);
      expect(funded.storageDepositInUgnot, 103700);
    });

    test('counts the storage deposit in the shortfall', () async {
      final (fundedClient, _) = createClientHolding(
        1000000,
        simulationResponses: [
          sendCappedAt1Response,
          sendCappedAsRequiredResponse,
        ],
      );
      final funded = await vaultSendMessages.estimateFundedTransaction(
        fundedClient,
        publicKey: senderPublicKey,
      );
      final neededInUgnot = 1 + 103700 + funded.fee.gasFeeInUgnot;
      final (client, _) = createClientHolding(
        neededInUgnot - 1,
        simulationResponses: [
          sendCappedAt1Response,
          sendCappedAsRequiredResponse,
        ],
      );

      await expectLater(
        vaultSendMessages.estimateFundedTransaction(
          client,
          publicKey: senderPublicKey,
        ),
        throwsA(
          isA<InsufficientFundsException>()
              .having(
                (exception) => exception.neededInUgnot,
                'neededInUgnot',
                neededInUgnot,
              )
              .having(
                (exception) => exception.shortfallInUgnot,
                'shortfallInUgnot',
                1,
              )
              .having(
                (exception) => exception.isNeededAmountComplete,
                'isNeededAmountComplete',
                isTrue,
              ),
        ),
      );
    });

    test('names the deposit a signer cannot afford', () async {
      final (client, _) = createClientHolding(
        10000,
        simulationResponses: [
          openVaultCappedAt1Response,
          openVaultUnaffordableResponse,
        ],
      );
      final openVault = [
        buildOpenVaultCall(
          packagePath: vaultPackagePath,
          ownerAddress: senderAddress,
          guardianAddress: recipientAddress,
          dailyLimitInUgnot: 10000000,
        ),
      ];

      await expectLater(
        openVault.estimateFundedTransaction(client, publicKey: senderPublicKey),
        throwsA(
          isA<InsufficientFundsException>()
              .having(
                (exception) => exception.neededInUgnot,
                'neededInUgnot',
                344500,
              )
              .having(
                (exception) => exception.shortfallInUgnot,
                'shortfallInUgnot',
                334500,
              )
              .having(
                (exception) => exception.isNeededAmountComplete,
                'isNeededAmountComplete',
                isFalse,
              ),
        ),
      );
    });

    test('stops before simulating when the amount alone is short', () async {
      final (client, simulatedTransactions) = createClientHolding(400000);

      await expectLater(
        sendMessages.estimateFundedTransaction(
          client,
          publicKey: senderPublicKey,
        ),
        throwsA(
          isA<InsufficientFundsException>().having(
            (exception) => exception.shortfallInUgnot,
            'shortfallInUgnot',
            600000,
          ),
        ),
      );
      expect(simulatedTransactions, isEmpty);
    });

    test('rethrows a simulation that fails for another reason', () {
      final (client, _) = createClientHolding(
        1000000,
        simulationResponses: [simulationRealmPanicResponse],
      );

      expect(
        () => vaultSendMessages.estimateFundedTransaction(
          client,
          publicKey: senderPublicKey,
        ),
        throwsA(isA<TransactionSimulationFailedException>()),
      );
    });
  });
}
