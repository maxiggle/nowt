import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

// Returns fixed bytes and records every sign request.
class RecordingSigner implements TransactionSigner {
  final List<Uint8List> requestedSignBytes = [];

  @override
  final Uint8List publicKey = Uint8List(33)..[0] = 0x02;

  final Uint8List fixedSignature = Uint8List(64)..[0] = 0x01;

  @override
  Future<Uint8List> createSignature(Uint8List signBytes) async {
    requestedSignBytes.add(signBytes);
    return fixedSignature;
  }
}

void main() {
  group('signTransaction', () {
    const transaction = Transaction(
      messages: [
        MsgSend(
          fromAddress: 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
          toAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj',
          amountInUgnot: 1000000,
        ),
      ],
      fee: TransactionFee(gasWanted: 100000, gasFeeInUgnot: 1000000),
    );

    test('asks the signer once, for the sign bytes', () async {
      final signer = RecordingSigner();

      await signTransaction(
        transaction,
        signer: signer,
        chainId: 'dev',
        accountNumber: 7,
        sequence: 3,
      );

      expect(signer.requestedSignBytes, [
        buildSignBytes(
          transaction,
          chainId: 'dev',
          accountNumber: 7,
          sequence: 3,
        ),
      ]);
    });

    test("pairs the transaction with the signer's key and signature", () async {
      final signer = RecordingSigner();

      final signedTransaction = await signTransaction(
        transaction,
        signer: signer,
        chainId: 'dev',
        accountNumber: 7,
        sequence: 3,
      );

      expect(signedTransaction.transaction, same(transaction));
      expect(signedTransaction.publicKey, signer.publicKey);
      expect(signedTransaction.signature, signer.fixedSignature);
    });
  });
}
