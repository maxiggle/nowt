import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

final Uri rpcUrl = Uri.parse('http://127.0.0.1:26657');
const signerAddress = 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5';
const unusedAddress = 'g1qljy8m2z7lk0hjhlr8p03ymzvgtsmpfllfpdzu';

// Raw JSON-RPC responses from a local `gnodev local` node (gno v1.8.0, tm2
// v1.0.0-rc.0, chain id dev), captured with curl. The signer is the gnodev
// test1 key (TEST ONLY), account number 0; its transactions were built,
// signed and encoded by kosmos_dart.
//
// - accountFound: test1 after two sends, so sequence 2 and a public key.
// - accountNotFound: an address the chain has never seen; Data is null.
// - broadcastConfirmed: a MsgSend with 2,000,000 gas at sequence 1.
// - broadcastCheckTxOutOfGas: the same send with 100,000 gas, at sequence 0.
// - broadcastDeliverTxOutOfGas: with 1,000,000 gas, at sequence 0; it passed
//   check_tx and failed at height 3, spending its fee and sequence.
// - broadcastCheckTxUnauthorized: that transaction sent again.
// - broadcastInvalidParams: a tx that is not base64.
const accountFoundResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "ewogICJCYXNlQWNjb3VudCI6IHsKICAgICJhZGRyZXNzIjogImcxamc4bXR1dHU5a2hoZndjNG54bXVoY3BmdGYwcGFqZGhmdnNxZjUiLAogICAgImNvaW5zIjogIjk5OTk5OTcwMDAwMDB1Z25vdCIsCiAgICAicHVibGljX2tleSI6IHsKICAgICAgIkB0eXBlIjogIi90bS5QdWJLZXlTZWNwMjU2azEiLAogICAgICAidmFsdWUiOiAiQStGaE50c1hIakxmU0prMWxCOEZiaUw0bUdQamM1MEt0ODFKN0VLRG5KMnkiCiAgICB9LAogICAgImFjY291bnRfbnVtYmVyIjogIjAiLAogICAgInNlcXVlbmNlIjogIjIiCiAgfSwKICAiYXR0cmlidXRlcyI6ICIwIgp9",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const accountNotFoundResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "bnVsbA==",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const accountInvalidAddressResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": {
          "@type": "/std.InvalidAddressError"
        },
        "Data": null,
        "Events": null,
        "Log": "--= Error =--\nData: std.InvalidAddressError{abciError:std.abciError{}}\nMsg Traces:\n    0  gno/tm2/pkg/std/errors.go:98 - invalid query address not-an-address\nStack Trace:\n    0  gno/tm2/pkg/errors/errors.go:93\n    1  gno/tm2/pkg/std/errors.go:98\n    2  gno/tm2/pkg/sdk/auth/handler.go:189\n    3  gno/tm2/pkg/sdk/auth/handler.go:166\n    4  gno/tm2/pkg/sdk/baseapp.go:641\n    5  gno/tm2/pkg/sdk/baseapp.go:473\n    6  gno/tm2/pkg/bft/abci/client/local_client.go:193\n    7  gno/tm2/pkg/bft/appconn/app_conn.go:144\n    8  gno/tm2/pkg/bft/rpc/core/abci.go:29\n    9  /opt/homebrew/Cellar/go/1.27.4/libexec/src/reflect/value.go:586\n   10  /opt/homebrew/Cellar/go/1.27.4/libexec/src/reflect/value.go:369\n... 15 more lines elided",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const broadcastConfirmedResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "check_tx": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "GasWanted": "2000000",
      "GasUsed": "623618"
    },
    "deliver_tx": {
      "ResponseBase": {
        "Error": null,
        "Data": "",
        "Events": [
          {
            "@type": "/bank.TransferEvent",
            "from": "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5",
            "to": "g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj",
            "coins": "1000000ugnot"
          }
        ],
        "Log": "msg:0,success:true,log:,events:[]",
        "Info": ""
      },
      "GasWanted": "2000000",
      "GasUsed": "1237944"
    },
    "hash": "AN6qIXpyIIkV5np/gm2YBPFAJ+/1TR2hf0TAzV+yRJ0=",
    "height": "5"
  }
}
''';

const broadcastCheckTxOutOfGasResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "check_tx": {
      "ResponseBase": {
        "Error": {
          "@type": "/std.OutOfGasError"
        },
        "Data": null,
        "Events": null,
        "Log": "--= Error =--\nData: std.OutOfGasError{abciError:std.abciError{}}\nMsg Traces:\n    0  gno/tm2/pkg/std/errors.go:122 - gas used (311747) exceeds tx's gas wanted (100000) during operation: DepthSet; simulate with consensus maximum (10000000000) to get real transaction usage\nStack Trace:\n    0  gno/tm2/pkg/errors/errors.go:93\n    1  gno/tm2/pkg/std/errors.go:122\n    2  gno/tm2/pkg/sdk/auth/ante.go:107\n    3  /opt/homebrew/Cellar/go/1.27.4/libexec/src/runtime/panic.go:859\n    4  gno/tm2/pkg/store/types/gas.go:227\n    5  gno/tm2/pkg/store/types/gas.go:83\n    6  gno/tm2/pkg/store/cache/store.go:192\n    7  gno/tm2/pkg/sdk/auth/keeper.go:107\n    8  gno/tm2/pkg/sdk/bank/keeper.go:256\n    9  gno/tm2/pkg/sdk/bank/keeper.go:404\n   10  gno/tm2/pkg/sdk/bank/keeper.go:316\n... 23 more lines elided",
        "Info": ""
      },
      "GasWanted": "0",
      "GasUsed": "0"
    },
    "deliver_tx": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "GasWanted": "0",
      "GasUsed": "0"
    },
    "hash": "v2cmJRRUdgZVknRVwMZylEgDIBHSBwHFQXIuIpZoGK4=",
    "height": "0"
  }
}
''';

const broadcastCheckTxUnauthorizedResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "check_tx": {
      "ResponseBase": {
        "Error": {
          "@type": "/std.UnauthorizedError"
        },
        "Data": null,
        "Events": null,
        "Log": "--= Error =--\nData: std.UnauthorizedError{abciError:std.abciError{}}\nMsg Traces:\n    0  gno/tm2/pkg/std/errors.go:86 - signature verification failed; verify correct account, sequence, and chain-id\nStack Trace:\n    0  gno/tm2/pkg/errors/errors.go:93\n    1  gno/tm2/pkg/std/errors.go:86\n    2  gno/tm2/pkg/sdk/auth/ante.go:363\n    3  gno/gno.land/pkg/gnoland/app.go:242\n    4  gno/tm2/pkg/sdk/baseapp.go:1057\n    5  gno/tm2/pkg/sdk/baseapp.go:709\n    6  gno/tm2/pkg/bft/abci/client/local_client.go:103\n    7  gno/tm2/pkg/bft/appconn/app_conn.go:115\n    8  gno/tm2/pkg/bft/mempool/clist_mempool.go:284\n    9  gno/tm2/pkg/bft/mempool/clist_mempool.go:214\n   10  gno/tm2/pkg/bft/rpc/core/mempool.go:88\n... 17 more lines elided",
        "Info": ""
      },
      "GasWanted": "0",
      "GasUsed": "0"
    },
    "deliver_tx": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "GasWanted": "0",
      "GasUsed": "0"
    },
    "hash": "Qq0mje1SJTXbbbLOFno/npOpZAsNLzjqDMuYYovIVtU=",
    "height": "0"
  }
}
''';

const broadcastDeliverTxOutOfGasResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "check_tx": {
      "ResponseBase": {
        "Error": null,
        "Data": null,
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "GasWanted": "1000000",
      "GasUsed": "927941"
    },
    "deliver_tx": {
      "ResponseBase": {
        "Error": {
          "@type": "/std.OutOfGasError"
        },
        "Data": null,
        "Events": null,
        "Log": "gas used (1235409) exceeds tx's gas wanted (1000000) during operation: DepthSet; simulate with consensus maximum (10000000000) to get real transaction usage",
        "Info": ""
      },
      "GasWanted": "1000000",
      "GasUsed": "1235409"
    },
    "hash": "Qq0mje1SJTXbbbLOFno/npOpZAsNLzjqDMuYYovIVtU=",
    "height": "3"
  }
}
''';

const broadcastInvalidParamsResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "error": {
    "code": -32602,
    "message": "Invalid params",
    "data": "json: cannot unmarshal string into Go value of type types.Tx: illegal base64 data at input byte 0"
  }
}
''';

// Answers every request with [responseBody] and records the request bodies
// it received.
(GnoRpcClient, List<Map<String, Object?>>) createClientAnsweringWith(
  String responseBody,
) {
  final requestBodies = <Map<String, Object?>>[];
  final httpClient = MockClient((request) async {
    requestBodies.add(jsonDecode(request.body) as Map<String, Object?>);
    return http.Response(responseBody, 200);
  });
  return (GnoRpcClient(rpcUrl, httpClient: httpClient), requestBodies);
}

void main() {
  group('fetchAccount', () {
    test('queries auth/accounts for the address', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        accountFoundResponse,
      );

      await client.fetchAccount(signerAddress);

      expect(requestBodies.single, {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'abci_query',
        'params': {'path': 'auth/accounts/$signerAddress', 'data': ''},
      });
    });

    test('returns the account number and sequence', () async {
      final (client, _) = createClientAnsweringWith(accountFoundResponse);

      final account = await client.fetchAccount(signerAddress);

      expect(account.address, signerAddress);
      expect(account.accountNumber, 0);
      expect(account.sequence, 2);
    });

    test(
      'throws AccountNotFoundException for an address never seen',
      () async {
        final (client, _) = createClientAnsweringWith(accountNotFoundResponse);

        expect(
          client.fetchAccount(unusedAddress),
          throwsA(
            isA<AccountNotFoundException>().having(
              (exception) => exception.address,
              'address',
              unusedAddress,
            ),
          ),
        );
      },
    );

    test('throws QueryRejectedException when the node rejects the query', () {
      final (client, _) = createClientAnsweringWith(
        accountInvalidAddressResponse,
      );

      expect(
        client.fetchAccount('not-an-address'),
        throwsA(
          isA<QueryRejectedException>().having(
            (exception) => exception.errorType,
            'errorType',
            '/std.InvalidAddressError',
          ),
        ),
      );
    });
  });

  group('broadcastTransaction', () {
    final transactionBytes = Uint8List.fromList([1, 2, 3]);

    test('sends the bytes base64-encoded to broadcast_tx_commit', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        broadcastConfirmedResponse,
      );

      await client.broadcastTransaction(transactionBytes);

      expect(requestBodies.single, {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'broadcast_tx_commit',
        'params': {'tx': 'AQID'},
      });
    });

    test('returns the hash, block height and gas of a confirmed '
        'transaction', () async {
      final (client, _) = createClientAnsweringWith(broadcastConfirmedResponse);

      final confirmedTransaction = await client.broadcastTransaction(
        transactionBytes,
      );

      expect(
        base64.encode(confirmedTransaction.transactionHash),
        'AN6qIXpyIIkV5np/gm2YBPFAJ+/1TR2hf0TAzV+yRJ0=',
      );
      expect(confirmedTransaction.blockHeight, 5);
      expect(confirmedTransaction.gasWanted, 2000000);
      expect(confirmedTransaction.gasUsed, 1237944);
    });

    test('throws TransactionRejectedException, not in a block, when check_tx '
        'fails', () {
      final (client, _) = createClientAnsweringWith(
        broadcastCheckTxOutOfGasResponse,
      );

      expect(
        client.broadcastTransaction(transactionBytes),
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
              ),
        ),
      );
    });

    test('reports an unauthorized error from check_tx', () {
      final (client, _) = createClientAnsweringWith(
        broadcastCheckTxUnauthorizedResponse,
      );

      expect(
        client.broadcastTransaction(transactionBytes),
        throwsA(
          isA<TransactionRejectedException>().having(
            (exception) => exception.errorType,
            'errorType',
            '/std.UnauthorizedError',
          ),
        ),
      );
    });

    test('throws TransactionRejectedException, included in a block, when '
        'deliver_tx fails', () {
      final (client, _) = createClientAnsweringWith(
        broadcastDeliverTxOutOfGasResponse,
      );

      expect(
        client.broadcastTransaction(transactionBytes),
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
                isTrue,
              )
              .having(
                (exception) => exception.blockHeight,
                'blockHeight',
                3,
              ),
        ),
      );
    });

    test('throws RpcRequestException for a JSON-RPC error', () {
      final (client, _) = createClientAnsweringWith(
        broadcastInvalidParamsResponse,
      );

      expect(
        client.broadcastTransaction(transactionBytes),
        throwsA(
          isA<RpcRequestException>().having(
            (exception) => exception.message,
            'message',
            contains('Invalid params'),
          ),
        ),
      );
    });
  });

  test(
    'throws RpcRequestException when the node never answers',
    () async {
      final client = GnoRpcClient(
        rpcUrl,
        httpClient: MockClient((request) => Completer<http.Response>().future),
        requestTimeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        client.fetchAccount(signerAddress),
        throwsA(
          isA<RpcRequestException>().having(
            (exception) => exception.message,
            'message',
            contains('did not answer'),
          ),
        ),
      );
    },
    timeout: const Timeout(Duration(seconds: 2)),
  );

  test('throws RpcRequestException when the node answers with an HTTP '
      'error', () {
    final client = GnoRpcClient(
      rpcUrl,
      httpClient: MockClient(
        (request) async => http.Response('Bad Gateway', 502),
      ),
    );

    expect(
      client.fetchAccount(signerAddress),
      throwsA(
        isA<RpcRequestException>().having(
          (exception) => exception.message,
          'message',
          contains('502'),
        ),
      ),
    );
  });
}
