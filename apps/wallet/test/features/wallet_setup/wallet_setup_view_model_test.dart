import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/wallet_setup/view_model/wallet_setup_view_model.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

void main() {
  late FakeGnowtStore seedStore;
  late FakePublicKeyStorage publicKeyStorage;
  late FakeGnoRpcClient rpcClient;
  late WalletSetupViewModel walletSetup;

  setUp(() {
    seedStore = FakeGnowtStore();
    publicKeyStorage = FakePublicKeyStorage();
    rpcClient = FakeGnoRpcClient();
    walletSetup = WalletSetupViewModel(
      seedStore: seedStore,
      publicKeyStorage: publicKeyStorage,
      rpcClient: rpcClient,
    );
  });

  test('importWallet stores the seed and shows the gnokey address', () async {
    await walletSetup.importWallet('  ${testMnemonic.toUpperCase()}\n');

    expect(walletSetup.address, testAddress);
    expect(walletSetup.importErrorMessage, isNull);
    expect(seedStore.storedSeed, hasLength(64));
    expect(publicKeyStorage.savedPublicKey, walletSetup.publicKey);
  });

  test('importWallet rejects a phrase with a missing word', () async {
    await walletSetup.importWallet(
      testMnemonic.split(' ').skip(1).join(' '),
    );

    expect(walletSetup.importErrorMessage, isNotNull);
    expect(walletSetup.publicKey, isNull);
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet names a misspelled word', () async {
    final words = testMnemonic.split(' ')..[4] = 'drafts';

    await walletSetup.importWallet(words.join(' '));

    expect(walletSetup.importErrorMessage, contains('Word 5'));
    expect(walletSetup.publicKey, isNull);
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet rejects swapped words by their checksum', () async {
    final words = testMnemonic.split(' ');
    final swappedWords = [words[1], words[0], ...words.skip(2)];

    await walletSetup.importWallet(swappedWords.join(' '));

    expect(walletSetup.importErrorMessage, contains('swapped'));
    expect(walletSetup.publicKey, isNull);
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet keeps no wallet when the prompt is cancelled', () async {
    seedStore.nextPromptFailure = const BiometricCancelledException();

    await walletSetup.importWallet(testMnemonic);

    expect(walletSetup.importErrorMessage, isNotNull);
    expect(walletSetup.publicKey, isNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
    expect(walletSetup.setupProgress, isNull);
    expect(walletSetup.addressAwaitingVault, isNull);
  });

  test('loadWallet ignores a public key whose seed is gone', () async {
    publicKeyStorage.savedPublicKey = Uint8List(33);

    await walletSetup.loadWallet();

    expect(walletSetup.isLoading, isFalse);
    expect(walletSetup.publicKey, isNull);
  });

  test('removeWallet wipes the seed and the public key', () async {
    await walletSetup.importWallet(testMnemonic);

    await walletSetup.removeWallet();

    expect(seedStore.storedSeed, isNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
    expect(walletSetup.publicKey, isNull);
  });

  test('importWallet keeps a wallet whose vault is already open', () async {
    await walletSetup.importWallet(testMnemonic);

    expect(walletSetup.address, testAddress);
    expect(seedStore.promptReasons, ['Protect your wallet']);
    expect(rpcClient.submittedTransactions, isEmpty);
  });

  group('without a vault', () {
    setUp(() => rpcClient.vault = null);

    test('importWallet opens the vault, then keeps the wallet', () async {
      rpcClient.requiredStorageDepositsInUgnot = [345000];
      final progressSteps = <String>[];
      walletSetup.addListener(() {
        final progress = walletSetup.setupProgress;
        if (progress != null && !progressSteps.contains(progress)) {
          progressSteps.add(progress);
        }
      });

      await walletSetup.importWallet(testMnemonic);

      final openVault = rpcClient.simulatedMessages.last as MsgCall;
      expect(openVault.functionName, 'OpenVault');
      expect(openVault.callerAddress, testAddress);
      expect(openVault.arguments, [vaultGuardianAddress, '10000000']);
      expect(openVault.maxDepositInUgnot, 345000);
      expect(seedStore.promptReasons, [
        'Protect your wallet',
        'Open your vault, limited to 10 GNOT a day',
      ]);
      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(walletSetup.address, testAddress);
      expect(publicKeyStorage.savedPublicKey, walletSetup.publicKey);
      expect(walletSetup.setupProgress, isNull);
      expect(progressSteps, [
        'Protecting your wallet with biometrics',
        'Checking your vault on onyx-1',
        'Checking your GNOT covers the fee and storage deposit',
        'Opening your vault: approve with biometrics',
        'Waiting for onyx-1 to confirm your vault',
      ]);
    });

    test('importWallet waits for funds to pay the vault fee', () async {
      rpcClient.balances = [
        Coin(denomination: 'ugnot', amount: BigInt.from(1000)),
      ];

      await walletSetup.importWallet(testMnemonic);

      expect(walletSetup.publicKey, isNull);
      expect(publicKeyStorage.savedPublicKey, isNull);
      expect(walletSetup.addressAwaitingVault, testAddress);
      expect(
        walletSetup.vaultSetupErrorMessage,
        contains('0.000078 GNOT short'),
      );
      expect(rpcClient.submittedTransactions, isEmpty);
      expect(seedStore.promptReasons, ['Protect your wallet']);
    });

    test('openVault opens the vault once the wallet is funded', () async {
      rpcClient.balances = [];
      await walletSetup.importWallet(testMnemonic);
      rpcClient.balances = [
        Coin(denomination: 'ugnot', amount: BigInt.from(5000000)),
      ];

      await walletSetup.openVault();

      expect(walletSetup.address, testAddress);
      expect(walletSetup.vaultSetupErrorMessage, isNull);
      expect(rpcClient.submittedTransactions, hasLength(1));
    });

    test('importWallet asks to fund an address with no account', () async {
      rpcClient.account = null;

      await walletSetup.importWallet(testMnemonic);

      expect(walletSetup.publicKey, isNull);
      expect(walletSetup.vaultSetupErrorMessage, contains('faucet'));
    });

    test('importWallet asks to retry when onyx-1 cannot be reached', () async {
      rpcClient.nextRequestFailure = const RpcRequestException('offline');

      await walletSetup.importWallet(testMnemonic);

      expect(walletSetup.publicKey, isNull);
      expect(walletSetup.vaultSetupErrorMessage, contains('Could not reach'));
      expect(rpcClient.submittedTransactions, isEmpty);
    });

    test('importWallet asks to retry a cancelled vault approval', () async {
      walletSetup.addListener(() {
        if (walletSetup.setupProgress ==
            'Opening your vault: approve with biometrics') {
          seedStore.nextPromptFailure = const BiometricCancelledException();
        }
      });

      await walletSetup.importWallet(testMnemonic);

      expect(walletSetup.publicKey, isNull);
      expect(walletSetup.vaultSetupErrorMessage, contains('biometric'));
      expect(rpcClient.submittedTransactions, isEmpty);
    });

    test('openVault finds a vault that was confirmed late', () async {
      rpcClient.isConfirmationSlow = true;
      await walletSetup.importWallet(testMnemonic);
      expect(walletSetup.vaultSetupErrorMessage, contains('not confirmed'));
      rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 0);

      await walletSetup.openVault();

      expect(walletSetup.address, testAddress);
      expect(rpcClient.submittedTransactions, hasLength(1));
    });

    test('discardWalletAwaitingVault wipes the seed', () async {
      rpcClient.balances = [];
      await walletSetup.importWallet(testMnemonic);

      await walletSetup.discardWalletAwaitingVault();

      expect(seedStore.storedSeed, isNull);
      expect(walletSetup.addressAwaitingVault, isNull);
      expect(walletSetup.vaultSetupErrorMessage, isNull);
    });
  });
}
