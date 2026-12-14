import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/services/wallet_backup_encryption.dart';
import 'package:wallet/shared/utilities/biometric_messages.dart';

const _minimumPasswordLength = 12;

/// Whether the user saved a backup of this wallet, or set it up from one or
/// from its recovery phrase.
final FutureProvider<bool> isWalletBackedUpProvider =
    FutureProvider.autoDispose<bool>((ref) async {
      final address = ref.watch(readyWalletProvider).address;
      final storage = ref.watch(backupRecordStorageProvider);
      return await storage.loadBackedUpAddress() == address;
    });

final NotifierProvider<WalletBackupNotifier, WalletBackupState>
walletBackupProvider =
    NotifierProvider.autoDispose<WalletBackupNotifier, WalletBackupState>(
      WalletBackupNotifier.new,
    );

sealed class WalletBackupState {
  const WalletBackupState();
}

class BackupNotSaved extends WalletBackupState {
  const BackupNotSaved({this.errorMessage});

  final String? errorMessage;
}

class BackupInProgress extends WalletBackupState {
  const BackupInProgress(this.progress);

  final String progress;
}

class BackupSaved extends WalletBackupState {
  const BackupSaved();
}

/// Encrypts the wallet's seed with a password and lets the user save the
/// file.
class WalletBackupNotifier extends Notifier<WalletBackupState> {
  @override
  WalletBackupState build() => const BackupNotSaved();

  /// The password is a `String` only because a text field can hold nothing
  /// else; its bytes are zeroed once the key is made.
  Future<void> backUpWallet(
    String password, {
    required String passwordConfirmation,
  }) async {
    if (state is BackupInProgress) return;
    final passwordProblem = _describePasswordProblem(
      password,
      passwordConfirmation,
    );
    if (passwordProblem != null) {
      state = BackupNotSaved(errorMessage: passwordProblem);
      return;
    }
    final address = ref.read(readyWalletProvider).address;
    final recordStorage = ref.read(backupRecordStorageProvider);
    final filePicker = ref.read(backupFilePickerProvider);
    try {
      state = const BackupInProgress('Locking your backup…');
      final backupFile = await _createBackupFile(password);
      // Null once the user left the screen.
      if (backupFile == null || !ref.mounted) return;
      state = const BackupInProgress('Choose where to keep your backup');
      final isSaved = await filePicker.saveBackup(
        backupFile,
        now: DateTime.now(),
      );
      if (isSaved) await recordStorage.saveBackedUpAddress(address);
      if (!ref.mounted) return;
      if (isSaved) ref.invalidate(isWalletBackedUpProvider);
      state = isSaved
          ? const BackupSaved()
          : const BackupNotSaved(
              errorMessage: 'Backup not saved. You closed the file picker.',
            );
    } on Exception catch (exception) {
      if (!ref.mounted) return;
      state = BackupNotSaved(errorMessage: _describeFailure(exception));
    }
  }

  Future<Uint8List?> _createBackupFile(String password) async {
    final seedStore = ref.read(seedStoreProvider);
    // The slow part comes first, so the seed is unlocked only for an instant.
    final backupKey = await deriveNewBackupKey(utf8.encode(password));
    try {
      if (!ref.mounted) return null;
      return await seedStore.useSeed(
        (seed) async => encryptSeedForBackup(seed, backupKey),
        promptReason: 'Back up your wallet',
      );
    } finally {
      backupKey.wipe();
    }
  }
}

String? _describePasswordProblem(String password, String confirmation) {
  if (password.length < _minimumPasswordLength) {
    return 'Use a password of at least $_minimumPasswordLength characters.';
  }
  return password == confirmation ? null : 'The two passwords are different.';
}

String _describeFailure(Exception exception) => switch (exception) {
  BiometricCancelledException() =>
    'Backup not saved. The approval was cancelled.',
  BiometricUnavailableException() => biometricsMissingMessage,
  SeedInvalidatedException() => seedInvalidatedMessage,
  PlatformException() => 'Backup not saved. Choose another place for the file.',
  _ => 'Backup not saved. Something went wrong. Try again.',
};
