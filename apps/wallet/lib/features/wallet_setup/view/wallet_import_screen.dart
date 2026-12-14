import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/features/wallet_setup/view/wallet_restore_screen.dart';
import 'package:wallet/shared/widgets/error_toast.dart';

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
  Widget build(BuildContext context) {
    // The home screen is under this one once the wallet is ready.
    ref.listen(walletSetupProvider, (_, setup) {
      if (setup is WalletReady) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Get your wallet back')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: switch (ref.watch(walletSetupProvider)) {
          WalletMissing() => _buildRecoveryPhraseForm(),
          WalletPreparing(:final progress) => [
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 16),
            Text(progress, textAlign: TextAlign.center),
          ],
          // The app shows another screen in these.
          WalletLoading() || WalletLocked() || WalletReady() => const [],
        },
      ),
    );
  }

  List<Widget> _buildRecoveryPhraseForm() => [
    const Text(
      'Enter your recovery phrase. Its seed is stored encrypted by '
      "this phone's secure hardware and unlocked with biometrics for "
      'every transaction.',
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
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        labelText: 'Recovery phrase',
      ),
    ),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: _importWallet,
      child: const Text('Import'),
    ),
    const SizedBox(height: 32),
    const Text('Or use the backup file you saved from nowt.'),
    const SizedBox(height: 12),
    OutlinedButton(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const WalletRestoreScreen()),
      ),
      child: const Text('Restore from a backup'),
    ),
  ];

  Future<void> _importWallet() => attemptWithErrorToast(
    context,
    () => _walletSetup.importWallet(_recoveryPhraseController.text),
    readErrorMessage: () => switch (ref.read(walletSetupProvider)) {
      WalletMissing(:final importErrorMessage) => importErrorMessage,
      _ => null,
    },
  );
}
