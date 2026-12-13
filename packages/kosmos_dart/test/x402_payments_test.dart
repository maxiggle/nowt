import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'funded_transaction_estimation_test.dart' show balancesResponseHolding;
import 'gas_price_test.dart' show gasPriceResponse;
import 'gno_rpc_client_test.dart' show rpcUrl;
import 'simulate_transaction_test.dart'
    show consensusParamsResponse, simulationRealmPanicResponse;

// TEST ONLY. The public gnodev test1 mnemonic; it must never hold real funds.
const _testOnlyMnemonic =
    'source bonus chronic canvas draft south burst lottery vacant surface '
    'solve popular case indicate oppose farm nothing bullet exhibit title '
    'speed wink action roast';

// The payment-required header https://x402.gno.dev/weather answered with,
// captured with curl on Dec 12, 2026. It asks for 250000 ugnot on onyx-1.
const weatherPaymentRequiredHeader =
    'eyJ4NDAyVmVyc2lvbiI6MiwiZXJyb3IiOiJQYXltZW50IHJlcXVpcmVkIiwicmVzb3VyY2Ui'
    'OnsidXJsIjoiaHR0cHM6Ly94NDAyLmduby5kZXYvd2VhdGhlciIsImRlc2NyaXB0aW9uIjoi'
    'U2FtcGxlIHdlYXRoZXIgZGF0YSAoZGVtbykiLCJtaW1lVHlwZSI6ImFwcGxpY2F0aW9uL2pz'
    'b24ifSwiYWNjZXB0cyI6W3sic2NoZW1lIjoiZXhhY3QiLCJuZXR3b3JrIjoiZ25vOm9ueXgt'
    'MSIsImFzc2V0IjoidWdub3QiLCJhbW91bnQiOiIyNTAwMDAiLCJwYXlUbyI6ImcxdzZzOTUy'
    'ZTUzcWhhdGttNzYzZGphNjJkM3p4eng5aGVzNXkyZ2YiLCJtYXhUaW1lb3V0U2Vjb25kcyI6'
    'MzAwLCJleHRyYSI6eyJhcmVGZWVzU3BvbnNvcmVkIjpmYWxzZX19XX0=';

// The transaction the official client, @gnolang/x402, signs with test1 for
// _goldenOffer, at account number 12, sequence 7 and 1 ugnot per 1000 gas:
// client/exact/testdata/tsclient_master_payment.b64 of github.com/gnolang/x402
// at bca6473.
const _goldenTransactionBase64 =
    'CnIKDS9iYW5rLk1zZ1NlbmQSYQooZzFqZzhtdHV0dTlraGhmd2M0bnhtdWhjcGZ0ZjBwYWpk'
    'aGZ2c3FmNRIoZzF1N3k2Njd6NjR4Mmg3dmM2Zm1wY3ByZ2V5NGNrMjMzamF3dzl6cRoLMjUw'
    'MDAwdWdub3QSEQiA2sQJEgoyMDAwMHVnbm90Gn4KOgoTL3RtLlB1YktleVNlY3AyNTZrMRIj'
    'CiED4WE22xceMt9ImTWUHwVuIviYY+NznQq3zUnsQoOcnbISQARV6qteZ0KfxAUiBIKbZmfd'
    'GTiclZGbWv4HNZ8R0YN9czXUEGJx1XcmGkrM6vYZqa7dd40iomoohv3UcAcrKgAiDHg0MDIt'
    'aW50ZXJvcA==';

const Map<String, Object?> _goldenOffer = {
  'scheme': 'exact',
  'network': 'gno:dev',
  'asset': 'ugnot',
  'amount': '250000',
  'payTo': 'g1u7y667z64x2h7vc6fmpcprgey4ck233jaww9zq',
  'maxTimeoutSeconds': 300,
  'extra': {'areFeesSponsored': false, 'memo': 'x402-interop'},
};

const _resource = {
  'url': 'https://example.com/weather',
  'description': 'Weather data',
};

// Simulated gas that the SDK's 5% margin turns into the 10,000,000 gas the
// official client always asks for.
const _goldenGasUsed = 9523809;

class _Test1Signer implements TransactionSigner {
  final Uint8List _privateKey = derivePrivateKeyFromSeed(
    deriveSeedFromMnemonic(utf8.encode(_testOnlyMnemonic)),
  );
  int signatureCount = 0;

  @override
  Uint8List get publicKey => derivePublicKeyFromPrivateKey(_privateKey);

  @override
  Future<Uint8List> createSignature(Uint8List signBytes) async {
    signatureCount++;
    return createTransactionSignature(signBytes, privateKey: _privateKey);
  }
}

String _encodeHeader(Object? json) =>
    base64.encode(utf8.encode(jsonEncode(json)));

Map<String, Object?> _decodeHeader(String header) =>
    jsonDecode(utf8.decode(base64.decode(header))) as Map<String, Object?>;

X402PaymentRequest _requestOffering(List<Object?> offers) =>
    X402PaymentRequest.fromHeader(
      _encodeHeader({
        'x402Version': 2,
        'resource': _resource,
        'accepts': offers,
      }),
    );

// tm2 writes gas as zigzag varints; field 3 is the gas used.
String _simulationResponseUsing(int gasUsed) {
  final deliverTransactionBytes = [0x18];
  var remainingBits = gasUsed * 2;
  while (remainingBits > 0x7f) {
    deliverTransactionBytes.add((remainingBits & 0x7f) | 0x80);
    remainingBits >>= 7;
  }
  deliverTransactionBytes.add(remainingBits);
  return jsonEncode({
    'jsonrpc': '2.0',
    'id': 1,
    'result': {
      'response': {
        'ResponseBase': {'Error': null, 'Data': null, 'Log': ''},
        'Value': base64.encode(deliverTransactionBytes),
      },
    },
  });
}

// Answers as a node on chain dev where test1 has account number 12 and
// sequence 7.
GnoRpcClient _createClient({
  int balanceInUgnot = 1000000000,
  String? simulationResponse,
}) => GnoRpcClient(
  rpcUrl,
  httpClient: MockClient((request) async {
    final requestBody = jsonDecode(request.body) as Map<String, Object?>;
    final parameters = requestBody['params']! as Map<String, Object?>;
    final path = '${parameters['path'] ?? requestBody['method']}';
    return http.Response(switch (path) {
      'status' => jsonEncode({
        'result': {
          'node_info': {'network': 'dev'},
          'sync_info': {
            'latest_block_height': '1',
            'latest_block_time': '2026-12-12T00:00:00Z',
          },
        },
      }),
      'consensus_params' => consensusParamsResponse,
      'auth/gasprice' => gasPriceResponse,
      '.app/simulate' =>
        simulationResponse ?? _simulationResponseUsing(_goldenGasUsed),
      _ when path.startsWith('auth/accounts/') => jsonEncode({
        'result': {
          'response': {
            'ResponseBase': {
              'Data': _encodeHeader({
                'BaseAccount': {
                  'address': path.split('/').last,
                  'account_number': '12',
                  'sequence': '7',
                },
              }),
            },
          },
        },
      }),
      _ => balancesResponseHolding(balanceInUgnot),
    }, 200);
  }),
);

void main() {
  final signer = _Test1Signer();

  group('X402PaymentRequest.fromHeader', () {
    test('reads what a live seller asks for', () {
      final paymentRequest = X402PaymentRequest.fromHeader(
        weatherPaymentRequiredHeader,
      );

      expect(paymentRequest.resourceUrl, 'https://x402.gno.dev/weather');
      expect(paymentRequest.resourceDescription, 'Sample weather data (demo)');
      expect(paymentRequest.error, 'Payment required');
    });

    for (final (description, header) in [
      ('is not base64', 'not base64!'),
      ('is not JSON', base64.encode(utf8.encode('weather'))),
      ('is not a JSON object', _encodeHeader([1])),
      (
        'is x402 version 1',
        _encodeHeader({'x402Version': 1, 'accepts': <Object?>[]}),
      ),
      ('has no offers', _encodeHeader({'x402Version': 2})),
    ]) {
      test('throws FormatException when the header $description', () {
        expect(
          () => X402PaymentRequest.fromHeader(header),
          throwsFormatException,
        );
      });
    }
  });

  group('prepareX402Payment', () {
    test('builds a send of the price without signing it', () async {
      final countBefore = signer.signatureCount;

      final payment = await _createClient().prepareX402Payment(
        _requestOffering([_goldenOffer]),
        publicKey: signer.publicKey,
      );

      expect(payment.amountInUgnot, 250000);
      expect(payment.payToAddress, _goldenOffer['payTo']);
      expect(payment.chainId, 'dev');
      expect(payment.transaction.memo, 'x402-interop');
      expect(signer.signatureCount, countBefore);
    });

    test('pays twice the gas price', () async {
      final payment = await _createClient().prepareX402Payment(
        _requestOffering([_goldenOffer]),
        publicKey: signer.publicKey,
      );

      expect(payment.transaction.fee.gasWanted, 10000000);
      expect(payment.transaction.fee.gasFeeInUgnot, 20000);
    });

    test('skips offers it cannot pay', () async {
      final payment = await _createClient().prepareX402Payment(
        _requestOffering([
          'not an offer',
          {..._goldenOffer, 'network': 'eip155:84532', 'amount': '1'},
          _goldenOffer,
        ]),
        publicKey: signer.publicKey,
      );

      expect(payment.amountInUgnot, 250000);
    });

    for (final (description, terms) in <(String, Map<String, Object?>)>[
      ('another chain', {'network': 'gno:onyx-1'}),
      ('another scheme', {'scheme': 'upto'}),
      ('another asset', {'asset': 'uusdc'}),
      ('no amount', {'amount': null}),
      ('a zero amount', {'amount': '0'}),
      ('a negative amount', {'amount': '-1'}),
      ('a fractional amount', {'amount': '1.5'}),
      ('an amount past 64 bits', {'amount': '9223372036854775808'}),
      ('a malformed recipient', {'payTo': 'g1seller'}),
      (
        'an uppercase recipient',
        {'payTo': 'G1U7Y667Z64X2H7VC6FMPCPRGEY4CK233JAWW9ZQ'},
      ),
      (
        'an unknown transfer method',
        {
          'extra': {'assetTransferMethod': 'session'},
        },
      ),
      (
        'an unknown payment flow',
        {
          'extra': {'paymentFlow': 'upfront'},
        },
      ),
      (
        'a memo that is not text',
        {
          'extra': {'memo': 1},
        },
      ),
      (
        'a memo over 256 bytes',
        {
          'extra': {'memo': 'é' * 129},
        },
      ),
    ]) {
      test('refuses an offer with $description', () async {
        await expectLater(
          _createClient().prepareX402Payment(
            _requestOffering([
              {..._goldenOffer, ...terms},
            ]),
            publicKey: signer.publicKey,
          ),
          throwsA(
            isA<UnsupportedX402OffersException>().having(
              (exception) => exception.chainId,
              'chainId',
              'dev',
            ),
          ),
        );
      });
    }

    test('throws when the payer cannot cover the price', () async {
      await expectLater(
        _createClient(balanceInUgnot: 249999).prepareX402Payment(
          _requestOffering([_goldenOffer]),
          publicKey: signer.publicKey,
        ),
        throwsA(isA<InsufficientFundsException>()),
      );
    });

    test('throws when the payment would fail on chain', () async {
      await expectLater(
        _createClient(
          simulationResponse: simulationRealmPanicResponse,
        ).prepareX402Payment(
          _requestOffering([_goldenOffer]),
          publicKey: signer.publicKey,
        ),
        throwsA(isA<TransactionSimulationFailedException>()),
      );
    });
  });

  group('createSignatureHeader', () {
    test('signs the official client transaction byte for byte', () async {
      final payment = await _createClient().prepareX402Payment(
        _requestOffering([_goldenOffer]),
        publicKey: signer.publicKey,
      );

      final paymentJson = _decodeHeader(
        await payment.createSignatureHeader(signer),
      );

      expect(paymentJson, {
        'x402Version': 2,
        'resource': _resource,
        'accepted': _goldenOffer,
        'payload': {'transaction': _goldenTransactionBase64},
      });
    });

    test('repeats the extensions the seller sent', () async {
      const extensions = {
        'receipts': {
          'info': {'id': 7},
          'schema': <String, Object?>{},
        },
      };
      final payment = await _createClient().prepareX402Payment(
        X402PaymentRequest.fromHeader(
          _encodeHeader({
            'x402Version': 2,
            'accepts': [_goldenOffer],
            'extensions': extensions,
          }),
        ),
        publicKey: signer.publicKey,
      );

      final paymentJson = _decodeHeader(
        await payment.createSignatureHeader(signer),
      );

      expect(paymentJson['extensions'], extensions);
      expect(paymentJson, isNot(contains('resource')));
    });
  });

  group('X402Settlement.fromHeader', () {
    final transactionHashHex = 'ab' * 32;

    test('reads a settled payment', () {
      final settlement = X402Settlement.fromHeader(
        _encodeHeader({
          'success': true,
          'transaction': transactionHashHex,
          'network': 'gno:dev',
        }),
      );

      expect(settlement.isSuccessful, isTrue);
      expect(settlement.transactionHash, List.filled(32, 0xab));
      expect(settlement.isPending, isFalse);
    });

    test('keeps the hash of a pending payment', () {
      final settlement = X402Settlement.fromHeader(
        _encodeHeader({
          'success': false,
          'errorReason': 'settlement_pending',
          'transaction': transactionHashHex,
          'network': 'gno:dev',
        }),
      );

      expect(settlement.isSuccessful, isFalse);
      expect(settlement.isPending, isTrue);
      expect(settlement.transactionHash, isNotNull);
    });

    test('has no hash when nothing was broadcast', () {
      final settlement = X402Settlement.fromHeader(
        _encodeHeader({
          'success': false,
          'errorReason': 'duplicate_settlement',
          'transaction': '',
        }),
      );

      expect(settlement.transactionHash, isNull);
      expect(settlement.errorReason, 'duplicate_settlement');
    });

    test('throws FormatException for anything else', () {
      expect(
        () => X402Settlement.fromHeader(_encodeHeader({'paid': true})),
        throwsFormatException,
      );
    });
  });
}
