import 'dart:io';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';

/// Signs with the key at `m/44'/118'/0'/0/0` of a recovery phrase held in
/// memory, the way gnokey derives it.
///
/// For examples and scripts only: an app keeps the key in secure storage
/// and implements [TransactionSigner] on top of it instead.
class MnemonicSigner implements TransactionSigner {
  /// Creates a signer for a recovery phrase given as UTF-8 bytes, which
  /// the signer keeps until [wipe] zeroes them.
  MnemonicSigner(this._mnemonicUtf8Bytes) {
    validateMnemonic(_mnemonicUtf8Bytes);
    publicKey = _signWithPrivateKey(derivePublicKeyFromPrivateKey);
    address = deriveAddressFromPublicKey(publicKey);
  }

  final Uint8List _mnemonicUtf8Bytes;

  @override
  late final Uint8List publicKey;

  /// The address the key signs for.
  late final String address;

  @override
  Future<Uint8List> createSignature(Uint8List signBytes) async =>
      _signWithPrivateKey(
        (privateKey) =>
            createTransactionSignature(signBytes, privateKey: privateKey),
      );

  /// Zeroes the recovery phrase once no more signatures are needed.
  void wipe() => _mnemonicUtf8Bytes.fillRange(0, _mnemonicUtf8Bytes.length, 0);

  T _signWithPrivateKey<T>(T Function(Uint8List privateKey) useKey) {
    final seed = deriveSeedFromMnemonic(_mnemonicUtf8Bytes);
    final privateKey = derivePrivateKeyFromSeed(seed);
    try {
      return useKey(privateKey);
    } finally {
      privateKey.fillRange(0, privateKey.length, 0);
      seed.fillRange(0, seed.length, 0);
    }
  }
}

/// Reads a recovery phrase from standard input as bytes, so it never
/// becomes a Dart String, and drops the trailing newline.
Future<Uint8List> readMnemonicFromStandardInput() async {
  final inputBytes = Uint8List.fromList(
    await stdin.expand((chunk) => chunk).toList(),
  );
  var end = inputBytes.length;
  while (end > 0 &&
      (inputBytes[end - 1] == 0x0a || inputBytes[end - 1] == 0x0d)) {
    end--;
  }
  final mnemonicUtf8Bytes = Uint8List.fromList(inputBytes.sublist(0, end));
  inputBytes.fillRange(0, inputBytes.length, 0);
  return mnemonicUtf8Bytes;
}

/// Estimates the fee for [messages], signs them with [signer] and waits for
/// a block to include them.
Future<ConfirmedTransaction> signAndBroadcast(
  List<TransactionMessage> messages, {
  required GnoRpcClient rpcClient,
  required MnemonicSigner signer,
}) async {
  // Fails here, before signing, if the transaction would fail on chain.
  final fee = await rpcClient.estimateTransactionFee(
    messages,
    publicKey: signer.publicKey,
  );
  final nodeStatus = await rpcClient.fetchNodeStatus();
  final account = await rpcClient.fetchAccount(signer.address);
  final signedTransaction = await signTransaction(
    Transaction(messages: messages, fee: fee),
    signer: signer,
    chainId: nodeStatus.chainId,
    accountNumber: account.accountNumber,
    sequence: account.sequence,
  );
  final transactionHash = await rpcClient.submitTransaction(
    encodeSignedTransactionToAminoBinary(signedTransaction),
  );
  return rpcClient.waitForTransaction(transactionHash);
}
