import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/services/wallet_backup_encryption.dart';
import 'package:wallet/shared/utilities/cloud_storage_name.dart';
import 'package:wallet/shared/widgets/backup_password_field.dart';
import 'package:wallet/shared/widgets/error_toast.dart';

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
          WalletMissing() => _buildForm(),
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

  List<Widget> _buildForm() {
    final backupFile = _backupFile;
    return [
      Text(
        'Choose the nowt backup file you saved, for example in '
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
      if (backupFile != null) ...[
        const SizedBox(height: 16),
        BackupPasswordField(
          controller: _passwordController,
          label: 'Backup password',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => _restoreWallet(backupFile),
          child: const Text('Restore'),
        ),
      ],
    ];
  }

  Future<void> _restoreWallet(Uint8List backupFile) => attemptWithErrorToast(
    context,
    () => ref
        .read(walletSetupProvider.notifier)
        .restoreWallet(backupFile, _passwordController.text),
    readErrorMessage: () => switch (ref.read(walletSetupProvider)) {
      WalletMissing(:final restoreErrorMessage) => restoreErrorMessage,
      _ => null,
    },
  );

  Future<void> _pickBackup() async {
    String? errorMessage;
    await attemptWithErrorToast(context, () async {
      try {
        final pickedFile = await ref
            .read(backupFilePickerProvider)
            .pickBackup();
        if (mounted) setState(() => _backupFile = pickedFile ?? _backupFile);
      } on InvalidBackupFileException {
        errorMessage = invalidBackupFileMessage;
      } on PlatformException {
        errorMessage = 'That file could not be opened. Try again.';
      }
    }, readErrorMessage: () => errorMessage);
  }
}
