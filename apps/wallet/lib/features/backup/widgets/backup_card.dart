import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/backup/view/backup_screen.dart';

/// Opens the backup screen, and says whether the wallet still needs a backup.
class BackupCard extends StatelessWidget {
  const BackupCard({required this.isBackedUp, super.key});

  final bool isBackedUp;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: isBackedUp ? HomeColors.card : HomeColors.lavender,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => unawaited(
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const BackupScreen()),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            spacing: 11,
            children: [
              const CircleAvatar(
                radius: 24.5,
                backgroundColor: HomeColors.iconCircle,
                child: Icon(
                  Icons.cloud_upload_outlined,
                  color: Colors.black,
                  size: 22,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      isBackedUp ? 'Wallet backup' : 'Back up your wallet',
                      style: AppTextStyles.baseMedium(context),
                    ),
                    Text(
                      isBackedUp
                          ? 'Save another copy or use a new password.'
                          : 'Without a backup, losing this phone loses your '
                                'GNOT.',
                      style: AppTextStyles.smRegular(
                        context,
                        color: HomeColors.charcoal,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.black),
            ],
          ),
        ),
      ),
    ),
  );
}
