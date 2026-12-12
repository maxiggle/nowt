import 'package:flutter/material.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/send/view_model/send_view_model.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';

class SendScreen extends StatefulWidget {
  const SendScreen({required this.sendViewModel, super.key});

  final SendViewModel sendViewModel;

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final _recipientAddressController = TextEditingController();
  final _gnotAmountController = TextEditingController();

  @override
  void dispose() {
    _recipientAddressController.dispose();
    _gnotAmountController.dispose();
    widget.sendViewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Send GNOT')),
    body: ListenableBuilder(
      listenable: widget.sendViewModel,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(24),
        children: switch (widget.sendViewModel.stage) {
          SendStage.editing || SendStage.estimating => _buildSendForm(),
          SendStage.reviewing || SendStage.sending => _buildPreview(),
          SendStage.confirmed => _buildConfirmation(),
        },
      ),
    ),
  );

  List<Widget> _buildSendForm() => [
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
    _buildErrorMessage(),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: _isEstimating
          ? null
          : () => widget.sendViewModel.reviewSend(
              recipientAddress: _recipientAddressController.text,
              gnotAmountText: _gnotAmountController.text,
            ),
      child: Text(_isEstimating ? 'Estimating fee…' : 'Review'),
    ),
  ];

  bool get _isEstimating => widget.sendViewModel.stage == SendStage.estimating;

  // Everything the signature commits to that the user can judge, shown
  // before the biometric prompt: no blind signing.
  List<Widget> _buildPreview() {
    final send = widget.sendViewModel.pendingSend!;
    final fee = widget.sendViewModel.fee!;
    final isSending = widget.sendViewModel.stage == SendStage.sending;
    return [
      Text(
        'Check before approving',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const _PreviewRow(label: 'Network', value: onyxChainId),
      _PreviewRow(label: 'From', value: widget.sendViewModel.senderAddress),
      const _PreviewRow(
        label: 'Realm calls',
        value: '$vaultPackagePath: Deposit, then Withdraw',
      ),
      _PreviewRow(label: 'To', value: send.recipientAddress),
      _PreviewRow(
        label: 'Amount',
        value: '${formatUgnotAsGnot(send.amountInUgnot)} GNOT',
      ),
      _PreviewRow(
        label: 'Network fee',
        value:
            '${formatUgnotAsGnot(fee.gasFeeInUgnot)} GNOT '
            '(up to ${fee.gasWanted} gas)',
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
      _buildErrorMessage(),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: isSending ? null : widget.sendViewModel.approveAndSend,
        child: Text(isSending ? 'Sending…' : 'Approve and send'),
      ),
      TextButton(
        onPressed: isSending ? null : widget.sendViewModel.editSend,
        child: const Text('Edit'),
      ),
    ];
  }

  List<Widget> _buildConfirmation() {
    final confirmedTransaction = widget.sendViewModel.confirmedTransaction!;
    return [
      Text('Sent', style: Theme.of(context).textTheme.titleMedium),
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

  Widget _buildErrorMessage() {
    final errorMessage = widget.sendViewModel.errorMessage;
    if (errorMessage == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        errorMessage,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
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
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        SelectableText(value),
      ],
    ),
  );
}
