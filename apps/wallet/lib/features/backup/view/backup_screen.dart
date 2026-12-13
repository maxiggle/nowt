import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/backup/providers/wallet_backup_provider.dart';
import 'package:wallet/shared/utilities/cloud_storage_name.dart';
import 'package:wallet/shared/widgets/backup_password_field.dart';
import 'package:wallet/shared/widgets/primary_button.dart';

/// Takes a password, then saves the wallet locked with it as a file.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: HomeColors.sheet,
    appBar: AppBar(
      backgroundColor: HomeColors.sheet,
      title: const Text('Back up your wallet'),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: switch (ref.watch(walletBackupProvider)) {
          BackupNotSaved(:final errorMessage) => _buildForm(errorMessage),
          BackupInProgress(:final progress) => [
            const SizedBox(height: 48),
            const Center(child: CircularProgressIndicator(color: Colors.black)),
            const SizedBox(height: 16),
            Text(
              progress,
              textAlign: TextAlign.center,
              style: AppTextStyles.baseRegular(context),
            ),
          ],
          BackupSaved() => _buildConfirmation(),
        },
      ),
    ),
  );

  List<Widget> _buildForm(String? errorMessage) => [
    Text(
      'Your wallet is saved as a file that only your password opens. Keep it '
      'in $cloudStorageName, so you can get your wallet back without this '
      'phone.',
      style: AppTextStyles.baseRegular(context),
    ),
    const SizedBox(height: 20),
    BackupPasswordField(
      controller: _passwordController,
      label: 'Backup password',
      helperText: 'At least 12 characters. Four random words work well.',
    ),
    const SizedBox(height: 12),
    BackupPasswordField(
      controller: _confirmationController,
      label: 'Repeat the password',
      errorText: errorMessage,
    ),
    const SizedBox(height: 16),
    Text(
      'Nobody can reset this password, not even gnowt. Anyone with the file '
      'and the password can spend your GNOT.',
      style: AppTextStyles.smRegular(context, color: HomeColors.charcoal),
    ),
    const SizedBox(height: 20),
    PrimaryButton(
      label: 'Back up',
      onPressed: () => ref
          .read(walletBackupProvider.notifier)
          .backUpWallet(
            _passwordController.text,
            passwordConfirmation: _confirmationController.text,
          ),
    ),
  ];

  List<Widget> _buildConfirmation() => [
    const SizedBox(height: 24),
    const Icon(Icons.check_circle, color: HomeColors.green, size: 64),
    const SizedBox(height: 16),
    Text(
      'Backup saved',
      textAlign: TextAlign.center,
      style: AppTextStyles.xlSemiBold(context),
    ),
    const SizedBox(height: 12),
    Text(
      'Keep the password somewhere safe, away from the file. To get your '
      'wallet back, choose "I already have a wallet" when you set up gnowt.',
      textAlign: TextAlign.center,
      style: AppTextStyles.baseRegular(context),
    ),
    const SizedBox(height: 28),
    PrimaryButton(
      label: 'Done',
      onPressed: () => Navigator.of(context).pop(),
    ),
  ];
}
