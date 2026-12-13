import 'dart:convert';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:kosmos_dart/src/bech32_encoding.dart';
import 'package:pointycastle/digests/ripemd160.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:test/test.dart';

// Expected addresses come from gnokey v1.8.0 for the public gnodev test1
// mnemonic (TEST ONLY) at derivation index 0 and 1. The two keys cover both
// compressed public key prefixes, 0x03 and 0x02.
void main() {
  group('deriveAddressFromPublicKey', () {
    test('matches gnokey for test1 at index 0', () {
      final publicKey = base64Decode(
        'A+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2y',
      );

      expect(
        deriveAddressFromPublicKey(publicKey),
        'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
      );
    });

    test('matches gnokey for test1 at index 1', () {
      final publicKey = base64Decode(
        'AgRVZeBhCNiXMgeopMseJTFgTUwWKdw1TibC+g1lyO3E',
      );

      expect(
        deriveAddressFromPublicKey(publicKey),
        'g1kcdd3n0d472g2p5l8svyg9t0wq6h5857nq992f',
      );
    });

    test('rejects an uncompressed public key', () {
      final uncompressedPublicKey = Uint8List(65)..[0] = 0x04;

      expect(
        () => deriveAddressFromPublicKey(uncompressedPublicKey),
        throwsA(isA<InvalidPublicKeyException>()),
      );
    });

    test('rejects a 33-byte key without a compressed prefix', () {
      final publicKeyWithWrongPrefix = Uint8List(33)..[0] = 0x04;

      expect(
        () => deriveAddressFromPublicKey(publicKeyWithWrongPrefix),
        throwsA(isA<InvalidPublicKeyException>()),
      );
    });
  });

  group('decodeAddress', () {
    const testOnlyAddress = 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5';

    test('returns the public key hash the address encodes', () {
      final publicKey = base64Decode(
        'A+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2y',
      );

      expect(
        decodeAddress(testOnlyAddress),
        RIPEMD160Digest().process(SHA256Digest().process(publicKey)),
      );
    });

    test('accepts an all-uppercase address, as BIP-173 allows', () {
      expect(
        decodeAddress(testOnlyAddress.toUpperCase()),
        decodeAddress(testOnlyAddress),
      );
    });

    test('rejects a single mistyped character', () {
      expect(
        () => decodeAddress('g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf6'),
        throwsA(
          isA<InvalidAddressException>().having(
            (exception) => exception.address,
            'address',
            'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf6',
          ),
        ),
      );
    });
  });

  group('isValidAddress', () {
    test('accepts gnokey addresses', () {
      expect(
        isValidAddress('g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5'),
        isTrue,
      );
      expect(
        isValidAddress('g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj'),
        isTrue,
      );
    });

    test('rejects malformed addresses', () {
      for (final malformedAddress in [
        '',
        'g1',
        'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf6',
        'G1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
        'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqfb',
        'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsq',
        'cosmos1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
        ' g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
      ]) {
        expect(
          isValidAddress(malformedAddress),
          isFalse,
          reason: malformedAddress,
        );
      }
    });

    test('rejects valid bech32 whose payload is not 20 bytes', () {
      expect(isValidAddress(encodeBech32('g', Uint8List(32))), isFalse);
    });
  });
}
