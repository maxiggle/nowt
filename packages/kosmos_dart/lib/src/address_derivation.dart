import 'dart:typed_data';

import 'package:kosmos_dart/src/bech32_encoding.dart';
import 'package:pointycastle/digests/ripemd160.dart';
import 'package:pointycastle/digests/sha256.dart';

/// The bech32 human-readable part of every gno.land account address.
const gnoAddressPrefix = 'g';

const _compressedPublicKeyLengthInBytes = 33;
const _addressLengthInBytes = 20;

/// Derives the gno.land account address (`g1...`) of a compressed
/// secp256k1 public key, the same way gnokey does:
/// bech32 of RIPEMD-160(SHA-256(public key)).
///
/// ```dart
/// final publicKey = base64Decode(
///   'A+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2y',
/// );
/// deriveAddressFromPublicKey(publicKey);
/// // g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5
/// ```
///
/// Throws [InvalidPublicKeyException] unless [compressedPublicKey] is
/// 33 bytes starting with 0x02 or 0x03.
String deriveAddressFromPublicKey(Uint8List compressedPublicKey) {
  if (!_isCompressedPublicKey(compressedPublicKey)) {
    throw InvalidPublicKeyException(compressedPublicKey.length);
  }
  final publicKeyHash = RIPEMD160Digest().process(
    SHA256Digest().process(compressedPublicKey),
  );
  return encodeBech32(gnoAddressPrefix, publicKeyHash);
}

/// Decodes a gno.land account address into the 20-byte hash it encodes,
/// checking its `g` prefix and bech32 checksum.
///
/// ```dart
/// decodeAddress('g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5'); // 20 bytes
/// ```
///
/// Throws [InvalidAddressException] if [address] is not a valid `g1`
/// address, for example because of a typo the checksum catches.
Uint8List decodeAddress(String address) {
  final addressHash = decodeBech32(gnoAddressPrefix, address);
  if (addressHash == null || addressHash.length != _addressLengthInBytes) {
    throw InvalidAddressException(address);
  }
  return addressHash;
}

/// Whether [address] is a valid gno.land account address, for checking
/// what a user typed or scanned before building a transaction with it.
///
/// ```dart
/// isValidAddress('g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5'); // true
/// isValidAddress('g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf6'); // false
/// ```
bool isValidAddress(String address) {
  final addressHash = decodeBech32(gnoAddressPrefix, address);
  return addressHash != null && addressHash.length == _addressLengthInBytes;
}

bool _isCompressedPublicKey(Uint8List publicKey) =>
    publicKey.length == _compressedPublicKeyLengthInBytes &&
    (publicKey.first == 0x02 || publicKey.first == 0x03);

/// Thrown when a public key is not a 33-byte compressed secp256k1 key.
///
/// ```dart
/// try {
///   deriveAddressFromPublicKey(uncompressedPublicKey);
/// } on InvalidPublicKeyException catch (exception) {
///   print(exception.lengthInBytes); // 65
/// }
/// ```
class InvalidPublicKeyException implements Exception {
  /// Creates the exception for a key of [lengthInBytes] bytes.
  const InvalidPublicKeyException(this.lengthInBytes);

  /// Length of the rejected public key.
  final int lengthInBytes;

  @override
  String toString() =>
      'InvalidPublicKeyException: expected a 33-byte compressed secp256k1 '
      'public key starting with 0x02 or 0x03, got $lengthInBytes bytes';
}

/// Thrown when a string is not a valid gno.land account address.
///
/// ```dart
/// try {
///   decodeAddress(recipientAddress);
/// } on InvalidAddressException catch (exception) {
///   print('Not a gno.land address: ${exception.address}');
/// }
/// ```
class InvalidAddressException implements Exception {
  /// Creates the exception for the rejected [address].
  const InvalidAddressException(this.address);

  /// The rejected address, as given.
  final String address;

  @override
  String toString() =>
      'InvalidAddressException: $address is not a valid g1 address';
}
