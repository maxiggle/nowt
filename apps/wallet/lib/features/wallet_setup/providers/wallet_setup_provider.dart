import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/services/backup_record_storage.dart';
import 'package:wallet/services/public_key_storage.dart';
import 'package:wallet/services/wallet_backup_encryption.dart';
import 'package:wallet/shared/utilities/biometric_messages.dart';

const invalidBackupFileMessage =
    'This is not a nowt backup. Choose the file you saved.';

final walletSetupProvider =
    NotifierProvider<WalletSetupNotifier, WalletSetupState>(
      WalletSetupNotifier.new,
    );

/// The wallet on this phone, for the screens that only show once it is
/// ready.
final readyWalletProvider = NotifierProvider<ReadyWalletNotifier, WalletReady>(
  ReadyWalletNotifier.new,
);

class ReadyWalletNotifier extends Notifier<WalletReady> {
  // The screens of a deleted wallet still show it while they close.
  @override
  WalletReady build() => switch (ref.watch(walletSetupProvider)) {
    final WalletReady wallet => wallet,
    _ => stateOrNull ?? (throw StateError('This phone has no wallet yet.')),
  };
}

/// Finds, creates, imports, restores and removes this phone's wallet.
class WalletSetupNotifier extends Notifier<WalletSetupState> {
  late NowtStore _seedStore;
  late PublicKeyStorage _publicKeyStorage;
  late BackupRecordStorage _backupRecordStorage;

  @override
  WalletSetupState build() {
    _seedStore = ref.watch(seedStoreProvider);
    _publicKeyStorage = ref.watch(publicKeyStorageProvider);
    _backupRecordStorage = ref.watch(backupRecordStorageProvider);
    unawaited(_loadWallet());
    return const WalletLoading();
  }

  Future<void> _loadWallet() async {
    final storedPublicKey = await _publicKeyStorage.loadPublicKey();
    if (!await _seedStore.hasStoredSeed()) {
      state = const WalletMissing();
    } else if (storedPublicKey == null) {
      state = const WalletLocked();
    } else {
      state = WalletReady(storedPublicKey);
    }
  }

  /// Creates a wallet from a new random seed and stores it behind
  /// biometrics.
  Future<void> createWallet() async {
    // A second tap before the button is gone must not replace the wallet.
    if (state is! WalletMissing) return;
    final mnemonicBytes = generateMnemonic();
    final errorMessage = await _protectWallet(
      mnemonicBytes,
      isBackedUp: false,
    );
    if (errorMessage != null) {
      state = WalletMissing(creationErrorMessage: errorMessage);
    }
  }

  /// Derives the wallet from [recoveryPhrase] and stores its seed behind
  /// biometrics. The phrase is a `String` only because a text field can hold
  /// nothing else; its bytes and the seed are zeroed here.
  Future<void> importWallet(String recoveryPhrase) async {
    if (state is! WalletMissing) return;
    final words = recoveryPhrase.trim().toLowerCase().split(RegExp(r'\s+'));
    final mnemonicBytes = Uint8List.fromList(utf8.encode(words.join(' ')));
    try {
      validateMnemonic(mnemonicBytes);
    } on InvalidMnemonicException catch (exception) {
      mnemonicBytes.fillRange(0, mnemonicBytes.length, 0);
      state = WalletMissing(
        importErrorMessage: _describeInvalidRecoveryPhrase(exception),
      );
      return;
    }
    final errorMessage = await _protectWallet(mnemonicBytes, isBackedUp: true);
    if (errorMessage != null) {
      state = WalletMissing(importErrorMessage: errorMessage);
    }
  }

  /// Opens [backupFile] with [password] and stores its seed behind
  /// biometrics. The password is a `String` for the same reason as a recovery
  /// phrase; its bytes and the seed are zeroed here.
  Future<void> restoreWallet(Uint8List backupFile, String password) async {
    if (state is! WalletMissing) return;
    state = const WalletPreparing('Opening your backup');
    String? errorMessage;
    try {
      errorMessage = await _protectSeed(
        await decryptSeedFromBackup(backupFile, utf8.encode(password)),
        isBackedUp: true,
      );
    } on InvalidBackupFileException {
      errorMessage = invalidBackupFileMessage;
    } on WrongBackupPasswordException {
      errorMessage = 'Wrong password for this backup. Try again.';
    }
    if (errorMessage != null) {
      state = WalletMissing(restoreErrorMessage: errorMessage);
    }
  }

  /// Reads the public key of the seed already on this phone, after a
  /// biometric approval, and keeps that wallet.
  Future<void> unlockWallet() async {
    if (state is! WalletLocked) return;
    state = const WalletPreparing('Approve with biometrics');
    try {
      final publicKey = await _seedStore.useSeed(
        (seed) async => _derivePublicKeyFromSeed(seed),
        promptReason: 'Unlock your wallet',
      );
      await _publicKeyStorage.savePublicKey(publicKey);
      state = WalletReady(publicKey);
    } on BiometricCancelledException {
      state = const WalletLocked(
        errorMessage: 'Wallet not unlocked. The approval was cancelled.',
      );
    } on BiometricUnavailableException {
      state = const WalletLocked(errorMessage: biometricsMissingMessage);
    } on SeedInvalidatedException {
      state = const WalletMissing(creationErrorMessage: seedInvalidatedMessage);
    }
  }

  Future<void> removeWallet() async {
    await _seedStore.wipeSeed();
    await _publicKeyStorage.deletePublicKey();
    await _backupRecordStorage.deleteBackedUpAddress();
    state = const WalletMissing();
  }

  // Zeroes mnemonicBytes. Returns the same as _protectSeed.
  Future<String?> _protectWallet(
    Uint8List mnemonicBytes, {
    required bool isBackedUp,
  }) {
    final seed = deriveSeedFromMnemonic(mnemonicBytes);
    mnemonicBytes.fillRange(0, mnemonicBytes.length, 0);
    return _protectSeed(seed, isBackedUp: isBackedUp);
  }

  // Zeroes seed. Returns why the wallet was not kept, or null once it is
  // ready.
  Future<String?> _protectSeed(
    Uint8List seed, {
    required bool isBackedUp,
  }) async {
    state = const WalletPreparing('Protecting your wallet with biometrics');
    try {
      final publicKey = _derivePublicKeyFromSeed(seed);
      // A usable seed shows as WalletLocked or WalletReady, so one found
      // here can no longer be unlocked.
      await _seedStore.wipeSeed();
      await _seedStore.storeSeed(seed, promptReason: 'Protect your wallet');
      await _publicKeyStorage.savePublicKey(publicKey);
      final wallet = WalletReady(publicKey);
      if (isBackedUp) {
        await _backupRecordStorage.saveBackedUpAddress(wallet.address);
      }
      state = wallet;
      return null;
    } on BiometricCancelledException {
      return 'Wallet not saved. The approval was cancelled.';
    } on BiometricUnavailableException {
      return biometricsMissingMessage;
    } finally {
      seed.fillRange(0, seed.length, 0);
    }
  }

  Uint8List _derivePublicKeyFromSeed(Uint8List seed) {
    final privateKey = derivePrivateKeyFromSeed(seed);
    try {
      return derivePublicKeyFromPrivateKey(privateKey);
    } finally {
      privateKey.fillRange(0, privateKey.length, 0);
    }
  }
}

String _describeInvalidRecoveryPhrase(InvalidMnemonicException exception) =>
    switch (exception.problem) {
      MnemonicProblem.wrongWordCount =>
        'Enter all 12, 15, 18, 21 or 24 words of your recovery phrase.',
      MnemonicProblem.unknownWord =>
        'Word ${exception.wordPosition} is not a recovery phrase word. '
            'Check its spelling.',
      MnemonicProblem.checksumMismatch =>
        'These words are not a valid recovery phrase. '
            'Check for a mistyped or swapped word.',
    };
