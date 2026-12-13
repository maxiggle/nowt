import 'dart:typed_data';

import 'package:kosmos_dart/src/key_derivation.dart';
import 'package:pointycastle/api.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/curves/secp256k1.dart';
import 'package:pointycastle/macs/hmac.dart';
import 'package:pointycastle/signers/ecdsa_signer.dart';

const _privateKeyLengthInBytes = 32;
const _scalarLengthInBytes = 32;
const _hmacSha256BlockLengthInBytes = 64;

final _secp256k1 = ECCurve_secp256k1();
final BigInt _halfGroupOrder = _secp256k1.n >> 1;

/// Signs [signBytes] with the secp256k1 [privateKey], as `gnokey sign` does,
/// and returns the 64-byte signature `r || s`.
///
/// The signature is ECDSA over SHA-256 of [signBytes], with the nonce derived
/// deterministically (RFC 6979) and `s` in the lower half of the group order.
/// Callers should zero [privateKey] right after this returns.
///
/// ```dart
/// final privateKey = derivePrivateKeyFromSeed(seed);
/// try {
///   final signature = createTransactionSignature(
///     buildSignBytes(
///       transaction,
///       chainId: 'onyx-1',
///       accountNumber: 123456,
///       sequence: 42,
///     ),
///     privateKey: privateKey,
///   );
/// } finally {
///   privateKey.fillRange(0, privateKey.length, 0);
/// }
/// ```
///
/// Throws [InvalidPrivateKeyException] unless [privateKey] is 32 bytes
/// encoding a scalar between 1 and the secp256k1 group order.
Uint8List createTransactionSignature(
  Uint8List signBytes, {
  required Uint8List privateKey,
}) {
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

  final signer =
      ECDSASigner(
        SHA256Digest(),
        HMac(SHA256Digest(), _hmacSha256BlockLengthInBytes),
      )..init(
        true,
        PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(scalar, _secp256k1)),
      );
  final signature = signer.generateSignature(signBytes) as ECSignature;

  // gno.land rejects signatures whose s is in the upper half of the group
  // order, so a high s is replaced by its equally valid negation.
  final lowS = signature.s > _halfGroupOrder
      ? _secp256k1.n - signature.s
      : signature.s;

  return Uint8List(_scalarLengthInBytes * 2)
    ..setRange(0, _scalarLengthInBytes, _encodeScalar(signature.r))
    ..setRange(
      _scalarLengthInBytes,
      _scalarLengthInBytes * 2,
      _encodeScalar(lowS),
    );
}

BigInt _decodeScalar(Uint8List bytes) => bytes.fold(
  BigInt.zero,
  (scalar, byte) => (scalar << 8) | BigInt.from(byte),
);

Uint8List _encodeScalar(BigInt scalar) {
  final bytes = Uint8List(_scalarLengthInBytes);
  var remaining = scalar;
  for (var index = bytes.length - 1; index >= 0; index--) {
    bytes[index] = (remaining & BigInt.from(0xff)).toInt();
    remaining >>= 8;
  }
  return bytes;
}
