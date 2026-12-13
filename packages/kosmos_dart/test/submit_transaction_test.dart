import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'fetch_transaction_test.dart' show transactionNotFoundResponse;
import 'gno_rpc_client_test.dart' show createClientAnsweringWith, rpcUrl;

// Raw JSON-RPC responses from a local `gnodev local` node (gno v1.8.0, chain
// id dev), captured on Dec 3, 2026. The signer is the gnodev test1 key (TEST
// ONLY); kosmos_dart built, signed and encoded both sends of 1 ugnot.
//
// - submitAccepted: broadcast_tx_sync of a send with 2,000,000 gas.
// - submitRejected: the next send with 100,000 gas, refused by check_tx.
// - acceptedTransactionConfirmed: the tx lookup of the accepted send, which
//   landed at height 3.
// - submitAlreadyInCache: broadcast_tx_sync of a send already submitted,
//   both while it waited for a block and after one included it.
const submitAcceptedResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "error": null,
    "data": null,
    "log": "",
    "hash": "SMgq1jvwlMxMFCquZNva68l9Jp2SZ+hMsVw/trqaTKk="
  }
}
''';

const submitRejectedResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "error": {
      "@type": "/std.OutOfGasError"
    },
    "data": null,
    "log": "--= Error =--\nData: std.OutOfGasError{abciError:std.abciError{}}\nMsg Traces:\n    0  gno/tm2/pkg/std/errors.go:122 - gas used (313592) exceeds tx's gas wanted (100000) during operation: DepthSet; simulate with consensus maximum (10000000000) to get real transaction usage\nStack Trace:\n    0  gno/tm2/pkg/errors/errors.go:93\n    1  gno/tm2/pkg/std/errors.go:122\n    2  gno/tm2/pkg/sdk/auth/ante.go:107\n    3  /opt/homebrew/Cellar/go/1.27.4/libexec/src/runtime/panic.go:859\n    4  gno/tm2/pkg/store/types/gas.go:227\n    5  gno/tm2/pkg/store/types/gas.go:83\n    6  gno/tm2/pkg/store/cache/store.go:192\n    7  gno/tm2/pkg/sdk/auth/keeper.go:107\n    8  gno/tm2/pkg/sdk/bank/keeper.go:256\n    9  gno/tm2/pkg/sdk/bank/keeper.go:404\n   10  gno/tm2/pkg/sdk/bank/keeper.go:316\n... 23 more lines elided",
    "hash": "RazEO2OjUo/HwOv7s7OwZXb0OKnHgvikqx58oDdHJ+c="
  }
}
''';

const acceptedTransactionConfirmedResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "hash": "SMgq1jvwlMxMFCquZNva68l9Jp2SZ+hMsVw/trqaTKk=",
    "height": "3",
    "index": 0,
    "tx_result": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": [
          {
            "@type": "/bank.TransferEvent",
            "from": "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5",
            "to": "g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj",
            "coins": "1ugnot"
          }
        ],
        "Log": "msg:0,success:true,log:,events:[]",
        "Info": ""
      },
      "GasWanted": "2000000",
      "GasUsed": "1235471"
    },
    "tx": "Cm0KDS9iYW5rLk1zZ1NlbmQSXAooZzFqZzhtdHV0dTlraGhmd2M0bnhtdWhjcGZ0ZjBwYWpkaGZ2c3FmNRIoZzF1czg0Mjh1MmE1c2F0cmx4emFncXFhNW02dm11emUwMjVhbmpsahoGMXVnbm90EhMIgJL0ARIMMTAwMDAwMHVnbm90Gn4KOgoTL3RtLlB1YktleVNlY3AyNTZrMRIjCiED4WE22xceMt9ImTWUHwVuIviYY+NznQq3zUnsQoOcnbISQCqatZezn31KiNqjg64NCSTYU9DxaBApYfmp4OPdHXnpMpShiGipSk+OfrkhSBcKkDUwMg7sH1QhAXRcaBpUbxw="
  }
}
''';

const submitAlreadyInCacheResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "error": {
    "code": -32603,
    "message": "Internal error",
    "data": "Tx already exists in cache"
  }
}
''';

final Uint8List acceptedTransactionHash = base64.decode(
  'SMgq1jvwlMxMFCquZNva68l9Jp2SZ+hMsVw/trqaTKk=',
);

// Answers requests with [responseBodies] in turn, repeating the last one,
// and counts the requests.
(GnoRpcClient, List<String>) createClientAnsweringInTurn(
  List<String> responseBodies,
) {
  final requestedMethods = <String>[];
  final httpClient = MockClient((request) async {
    final requestBody = jsonDecode(request.body) as Map<String, Object?>;
    requestedMethods.add(requestBody['method']! as String);
    final responseIndex = requestedMethods.length - 1;
    return http.Response(
      responseBodies[responseIndex < responseBodies.length
          ? responseIndex
          : responseBodies.length - 1],
      200,
    );
  });
  return (GnoRpcClient(rpcUrl, httpClient: httpClient), requestedMethods);
}

void main() {
  group('submitTransaction', () {
    final transactionBytes = Uint8List.fromList([1, 2, 3]);

    test('sends the bytes base64-encoded to broadcast_tx_sync', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        submitAcceptedResponse,
      );

      await client.submitTransaction(transactionBytes);

      expect(requestBodies.single['method'], 'broadcast_tx_sync');
      expect(requestBodies.single['params'], {'tx': 'AQID'});
    });

    test('returns the hash of an accepted transaction', () async {
      final (client, _) = createClientAnsweringWith(submitAcceptedResponse);

      expect(
        await client.submitTransaction(transactionBytes),
        acceptedTransactionHash,
      );
    });

    test('returns the hash when the node already holds it', () async {
      final (client, _) = createClientAnsweringWith(
        submitAlreadyInCacheResponse,
      );
      // The accepted send, as acceptedTransactionConfirmed records it.
      final acceptedTransactionBytes = base64.decode(
        'Cm0KDS9iYW5rLk1zZ1NlbmQSXAooZzFqZzhtdHV0dTlraGhmd2M0bnhtdWhjcGZ0ZjBwYW'
        'pkaGZ2c3FmNRIoZzF1czg0Mjh1MmE1c2F0cmx4emFncXFhNW02dm11emUwMjVhbmpsahoG'
        'MXVnbm90EhMIgJL0ARIMMTAwMDAwMHVnbm90Gn4KOgoTL3RtLlB1YktleVNlY3AyNTZrMR'
        'IjCiED4WE22xceMt9ImTWUHwVuIviYY+NznQq3zUnsQoOcnbISQCqatZezn31KiNqjg64N'
        'CSTYU9DxaBApYfmp4OPdHXnpMpShiGipSk+OfrkhSBcKkDUwMg7sH1QhAXRcaBpUbxw=',
      );

      expect(
        await client.submitTransaction(acceptedTransactionBytes),
        acceptedTransactionHash,
      );
    });

    test('throws TransactionRejectedException, not in a block, when the node '
        'refuses it', () {
      final (client, _) = createClientAnsweringWith(submitRejectedResponse);

      expect(
        client.submitTransaction(transactionBytes),
        throwsA(
          isA<TransactionRejectedException>()
              .having(
                (exception) => exception.errorType,
                'errorType',
                '/std.OutOfGasError',
              )
              .having(
                (exception) => exception.isIncludedInBlock,
                'isIncludedInBlock',
                isFalse,
              )
              .having(
                (exception) => exception.log,
                'log',
                contains("exceeds tx's gas wanted (100000)"),
              ),
        ),
      );
    });
  });

  group('waitForTransaction', () {
    test('polls until a block includes the transaction', () async {
      final (client, requestedMethods) = createClientAnsweringInTurn([
        transactionNotFoundResponse,
        transactionNotFoundResponse,
        acceptedTransactionConfirmedResponse,
      ]);

      final confirmedTransaction = await client.waitForTransaction(
        acceptedTransactionHash,
        pollInterval: Duration.zero,
      );

      expect(requestedMethods, ['tx', 'tx', 'tx']);
      expect(confirmedTransaction.blockHeight, 3);
      expect(confirmedTransaction.gasUsed, 1235471);
    });

    test(
      'throws TransactionConfirmationTimeoutException after the timeout',
      () {
        final (client, _) = createClientAnsweringInTurn([
          transactionNotFoundResponse,
        ]);

        expect(
          client.waitForTransaction(
            acceptedTransactionHash,
            timeout: const Duration(milliseconds: 50),
            pollInterval: const Duration(milliseconds: 10),
          ),
          throwsA(
            isA<TransactionConfirmationTimeoutException>().having(
              (exception) => exception.transactionHash,
              'transactionHash',
              acceptedTransactionHash,
            ),
          ),
        );
      },
    );
  });
}
