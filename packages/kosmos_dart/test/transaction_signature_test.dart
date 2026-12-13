import 'dart:convert';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

// TEST ONLY. The public gnodev test1 mnemonic; it must never hold real funds.
const testOnlyMnemonic =
    'source bonus chronic canvas draft south burst lottery vacant surface '
    'solve popular case indicate oppose farm nothing bullet exhibit title '
    'speed wink action roast';

Uint8List deriveTestOnlyPrivateKey() => derivePrivateKeyFromSeed(
  deriveSeedFromMnemonic(Uint8List.fromList(utf8.encode(testOnlyMnemonic))),
);

// Sign bytes and expected signatures are golden vectors produced by
// gnokey v1.8.0 (gnokey sign).
void main() {
  group('createTransactionSignature', () {
    final goldenVectors = {
      'a MsgSend': (
        signBytes:
            '{"account_number":"7","chain_id":"dev","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"100000"},"memo":"","msgs":[{"@type":"/bank.MsgSend","amount":"1000000ugnot","from_address":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","to_address":"g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj"}],"sequence":"3"}',
        signatureBase64:
            '/b6bLGVjx5dC/AvVBTwx3a22vchjkw5berB54KRPXbdHh6h8yLtWoBb7LgNxz3bLHrP0UliJIVHvN+I2YDCGOQ==',
      ),
      'a MsgCall with arguments': (
        signBytes:
            '{"account_number":"123456","chain_id":"onyx-1","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"2000000"},"memo":"","msgs":[{"@type":"/vm.m_call","args":["g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj","2500000"],"caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"Withdraw","max_deposit":"","pkg_path":"gno.land/r/gnowt/vault/v1","send":""}],"sequence":"42"}',
        signatureBase64:
            'l0HeK8PrqZdjlY1g2Piv2ZvAfk7ghJJ44d37KUcOqTcaMHY9rMzRUEE8Jc/1URBVmsFZC04jUVpglWt68/0kUw==',
      ),
      'a MsgCall that sends ugnot with a memo': (
        signBytes:
            r'{"account_number":"123456","chain_id":"onyx-1","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"2000000"},"memo":"café \"quoted\" \u003ctag\u003e \u0026 ✓","msgs":[{"@type":"/vm.m_call","caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"Deposit","max_deposit":"","pkg_path":"gno.land/r/gnowt/vault/v1","send":"5000000ugnot"}],"sequence":"43"}',
        signatureBase64:
            'Nz/svCS2ERHX5zOgGJv+B4tHjfVPNjXh2f27g1CyJZZ+DCEYHmBeMxDbOoCbOitA8pYJbksgIlgKCQqqe0jOeQ==',
      ),
      'a MsgCall that caps its storage deposit': (
        signBytes:
            '{"account_number":"123456","chain_id":"onyx-1","fee":{"amount":[{"amount":"1000000","denom":"ugnot"}],"gas":"2000000"},"memo":"","msgs":[{"@type":"/vm.m_call","args":["g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj","2500000"],"caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"Withdraw","max_deposit":"134200ugnot","pkg_path":"gno.land/r/gnowt/vault/v1","send":""}],"sequence":"44"}',
        signatureBase64:
            // gnokey prints each vector on one line.
            // ignore: lines_longer_than_80_chars
            '0ScQPqRcGrC4YfSoZd6pqlbPWO5kH7vzeouGbexUixQxAiPU2k6dRUgEq7IKl8Ethc2aNlKLpTzfZqsncxvEwQ==',
      ),
    };

    for (final MapEntry(key: description, value: goldenVector)
        in goldenVectors.entries) {
      test('matches gnokey for $description', () {
        final signature = createTransactionSignature(
          Uint8List.fromList(utf8.encode(goldenVector.signBytes)),
          privateKey: deriveTestOnlyPrivateKey(),
        );

        expect(base64.encode(signature), goldenVector.signatureBase64);
      });
    }

    test('returns a low-S signature, as gno.land requires', () {
      // Half the secp256k1 group order, big-endian.
      final halfGroupOrder = BigInt.parse(
        '7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0',
        radix: 16,
      );
      for (var messageIndex = 0; messageIndex < 20; messageIndex++) {
        final signature = createTransactionSignature(
          Uint8List.fromList(utf8.encode('message $messageIndex')),
          privateKey: deriveTestOnlyPrivateKey(),
        );
        final sHex = signature
            .sublist(32)
            .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
            .join();

        expect(
          BigInt.parse(sHex, radix: 16) <= halfGroupOrder,
          isTrue,
          reason: 'S is above half the group order for message $messageIndex',
        );
      }
    });

    test('rejects a private key that is not 32 bytes', () {
      expect(
        () => createTransactionSignature(
          Uint8List.fromList(utf8.encode('{}')),
          privateKey: Uint8List(31),
        ),
        throwsA(isA<InvalidPrivateKeyException>()),
      );
    });

    test('rejects the zero key', () {
      expect(
        () => createTransactionSignature(
          Uint8List.fromList(utf8.encode('{}')),
          privateKey: Uint8List(32),
        ),
        throwsA(isA<InvalidPrivateKeyException>()),
      );
    });
  });
}
