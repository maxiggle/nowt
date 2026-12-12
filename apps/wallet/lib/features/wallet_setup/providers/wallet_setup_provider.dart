import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/services/hardware_wrapped_signer.dart';
import 'package:wallet/services/public_key_storage.dart';
import 'package:wallet/shared/utilities/insufficient_funds_message.dart';

final walletSetupProvider =
    NotifierProvider<WalletSetupNotifier, WalletSetupState>(
      WalletSetupNotifier.new,
    );

/// The wallet on this phone, for the screens that only show once it is
/// ready.
final readyWalletProvider = Provider<WalletReady>(
  (ref) => switch (ref.watch(walletSetupProvider)) {
    final WalletReady wallet => wallet,
    _ => throw StateError('This phone has no wallet yet.'),
  },
);

/// Finds, imports and removes this phone's wallet.
///
/// Importing also opens the wallet's vault, so every send is held to its
/// daily limit. The wallet is kept only once its vault is open.
class WalletSetupNotifier extends Notifier<WalletSetupState> {
  late GnowtStore _seedStore;
  late PublicKeyStorage _publicKeyStorage;
  late GnoRpcClient _rpcClient;

  /// The imported wallet's key while its vault is not open yet.
  Uint8List? _publicKeyAwaitingVault;

  @override
  WalletSetupState build() {
    _seedStore = ref.watch(seedStoreProvider);
    _publicKeyStorage = ref.watch(publicKeyStorageProvider);
    _rpcClient = ref.watch(rpcClientProvider);
    unawaited(_loadWallet());
    return const WalletLoading();
  }

  Future<void> _loadWallet() async {
    final storedPublicKey = await _publicKeyStorage.loadPublicKey();
    final hasStoredSeed = await _seedStore.hasStoredSeed();
    state = hasStoredSeed && storedPublicKey != null
        ? WalletReady(storedPublicKey)
        : const WalletMissing();
  }

  /// Derives the wallet from [recoveryPhrase], stores its seed behind
  /// biometrics and opens its vault. The phrase is a `String` only because
  /// a text field can hold nothing else; its bytes and the seed are zeroed
  /// here.
  Future<void> importWallet(String recoveryPhrase) async {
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
    _showProgress('Protecting your wallet with biometrics');

    final seed = deriveSeedFromMnemonic(mnemonicBytes);
    mnemonicBytes.fillRange(0, mnemonicBytes.length, 0);
    try {
      final importedPublicKey = _derivePublicKeyFromSeed(seed);
      // Import is only offered without a usable wallet, so a seed found
      // here is left over from an interrupted import.
      await _seedStore.wipeSeed();
      await _seedStore.storeSeed(seed, promptReason: 'Protect your wallet');
      _publicKeyAwaitingVault = importedPublicKey;
    } on BiometricCancelledException {
      state = const WalletMissing(
        importErrorMessage: 'Approve with biometrics to protect your wallet.',
      );
    } on BiometricUnavailableException {
      state = const WalletMissing(
        importErrorMessage:
            'Set up a screen lock and Face ID or a fingerprint first.',
      );
    } finally {
      seed.fillRange(0, seed.length, 0);
    }
    if (_publicKeyAwaitingVault != null) await openVault();
  }

  /// Opens the vault of the imported wallet, or finds it already open, and
  /// then keeps the wallet. On failure it says why, for a retry.
  Future<void> openVault() async {
    final ownerPublicKey = _publicKeyAwaitingVault!;
    final ownerAddress = deriveAddressFromPublicKey(ownerPublicKey);
    try {
      _showProgress('Checking your vault on onyx-1');
      await ensureNodeServesOnyx(_rpcClient);
      // A retry finds the vault an earlier, unconfirmed attempt opened.
      final vault = await _rpcClient.fetchVault(
        Env.vaultPackagePath,
        ownerAddress,
      );
      if (vault == null) {
        await _openNewVault(ownerPublicKey, ownerAddress);
      }
      await _keepWallet(ownerPublicKey);
    } on Exception catch (exception) {
      state = WalletAwaitingVault(
        address: ownerAddress,
        errorMessage: _describeVaultSetupFailure(exception),
      );
    }
  }

  /// Drops the imported wallet whose vault is not open, to enter another
  /// recovery phrase.
  Future<void> discardWalletAwaitingVault() async {
    await _seedStore.wipeSeed();
    _publicKeyAwaitingVault = null;
    state = const WalletMissing();
  }

  Future<void> removeWallet() async {
    await _seedStore.wipeSeed();
    await _publicKeyStorage.deletePublicKey();
    state = const WalletMissing();
  }

  // Fee and funds are checked before the biometric prompt, so no gas is
  // spent on an opening the chain would refuse.
  Future<void> _openNewVault(
    Uint8List ownerPublicKey,
    String ownerAddress,
  ) async {
    if (ownerAddress == Env.vaultGuardianAddress) {
      throw const _GuardianWalletException();
    }
    await _rpcClient.fetchAccount(ownerAddress);
    _showProgress('Checking your GNOT covers the fee and storage deposit');
    final messages = [
      buildOpenVaultCall(
        packagePath: Env.vaultPackagePath,
        ownerAddress: ownerAddress,
        guardianAddress: Env.vaultGuardianAddress,
        dailyLimitInUgnot: vaultDailyLimitInUgnot,
      ),
    ];
    final funded = await messages.estimateFundedTransaction(
      _rpcClient,
      publicKey: ownerPublicKey,
    );
    _showProgress('Opening your vault: approve with biometrics');
    final transactionHash = await signAndSubmitTransaction(
      Transaction(messages: funded.messages, fee: funded.fee),
      rpcClient: _rpcClient,
      seedStore: _seedStore,
      publicKey: ownerPublicKey,
      promptReason:
          'Open your vault, limited to '
          '${formatUgnotAsGnot(vaultDailyLimitInUgnot)} GNOT a day',
    );
    _showProgress('Waiting for onyx-1 to confirm your vault');
    await _rpcClient.waitForTransaction(transactionHash);
  }

  Future<void> _keepWallet(Uint8List ownerPublicKey) async {
    await _publicKeyStorage.savePublicKey(ownerPublicKey);
    _publicKeyAwaitingVault = null;
    state = WalletReady(ownerPublicKey);
  }

  void _showProgress(String progress) => state = WalletImporting(progress);

  Uint8List _derivePublicKeyFromSeed(Uint8List seed) {
    final privateKey = derivePrivateKeyFromSeed(seed);
    try {
      return derivePublicKeyFromPrivateKey(privateKey);
    } finally {
      privateKey.fillRange(0, privateKey.length, 0);
    }
  }
}

String _describeVaultSetupFailure(Exception exception) => switch (exception) {
  InsufficientFundsException() =>
    '${describeShortfall(exception, purpose: 'Opening your vault')} Send GNOT '
        'to the address below, then retry.',
  AccountNotFoundException() =>
    'This address has no GNOT on onyx-1 yet, and opening your vault needs a '
        'little for the network fee. Fund the address below from the onyx-1 '
        'faucet, then retry.',
  _GuardianWalletException() =>
    "This wallet is gnowt's vault guardian, so it cannot have a vault of its "
        'own. Use a different recovery phrase.',
  BiometricCancelledException() =>
    'Opening your vault needs your biometric approval. Retry to approve it.',
  BiometricUnavailableException() =>
    'Set up a screen lock and Face ID or a fingerprint, then retry.',
  WrongNetworkException(:final chainId) =>
    'The node serves $chainId, not ${Env.chainId}, so your vault cannot be '
        'opened there.',
  TransactionConfirmationTimeoutException() =>
    'Your vault was submitted, but onyx-1 has not confirmed it yet. Retry in '
        'a minute to check again.',
  RpcRequestException() =>
    'Could not reach onyx-1 to open your vault. Check your connection, then '
        'retry.',
  _ => 'onyx-1 did not open your vault. Retry in a minute.',
};

/// The guardian cannot guard a vault of its own, so the realm refuses it.
class _GuardianWalletException implements Exception {
  const _GuardianWalletException();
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
