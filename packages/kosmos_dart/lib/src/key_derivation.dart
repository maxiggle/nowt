import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/api.dart';
import 'package:pointycastle/digests/sha512.dart';
import 'package:pointycastle/ecc/curves/secp256k1.dart';
import 'package:pointycastle/key_derivators/api.dart';
import 'package:pointycastle/key_derivators/pbkdf2.dart';
import 'package:pointycastle/macs/hmac.dart';

const _seedLengthInBytes = 64;
const _privateKeyLengthInBytes = 32;
const _pbkdf2Rounds = 2048;
const _hmacSha512BlockLengthInBytes = 128;
const _hardenedIndexOffset = 0x80000000;
const _bip44Purpose = 44;
const _gnoCoinType = 118;
const _externalChain = 0;

final _secp256k1 = ECCurve_secp256k1();

/// Derives the 64-byte BIP-39 seed from a mnemonic, as gnokey does:
/// PBKDF2-HMAC-SHA512, 2048 rounds, salt `"mnemonic"`, no passphrase.
///
/// [mnemonicUtf8Bytes] must be the words in lowercase, separated by single
/// spaces. The mnemonic is not checked against the BIP-39 word list.
/// Callers should zero both the mnemonic bytes and the returned seed once
/// they are done with them.
///
/// ```dart
/// final seed = deriveSeedFromMnemonic(
///   Uint8List.fromList(utf8.encode('source bonus chronic ...')),
/// );
/// ```
Uint8List deriveSeedFromMnemonic(Uint8List mnemonicUtf8Bytes) {
  final pbkdf2 =
      PBKDF2KeyDerivator(
        HMac(SHA512Digest(), _hmacSha512BlockLengthInBytes),
      )..init(
        Pbkdf2Parameters(
          Uint8List.fromList(utf8.encode('mnemonic')),
          _pbkdf2Rounds,
          _seedLengthInBytes,
        ),
      );
  return pbkdf2.process(mnemonicUtf8Bytes);
}

/// Derives the secp256k1 private key at the gno.land path
/// `m/44'/118'/accountIndex'/0/addressIndex` from a BIP-39 [seed], as
/// `gnokey add -account <accountIndex> -index <addressIndex>` does.
///
/// Callers should zero the returned key right after signing.
///
/// ```dart
/// final privateKey = derivePrivateKeyFromSeed(seed);
/// try {
///   // sign with privateKey
/// } finally {
///   privateKey.fillRange(0, privateKey.length, 0);
/// }
/// ```
///
/// Throws [InvalidSeedException] unless [seed] is 64 bytes.
Uint8List derivePrivateKeyFromSeed(
  Uint8List seed, {
  int accountIndex = 0,
  int addressIndex = 0,
}) {
  if (seed.length != _seedLengthInBytes) {
    throw InvalidSeedException(seed.length);
  }
  RangeError.checkValueInInterval(accountIndex, 0, _hardenedIndexOffset - 1);
  RangeError.checkValueInInterval(addressIndex, 0, _hardenedIndexOffset - 1);

  var (privateKey, chainCode) = _computeSplitHmacSha512(
    key: Uint8List.fromList(utf8.encode('Bitcoin seed')),
    message: seed,
  );
  for (final childIndex in [
    _bip44Purpose + _hardenedIndexOffset,
    _gnoCoinType + _hardenedIndexOffset,
    accountIndex + _hardenedIndexOffset,
    _externalChain,
    addressIndex,
  ]) {
    final (childPrivateKey, childChainCode) = _deriveChildPrivateKey(
      privateKey,
      chainCode,
      childIndex,
    );
    _zeroBytes(privateKey);
    _zeroBytes(chainCode);
    privateKey = childPrivateKey;
    chainCode = childChainCode;
  }
  _zeroBytes(chainCode);
  return privateKey;
}

/// Derives the 33-byte compressed secp256k1 public key of [privateKey].
///
/// ```dart
/// final publicKey = derivePublicKeyFromPrivateKey(privateKey);
/// deriveAddressFromPublicKey(publicKey); // g1...
/// ```
///
/// Throws [InvalidPrivateKeyException] unless [privateKey] is 32 bytes
/// encoding a scalar between 1 and the secp256k1 group order.
Uint8List derivePublicKeyFromPrivateKey(Uint8List privateKey) {
  if (privateKey.length != _privateKeyLengthInBytes) {
    throw InvalidPrivateKeyException(
      'expected 32 bytes, got ${privateKey.length}',
    );
  }
  final scalar = _decodeScalar(privateKey);
  if (scalar == BigInt.zero || scalar >= _secp256k1.n) {
    throw const InvalidPrivateKeyException(
      'scalar is outside the secp256k1 group order',
    );
  }
  return (_secp256k1.G * scalar)!.getEncoded();
}

// BIP-32 private parent key to private child key (CKDpriv).
(Uint8List, Uint8List) _deriveChildPrivateKey(
  Uint8List parentPrivateKey,
  Uint8List parentChainCode,
  int childIndex,
) {
  final message = Uint8List(37);
  if (childIndex >= _hardenedIndexOffset) {
    message.setRange(1, 33, parentPrivateKey);
  } else {
    message.setRange(0, 33, derivePublicKeyFromPrivateKey(parentPrivateKey));
  }
  ByteData.sublistView(message).setUint32(33, childIndex);

  final (tweak, childChainCode) = _computeSplitHmacSha512(
    key: parentChainCode,
    message: message,
  );
  _zeroBytes(message);
  final childPrivateKey = _encodeScalar(
    (_decodeScalar(parentPrivateKey) + _decodeScalar(tweak)) % _secp256k1.n,
  );
  _zeroBytes(tweak);
  return (childPrivateKey, childChainCode);
}

(Uint8List, Uint8List) _computeSplitHmacSha512({
  required Uint8List key,
  required Uint8List message,
}) {
  final hmac = HMac(SHA512Digest(), _hmacSha512BlockLengthInBytes)
    ..init(KeyParameter(key));
  final digest = hmac.process(message);
  final halves = (digest.sublist(0, 32), digest.sublist(32));
  _zeroBytes(digest);
  return halves;
}

BigInt _decodeScalar(Uint8List bytes) => bytes.fold(
  BigInt.zero,
  (scalar, byte) => (scalar << 8) | BigInt.from(byte),
);

Uint8List _encodeScalar(BigInt scalar) {
  final bytes = Uint8List(_privateKeyLengthInBytes);
  var remaining = scalar;
  for (var index = bytes.length - 1; index >= 0; index--) {
    bytes[index] = (remaining & BigInt.from(0xff)).toInt();
    remaining >>= 8;
  }
  return bytes;
}

// Secrets in byte buffers we own are overwritten as soon as they are no
// longer needed. BigInt copies made for the curve arithmetic are immutable
// and cannot be wiped; that residue is a known limit of doing this in Dart.
void _zeroBytes(Uint8List bytes) => bytes.fillRange(0, bytes.length, 0);

/// Thrown when a BIP-39 seed is not 64 bytes.
///
/// ```dart
/// try {
///   derivePrivateKeyFromSeed(Uint8List(32));
/// } on InvalidSeedException catch (exception) {
///   print(exception.lengthInBytes); // 32
/// }
/// ```
class InvalidSeedException implements Exception {
  /// Creates the exception for a seed of [lengthInBytes] bytes.
  const InvalidSeedException(this.lengthInBytes);

  /// Length of the rejected seed.
  final int lengthInBytes;

  @override
  String toString() =>
      'InvalidSeedException: expected a 64-byte BIP-39 seed, '
      'got $lengthInBytes bytes';
}

/// Thrown when a private key is not a valid 32-byte secp256k1 scalar.
///
/// ```dart
/// try {
///   derivePublicKeyFromPrivateKey(Uint8List(32));
/// } on InvalidPrivateKeyException catch (exception) {
///   print(exception.reason);
/// }
/// ```
class InvalidPrivateKeyException implements Exception {
  /// Creates the exception, explaining why the key was rejected.
  const InvalidPrivateKeyException(this.reason);

  /// Why the key was rejected. Never contains key material.
  final String reason;

  @override
  String toString() => 'InvalidPrivateKeyException: $reason';
}
