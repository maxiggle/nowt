import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

void main() {
  late FakeGnowtStore seedStore;
  late FakePublicKeyStorage publicKeyStorage;
  late FakeGnoRpcClient rpcClient;
  late ProviderContainer container;
  late WalletSetupNotifier walletSetup;

  setUp(() async {
    seedStore = FakeGnowtStore();
    publicKeyStorage = FakePublicKeyStorage();
    rpcClient = FakeGnoRpcClient();
    container = ProviderContainer.test(
      overrides: [
        seedStoreProvider.overrideWithValue(seedStore),
        publicKeyStorageProvider.overrideWithValue(publicKeyStorage),
        rpcClientProvider.overrideWithValue(rpcClient),
      ],
    );
    walletSetup = container.read(walletSetupProvider.notifier);
    await pumpEventQueue();
  });

  WalletSetupState readSetup() => container.read(walletSetupProvider);
  String? readImportError() =>
      (readSetup() as WalletMissing).importErrorMessage;
  WalletAwaitingVault readAwaitingVault() => readSetup() as WalletAwaitingVault;
  WalletReady readWallet() => readSetup() as WalletReady;

  test('importWallet stores the seed and shows the gnokey address', () async {
    await walletSetup.importWallet('  ${testMnemonic.toUpperCase()}\n');

    expect(readWallet().address, testAddress);
    expect(seedStore.storedSeed, hasLength(64));
    expect(publicKeyStorage.savedPublicKey, readWallet().publicKey);
  });

  test('importWallet rejects a phrase with a missing word', () async {
    await walletSetup.importWallet(
      testMnemonic.split(' ').skip(1).join(' '),
    );

    expect(readImportError(), isNotNull);
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet names a misspelled word', () async {
    final words = testMnemonic.split(' ')..[4] = 'drafts';

    await walletSetup.importWallet(words.join(' '));

    expect(readImportError(), contains('Word 5'));
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet rejects swapped words by their checksum', () async {
    final words = testMnemonic.split(' ');
    final swappedWords = [words[1], words[0], ...words.skip(2)];

    await walletSetup.importWallet(swappedWords.join(' '));

    expect(readImportError(), contains('swapped'));
    expect(seedStore.promptReasons, isEmpty);
  });

  test('importWallet keeps no wallet when the prompt is cancelled', () async {
    seedStore.nextPromptFailure = const BiometricCancelledException();

    await walletSetup.importWallet(testMnemonic);

    expect(readImportError(), isNotNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
  });

  test('loadWallet ignores a public key whose seed is gone', () async {
    publicKeyStorage.savedPublicKey = Uint8List(33);

    container.invalidate(walletSetupProvider);
    expect(readSetup(), isA<WalletLoading>());
    await pumpEventQueue();

    expect(readSetup(), isA<WalletMissing>());
  });

  test('a wallet on this phone is found at startup', () async {
    await walletSetup.importWallet(testMnemonic);

    container.invalidate(walletSetupProvider);
    readSetup();
    await pumpEventQueue();

    expect(readWallet().address, testAddress);
  });

  test('removeWallet wipes the seed and the public key', () async {
    await walletSetup.importWallet(testMnemonic);

    await walletSetup.removeWallet();

    expect(seedStore.storedSeed, isNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
    expect(readSetup(), isA<WalletMissing>());
  });

  test('importWallet keeps a wallet whose vault is already open', () async {
    await walletSetup.importWallet(testMnemonic);

    expect(readWallet().address, testAddress);
    expect(seedStore.promptReasons, ['Protect your wallet']);
    expect(rpcClient.submittedTransactions, isEmpty);
  });

  group('without a vault', () {
    setUp(() => rpcClient.vault = null);

    test('importWallet opens the vault, then keeps the wallet', () async {
      rpcClient.requiredStorageDepositsInUgnot = [345000];
      final progressSteps = <String>[];
      container.listen(walletSetupProvider, (_, setup) {
        if (setup case WalletImporting(:final progress)) {
          progressSteps.add(progress);
        }
      });

      await walletSetup.importWallet(testMnemonic);

      final openVault = rpcClient.simulatedMessages.last as MsgCall;
      expect(openVault.functionName, 'OpenVault');
      expect(openVault.callerAddress, testAddress);
      expect(openVault.arguments, [Env.vaultGuardianAddress, '10000000']);
      expect(openVault.maxDepositInUgnot, 345000);
      expect(seedStore.promptReasons, [
        'Protect your wallet',
        'Open your vault, limited to 10 GNOT a day',
      ]);
      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(readWallet().address, testAddress);
      expect(publicKeyStorage.savedPublicKey, readWallet().publicKey);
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

      expect(publicKeyStorage.savedPublicKey, isNull);
      expect(readAwaitingVault().address, testAddress);
      expect(
        readAwaitingVault().errorMessage,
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

      expect(readWallet().address, testAddress);
      expect(rpcClient.submittedTransactions, hasLength(1));
    });

    test('importWallet asks to fund an address with no account', () async {
      rpcClient.account = null;

      await walletSetup.importWallet(testMnemonic);

      expect(readAwaitingVault().errorMessage, contains('faucet'));
    });

    test('importWallet asks to retry when onyx-1 cannot be reached', () async {
      rpcClient.nextRequestFailure = const RpcRequestException('offline');

      await walletSetup.importWallet(testMnemonic);

      expect(readAwaitingVault().errorMessage, contains('Could not reach'));
      expect(rpcClient.submittedTransactions, isEmpty);
    });

    test('importWallet asks to retry a cancelled vault approval', () async {
      container.listen(walletSetupProvider, (_, setup) {
        if (setup case WalletImporting(
          progress: 'Opening your vault: approve with biometrics',
        )) {
          seedStore.nextPromptFailure = const BiometricCancelledException();
        }
      });

      await walletSetup.importWallet(testMnemonic);

      expect(readAwaitingVault().errorMessage, contains('biometric'));
      expect(rpcClient.submittedTransactions, isEmpty);
    });

    test('openVault finds a vault that was confirmed late', () async {
      rpcClient.isConfirmationSlow = true;
      await walletSetup.importWallet(testMnemonic);
      expect(readAwaitingVault().errorMessage, contains('not confirmed'));
      rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 0);

      await walletSetup.openVault();

      expect(readWallet().address, testAddress);
      expect(rpcClient.submittedTransactions, hasLength(1));
    });

    test('discardWalletAwaitingVault wipes the seed', () async {
      rpcClient.balances = [];
      await walletSetup.importWallet(testMnemonic);

      await walletSetup.discardWalletAwaitingVault();

      expect(seedStore.storedSeed, isNull);
      expect(readSetup(), isA<WalletMissing>());
    });
  });
}
