import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/backup/providers/wallet_backup_provider.dart';
import 'package:wallet/features/backup/widgets/backup_card.dart';
import 'package:wallet/features/guardian/widgets/withdrawal_request_cards.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/transfers/providers/transfers_provider.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';

/// What needs the user's attention, then what happened to their GNOT,
/// latest first.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({required this.onRefresh, super.key});

  final RefreshCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertMessage = ref.watch(walletAlertProvider);
    final isBackedUp = ref.watch(isWalletBackedUpProvider).value;
    final history = ref.watch(transferHistoryProvider);
    final transfers = _listNotableTransfers(history.value);
    return Scaffold(
      backgroundColor: HomeColors.sheet,
      appBar: AppBar(
        backgroundColor: HomeColors.sheet,
        title: const Text('Notifications'),
      ),
      body: RefreshIndicator(
        color: Colors.black,
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          children: [
            if (alertMessage != null)
              _NotificationCard(
                icon: Icons.priority_high,
                title: 'Needs your attention',
                details: alertMessage,
              ),
            WithdrawalRequestCards(onRefresh: onRefresh),
            if (isBackedUp != null) BackupCard(isBackedUp: isBackedUp),
            if (transfers.isEmpty)
              MessageCard(describeMissingTransfers(history)),
            for (final transfer in transfers)
              _buildTransferNotification(transfer),
          ],
        ),
      ),
    );
  }

  // The wallet's transfers already show GNOT moved to or from the vault.
  List<Transfer> _listNotableTransfers(TransferHistory? history) => [
    ...?history?.walletTransfers,
    ...?history?.vaultTransfers.where(
      (transfer) => transfer.counterpartyAccount == null,
    ),
  ]..sort((first, second) => second.confirmedAt.compareTo(first.confirmedAt));

  Widget _buildTransferNotification(Transfer transfer) {
    final amount = '${formatUgnotAsGnot(transfer.amountInUgnot)} GNOT';
    // "Your vault" reads as "your vault" inside these sentences.
    final counterparty = transfer.counterpartyAccount == null
        ? describeCounterparty(transfer)
        : describeCounterparty(transfer).toLowerCase();
    final timeSince = describeTimeSince(
      transfer.confirmedAt,
      now: DateTime.now(),
    );
    return transfer.isReceived
        ? _NotificationCard(
            icon: Icons.south_west,
            title: 'You received $amount',
            details: 'From $counterparty · $timeSince',
          )
        : _NotificationCard(
            icon: Icons.north_east,
            title: 'You sent $amount',
            details: 'To $counterparty · $timeSince',
          );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.icon,
    required this.title,
    required this.details,
  });

  final IconData icon;
  final String title;
  final String details;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      spacing: 11,
      children: [
        CircleAvatar(
          radius: 24.5,
          backgroundColor: HomeColors.iconCircle,
          child: Icon(icon, color: Colors.black, size: 20),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                title,
                style: AppTextStyles.baseMedium(context),
              ),
              Text(
                details,
                style: AppTextStyles.smRegular(
                  context,
                  color: HomeColors.mutedText,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
