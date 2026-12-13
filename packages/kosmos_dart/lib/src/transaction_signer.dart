import 'dart:typed_data';

/// Signs transactions for the SDK without the SDK ever seeing the key.
///
/// The app implements this on top of its key storage: it unlocks the key
/// (for example after a biometric prompt), signs, and wipes the key before
/// returning. The SDK only passes in sign bytes and receives a signature.
///
/// ```dart
/// class HardwareWrappedSigner implements TransactionSigner {
///   HardwareWrappedSigner(this.publicKey);
///
///   @override
///   final Uint8List publicKey;
///
///   @override
///   Future<Uint8List> createSignature(Uint8List signBytes) async {
///     final seed = await unwrapSeedAfterBiometricApproval();
///     final privateKey = derivePrivateKeyFromSeed(seed);
///     try {
///       return createTransactionSignature(signBytes, privateKey: privateKey);
///     } finally {
///       privateKey.fillRange(0, privateKey.length, 0);
///       seed.fillRange(0, seed.length, 0);
///     }
///   }
/// }
/// ```
abstract interface class TransactionSigner {
  /// The signer's 33-byte compressed secp256k1 public key, which a signed
  /// transaction carries so gno.land can verify the signature.
  ///
  /// It is not secret, so the app can keep it next to the wrapped seed and
  /// return it without a biometric prompt.
  Uint8List get publicKey;

  /// Returns the 64-byte secp256k1 signature `r || s` over [signBytes], as
  /// `createTransactionSignature` produces.
  Future<Uint8List> createSignature(Uint8List signBytes);
}
