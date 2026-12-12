import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/features/wallet_setup/widgets/copyable_address.dart';

class WalletImportScreen extends ConsumerStatefulWidget {
  const WalletImportScreen({super.key});

  @override
  ConsumerState<WalletImportScreen> createState() => _WalletImportScreenState();
}

class _WalletImportScreenState extends ConsumerState<WalletImportScreen> {
  final _recoveryPhraseController = TextEditingController();

  WalletSetupNotifier get _walletSetup =>
      ref.read(walletSetupProvider.notifier);

  @override
  void dispose() {
    _recoveryPhraseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Import wallet')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: switch (ref.watch(walletSetupProvider)) {
        WalletMissing(:final importErrorMessage) => _buildRecoveryPhraseForm(
          importErrorMessage,
        ),
        WalletImporting(:final progress) => [_buildProgressCard(progress)],
        final WalletAwaitingVault wallet => [_buildVaultFailureCard(wallet)],
        // The app shows another screen in these.
        WalletLoading() || WalletReady() => const [],
      },
    ),
  );

  List<Widget> _buildRecoveryPhraseForm(String? importErrorMessage) => [
    const Text(
      'Enter your recovery phrase. Its seed is stored encrypted by '
      "this phone's secure hardware and unlocked with biometrics for "
      'every transaction.',
    ),
    const SizedBox(height: 8),
    Text(
      'Importing also opens your vault on onyx-1, which limits sends to '
      '${formatUgnotAsGnot(vaultDailyLimitInUgnot)} GNOT in any 24 hours. '
      'Opening it is paid from this wallet: a small network fee, and about '
      '0.35 GNOT locked as storage deposit for the data the vault keeps.',
    ),
    const SizedBox(height: 16),
    TextField(
      controller: _recoveryPhraseController,
      minLines: 3,
      maxLines: 5,
      autocorrect: false,
      enableSuggestions: false,
      // Keeps the keyboard from learning the words.
      enableIMEPersonalizedLearning: false,
      decoration: InputDecoration(
        border: const OutlineInputBorder(),
        labelText: 'Recovery phrase',
        errorText: importErrorMessage,
        errorMaxLines: 3,
      ),
    ),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: () =>
          _walletSetup.importWallet(_recoveryPhraseController.text),
      child: const Text('Import'),
    ),
  ];

  Widget _buildProgressCard(String progress) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Wait, we are setting up your wallet',
            style: AppTextStyles.titleMedium(context),
          ),
          const SizedBox(height: 8),
          Text(progress, textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  Widget _buildVaultFailureCard(WalletAwaitingVault wallet) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your vault is not open yet',
            style: AppTextStyles.titleMedium(context),
          ),
          const SizedBox(height: 8),
          Text(
            wallet.errorMessage,
            style: AppTextStyles.error(context),
          ),
          CopyableAddress(address: wallet.address),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _walletSetup.openVault,
            child: const Text('Retry'),
          ),
          TextButton(
            onPressed: _walletSetup.discardWalletAwaitingVault,
            child: const Text('Use a different recovery phrase'),
          ),
        ],
      ),
    ),
  );
}
