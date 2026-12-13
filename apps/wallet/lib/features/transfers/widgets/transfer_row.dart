import 'package:flutter/material.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';
import 'package:wallet/features/transfers/models/transfer.dart';

/// One transfer: the other address, when and how much.
class TransferRow extends StatelessWidget {
  const TransferRow({required this.transfer, super.key});

  final Transfer transfer;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 74),
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.only(left: 12, right: 20),
    decoration: BoxDecoration(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        CircleAvatar(
          radius: 24.5,
          backgroundColor: HomeColors.iconCircle,
          child: CircleAvatar(
            radius: 13,
            backgroundColor: Colors.black,
            child: Icon(
              transfer.isReceived ? Icons.south_west : Icons.north_east,
              color: Colors.white,
              size: 16,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              Text(
                describeCounterparty(transfer),
                style: AppTextStyles.baseMedium(context),
              ),
              Text(
                describeTimeSince(transfer.confirmedAt, now: DateTime.now()),
                style: AppTextStyles.xsRegular(
                  context,
                  color: HomeColors.mutedText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FittedBox(
            alignment: Alignment.centerRight,
            fit: BoxFit.scaleDown,
            child: Text(
              '${transfer.isReceived ? '+' : '-'}'
              '${formatUgnotAsGnot(transfer.amountInUgnot)} GNOT',
              style: AppTextStyles.lgMedium(
                context,
                color: transfer.isReceived ? HomeColors.green : Colors.black,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Stands in for transfers while there are none to show.
class MessageCard extends StatelessWidget {
  const MessageCard(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 74),
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: AppTextStyles.smRegular(context, color: HomeColors.mutedText),
    ),
  );
}

/// Names who is on the other side of [transfer].
String describeCounterparty(Transfer transfer) =>
    switch (transfer.counterpartyAccount) {
      GnotAccount.wallet => 'Your wallet',
      GnotAccount.vault => 'Your vault',
      null => shortenAddress(transfer.counterpartyAddress),
    };

String shortenAddress(String address) =>
    '${address.substring(0, 6)}…${address.substring(address.length - 4)}';

String describeTimeSince(DateTime confirmedAt, {required DateTime now}) {
  final elapsed = now.difference(confirmedAt);
  if (elapsed.inMinutes < 1) return 'Just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes}m ago';
  if (elapsed.inDays < 1) return '${elapsed.inHours}h ago';
  if (elapsed.inDays == 1) return '1 day ago';
  return '${elapsed.inDays} days ago';
}
