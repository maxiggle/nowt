import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/features/send/providers/send_provider.dart';
import 'package:wallet/features/send/providers/send_state.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';

class SendScreen extends ConsumerStatefulWidget {
  const SendScreen({
    this.initialRecipientAddress = '',
    super.key,
  });

  final String initialRecipientAddress;

  @override
  ConsumerState<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends ConsumerState<SendScreen> {
  late final _recipientAddressController = TextEditingController(
    text: widget.initialRecipientAddress,
  );
  final _gnotAmountController = TextEditingController();

  SendNotifier get _sendNotifier => ref.read(sendProvider.notifier);

  @override
  void dispose() {
    _recipientAddressController.dispose();
    _gnotAmountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Send GNOT')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: switch (ref.watch(sendProvider)) {
        final SendEditing editing => _buildSendForm(editing),
        final SendReviewing reviewing => _buildPreview(reviewing),
        SendConfirmed(:final confirmedTransaction) => _buildConfirmation(
          confirmedTransaction,
        ),
      },
    ),
  );

  List<Widget> _buildSendForm(SendEditing editing) => [
    TextField(
      controller: _recipientAddressController,
      autocorrect: false,
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        labelText: 'Recipient address',
      ),
    ),
    const SizedBox(height: 16),
    TextField(
      controller: _gnotAmountController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        labelText: 'Amount',
        suffixText: 'GNOT',
      ),
    ),
    _buildErrorMessage(editing.errorMessage),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: editing.isEstimating
          ? null
          : () => _sendNotifier.reviewSend(
              recipientAddress: _recipientAddressController.text,
              gnotAmountText: _gnotAmountController.text,
            ),
      child: Text(editing.isEstimating ? 'Estimating fee…' : 'Review'),
    ),
  ];

  // Everything the signature commits to that the user can judge, shown
  // before the biometric prompt: no blind signing.
  List<Widget> _buildPreview(SendReviewing reviewing) {
    final SendReviewing(pendingSend: send, :isSending) = reviewing;
    return [
      Text(
        'Check before approving',
        style: AppTextStyles.titleMedium(context),
      ),
      const _PreviewRow(label: 'Network', value: Env.chainId),
      _PreviewRow(label: 'From', value: send.senderAddress),
      const _PreviewRow(
        label: 'Realm calls',
        value: '${Env.vaultPackagePath}: Deposit, then Withdraw',
      ),
      _PreviewRow(label: 'To', value: send.recipientAddress),
      _PreviewRow(
        label: 'Amount',
        value: '${formatUgnotAsGnot(send.amountInUgnot)} GNOT',
      ),
      _PreviewRow(
        label: 'Network fee',
        value:
            '${formatUgnotAsGnot(send.fee.gasFeeInUgnot)} GNOT '
            '(up to ${send.fee.gasWanted} gas)',
      ),
      _PreviewRow(
        label: 'Storage deposit, locked by the vault realm',
        value: '${formatUgnotAsGnot(send.storageDepositInUgnot)} GNOT',
      ),
      _PreviewRow(
        label: 'Daily limit left after this send',
        value:
            '${formatUgnotAsGnot(send.remainingDailyLimitAfterSendInUgnot)} '
            'GNOT',
      ),
      _buildErrorMessage(reviewing.errorMessage),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: isSending ? null : _sendNotifier.approveAndSend,
        child: Text(isSending ? 'Sending…' : 'Approve and send'),
      ),
      TextButton(
        onPressed: isSending ? null : _sendNotifier.editSend,
        child: const Text('Edit'),
      ),
    ];
  }

  List<Widget> _buildConfirmation(
    ConfirmedTransaction confirmedTransaction,
  ) {
    return [
      Text('Sent', style: AppTextStyles.titleMedium(context)),
      _PreviewRow(
        label: 'Transaction hash',
        value: encodeHexUppercase(confirmedTransaction.transactionHash),
      ),
      _PreviewRow(
        label: 'Block',
        value: '${confirmedTransaction.blockHeight}',
      ),
      _PreviewRow(
        label: 'Gas used',
        value:
            '${confirmedTransaction.gasUsed} of '
            '${confirmedTransaction.gasWanted}',
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Done'),
      ),
    ];
  }

  Widget _buildErrorMessage(String? errorMessage) {
    if (errorMessage == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        errorMessage,
        style: AppTextStyles.error(context),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelLarge(context)),
        SelectableText(value),
      ],
    ),
  );
}
