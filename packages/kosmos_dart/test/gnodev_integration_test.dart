@Tags(['gnodev'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

// TEST ONLY. The public gnodev test1 mnemonic, which gnodev funds at
// genesis; it must never hold real funds.
const _testOnlyMnemonic =
    'source bonus chronic canvas draft south burst lottery vacant surface '
    'solve popular case indicate oppose farm nothing bullet exhibit title '
    'speed wink action roast';

const _counterPackagePath = 'gno.land/r/demo/counter';

// Runs only through integration/test_against_gnodev.sh, which starts a fresh
// gnodev with the counter realm and sets GNODEV_RPC_URL.
void main() {
  final rpcClient = GnoRpcClient(
    Uri.parse(Platform.environment['GNODEV_RPC_URL'] ?? ''),
  );
  final sender = _MnemonicSigner(addressIndex: 0);
  final recipient = _MnemonicSigner(addressIndex: 1);

  Future<ConfirmedTransaction> signAndSubmit(
    List<TransactionMessage> messages,
  ) async {
    final fee = await rpcClient.estimateTransactionFee(
      messages,
      publicKey: sender.publicKey,
    );
    final account = await rpcClient.fetchAccount(sender.address);
    final signedTransaction = await signTransaction(
      Transaction(messages: messages, fee: fee),
      signer: sender,
      chainId: 'dev',
      accountNumber: account.accountNumber,
      sequence: account.sequence,
    );
    final transactionHash = await rpcClient.submitTransaction(
      encodeSignedTransactionToAminoBinary(signedTransaction),
    );
    return rpcClient.waitForTransaction(transactionHash);
  }

  test('fetchNodeStatus reads the chain gnodev serves', () async {
    final nodeStatus = await rpcClient.fetchNodeStatus();

    expect(nodeStatus.chainId, 'dev');
  });

  test('fetchAccount and fetchBalances read the funded account', () async {
    final account = await rpcClient.fetchAccount(sender.address);
    final balances = await rpcClient.fetchBalances(sender.address);

    expect(account.accountNumber, 0);
    expect(
      balances.singleWhere((coin) => coin.denomination == 'ugnot').amount,
      greaterThan(BigInt.zero),
    );
  });

  test('a signed MsgSend moves ugnot to the recipient', () async {
    const amountInUgnot = 1500000;

    final confirmedTransaction = await signAndSubmit([
      MsgSend(
        fromAddress: sender.address,
        toAddress: recipient.address,
        amountInUgnot: amountInUgnot,
      ),
    ]);

    expect(confirmedTransaction.gasUsed, greaterThan(0));
    final recipientBalances = await rpcClient.fetchBalances(recipient.address);
    expect(recipientBalances.single.amount, BigInt.from(amountInUgnot));
  });

  test('a signed MsgCall changes realm state', () async {
    expect(await rpcClient.renderRealm(_counterPackagePath), '0');

    await signAndSubmit([
      MsgCall(
        callerAddress: sender.address,
        packagePath: _counterPackagePath,
        functionName: 'Increment',
      ),
    ]);

    expect(await rpcClient.renderRealm(_counterPackagePath), '1');
  });

  test('estimateTransactionFee refuses a call that would fail', () async {
    await expectLater(
      rpcClient.estimateTransactionFee(
        [
          MsgCall(
            callerAddress: sender.address,
            packagePath: _counterPackagePath,
            functionName: 'Decrement',
          ),
        ],
        publicKey: sender.publicKey,
      ),
      throwsA(isA<TransactionSimulationFailedException>()),
    );
  });
}

// Signs with a key derived from the test mnemonic, wiping the seed and the
// private key after each signature as an app would.
class _MnemonicSigner implements TransactionSigner {
  _MnemonicSigner({required this.addressIndex}) {
    _withPrivateKey(
      (privateKey) => publicKey = derivePublicKeyFromPrivateKey(privateKey),
    );
    address = deriveAddressFromPublicKey(publicKey);
  }

  final int addressIndex;

  @override
  late final Uint8List publicKey;

  late final String address;

  @override
  Future<Uint8List> createSignature(Uint8List signBytes) async =>
      _withPrivateKey(
        (privateKey) =>
            createTransactionSignature(signBytes, privateKey: privateKey),
      );

  T _withPrivateKey<T>(T Function(Uint8List privateKey) useKey) {
    final mnemonicUtf8Bytes = Uint8List.fromList(
      utf8.encode(_testOnlyMnemonic),
    );
    final seed = deriveSeedFromMnemonic(mnemonicUtf8Bytes);
    final privateKey = derivePrivateKeyFromSeed(
      seed,
      addressIndex: addressIndex,
    );
    try {
      return useKey(privateKey);
    } finally {
      privateKey.fillRange(0, privateKey.length, 0);
      seed.fillRange(0, seed.length, 0);
      mnemonicUtf8Bytes.fillRange(0, mnemonicUtf8Bytes.length, 0);
    }
  }
}
