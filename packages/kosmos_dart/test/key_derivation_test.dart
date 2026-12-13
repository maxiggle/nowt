import 'dart:convert';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

// TEST ONLY. The public gnodev test1 mnemonic; it must never hold real funds.
const testOnlyMnemonic =
    'source bonus chronic canvas draft south burst lottery vacant surface '
    'solve popular case indicate oppose farm nothing bullet exhibit title '
    'speed wink action roast';

// PBKDF2-HMAC-SHA512 of the mnemonic, salt "mnemonic", 2048 rounds, as
// computed independently by Python's hashlib.
const testOnlySeedHex =
    '865e665e4b16a8c1619cb9e01a7ff58c8c3ada44866f3b90c0c941d0a60b2e2c'
    '31744162c363508a2aef54c246842da56af7fce82184de161ab774820d391f90';

Uint8List decodeHex(String hex) => Uint8List.fromList([
  for (var index = 0; index < hex.length; index += 2)
    int.parse(hex.substring(index, index + 2), radix: 16),
]);

// Expected public keys and addresses come from gnokey v1.8.0
// (gnokey add -recover -account <n> -index <n>).
void main() {
  group('deriveSeedFromMnemonic', () {
    test('matches PBKDF2-HMAC-SHA512 with an empty passphrase', () {
      final seed = deriveSeedFromMnemonic(
        Uint8List.fromList(utf8.encode(testOnlyMnemonic)),
      );

      expect(seed, decodeHex(testOnlySeedHex));
    });
  });

  group('derivePrivateKeyFromSeed and derivePublicKeyFromPrivateKey', () {
    final seed = decodeHex(testOnlySeedHex);

    void expectGnokeyKey({
      required int accountIndex,
      required int addressIndex,
      required String publicKeyBase64,
      required String address,
    }) {
      final privateKey = derivePrivateKeyFromSeed(
        seed,
        accountIndex: accountIndex,
        addressIndex: addressIndex,
      );
      final publicKey = derivePublicKeyFromPrivateKey(privateKey);

      expect(base64Encode(publicKey), publicKeyBase64);
      expect(deriveAddressFromPublicKey(publicKey), address);
    }

    test('match gnokey at account 0, index 0', () {
      expectGnokeyKey(
        accountIndex: 0,
        addressIndex: 0,
        publicKeyBase64: 'A+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2y',
        address: 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
      );
    });

    test('match gnokey at account 0, index 1', () {
      expectGnokeyKey(
        accountIndex: 0,
        addressIndex: 1,
        publicKeyBase64: 'AgRVZeBhCNiXMgeopMseJTFgTUwWKdw1TibC+g1lyO3E',
        address: 'g1kcdd3n0d472g2p5l8svyg9t0wq6h5857nq992f',
      );
    });

    test('match gnokey at account 1, index 2', () {
      expectGnokeyKey(
        accountIndex: 1,
        addressIndex: 2,
        publicKeyBase64: 'AjpaXEiO2sbLAJE3BvCcFHMDYHZzKWiN05pDyIatm5/y',
        address: 'g16dverxg6s6vzha89k22c3zusx6sug5ycjyjq2j',
      );
    });
  });

  group('input checks', () {
    test('derivePrivateKeyFromSeed rejects a seed that is not 64 bytes', () {
      expect(
        () => derivePrivateKeyFromSeed(Uint8List(32)),
        throwsA(isA<InvalidSeedException>()),
      );
    });

    test(
      'derivePublicKeyFromPrivateKey rejects a key that is not 32 bytes',
      () {
        expect(
          () => derivePublicKeyFromPrivateKey(Uint8List(31)),
          throwsA(isA<InvalidPrivateKeyException>()),
        );
      },
    );

    test('derivePublicKeyFromPrivateKey rejects the zero key', () {
      expect(
        () => derivePublicKeyFromPrivateKey(Uint8List(32)),
        throwsA(isA<InvalidPrivateKeyException>()),
      );
    });
  });
}
