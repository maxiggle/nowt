import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/vault_opening/providers/vault_opening_state.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/services/hardware_wrapped_signer.dart';
import 'package:wallet/shared/utilities/biometric_messages.dart';
import 'package:wallet/shared/utilities/insufficient_funds_message.dart';

final NotifierProvider<VaultOpeningNotifier, VaultOpeningState>
vaultOpeningProvider =
    NotifierProvider.autoDispose<VaultOpeningNotifier, VaultOpeningState>(
      VaultOpeningNotifier.new,
    );

/// Opens the wallet's vault: choose a daily limit and a guardian, review
/// what it costs, approve with biometrics.
class VaultOpeningNotifier extends Notifier<VaultOpeningState> {
  late WalletReady _wallet;
  late NowtStore _seedStore;
  late GnoRpcClient _rpcClient;

  // Read here, not while opening: opening goes on after its screen closes,
  // when the providers can no longer be read.
  @override
  VaultOpeningState build() {
    _wallet = ref.watch(readyWalletProvider);
    _seedStore = ref.watch(seedStoreProvider);
    _rpcClient = ref.watch(rpcClientProvider);
    return const VaultLimitChoosing();
  }

  /// Checks that a vault limited to [gnotAmountText] a day and guarded by
  /// [guardianAddress] can be opened and estimates its cost, so the preview
  /// shows only what the chain accepts.
  Future<void> reviewVault(
    String gnotAmountText, {
    required String guardianAddress,
  }) async {
    final dailyLimitInUgnot = parseGnotAmountToUgnot(gnotAmountText);
    if (dailyLimitInUgnot == null || dailyLimitInUgnot == 0) {
      state = const VaultLimitChoosing(
        errorMessage: 'Enter a daily limit above 0 GNOT, such as 25.',
      );
      return;
    }
    final trimmedGuardianAddress = guardianAddress.trim();
    final guardianProblem = _describeGuardianProblem(
      trimmedGuardianAddress,
      ownerAddress: _wallet.address,
    );
    if (guardianProblem != null) {
      state = VaultLimitChoosing(errorMessage: guardianProblem);
      return;
    }
    state = const VaultLimitChoosing(isEstimating: true);
    try {
      _showIfMounted(
        await _checkVault(
          dailyLimitInUgnot,
          guardianAddress: trimmedGuardianAddress,
        ),
      );
    } on Exception catch (exception) {
      _showIfMounted(
        VaultLimitChoosing(
          errorMessage: _describeOpeningFailure(exception),
          isShortOfFunds:
              exception is InsufficientFundsException ||
              exception is AccountNotFoundException,
        ),
      );
    }
  }

  void changeRules() => state = const VaultLimitChoosing();

  /// Signs the reviewed vault after a biometric prompt and broadcasts it.
  Future<void> approveAndOpen() async {
    final reviewed = state;
    // A second tap before the button is disabled must not sign twice.
    if (reviewed is! VaultReviewing || reviewed.isOpening) return;
    final vault = reviewed.pendingVault;
    state = VaultReviewing(vault, isOpening: true);
    try {
      final transactionHash = await signAndSubmitTransaction(
        Transaction(messages: vault.messages, fee: vault.fee),
        rpcClient: _rpcClient,
        seedStore: _seedStore,
        publicKey: _wallet.publicKey,
        promptReason:
            'Open your vault, limited to '
            '${formatUgnotAsGnot(vault.dailyLimitInUgnot)} GNOT a day',
      );
      _showIfMounted(await _waitForConfirmation(transactionHash));
    } on Exception catch (exception) {
      _showIfMounted(
        VaultReviewing(
          vault,
          errorMessage: _describeOpeningFailure(exception),
        ),
      );
    }
  }

  void _showIfMounted(VaultOpeningState nextState) {
    if (ref.mounted) state = nextState;
  }

  // Once signed, no answer does not mean the vault was not opened. The next
  // review looks for it before opening another.
  Future<VaultOpeningState> _waitForConfirmation(
    Uint8List transactionHash,
  ) async {
    const unconfirmed = VaultLimitChoosing(
      errorMessage:
          'onyx-1 has not confirmed your vault yet. Tap Review in a minute to '
          'check.',
    );
    try {
      await _rpcClient.waitForTransaction(transactionHash);
      return const VaultOpened();
    } on RpcRequestException {
      return unconfirmed;
    } on TransactionConfirmationTimeoutException {
      return unconfirmed;
    }
  }

  // Fee and funds are checked before the preview, so no gas is spent on an
  // opening the chain would refuse.
  Future<VaultOpeningState> _checkVault(
    int dailyLimitInUgnot, {
    required String guardianAddress,
  }) async {
    await ensureNodeServesOnyx(_rpcClient);
    final ownerAddress = _wallet.address;
    final existingVault = await _rpcClient.fetchVault(
      Env.vaultPackagePath,
      ownerAddress,
    );
    if (existingVault != null) return const VaultOpened();
    await _rpcClient.fetchAccount(ownerAddress);
    final funded = await [
      buildOpenVaultCall(
        packagePath: Env.vaultPackagePath,
        ownerAddress: ownerAddress,
        guardianAddress: guardianAddress,
        dailyLimitInUgnot: dailyLimitInUgnot,
      ),
    ].estimateFundedTransaction(_rpcClient, publicKey: _wallet.publicKey);
    return VaultReviewing(
      PendingVault(
        ownerAddress: ownerAddress,
        guardianAddress: guardianAddress,
        dailyLimitInUgnot: dailyLimitInUgnot,
        storageDepositInUgnot: funded.storageDepositInUgnot,
        fee: funded.fee,
        messages: funded.messages,
      ),
    );
  }
}

String? _describeGuardianProblem(
  String guardianAddress, {
  required String ownerAddress,
}) {
  if (!isValidAddress(guardianAddress)) {
    return "Enter your guardian's g1 address and check it for typos.";
  }
  // The realm refuses the first, and nobody could approve for the second.
  if (guardianAddress == ownerAddress) {
    return 'You cannot be your own guardian. Enter the address of someone '
        'you trust.';
  }
  if (guardianAddress == Env.vaultRealmAddress) {
    return 'The vault cannot guard itself. Enter the address of someone you '
        'trust.';
  }
  return null;
}

String _describeOpeningFailure(Exception exception) => switch (exception) {
  InsufficientFundsException() => describeShortfall(
    exception,
    purpose: 'to open your vault',
  ),
  AccountNotFoundException() =>
    'Your wallet has no GNOT yet. Opening a vault needs about 0.35. Get some '
        'from the onyx-1 faucet first.',
  BiometricCancelledException() =>
    'Vault not opened. The approval was cancelled.',
  BiometricUnavailableException() => biometricsMissingMessage,
  SeedInvalidatedException() => seedInvalidatedMessage,
  WrongNetworkException(:final chainId) =>
    'Vault not opened. The app reached $chainId instead of ${Env.chainId}.',
  RpcRequestException() =>
    'Vault not opened. Could not reach onyx-1. Check your connection.',
  _ => 'Vault not opened. Something went wrong. Try again in a minute.',
};
