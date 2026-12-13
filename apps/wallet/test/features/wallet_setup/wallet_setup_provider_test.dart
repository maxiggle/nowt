import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

void main() {
  late FakeGnowtStore seedStore;
  late FakePublicKeyStorage publicKeyStorage;
  late FakeBackupRecordStorage backupRecordStorage;
  late FakeGnoRpcClient rpcClient;
  late ProviderContainer container;
  late WalletSetupNotifier walletSetup;

  setUp(() async {
    seedStore = FakeGnowtStore();
    publicKeyStorage = FakePublicKeyStorage();
    backupRecordStorage = FakeBackupRecordStorage();
    rpcClient = FakeGnoRpcClient();
    container = ProviderContainer.test(
      overrides: [
        seedStoreProvider.overrideWithValue(seedStore),
        publicKeyStorageProvider.overrideWithValue(publicKeyStorage),
        backupRecordStorageProvider.overrideWithValue(backupRecordStorage),
        rpcClientProvider.overrideWithValue(rpcClient),
      ],
    );
    walletSetup = container.read(walletSetupProvider.notifier);
    await pumpEventQueue();
  });

  WalletSetupState readSetup() => container.read(walletSetupProvider);
  String? readImportError() =>
      (readSetup() as WalletMissing).importErrorMessage;
  WalletReady readWallet() => readSetup() as WalletReady;

  test('importWallet stores the seed and shows the gnokey address', () async {
    await walletSetup.importWallet('  ${testMnemonic.toUpperCase()}\n');

    expect(readWallet().address, testAddress);
    expect(seedStore.storedSeed, hasLength(64));
    expect(publicKeyStorage.savedPublicKey, readWallet().publicKey);
    expect(backupRecordStorage.backedUpAddress, testAddress);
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

  test('removeWallet wipes everything kept about the wallet', () async {
    await walletSetup.importWallet(testMnemonic);

    await walletSetup.removeWallet();

    expect(seedStore.storedSeed, isNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
    expect(backupRecordStorage.backedUpAddress, isNull);
    expect(readSetup(), isA<WalletMissing>());
  });

  test('createWallet stores a new seed and shows its address', () async {
    await walletSetup.createWallet();

    final firstAddress = readWallet().address;
    expect(
      deriveAddressFromPublicKey(
        derivePublicKeyFromPrivateKey(
          derivePrivateKeyFromSeed(seedStore.storedSeed!),
        ),
      ),
      firstAddress,
    );
    expect(publicKeyStorage.savedPublicKey, readWallet().publicKey);
    expect(seedStore.promptReasons, ['Protect your wallet']);
    expect(rpcClient.submittedTransactions, isEmpty);
    expect(backupRecordStorage.backedUpAddress, isNull);

    await walletSetup.removeWallet();
    await walletSetup.createWallet();
    expect(readWallet().address, isNot(firstAddress));
  });

  test('createWallet keeps no wallet when the prompt is cancelled', () async {
    seedStore.nextPromptFailure = const BiometricCancelledException();

    await walletSetup.createWallet();

    expect(
      (readSetup() as WalletMissing).creationErrorMessage,
      contains('biometrics'),
    );
    expect(seedStore.storedSeed, isNull);
    expect(publicKeyStorage.savedPublicKey, isNull);
  });

  test('createWallet makes one wallet when tapped twice', () async {
    await [walletSetup.createWallet(), walletSetup.createWallet()].wait;

    expect(seedStore.promptReasons, ['Protect your wallet']);
  });

  group('restoreWallet', () {
    final backupFile = File(
      'test/fixtures/backup_made_with_openssl.json',
    ).readAsBytesSync();
    String? readRestoreError() =>
        (readSetup() as WalletMissing).restoreErrorMessage;

    test('brings back the wallet in a backup', () async {
      await walletSetup.restoreWallet(backupFile, 'TEST ONLY pässword');

      expect(readWallet().address, testAddress);
      expect(seedStore.storedSeed, deriveTestSeed());
      expect(seedStore.promptReasons, ['Protect your wallet']);
      expect(publicKeyStorage.savedPublicKey, deriveTestPublicKey());
      expect(backupRecordStorage.backedUpAddress, testAddress);
    });

    test('keeps no wallet when the password is wrong', () async {
      await walletSetup.restoreWallet(backupFile, 'TEST ONLY wrong');

      expect(readRestoreError(), contains('password'));
      expect(seedStore.promptReasons, isEmpty);
      expect(publicKeyStorage.savedPublicKey, isNull);
    });

    test('keeps no wallet when the file is not a backup', () async {
      await walletSetup.restoreWallet(Uint8List(3), 'TEST ONLY pässword');

      expect(readRestoreError(), contains('not a nowt backup'));
      expect(seedStore.promptReasons, isEmpty);
    });

    test('can be tried again once the prompt is cancelled', () async {
      seedStore.nextPromptFailure = const BiometricCancelledException();
      await walletSetup.restoreWallet(backupFile, 'TEST ONLY pässword');
      expect(readRestoreError(), contains('biometrics'));
      expect(backupRecordStorage.backedUpAddress, isNull);

      await walletSetup.restoreWallet(backupFile, 'TEST ONLY pässword');

      expect(readWallet().address, testAddress);
    });
  });

  group('with a seed but no public key, as after a reinstall', () {
    setUp(() async {
      seedStore.storedSeed = deriveTestSeed();
      container.invalidate(walletSetupProvider);
      readSetup();
      await pumpEventQueue();
      expect(readSetup(), isA<WalletLocked>());
    });

    test('unlockWallet brings the wallet back', () async {
      await walletSetup.unlockWallet();

      expect(readWallet().address, testAddress);
      expect(publicKeyStorage.savedPublicKey, deriveTestPublicKey());
    });

    test('creating or importing does not replace the wallet', () async {
      await walletSetup.createWallet();
      await walletSetup.importWallet(testMnemonic);

      expect(seedStore.storedSeed, deriveTestSeed());
      expect(seedStore.promptReasons, isEmpty);
    });

    test('unlockWallet can be tried again once cancelled', () async {
      seedStore.nextPromptFailure = const BiometricCancelledException();
      await walletSetup.unlockWallet();
      expect((readSetup() as WalletLocked).errorMessage, isNotNull);

      await walletSetup.unlockWallet();

      expect(readWallet().address, testAddress);
    });

    test('a seed the biometrics no longer open makes way', () async {
      seedStore.nextPromptFailure = const SeedInvalidatedException();
      await walletSetup.unlockWallet();
      expect(
        (readSetup() as WalletMissing).creationErrorMessage,
        contains('biometrics changed'),
      );

      await walletSetup.importWallet(testMnemonic);

      expect(readWallet().address, testAddress);
    });
  });
}
