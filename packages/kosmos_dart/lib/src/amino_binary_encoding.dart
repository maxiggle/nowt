import 'dart:convert';
import 'dart:typed_data';

import 'package:kosmos_dart/src/signed_transaction.dart';
import 'package:kosmos_dart/src/transaction.dart';
import 'package:pointycastle/digests/sha256.dart';

const _ugnotDenomination = 'ugnot';
const _wireTypeVarint = 0;
const _wireTypeLengthDelimited = 2;

/// Encodes [signedTransaction] in amino binary, the bytes gnokey broadcasts.
///
/// ```dart
/// final transactionBytes = encodeSignedTransactionToAminoBinary(
///   await signTransaction(
///     transaction,
///     signer: hardwareWrappedSigner,
///     chainId: 'onyx-1',
///     accountNumber: 123456,
///     sequence: 42,
///   ),
/// );
/// ```
Uint8List encodeSignedTransactionToAminoBinary(
  SignedTransaction signedTransaction,
) {
  // Field numbers follow the order of the fields in tm2's std.Tx and in the
  // Go structs of each message, which is how amino numbers them.
  final SignedTransaction(:transaction, :publicKey, :signature) =
      signedTransaction;
  final writer = _AminoWriter();
  for (final message in transaction.messages) {
    writer.writeEmbedded(1, _encodeMessageAsAny(message));
  }
  writer
    ..writeEmbedded(2, _encodeFee(transaction.fee))
    ..writeEmbedded(3, _encodeSignature(publicKey, signature))
    ..writeString(4, transaction.memo);
  return writer.toBytes();
}

/// Computes the hash that identifies [transactionBytes], a signed
/// transaction in amino binary, on chain: their SHA-256.
///
/// It needs no node, so a transaction can be looked up even when the answer
/// to submitting it was lost.
///
/// ```dart
/// final transactionHash = computeTransactionHash(transactionBytes);
/// await rpcClient.waitForTransaction(transactionHash);
/// ```
Uint8List computeTransactionHash(Uint8List transactionBytes) =>
    SHA256Digest().process(transactionBytes);

Uint8List _encodeMessageAsAny(TransactionMessage message) {
  final (typeUrl, value) = switch (message) {
    MsgSend() => ('/bank.MsgSend', _encodeMsgSend(message)),
    MsgCall() => ('/vm.m_call', _encodeMsgCall(message)),
  };
  return (_AminoWriter()
        ..writeString(1, typeUrl)
        ..writeEmbedded(2, value))
      .toBytes();
}

Uint8List _encodeMsgSend(MsgSend message) =>
    (_AminoWriter()
          ..writeString(1, message.fromAddress)
          ..writeString(2, message.toAddress)
          ..writeString(3, '${message.amountInUgnot}$_ugnotDenomination'))
        .toBytes();

Uint8List _encodeMsgCall(MsgCall message) {
  final writer = _AminoWriter()
    ..writeString(1, message.callerAddress)
    ..writeString(2, _formatUgnotCoins(message.sendInUgnot))
    ..writeString(3, _formatUgnotCoins(message.maxDepositInUgnot))
    ..writeString(4, message.packagePath)
    ..writeString(5, message.functionName);
  for (final argument in message.arguments) {
    writer.writeString(6, argument);
  }
  return writer.toBytes();
}

// Amino writes zero coins as an empty string, which the writer leaves out.
String _formatUgnotCoins(int amountInUgnot) =>
    amountInUgnot == 0 ? '' : '$amountInUgnot$_ugnotDenomination';

Uint8List _encodeFee(TransactionFee fee) =>
    (_AminoWriter()
          ..writeSignedVarint(1, fee.gasWanted)
          ..writeString(2, '${fee.gasFeeInUgnot}$_ugnotDenomination'))
        .toBytes();

Uint8List _encodeSignature(Uint8List publicKey, Uint8List signature) {
  final publicKeyAsAny = _AminoWriter()
    ..writeString(1, '/tm.PubKeySecp256k1')
    ..writeEmbedded(2, (_AminoWriter()..writeBytes(1, publicKey)).toBytes());
  return (_AminoWriter()
        ..writeEmbedded(1, publicKeyAsAny.toBytes())
        ..writeBytes(2, signature))
      .toBytes();
}

// Writes the protobuf wire format amino uses. Like amino, it leaves out
// empty strings, empty byte arrays and zero integers.
class _AminoWriter {
  final _bytes = BytesBuilder(copy: false);

  void writeString(int fieldNumber, String value) =>
      writeBytes(fieldNumber, Uint8List.fromList(utf8.encode(value)));

  void writeBytes(int fieldNumber, Uint8List value) {
    if (value.isEmpty) return;
    writeEmbedded(fieldNumber, value);
  }

  // Unlike writeBytes, writes the field even when [value] is empty, as
  // amino does for embedded structs.
  void writeEmbedded(int fieldNumber, Uint8List value) {
    _writeFieldKey(fieldNumber, _wireTypeLengthDelimited);
    _writeUnsignedVarint(value.length);
    _bytes.add(value);
  }

  // Amino encodes Go int64 fields as zigzag varints.
  void writeSignedVarint(int fieldNumber, int value) {
    if (value == 0) return;
    _writeFieldKey(fieldNumber, _wireTypeVarint);
    _writeUnsignedVarint((value << 1) ^ (value >> 63));
  }

  void _writeFieldKey(int fieldNumber, int wireType) =>
      _writeUnsignedVarint((fieldNumber << 3) | wireType);

  void _writeUnsignedVarint(int value) {
    var remaining = value;
    while (remaining >= 0x80 || remaining < 0) {
      _bytes.addByte((remaining & 0x7f) | 0x80);
      remaining >>>= 7;
    }
    _bytes.addByte(remaining);
  }

  Uint8List toBytes() => _bytes.takeBytes();
}
