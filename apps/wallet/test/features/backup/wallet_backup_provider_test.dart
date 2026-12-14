import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/backup/providers/wallet_backup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/services/wallet_backup_encryption.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

// TEST ONLY.
const _password = 'TEST ONLY password';

void main() {
  late FakeNowtStore seedStore;
  late FakeBackupRecordStorage recordStorage;
  late FakeBackupFilePicker filePicker;
  late ProviderContainer container;
  late ProviderSubscription<WalletBackupState> screen;

  setUp(() async {
    seedStore = FakeNowtStore()..storedSeed = deriveTestSeed();
    recordStorage = FakeBackupRecordStorage();
    filePicker = FakeBackupFilePicker();
    container = ProviderContainer.test(
      overrides: [
        seedStoreProvider.overrideWithValue(seedStore),
        publicKeyStorageProvider.overrideWithValue(
          FakePublicKeyStorage()..savedPublicKey = deriveTestPublicKey(),
        ),
        backupRecordStorageProvider.overrideWithValue(recordStorage),
        backupFilePickerProvider.overrideWithValue(filePicker),
      ],
    )..read(walletSetupProvider);
    await pumpEventQueue();
    screen = container.listen(walletBackupProvider, (_, _) {});
    container.listen(isWalletBackedUpProvider, (_, _) {});
    expect(await container.read(isWalletBackedUpProvider.future), isFalse);
  });

  Future<void> backUpWallet({
    String password = _password,
    String confirmation = _password,
  }) => container
      .read(walletBackupProvider.notifier)
      .backUpWallet(password, passwordConfirmation: confirmation);
  String? readError() =>
      (container.read(walletBackupProvider) as BackupNotSaved).errorMessage;

  test('saves a file the password opens, after one approval', () async {
    await backUpWallet();

    expect(container.read(walletBackupProvider), isA<BackupSaved>());
    expect(seedStore.promptReasons, ['Back up your wallet']);
    expect(
      await decryptSeedFromBackup(
        filePicker.backupFile!,
        utf8.encode(_password),
      ),
      deriveTestSeed(),
    );
    expect(await container.read(isWalletBackedUpProvider.future), isTrue);
  });

  test('refuses a short or mistyped password before the prompt', () async {
    await backUpWallet(password: 'short', confirmation: 'short');
    expect(readError(), contains('12 characters'));

    await backUpWallet(confirmation: 'TEST ONLY passwrod');
    expect(readError(), contains('different'));

    expect(seedStore.promptReasons, isEmpty);
  });

  for (final (problem, failure, explanation) in [
    ('a cancelled prompt', const BiometricCancelledException(), 'cancelled'),
    (
      'a seed that can no longer be unlocked',
      const SeedInvalidatedException(),
      'biometrics changed',
    ),
  ]) {
    test('$problem saves nothing', () async {
      seedStore.nextPromptFailure = failure;

      await backUpWallet();

      expect(readError(), contains(explanation));
      expect(filePicker.backupFile, isNull);
      expect(recordStorage.backedUpAddress, isNull);
    });
  }

  test('a cancelled or failed save does not count as a backup', () async {
    filePicker.isNextPickerCancelled = true;
    await backUpWallet();
    expect(readError(), contains('not saved'));

    filePicker.nextFailure = PlatformException(code: 'save_file_error');
    await backUpWallet();
    expect(readError(), contains('another place'));

    expect(recordStorage.backedUpAddress, isNull);
  });

  test('leaving the screen while the key is made asks for nothing', () async {
    final backup = backUpWallet();
    screen.close();

    await backup;

    expect(seedStore.promptReasons, isEmpty);
    expect(filePicker.backupFile, isNull);
  });
}
