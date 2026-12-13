import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/send/providers/send_provider.dart';
import 'package:wallet/features/send/providers/send_state.dart';
import 'package:wallet/features/send/view/scan_address_screen.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';
import 'package:wallet/shared/widgets/primary_button.dart';
import 'package:wallet/shared/widgets/transaction_receipt.dart';
import 'package:wallet/shared/widgets/transaction_step.dart';

/// Sends GNOT along [route], from filling it in to its confirmation.
class SendScreen extends ConsumerStatefulWidget {
  const SendScreen({
    required this.route,
    this.initialRecipientAddress = '',
    super.key,
  });

  final SendRoute route;
  final String initialRecipientAddress;

  @override
  ConsumerState<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends ConsumerState<SendScreen> {
  late final _recipientAddressController = TextEditingController(
    text: widget.initialRecipientAddress,
  );
  final _gnotAmountController = TextEditingController();
  late final bool _isRecipientNeeded =
      _route != SendRoute.walletToVault &&
      widget.initialRecipientAddress.isEmpty;

  SendRoute get _route => widget.route;
  SendNotifier get _sendNotifier => ref.read(sendProvider(_route).notifier);

  @override
  void dispose() {
    _recipientAddressController.dispose();
    _gnotAmountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      switch (ref.watch(sendProvider(_route))) {
        final SendEditing editing => _buildSendForm(editing),
        final SendReviewing reviewing => _buildPreview(reviewing),
        final SendConfirmed confirmed => _buildConfirmation(confirmed),
      };

  Widget _buildSendForm(SendEditing editing) {
    final walletBalance = ref.watch(walletBalanceProvider).value;
    return TransactionStep(
      title: switch (_route) {
        SendRoute.walletToRecipient => 'Send GNOT',
        SendRoute.vaultToRecipient => 'Send from your vault',
        SendRoute.walletToVault => 'Add to your vault',
      },
      actions: [
        TransactionErrorMessage(editing.errorMessage),
        PrimaryButton(
          label: editing.isEstimating ? 'Estimating fee…' : 'Review',
          onPressed: editing.isEstimating ? null : _reviewSend,
        ),
      ],
      children: [
        if (_route != SendRoute.walletToVault) ...[
          _buildRecipientField(),
          const SizedBox(height: 8),
        ],
        _FieldCard(
          label: 'Amount',
          note: walletBalance == null ? null : _describeFunds(walletBalance),
          child: Row(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: TextField(
                  controller: _gnotAmountController,
                  autofocus: !_isRecipientNeeded,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  cursorColor: HomeColors.green,
                  style: AppTextStyles.headline(context),
                  decoration: InputDecoration.collapsed(
                    hintText: '0',
                    hintStyle: AppTextStyles.headline(
                      context,
                      color: HomeColors.mutedText,
                    ),
                  ),
                ),
              ),
              Text(
                'GNOT',
                style: AppTextStyles.lgMedium(
                  context,
                  color: HomeColors.mutedText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRecipientField() => _FieldCard(
    label: 'Recipient address',
    buttons: [
      if (_route == SendRoute.vaultToRecipient)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.black),
          onPressed: () => _recipientAddressController.text = ref
              .read(readyWalletProvider)
              .address,
          child: const Text('My wallet'),
        ),
      IconButton(
        tooltip: 'Scan the address',
        onPressed: _scanRecipientAddress,
        color: Colors.black,
        style: IconButton.styleFrom(backgroundColor: HomeColors.lavender),
        icon: const Icon(Icons.qr_code_scanner, size: 21),
      ),
    ],
    child: TextField(
      controller: _recipientAddressController,
      autofocus: _isRecipientNeeded,
      autocorrect: false,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.next,
      // The whole address stays in view, so the user can check it.
      minLines: 1,
      maxLines: 3,
      cursorColor: HomeColors.green,
      style: AppTextStyles.baseMedium(context),
      decoration: InputDecoration.collapsed(
        hintText: 'g1…',
        hintStyle: AppTextStyles.baseMedium(
          context,
          color: HomeColors.mutedText,
        ),
      ),
    ),
  );

  String? _describeFunds(WalletBalance walletBalance) {
    if (_route != SendRoute.vaultToRecipient) {
      return '${_formatGnot(walletBalance.balanceInUgnot)} in your wallet';
    }
    final vault = walletBalance.vault;
    if (vault == null) return null;
    return '${_formatGnot(vault.balanceInUgnot)} in your vault, '
        '${_formatGnot(vault.remainingDailyLimitInUgnot)} left to send today';
  }

  Future<void> _reviewSend() {
    // The keyboard would cover an error.
    FocusManager.instance.primaryFocus?.unfocus();
    return _sendNotifier.reviewSend(
      recipientAddress: _recipientAddressController.text,
      gnotAmountText: _gnotAmountController.text,
    );
  }

  Future<void> _scanRecipientAddress() async {
    final address = await Navigator.of(context).push(
      MaterialPageRoute<String>(builder: (_) => const ScanAddressScreen()),
    );
    if (address != null && mounted) _recipientAddressController.text = address;
  }

  // Everything the signature commits to that the user can judge, shown
  // before the biometric prompt: no blind signing.
  Widget _buildPreview(SendReviewing reviewing) {
    final SendReviewing(pendingSend: send, :isSending) = reviewing;
    return TransactionStep(
      title: 'Check before approving',
      actions: [
        TransactionErrorMessage(reviewing.errorMessage),
        PrimaryButton(
          label: switch ((_route, isSending)) {
            (SendRoute.walletToVault, true) => 'Adding…',
            (SendRoute.walletToVault, false) => 'Approve and add',
            (_, true) => 'Sending…',
            (_, false) => 'Approve and send',
          },
          onPressed: isSending ? null : _sendNotifier.approveAndSend,
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Colors.black,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: isSending ? null : _sendNotifier.editSend,
          child: const Text('Edit'),
        ),
      ],
      children: [
        TransactionReceipt(
          heading: _route == SendRoute.walletToVault ? 'You add' : 'You send',
          amount: _formatGnot(send.amountInUgnot),
          lineGroups: [
            [
              ReceiptLine(label: 'To', value: _describeRecipient(send)),
              ReceiptLine(
                label: 'From',
                value: _route == SendRoute.vaultToRecipient
                    ? 'Your vault'
                    : send.walletAddress,
              ),
            ],
            _buildCostLines(send),
            _buildChainLines(send),
          ],
        ),
      ],
    );
  }

  List<ReceiptLine> _buildCostLines(PendingSend send) => [
    ReceiptLine(
      label: 'Network fee',
      value:
          '${_formatGnot(send.fee.gasFeeInUgnot)} '
          '(up to ${send.fee.gasWanted} gas)',
    ),
    if (_route != SendRoute.walletToRecipient)
      ReceiptLine(
        label: 'Storage deposit, locked by the vault realm',
        value: _formatGnot(send.storageDepositInUgnot),
      ),
    ReceiptLine(
      label: _route == SendRoute.vaultToRecipient
          ? 'Paid by your wallet, at most'
          : 'Total, at most',
      value: _formatGnot(send.walletTotalInUgnot),
      isTotal: true,
    ),
  ];

  List<ReceiptLine> _buildChainLines(PendingSend send) => [
    if (send.remainingDailyLimitAfterSendInUgnot case final remainingInUgnot?)
      ReceiptLine(
        label: 'Daily limit left after this send',
        value: _formatGnot(remainingInUgnot),
      ),
    const ReceiptLine(label: 'Network', value: Env.chainId),
  ];

  Widget _buildConfirmation(SendConfirmed confirmed) {
    final SendConfirmed(
      confirmedSend: send,
      confirmedTransaction: transaction,
    ) = confirmed;
    final isAddingToVault = _route == SendRoute.walletToVault;
    return TransactionStep(
      title: isAddingToVault ? 'Added' : 'Sent',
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
          heading: isAddingToVault ? 'You added' : 'You sent',
          amount: _formatGnot(send.amountInUgnot),
          lineGroups: [
            [ReceiptLine(label: 'To', value: _describeRecipient(send))],
            [
              ReceiptLine(
                label: 'Transaction hash',
                value: encodeHexUppercase(transaction.transactionHash),
              ),
              ReceiptLine(label: 'Block', value: '${transaction.blockHeight}'),
              ReceiptLine(
                label: 'Gas used',
                value: '${transaction.gasUsed} of ${transaction.gasWanted}',
              ),
            ],
          ],
        ),
      ],
    );
  }
}

String _describeRecipient(PendingSend send) =>
    send.recipientAddress ?? 'Your vault';

String _formatGnot(int amountInUgnot) =>
    '${formatUgnotAsGnot(amountInUgnot)} GNOT';

/// A field under its label, with buttons to fill it in and a note below.
class _FieldCard extends StatelessWidget {
  const _FieldCard({
    required this.label,
    required this.child,
    this.buttons = const [],
    this.note,
  });

  final String label;
  final Widget child;
  final List<Widget> buttons;
  final String? note;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(16, buttons.isEmpty ? 16 : 4, 12, 16),
    decoration: BoxDecoration(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.smRegular(
                  context,
                  color: HomeColors.mutedText,
                ),
              ),
            ),
            ...buttons,
          ],
        ),
        child,
        if (note case final note?)
          Text(note, style: AppTextStyles.smMedium(context)),
      ],
    ),
  );
}
