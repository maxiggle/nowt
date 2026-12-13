import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/backup/providers/wallet_backup_provider.dart';
import 'package:wallet/features/backup/widgets/backup_card.dart';
import 'package:wallet/features/more/view/wallet_deletion_screen.dart';

/// What the user can do with the wallet itself, apart from its GNOT.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBackedUp = ref.watch(isWalletBackedUpProvider).value;
    return Scaffold(
      backgroundColor: HomeColors.sheet,
      appBar: AppBar(
        backgroundColor: HomeColors.sheet,
        title: const Text('More'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          if (isBackedUp != null) BackupCard(isBackedUp: isBackedUp),
          const _DeletionCard(),
        ],
      ),
    );
  }
}

class _DeletionCard extends StatelessWidget {
  const _DeletionCard();

  @override
  Widget build(BuildContext context) => Material(
    color: HomeColors.card,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.all(12),
      horizontalTitleGap: 11,
      leading: const CircleAvatar(
        radius: 24.5,
        backgroundColor: HomeColors.iconCircle,
        child: Icon(Icons.delete_outline, color: HomeColors.danger, size: 22),
      ),
      title: Text(
        'Delete wallet from this phone',
        style: AppTextStyles.baseMedium(context, color: HomeColors.danger),
      ),
      trailing: const Icon(Icons.chevron_right, color: Colors.black),
      onTap: () => unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const WalletDeletionScreen()),
        ),
      ),
    ),
  );
}
