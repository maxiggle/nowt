import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/backup/providers/wallet_backup_provider.dart';
import 'package:wallet/features/backup/widgets/backup_card.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

/// Says what deleting the wallet costs, and deletes it only once the user
/// has agreed to that.
class WalletDeletionScreen extends ConsumerStatefulWidget {
  const WalletDeletionScreen({super.key});

  @override
  ConsumerState<WalletDeletionScreen> createState() =>
      _WalletDeletionScreenState();
}

class _WalletDeletionScreenState extends ConsumerState<WalletDeletionScreen> {
  bool _hasAgreed = false;
  bool _isDeleting = false;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    // Until the record is read, the wallet counts as having no backup.
    final isBackedUp = ref.watch(isWalletBackedUpProvider).value ?? false;
    return Scaffold(
      backgroundColor: HomeColors.sheet,
      appBar: AppBar(
        backgroundColor: HomeColors.sheet,
        title: const Text('Delete wallet'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (!isBackedUp) ...[
              const BackupCard(isBackedUp: false),
              const SizedBox(height: 14),
            ],
            Text(
              isBackedUp
                  ? 'Your wallet and its vault stay on onyx-1, but this phone '
                        'can no longer open them. To get them back you need '
                        'your backup file and its password, or your recovery '
                        'phrase. Check that you still have one.'
                  : 'This wallet has no backup. Unless you have its recovery '
                        'phrase, nobody can get back its GNOT, or the GNOT in '
                        'its vault, once it is deleted.',
              style: AppTextStyles.baseRegular(context),
            ),
            const SizedBox(height: 16),
            _buildAgreement(isBackedUp: isBackedUp),
            const SizedBox(height: 16),
            if (_errorMessage case final errorMessage?) ...[
              Text(
                errorMessage,
                style: AppTextStyles.baseMedium(
                  context,
                  color: HomeColors.danger,
                ),
              ),
              const SizedBox(height: 16),
            ],
            _buildDeleteButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildAgreement({required bool isBackedUp}) => Material(
    color: HomeColors.card,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: CheckboxListTile(
      value: _hasAgreed,
      onChanged: _isDeleting
          ? null
          : (isChecked) => setState(() => _hasAgreed = isChecked ?? false),
      activeColor: Colors.black,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        isBackedUp
            ? 'I can get this wallet back without this phone.'
            : 'I understand that I can lose this wallet for good.',
        style: AppTextStyles.baseMedium(context),
      ),
    ),
  );

  Widget _buildDeleteButton() => FilledButton(
    onPressed: _hasAgreed && !_isDeleting ? _deleteWallet : null,
    style: FilledButton.styleFrom(
      backgroundColor: HomeColors.danger,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(58),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: AppTextStyles.lgMedium(context),
    ),
    child: const Text('Delete wallet'),
  );

  Future<void> _deleteWallet() async {
    setState(() {
      _isDeleting = true;
      _errorMessage = null;
    });
    try {
      await ref.read(walletSetupProvider.notifier).removeWallet();
      // The first screen is now the one that sets up a wallet.
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on Exception catch (exception) {
      debugPrint('Could not delete the wallet: $exception');
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _errorMessage = 'The wallet could not be deleted. Try again.';
      });
    }
  }
}
