import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/services/wallet_backup_encryption.dart';
import 'package:wallet/shared/utilities/cloud_storage_name.dart';
import 'package:wallet/shared/widgets/backup_password_field.dart';

/// Opens a backup file with its password and keeps the wallet in it.
class WalletRestoreScreen extends ConsumerStatefulWidget {
  const WalletRestoreScreen({super.key});

  @override
  ConsumerState<WalletRestoreScreen> createState() =>
      _WalletRestoreScreenState();
}

class _WalletRestoreScreenState extends ConsumerState<WalletRestoreScreen> {
  final _passwordController = TextEditingController();
  Uint8List? _backupFile;
  String? _pickErrorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(walletSetupProvider, (_, setup) {
      if (setup is WalletReady) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Restore from a backup')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: switch (ref.watch(walletSetupProvider)) {
          WalletMissing(:final restoreErrorMessage) => _buildForm(
            restoreErrorMessage,
          ),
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

  List<Widget> _buildForm(String? restoreErrorMessage) {
    final backupFile = _backupFile;
    return [
      Text(
        'Choose the gnowt backup file you saved, for example in '
        '$cloudStorageName.',
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: _pickBackup,
        icon: Icon(backupFile == null ? Icons.folder_open : Icons.check),
        label: Text(
          backupFile == null ? 'Choose backup file' : 'Choose another file',
        ),
      ),
      if (_pickErrorMessage case final message?) ...[
        const SizedBox(height: 8),
        Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      if (backupFile != null) ...[
        const SizedBox(height: 16),
        BackupPasswordField(
          controller: _passwordController,
          label: 'Backup password',
          errorText: restoreErrorMessage,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => ref
              .read(walletSetupProvider.notifier)
              .restoreWallet(backupFile, _passwordController.text),
          child: const Text('Restore'),
        ),
      ],
    ];
  }

  Future<void> _pickBackup() async {
    String? errorMessage;
    Uint8List? pickedFile;
    try {
      pickedFile = await ref.read(backupFilePickerProvider).pickBackup();
    } on InvalidBackupFileException {
      errorMessage = invalidBackupFileMessage;
    } on PlatformException {
      errorMessage = 'That file could not be opened. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _backupFile = pickedFile ?? _backupFile;
      _pickErrorMessage = errorMessage;
    });
  }
}
