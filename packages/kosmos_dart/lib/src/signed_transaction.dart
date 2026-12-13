import 'dart:typed_data';

import 'package:kosmos_dart/src/sign_bytes.dart';
import 'package:kosmos_dart/src/transaction.dart';
import 'package:kosmos_dart/src/transaction_signer.dart';

/// A [Transaction] together with its signer's public key and signature,
/// ready to be encoded and broadcast.
///
/// ```dart
/// final signedTransaction = await signTransaction(
///   transaction,
///   signer: hardwareWrappedSigner,
///   chainId: 'onyx-1',
///   accountNumber: 123456,
///   sequence: 42,
/// );
/// encodeSignedTransactionToAminoBinary(signedTransaction);
/// ```
class SignedTransaction {
  /// Pairs [transaction] with the [publicKey] and [signature] that sign it.
  const SignedTransaction({
    required this.transaction,
    required this.publicKey,
    required this.signature,
  });

  /// The transaction that was signed.
  final Transaction transaction;

  /// The signer's 33-byte compressed secp256k1 public key.
  final Uint8List publicKey;

  /// The 64-byte secp256k1 signature `r || s` over the sign bytes.
  final Uint8List signature;
}

/// Signs [transaction] with [signer] for [chainId], [accountNumber] and
/// [sequence].
///
/// [signer] is asked for exactly one signature, over the sign bytes. Show
/// the user what they are signing before calling this, since the signer may
/// prompt for approval.
///
/// ```dart
/// final signedTransaction = await signTransaction(
///   transaction,
///   signer: hardwareWrappedSigner,
///   chainId: 'onyx-1',
///   accountNumber: 123456,
///   sequence: 42,
/// );
/// ```
Future<SignedTransaction> signTransaction(
  Transaction transaction, {
  required TransactionSigner signer,
  required String chainId,
  required int accountNumber,
  required int sequence,
}) async {
  final signature = await signer.createSignature(
    buildSignBytes(
      transaction,
      chainId: chainId,
      accountNumber: accountNumber,
      sequence: sequence,
    ),
  );
  return SignedTransaction(
    transaction: transaction,
    publicKey: signer.publicKey,
    signature: signature,
  );
}
