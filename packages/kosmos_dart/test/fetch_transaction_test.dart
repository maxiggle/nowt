import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gno_rpc_client_test.dart' show createClientAnsweringWith;

// Raw JSON-RPC responses from onyx-1 (rpc.onyx.testnets.gno.land), captured
// with curl on Dec 3, 2026, for other users' transactions:
//
// - transactionConfirmed: at height 1598877, without error.
// - transactionFailed: at height 1598319; its realm rejected the call.
// - transactionNotFound: for an all-zero hash.
const transactionConfirmedResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "hash": "kANneiVEDQs4Fg9oFTm6ImULbtAo93Kg0siiYUhTOKY=",
    "height": "1598877",
    "index": 0,
    "tx_result": {
      "ResponseBase": {
        "Error": null,
        "Data": "Cgo=",
        "Events": [
          {
            "@type": "/tm.Event",
            "type": "Insert",
            "attrs": [
              {
                "key": "start",
                "value": "2"
              },
              {
                "key": "count",
                "value": "2"
              },
              {
                "key": "root",
                "value": "1b6b0d13c8f1d9bac5f4bc814d970ea3c4e26f4fe2077214b77edbb9e3451c05"
              }
            ],
            "pkg_path": "gno.land/r/g19m3rt0ahcfe9j75jnjyyk5p2uqfkd55n8vqsml/speakeasy/v0"
          },
          {
            "@type": "/tm.StorageDepositEvent",
            "bytes_delta": "56",
            "fee_delta": "5600ugnot",
            "pkg_path": "gno.land/r/g19m3rt0ahcfe9j75jnjyyk5p2uqfkd55n8vqsml/speakeasy/v0"
          }
        ],
        "Log": "msg:0,success:true,log:,events:[]",
        "Info": ""
      },
      "GasWanted": "15712745",
      "GasUsed": "12009844"
    },
    "tx": "CowECgovdm0ubV9jYWxsEv0DCihnMXJ4azJodXI4dHN3cXR4emczdHVkNmc4NHh3c3htMnJzd2g1ZHZ1IkBnbm8ubGFuZC9yL2cxOW0zcnQwYWhjZmU5ajc1am5qeXlrNXAydXFma2Q1NW44dnFzbWwvc3BlYWtlYXN5L3YwKgZJbnNlcnQyLEcyc05FOGp4MmJyRjlMeUJUWmNPbzhUaWIwL2lCM0lVdDM3YnVlTkZIQVU9MtgCRzVodW51ZGg1d0JpV01xVkpBc1NHOHFmT0xYNFBlc0hNcmp1Mk1WUURRWVh5Y3hTTitSdllGZjB1dU0xSFJmMWhvNVVhcXJ1cHYvYlRlVzBESGIyd3dWUkk4UnQrbUJ4dytaZ096VVA0NHpydVZzeHlucHVxMEYyNi9RVUFjTkpIQU95bnhWU0ZPY0V1SkMrT3MxRzVuUzJQcEZZa3cxRHBiWnJybUhjeFA4SkF3Qk13dG4wbm1uR2NiQ1dmaWdzVXZEb1pNYys2aGdpNlAvYUQrREUyeFJkQXY1TWM5Zm1qL1RBVkpyblNnWE96cmJrK0dnR3ZHRURuUS9UcllETUw4ZmVzYUFvSWpjNzVkN2N1eVFGdXJPOCtTcTV6OHY1NUMxT2N3UXR5dFVrUHdLZEZmbnhLUWhCNUNrMElBc2VkZWVhOWZRcjg0dHRDRlpUQnhzL0xnPT0SEQjSh/4OEgoxNzI4NHVnbm90Gn4KOgoTL3RtLlB1YktleVNlY3AyNTZrMRIjCiECST49vrLn5PEkvh1E9Joi7v1Cbha8mb9pwYyOAARxD3sSQFgm9AUkD1ak5LpGbbJUPKTVx135jXZGB5TkdSt0qdU8M5XD9oRXmGIFEHeUaoQTjJMwxos4cMf2uug4Cfbwdv0="
  }
}
''';

const transactionFailedResponse = r'''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "hash": "eClgF1LgPwlSg9QU69+gSPi5JL7NFvMIT0hGpXN/Y8o=",
    "height": "1598319",
    "index": 0,
    "tx_result": {
      "ResponseBase": {
        "Error": {
          "@type": "/abci.StringError",
          "value": "gnomeguard: withdraw rejected: cooldown active, try again later"
        },
        "Data": null,
        "Events": null,
        "Log": "msg:0,success:false,log:--= Error =--\nData: errors.FmtError{format:\"gnomeguard: withdraw rejected: cooldown active, try again later\", args:[]interface {}(nil)}\nMsg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - VM panic: gnomeguard: withdraw rejected: cooldown active, try again later\nStacktrace:\npanic: gnomeguard: withdraw rejected: cooldown active, try again later\nWithdraw at gno.land/r/g12uq5txhf3nfgw384t2ztmua8uknvrqc2vkvuzn/gnomeguard/gnomeguard.gno:456\n\n\nStack Trace:\n    0  /gnoroot/tm2/pkg/errors/errors.go:88\n    1  /gnoroot/tm2/pkg/errors/errors.go:103\n    2  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1567\n    3  /gnoroot/gno.land/pkg/sdk/vm/keeper.go:1521\n    4  /usr/local/go/src/runtime/panic.go:783\n    5  /gnoroot/gnovm/pkg/gnolang/machine.go:1891\n... 26 more lines elided,events:[]",
        "Info": "vm.version=v1.8.1-rc.1"
      },
      "GasWanted": "5000000",
      "GasUsed": "2405678"
    },
    "tx": "CrUBCgovdm0ubV9jYWxsEqYBCihnMTJ1cTV0eGhmM25mZ3czODR0Mnp0bXVhOHVrbnZycWMydmt2dXpuIj5nbm8ubGFuZC9yL2cxMnVxNXR4aGYzbmZndzM4NHQyenRtdWE4dWtudnJxYzJ2a3Z1em4vZ25vbWVndWFyZCoIV2l0aGRyYXcyKGcxMnVxNXR4aGYzbmZndzM4NHQyenRtdWE4dWtudnJxYzJ2a3Z1em4yBjEwMDAwMBIQCICt4gQSCTUwMDB1Z25vdBp+CjoKEy90bS5QdWJLZXlTZWNwMjU2azESIwohArdO1TYinI++b9U9tCL+CauKQt7Al7ygkNJ5I2M8uDmjEkAK1JgikttRKpwOCbDflvRZ1/iTL4HvdqIjd2juPhYeiGGLN94iQHqoYhpBylKIZHCbISutdnf+1IVKesTXChEZ"
  }
}
''';

const transactionNotFoundResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "error": {
    "code": -32603,
    "message": "Internal error",
    "data": "Could not find tx result for hash #0000000000000000000000000000000000000000000000000000000000000000"
  }
}
''';

Uint8List decodeHex(String hex) => Uint8List.fromList([
  for (var index = 0; index < hex.length; index += 2)
    int.parse(hex.substring(index, index + 2), radix: 16),
]);

void main() {
  group('fetchTransaction', () {
    final confirmedHash = decodeHex(
      '9003677A25440D0B38160F681539BA22650B6ED028F772A0D2C8A261485338A6',
    );

    test('sends the hash base64-encoded to the tx method', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        transactionConfirmedResponse,
      );

      await client.fetchTransaction(confirmedHash);

      expect(requestBodies.single['method'], 'tx');
      expect(requestBodies.single['params'], {
        'hash': 'kANneiVEDQs4Fg9oFTm6ImULbtAo93Kg0siiYUhTOKY=',
      });
    });

    test(
      'returns the block height and gas of a confirmed transaction',
      () async {
        final (client, _) = createClientAnsweringWith(
          transactionConfirmedResponse,
        );

        final confirmedTransaction = await client.fetchTransaction(
          confirmedHash,
        );

        expect(confirmedTransaction.transactionHash, confirmedHash);
        expect(confirmedTransaction.blockHeight, 1598877);
        expect(confirmedTransaction.gasWanted, 15712745);
        expect(confirmedTransaction.gasUsed, 12009844);
      },
    );

    test('throws TransactionRejectedException, included in a block, when it '
        'failed', () {
      final (client, _) = createClientAnsweringWith(transactionFailedResponse);

      expect(
        client.fetchTransaction(
          decodeHex(
            '7829601752E03F095283D414EBDFA048F8B924BECD16F3084F4846A5737F63CA',
          ),
        ),
        throwsA(
          isA<TransactionRejectedException>()
              .having(
                (exception) => exception.errorType,
                'errorType',
                '/abci.StringError',
              )
              .having(
                (exception) => exception.isIncludedInBlock,
                'isIncludedInBlock',
                isTrue,
              )
              .having(
                (exception) => exception.blockHeight,
                'blockHeight',
                1598319,
              ),
        ),
      );
    });

    test('throws TransactionNotFoundException for an unknown hash', () {
      final (client, _) = createClientAnsweringWith(
        transactionNotFoundResponse,
      );
      final unknownHash = Uint8List(32);

      expect(
        client.fetchTransaction(unknownHash),
        throwsA(
          isA<TransactionNotFoundException>().having(
            (exception) => exception.transactionHash,
            'transactionHash',
            unknownHash,
          ),
        ),
      );
    });
  });
}
