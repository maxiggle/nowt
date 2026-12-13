import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/guardian/models/withdrawal_request.dart';
import 'package:wallet/features/guardian/providers/request_answer_state.dart';
import 'package:wallet/features/guardian/providers/withdrawal_requests_provider.dart';
import 'package:wallet/features/guardian/view/request_answer_screen.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';

/// The payments that wait for the user's approval, then those of the user's
/// own vault that wait for its guardian. Nothing while none do.
class WithdrawalRequestCards extends ConsumerWidget {
  const WithdrawalRequestCards({required this.onRefresh, super.key});

  /// Runs when the user comes back from a request.
  final RefreshCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guardedRequests =
        ref.watch(guardedWithdrawalRequestsProvider).value ?? const [];
    final ownRequests =
        ref.watch(ownWithdrawalRequestsProvider).value ?? const [];
    return Column(
      children: [
        for (final request in guardedRequests)
          _RequestCard(
            icon: Icons.verified_user_outlined,
            isActionNeeded: true,
            title: 'Approve ${_describeAmount(request)}?',
            details:
                '${shortenAddress(request.ownerAddress)} wants to pay '
                '${_describeRecipient(request, ownWalletLabel: 'themselves')} '
                'from their vault',
            onPressed: () =>
                _openRequest(context, request, RequestAnswer.approve),
          ),
        for (final request in ownRequests)
          _RequestCard(
            icon: Icons.hourglass_top,
            isActionNeeded: false,
            title: 'Waiting for your guardian',
            details:
                '${_describeAmount(request)} to '
                '${_describeRecipient(request, ownWalletLabel: 'your wallet')}',
            onPressed: () =>
                _openRequest(context, request, RequestAnswer.cancel),
          ),
        if (guardedRequests.isNotEmpty || ownRequests.isNotEmpty)
          const SizedBox(height: 10),
      ],
    );
  }

  String _describeAmount(WithdrawalRequest request) =>
      '${formatUgnotAsGnot(request.withdrawal.amountInUgnot)} GNOT';

  String _describeRecipient(
    WithdrawalRequest request, {
    required String ownWalletLabel,
  }) => request.withdrawal.recipientAddress == request.ownerAddress
      ? ownWalletLabel
      : shortenAddress(request.withdrawal.recipientAddress);

  Future<void> _openRequest(
    BuildContext context,
    WithdrawalRequest request,
    RequestAnswer answer,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RequestAnswerScreen(
          answeredRequest: (
            ownerAddress: request.ownerAddress,
            withdrawalId: request.withdrawal.id,
            answer: answer,
          ),
        ),
      ),
    );
    if (context.mounted) await onRefresh();
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.icon,
    required this.isActionNeeded,
    required this.title,
    required this.details,
    required this.onPressed,
  });

  final IconData icon;
  final bool isActionNeeded;
  final String title;
  final String details;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: isActionNeeded ? HomeColors.lavender : HomeColors.card,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        horizontalTitleGap: 11,
        leading: CircleAvatar(
          radius: 24.5,
          backgroundColor: HomeColors.iconCircle,
          child: Icon(icon, color: Colors.black, size: 22),
        ),
        title: Text(title, style: AppTextStyles.baseMedium(context)),
        subtitle: Text(
          details,
          style: AppTextStyles.smRegular(context, color: HomeColors.charcoal),
        ),
        trailing: const Icon(Icons.chevron_right, color: Colors.black),
        onTap: onPressed,
      ),
    ),
  );
}
