import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gno_rpc_client_test.dart' show rpcUrl;

// Raw JSON-RPC responses of onyx-1 (rpc.onyx.testnets.gno.land), captured
// with curl on Dec 5, 2026. Each simulated transaction was built by kosmos_dart
// with a zeroed signature and a gas limit of 3,000,000,000, from
// g1hgu5stpmfn8u4kj78fjknxqcz3ju3np6k8lytt with a fee of 1 ugnot.
//
// - simulationSucceeded: a MsgSend of 1,000,000 ugnot, which used 932,648 gas.
// - simulationInsufficientFunds: a MsgSend of 999,000,000,000 ugnot.
// - simulationRealmPanic: a MsgCall of the vault's Withdraw from an address
//   that has no vault.
const consensusParamsResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "block_height": "1634001",
    "consensus_params": {
      "Block": {
        "MaxTxBytes": "1000000",
        "MaxDataBytes": "2000000",
        "MaxBlockBytes": "0",
        "MaxGas": "3000000000",
        "TimeIotaMS": "100"
      },
      "Validator": {
        "PubKeyTypeURLs": [
          "/tm.PubKeyEd25519"
        ]
      }
    }
  }
}
''';

const simulationSucceededResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": "Cp4BGnkKEy9iYW5rLlRyYW5zZmVyRXZlbnQSYgooZzFoZ3U1c3RwbWZuOHU0a2o3OGZqa254cWN6M2p1M25wNms4bHl0dBIoZzFzNDJod2c1cXd3YTg3NGxkNHloZ2t4djBhdHV4dW1tc3Z2OTI3cBoMMTAwMDAwMHVnbm90IiFtc2c6MCxzdWNjZXNzOnRydWUsbG9nOixldmVudHM6W10QgPiCrRYY0Oxx",
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const simulationInsufficientFundsResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": "CpsGCh0KGy9zdGQuSW5zdWZmaWNpZW50Q29pbnNFcnJvciL5BW1zZzowLHN1Y2Nlc3M6ZmFsc2UsbG9nOi0tPSBFcnJvciA9LS0KRGF0YTogc3RkLkluc3VmZmljaWVudENvaW5zRXJyb3J7YWJjaUVycm9yOnN0ZC5hYmNpRXJyb3J7fX0KTXNnIFRyYWNlczoKICAgIDAgIC9nbm9yb290L3RtMi9wa2cvc3RkL2Vycm9ycy5nbzoxMTAgLSBpbnN1ZmZpY2llbnQgYWNjb3VudCBmdW5kczsgODg5OTk5OTl1Z25vdCA8IDk5OTAwMDAwMDAwMHVnbm90ClN0YWNrIFRyYWNlOgogICAgMCAgL2dub3Jvb3QvdG0yL3BrZy9lcnJvcnMvZXJyb3JzLmdvOjkzCiAgICAxICAvZ25vcm9vdC90bTIvcGtnL3N0ZC9lcnJvcnMuZ286MTEwCiAgICAyICAvZ25vcm9vdC90bTIvcGtnL3Nkay9iYW5rL2tlZXBlci5nbzozOTMKICAgIDMgIC9nbm9yb290L3RtMi9wa2cvc2RrL2Jhbmsva2VlcGVyLmdvOjMwNgogICAgNCAgL2dub3Jvb3QvdG0yL3BrZy9zZGsvYmFuay9rZWVwZXIuZ286MTkxCiAgICA1ICAvZ25vcm9vdC90bTIvcGtnL3Nkay9iYW5rL2tlZXBlci5nbzoxNTgKICAgIDYgIC9nbm9yb290L3RtMi9wa2cvc2RrL2JhbmsvaGFuZGxlci5nbzo1MAogICAgNyAgL2dub3Jvb3QvdG0yL3BrZy9zZGsvYmFuay9oYW5kbGVyLmdvOjI4CiAgICA4ICAvZ25vcm9vdC90bTIvcGtnL3Nkay9iYXNlYXBwLmdvOjgzMwogICAgOSAgL2dub3Jvb3QvdG0yL3BrZy9zZGsvYmFzZWFwcC5nbzoxMTA0CiAgIDEwICAvZ25vcm9vdC90bTIvcGtnL3Nkay9oZWxwZXJzLmdvOjEyNwouLi4gMjIgbW9yZSBsaW5lcyBlbGlkZWQsZXZlbnRzOltdEID4gq0WGICRTA==",
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const simulationRealmPanicResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": "CrgGCjcKES9hYmNpLlN0cmluZ0Vycm9yEiIKIHZhdWx0OiB0aGlzIGFkZHJlc3MgaGFzIG5vIHZhdWx0IuQFbXNnOjAsc3VjY2VzczpmYWxzZSxsb2c6LS09IEVycm9yID0tLQpEYXRhOiBlcnJvcnMuRm10RXJyb3J7Zm9ybWF0OiJ2YXVsdDogdGhpcyBhZGRyZXNzIGhhcyBubyB2YXVsdCIsIGFyZ3M6W11pbnRlcmZhY2Uge30obmlsKX0KTXNnIFRyYWNlczoKICAgIDAgIC9nbm9yb290L3RtMi9wa2cvZXJyb3JzL2Vycm9ycy5nbzoxMDMgLSBWTSBwYW5pYzogdmF1bHQ6IHRoaXMgYWRkcmVzcyBoYXMgbm8gdmF1bHQKU3RhY2t0cmFjZToKcGFuaWM6IHZhdWx0OiB0aGlzIGFkZHJlc3MgaGFzIG5vIHZhdWx0CmZpbmRWYXVsdCBhdCBnbm8ubGFuZC9yL2cxNnB0MHgzMGMwaDA0cjQyaG51Mzd1d3JwcnI3cW11NjdlZHNlemcvdmF1bHQvdjEvdmF1bHQuZ25vOjUyCldpdGhkcmF3IGF0IGduby5sYW5kL3IvZzE2cHQweDMwYzBoMDRyNDJobnUzN3V3cnBycjdxbXU2N2Vkc2V6Zy92YXVsdC92MS9hcGkuZ25vOjQ2CgoKU3RhY2sgVHJhY2U6CiAgICAwICAvZ25vcm9vdC90bTIvcGtnL2Vycm9ycy9lcnJvcnMuZ286ODgKICAgIDEgIC9nbm9yb290L3RtMi9wa2cvZXJyb3JzL2Vycm9ycy5nbzoxMDMKICAgIDIgIC9nbm9yb290L2duby5sYW5kL3BrZy9zZGsvdm0va2VlcGVyLmdvOjE1NjcKICAgIDMgIC9nbm9yb290L2duby5sYW5kL3BrZy9zZGsvdm0va2VlcGVyLmdvOjE1MjEKICAgIDQgIC91c3IvbG9jYWwvZ28vc3JjL3J1bnRpbWUvcGFuaWMuZ286NzgzCi4uLiAyOSBtb3JlIGxpbmVzIGVsaWRlZCxldmVudHM6W10qFnZtLnZlcnNpb249djEuOC4xLXJjLjEQgPiCrRYYpPaSAw==",
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const senderAddress = 'g1hgu5stpmfn8u4kj78fjknxqcz3ju3np6k8lytt';
const recipientAddress = 'g1s42hwg5qwwa874ld4yhgkxv0atuxummsvv927p';
final Uint8List senderPublicKey = base64.decode(
  'Aqr5NKW5yoPZ+e0wZG4qHcv2o4mZ791FIyPmTuxi3Oyt',
);

// Answers consensus_params with [consensusParamsResponse] and abci_query
// with [simulationResponse], recording every request body.
(GnoRpcClient, List<Map<String, Object?>>) createClientSimulatingWith(
  String simulationResponse,
) {
  final requestBodies = <Map<String, Object?>>[];
  final httpClient = MockClient((request) async {
    final requestBody = jsonDecode(request.body) as Map<String, Object?>;
    requestBodies.add(requestBody);
    return http.Response(
      requestBody['method'] == 'consensus_params'
          ? consensusParamsResponse
          : simulationResponse,
      200,
    );
  });
  return (GnoRpcClient(rpcUrl, httpClient: httpClient), requestBodies);
}

Transaction createSendTransaction({required int gasWanted}) => Transaction(
  messages: const [
    MsgSend(
      fromAddress: senderAddress,
      toAddress: recipientAddress,
      amountInUgnot: 1000000,
    ),
  ],
  fee: TransactionFee(gasWanted: gasWanted, gasFeeInUgnot: 1),
);

void main() {
  group('simulateTransaction', () {
    test(
      'simulates the transaction unsigned, at the block gas limit',
      () async {
        final (client, requestBodies) = createClientSimulatingWith(
          simulationSucceededResponse,
        );

        await client.simulateTransaction(
          createSendTransaction(gasWanted: 100000),
          publicKey: senderPublicKey,
        );

        final expectedBytes = encodeSignedTransactionToAminoBinary(
          SignedTransaction(
            transaction: createSendTransaction(gasWanted: 3000000000),
            publicKey: senderPublicKey,
            signature: Uint8List(64),
          ),
        );
        expect(requestBodies.last['params'], {
          'path': '.app/simulate',
          'data': base64.encode(expectedBytes),
        });
      },
    );

    test('returns the gas the transaction used', () async {
      final (client, _) = createClientSimulatingWith(
        simulationSucceededResponse,
      );

      final gasUsed = await client.simulateTransaction(
        createSendTransaction(gasWanted: 100000),
        publicKey: senderPublicKey,
      );

      expect(gasUsed, 932648);
    });

    test("throws with the node's reason when the transaction would fail", () {
      final (client, _) = createClientSimulatingWith(
        simulationInsufficientFundsResponse,
      );

      expect(
        client.simulateTransaction(
          createSendTransaction(gasWanted: 100000),
          publicKey: senderPublicKey,
        ),
        throwsA(
          isA<TransactionSimulationFailedException>()
              .having(
                (exception) => exception.errorType,
                'errorType',
                '/std.InsufficientCoinsError',
              )
              .having(
                (exception) => exception.reason,
                'reason',
                'insufficient account funds; 88999999ugnot < 999000000000ugnot',
              )
              .having(
                (exception) => exception.isRealmPanic,
                'isRealmPanic',
                isFalse,
              ),
        ),
      );
    });

    test("throws with the realm's message when the realm panics", () {
      final (client, _) = createClientSimulatingWith(
        simulationRealmPanicResponse,
      );

      expect(
        client.simulateTransaction(
          createSendTransaction(gasWanted: 100000),
          publicKey: senderPublicKey,
        ),
        throwsA(
          isA<TransactionSimulationFailedException>()
              .having(
                (exception) => exception.reason,
                'reason',
                'vault: this address has no vault',
              )
              .having(
                (exception) => exception.isRealmPanic,
                'isRealmPanic',
                isTrue,
              ),
        ),
      );
    });
  });
}
