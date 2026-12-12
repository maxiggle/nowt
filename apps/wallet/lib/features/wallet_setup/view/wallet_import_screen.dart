import 'package:flutter/material.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/wallet_setup/view_model/wallet_setup_view_model.dart';
import 'package:wallet/features/wallet_setup/widgets/copyable_address.dart';

class WalletImportScreen extends StatefulWidget {
  const WalletImportScreen({required this.walletSetup, super.key});

  final WalletSetupViewModel walletSetup;

  @override
  State<WalletImportScreen> createState() => _WalletImportScreenState();
}

class _WalletImportScreenState extends State<WalletImportScreen> {
  final _recoveryPhraseController = TextEditingController();

  @override
  void dispose() {
    _recoveryPhraseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Import wallet')),
    body: ListenableBuilder(
      listenable: widget.walletSetup,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (widget.walletSetup.setupProgress case final progress?)
            _buildProgressCard(progress)
          else if (widget.walletSetup.addressAwaitingVault case final address?)
            _buildVaultFailureCard(address)
          else
            ..._buildRecoveryPhraseForm(),
        ],
      ),
    ),
  );

  List<Widget> _buildRecoveryPhraseForm() => [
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
        errorText: widget.walletSetup.importErrorMessage,
        errorMaxLines: 3,
      ),
    ),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: () =>
          widget.walletSetup.importWallet(_recoveryPhraseController.text),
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
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(progress, textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  Widget _buildVaultFailureCard(String address) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your vault is not open yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            widget.walletSetup.vaultSetupErrorMessage!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          CopyableAddress(address: address),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: widget.walletSetup.openVault,
            child: const Text('Retry'),
          ),
          TextButton(
            onPressed: widget.walletSetup.discardWalletAwaitingVault,
            child: const Text('Use a different recovery phrase'),
          ),
        ],
      ),
    ),
  );
}
