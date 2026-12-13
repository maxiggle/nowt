import 'dart:convert';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

const signerAddress = 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5';
const recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';
const vaultPackagePath = 'gno.land/r/gnowt/vault/v1';

// Public key of the gnodev test1 key, from the golden vectors.
final Uint8List signerPublicKey = base64.decode(
  'A+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2y',
);

// Signatures and expected bytes are golden vectors: what gnokey v1.8.0
// signs and broadcasts for each transaction.
void main() {
  group('encodeSignedTransactionToAminoBinary', () {
    test('matches gnokey for a MsgSend', () {
      const transaction = Transaction(
        messages: [
          MsgSend(
            fromAddress: signerAddress,
            toAddress: recipientAddress,
            amountInUgnot: 1000000,
          ),
        ],
        fee: TransactionFee(gasWanted: 100000, gasFeeInUgnot: 1000000),
      );

      final signedTransaction = SignedTransaction(
        transaction: transaction,
        publicKey: signerPublicKey,
        signature: base64.decode(
          '/b6bLGVjx5dC/AvVBTwx3a22vchjkw5berB54KRPXbdHh6h8yLtWoBb7LgNxz3bLHrP0UliJIVHvN+I2YDCGOQ==',
        ),
      );

      final transactionBytes = encodeSignedTransactionToAminoBinary(
        signedTransaction,
      );

      expect(
        base64.encode(transactionBytes),
        'CnMKDS9iYW5rLk1zZ1NlbmQSYgooZzFqZzhtdHV0dTlraGhmd2M0bnhtdWhjcGZ0ZjBwYWpkaGZ2c3FmNRIoZzF1czg0Mjh1MmE1c2F0cmx4emFncXFhNW02dm11emUwMjVhbmpsahoMMTAwMDAwMHVnbm90EhIIwJoMEgwxMDAwMDAwdWdub3Qafgo6ChMvdG0uUHViS2V5U2VjcDI1NmsxEiMKIQPhYTbbFx4y30iZNZQfBW4i+Jhj43OdCrfNSexCg5ydshJA/b6bLGVjx5dC/AvVBTwx3a22vchjkw5berB54KRPXbdHh6h8yLtWoBb7LgNxz3bLHrP0UliJIVHvN+I2YDCGOQ==',
      );
    });

    test('matches gnokey for a MsgCall that caps its storage deposit', () {
      const transaction = Transaction(
        messages: [
          MsgCall(
            callerAddress: signerAddress,
            packagePath: vaultPackagePath,
            functionName: 'Withdraw',
            arguments: [recipientAddress, '2500000'],
            maxDepositInUgnot: 134200,
          ),
        ],
        fee: TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000),
      );

      final signedTransaction = SignedTransaction(
        transaction: transaction,
        publicKey: signerPublicKey,
        signature: base64.decode(
          // gnokey prints each vector on one line.
          // ignore: lines_longer_than_80_chars
          '0ScQPqRcGrC4YfSoZd6pqlbPWO5kH7vzeouGbexUixQxAiPU2k6dRUgEq7IKl8Ethc2aNlKLpTzfZqsncxvEwQ==',
        ),
      );

      final transactionBytes = encodeSignedTransactionToAminoBinary(
        signedTransaction,
      );

      expect(
        base64.encode(transactionBytes),
        // gnokey prints each vector on one line.
        // ignore: lines_longer_than_80_chars
        'Cp4BCgovdm0ubV9jYWxsEo8BCihnMWpnOG10dXR1OWtoaGZ3YzRueG11aGNwZnRmMHBhamRoZnZzcWY1GgsxMzQyMDB1Z25vdCIZZ25vLmxhbmQvci9nbm93dC92YXVsdC92MSoIV2l0aGRyYXcyKGcxdXM4NDI4dTJhNXNhdHJseHphZ3FxYTVtNnZtdXplMDI1YW5qbGoyBzI1MDAwMDASEwiAkvQBEgwxMDAwMDAwdWdub3Qafgo6ChMvdG0uUHViS2V5U2VjcDI1NmsxEiMKIQPhYTbbFx4y30iZNZQfBW4i+Jhj43OdCrfNSexCg5ydshJA0ScQPqRcGrC4YfSoZd6pqlbPWO5kH7vzeouGbexUixQxAiPU2k6dRUgEq7IKl8Ethc2aNlKLpTzfZqsncxvEwQ==',
      );
    });

    test('matches gnokey for a MsgCall with arguments', () {
      const transaction = Transaction(
        messages: [
          MsgCall(
            callerAddress: signerAddress,
            packagePath: vaultPackagePath,
            functionName: 'Withdraw',
            arguments: [recipientAddress, '2500000'],
          ),
        ],
        fee: TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000),
      );

      final signedTransaction = SignedTransaction(
        transaction: transaction,
        publicKey: signerPublicKey,
        signature: base64.decode(
          'l0HeK8PrqZdjlY1g2Piv2ZvAfk7ghJJ44d37KUcOqTcaMHY9rMzRUEE8Jc/1URBVmsFZC04jUVpglWt68/0kUw==',
        ),
      );

      final transactionBytes = encodeSignedTransactionToAminoBinary(
        signedTransaction,
      );

      expect(
        base64.encode(transactionBytes),
        'CpEBCgovdm0ubV9jYWxsEoIBCihnMWpnOG10dXR1OWtoaGZ3YzRueG11aGNwZnRmMHBhamRoZnZzcWY1Ihlnbm8ubGFuZC9yL2dub3d0L3ZhdWx0L3YxKghXaXRoZHJhdzIoZzF1czg0Mjh1MmE1c2F0cmx4emFncXFhNW02dm11emUwMjVhbmpsajIHMjUwMDAwMBITCICS9AESDDEwMDAwMDB1Z25vdBp+CjoKEy90bS5QdWJLZXlTZWNwMjU2azESIwohA+FhNtsXHjLfSJk1lB8FbiL4mGPjc50Kt81J7EKDnJ2yEkCXQd4rw+upl2OVjWDY+K/Zm8B+TuCEknjh3fspRw6pNxowdj2szNFQQTwlz/VREFWawVkLTiNRWmCVa3rz/SRT',
      );
    });

    test('matches gnokey for a MsgCall that sends ugnot with a memo', () {
      const transaction = Transaction(
        messages: [
          MsgCall(
            callerAddress: signerAddress,
            packagePath: vaultPackagePath,
            functionName: 'Deposit',
            sendInUgnot: 5000000,
          ),
        ],
        fee: TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000),
        memo: 'café "quoted" <tag> & ✓',
      );

      final signedTransaction = SignedTransaction(
        transaction: transaction,
        publicKey: signerPublicKey,
        signature: base64.decode(
          'Nz/svCS2ERHX5zOgGJv+B4tHjfVPNjXh2f27g1CyJZZ+DCEYHmBeMxDbOoCbOitA8pYJbksgIlgKCQqqe0jOeQ==',
        ),
      );

      final transactionBytes = encodeSignedTransactionToAminoBinary(
        signedTransaction,
      );

      expect(
        base64.encode(transactionBytes),
        'CmoKCi92bS5tX2NhbGwSXAooZzFqZzhtdHV0dTlraGhmd2M0bnhtdWhjcGZ0ZjBwYWpkaGZ2c3FmNRIMNTAwMDAwMHVnbm90Ihlnbm8ubGFuZC9yL2dub3d0L3ZhdWx0L3YxKgdEZXBvc2l0EhMIgJL0ARIMMTAwMDAwMHVnbm90Gn4KOgoTL3RtLlB1YktleVNlY3AyNTZrMRIjCiED4WE22xceMt9ImTWUHwVuIviYY+NznQq3zUnsQoOcnbISQDc/7LwkthER1+czoBib/geLR431TzY14dn9u4NQsiWWfgwhGB5gXjMQ2zqAmzorQPKWCW5LICJYCgkKqntIznkiGmNhZsOpICJxdW90ZWQiIDx0YWc+ICYg4pyT',
      );
    });
  });
}
