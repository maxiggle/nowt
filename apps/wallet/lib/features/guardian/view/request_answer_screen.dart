import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/guardian/models/withdrawal_request.dart';
import 'package:wallet/features/guardian/providers/request_answer_provider.dart';
import 'package:wallet/features/guardian/providers/request_answer_state.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';
import 'package:wallet/shared/widgets/error_toast.dart';
import 'package:wallet/shared/widgets/primary_button.dart';
import 'package:wallet/shared/widgets/transaction_receipt.dart';
import 'package:wallet/shared/widgets/transaction_step.dart';

/// Approves a request from a vault the user guards, or takes back one from
/// their own.
class RequestAnswerScreen extends ConsumerWidget {
  const RequestAnswerScreen({required this.answeredRequest, super.key});

  final AnsweredRequest answeredRequest;

  bool get _isApproval => answeredRequest.answer == RequestAnswer.approve;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(requestAnswerProvider(answeredRequest).notifier);
    return switch (ref.watch(requestAnswerProvider(answeredRequest))) {
      RequestChecking() => const TransactionStep(
        title: 'Checking the request',
        actions: [],
        children: [
          Padding(
            padding: EdgeInsets.all(32),
            child: Center(
              child: CircularProgressIndicator(color: Colors.black),
            ),
          ),
        ],
      ),
      RequestCheckFailed(:final errorMessage) => TransactionStep(
        title: 'Could not open the request',
        actions: [
          PrimaryButton(label: 'Try again', onPressed: notifier.checkRequest),
        ],
        children: [TransactionErrorMessage(errorMessage)],
      ),
      final RequestReviewing reviewing => _buildPreview(
        reviewing,
        onApprove: () => attemptWithErrorToast(
          context,
          notifier.approveAndSubmit,
          readErrorMessage: () =>
              switch (ref.read(requestAnswerProvider(answeredRequest))) {
                RequestReviewing(:final errorMessage) => errorMessage,
                _ => null,
              },
        ),
      ),
      final RequestAnswered answered => _buildConfirmation(context, answered),
    };
  }

  // Everything the signature commits to that the user can judge, shown
  // before the biometric prompt: no blind signing.
  Widget _buildPreview(
    RequestReviewing reviewing, {
    required VoidCallback onApprove,
  }) {
    final RequestReviewing(:pendingAnswer, :isSubmitting) = reviewing;
    final PendingAnswer(:request, :fee) = pendingAnswer;
    return TransactionStep(
      title: _isApproval ? 'Check before approving' : 'Cancel this request?',
      actions: [
        TransactionErrorMessage(reviewing.unconfirmedMessage),
        PrimaryButton(
          label: switch ((_isApproval, isSubmitting)) {
            (true, true) => 'Approving…',
            (true, false) => 'Approve payment',
            (false, true) => 'Cancelling…',
            (false, false) => 'Cancel request',
          },
          onPressed: isSubmitting ? null : onApprove,
        ),
      ],
      children: [
        TransactionReceipt(
          heading: _isApproval ? 'You approve paying' : 'You asked to send',
          amount: _formatGnot(request.withdrawal.amountInUgnot),
          lineGroups: [
            [
              ..._buildPaymentLines(request),
              ReceiptLine(
                label: 'Asked',
                value: describeTimeSince(
                  request.withdrawal.requestedAt,
                  now: DateTime.now(),
                ),
              ),
            ],
            [
              ReceiptLine(
                label: 'Network fee',
                value:
                    '${_formatGnot(fee.gasFeeInUgnot)} '
                    '(up to ${fee.gasWanted} gas)',
              ),
              ReceiptLine(
                label: 'Storage deposit, locked by the vault realm',
                value: _formatGnot(pendingAnswer.storageDepositInUgnot),
              ),
              ReceiptLine(
                label: 'Paid by your wallet, at most',
                value: _formatGnot(pendingAnswer.walletTotalInUgnot),
                isTotal: true,
              ),
            ],
            const [ReceiptLine(label: 'Network', value: Env.chainId)],
          ],
        ),
        if (_isApproval) const _AskFirstNote(),
      ],
    );
  }

  Widget _buildConfirmation(BuildContext context, RequestAnswered answered) {
    final RequestAnswered(:request, confirmedTransaction: transaction) =
        answered;
    return TransactionStep(
      title: _isApproval ? 'Approved' : 'Cancelled',
      actions: [
        PrimaryButton(
          label: 'Done',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: CircleAvatar(
            radius: 32,
            backgroundColor: HomeColors.green,
            child: Icon(Icons.check, color: Colors.white, size: 34),
          ),
        ),
        TransactionReceipt(
          heading: _isApproval
              ? 'The vault paid'
              : 'Nothing was sent. You had asked to send',
          amount: _formatGnot(request.withdrawal.amountInUgnot),
          lineGroups: [
            _buildPaymentLines(request),
            [
              ReceiptLine(
                label: 'Transaction hash',
                value: encodeHexUppercase(transaction.transactionHash),
              ),
              ReceiptLine(label: 'Block', value: '${transaction.blockHeight}'),
            ],
          ],
        ),
      ],
    );
  }

  List<ReceiptLine> _buildPaymentLines(WithdrawalRequest request) => [
    ReceiptLine(label: 'To', value: request.withdrawal.recipientAddress),
    ReceiptLine(
      label: 'From',
      value: _isApproval
          ? 'The vault of ${request.ownerAddress}'
          : 'Your vault',
    ),
    if (!_isApproval)
      ReceiptLine(label: 'Guardian', value: request.guardianAddress),
  ];
}

/// A thief with the owner's key can send a request too, so only the guardian
/// asking the owner stops one.
class _AskFirstNote extends StatelessWidget {
  const _AskFirstNote();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
    child: Text(
      'Call them before you approve. Someone who stole their key could have '
      'sent this request.',
      style: AppTextStyles.baseMedium(context),
    ),
  );
}

String _formatGnot(int amountInUgnot) =>
    '${formatUgnotAsGnot(amountInUgnot)} GNOT';
