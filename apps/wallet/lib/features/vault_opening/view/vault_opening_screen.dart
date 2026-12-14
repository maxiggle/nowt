import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/vault_opening/providers/vault_opening_provider.dart';
import 'package:wallet/features/vault_opening/providers/vault_opening_state.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/shared/widgets/address_field.dart';
import 'package:wallet/shared/widgets/copyable_address.dart';
import 'package:wallet/shared/widgets/error_toast.dart';
import 'package:wallet/shared/widgets/primary_button.dart';
import 'package:wallet/shared/widgets/transaction_receipt.dart';
import 'package:wallet/shared/widgets/transaction_step.dart';

const _suggestedLimitsInGnot = ['10', '50', '100'];

/// Opens the wallet's vault.
class VaultOpeningScreen extends ConsumerStatefulWidget {
  const VaultOpeningScreen({super.key});

  @override
  ConsumerState<VaultOpeningScreen> createState() => _VaultOpeningScreenState();
}

class _VaultOpeningScreenState extends ConsumerState<VaultOpeningScreen> {
  final _limitController = TextEditingController(
    text: _suggestedLimitsInGnot.first,
  );
  final _limitFocusNode = FocusNode();
  final _guardianAddressController = TextEditingController();

  VaultOpeningNotifier get _vaultOpening =>
      ref.read(vaultOpeningProvider.notifier);

  @override
  void dispose() {
    _limitController.dispose();
    _limitFocusNode.dispose();
    _guardianAddressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      switch (ref.watch(vaultOpeningProvider)) {
        final VaultLimitChoosing choosing => _buildLimitForm(choosing),
        final VaultReviewing reviewing => _buildPreview(reviewing),
        VaultOpened() => _buildConfirmation(),
      };

  Widget _buildLimitForm(VaultLimitChoosing choosing) => TransactionStep(
    title: 'Open a vault',
    actions: [
      if (choosing.isShortOfFunds)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: CopyableAddress(
            address: ref.read(readyWalletProvider).address,
          ),
        ),
      PrimaryButton(
        label: choosing.isEstimating ? 'Estimating fee…' : 'Review',
        onPressed: choosing.isEstimating ? null : _reviewVault,
      ),
    ],
    children: [
      _LimitCard(controller: _limitController, focusNode: _limitFocusNode),
      const SizedBox(height: 8),
      AddressField(
        label: "Guardian's address",
        controller: _guardianAddressController,
        note:
            'Someone you trust who has nowt. They approve payments over your '
            'limit.',
      ),
      const SizedBox(height: 8),
      const _VaultFacts(),
    ],
  );

  Future<void> _reviewVault() => _attempt(
    () => _vaultOpening.reviewVault(
      _limitController.text,
      guardianAddress: _guardianAddressController.text,
    ),
  );

  Future<void> _attempt(Future<void> Function() attempt) =>
      attemptWithErrorToast(
        context,
        attempt,
        readErrorMessage: () => switch (ref.read(vaultOpeningProvider)) {
          VaultLimitChoosing(:final errorMessage) ||
          VaultReviewing(:final errorMessage) => errorMessage,
          VaultOpened() => null,
        },
      );

  // Everything the signature commits to that the user can judge, shown
  // before the biometric prompt: no blind signing.
  Widget _buildPreview(VaultReviewing reviewing) {
    final VaultReviewing(pendingVault: vault, :isOpening) = reviewing;
    return TransactionStep(
      title: 'Check before approving',
      actions: [
        PrimaryButton(
          label: isOpening ? 'Opening…' : 'Approve and open',
          onPressed: isOpening
              ? null
              : () => _attempt(_vaultOpening.approveAndOpen),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Colors.black,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: isOpening ? null : _vaultOpening.changeRules,
          child: const Text('Edit'),
        ),
      ],
      children: [
        TransactionReceipt(
          heading: 'Limit in any 24 hours',
          amount: _formatGnot(vault.dailyLimitInUgnot),
          lineGroups: [
            [
              ReceiptLine(label: 'From', value: vault.ownerAddress),
              ReceiptLine(
                label: 'Guardian, who approves larger withdrawals',
                value: vault.guardianAddress,
              ),
            ],
            [
              ReceiptLine(
                label: 'Network fee',
                value:
                    '${_formatGnot(vault.fee.gasFeeInUgnot)} '
                    '(up to ${vault.fee.gasWanted} gas)',
              ),
              ReceiptLine(
                label: 'Storage deposit, locked by the vault realm',
                value: _formatGnot(vault.storageDepositInUgnot),
              ),
              ReceiptLine(
                label: 'Total, at most',
                value: _formatGnot(
                  vault.fee.gasFeeInUgnot + vault.storageDepositInUgnot,
                ),
                isTotal: true,
              ),
            ],
            const [ReceiptLine(label: 'Network', value: Env.chainId)],
          ],
        ),
      ],
    );
  }

  Widget _buildConfirmation() => TransactionStep(
    title: 'All set',
    actions: [
      PrimaryButton(
        label: 'Done',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
    children: [
      _GreenCard(
        children: [
          const SizedBox(height: 16),
          const CircleAvatar(
            radius: 32,
            backgroundColor: HomeColors.green,
            child: Icon(Icons.check, color: Colors.white, size: 34),
          ),
          const SizedBox(height: 20),
          Text(
            'Your vault is open',
            textAlign: TextAlign.center,
            style: AppTextStyles.xlSemiBold(context),
          ),
          const SizedBox(height: 6),
          Text(
            'Tap Add on its card to move GNOT in from your wallet.',
            textAlign: TextAlign.center,
            style: AppTextStyles.baseMedium(
              context,
              color: HomeColors.mutedTextOnGreen,
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    ],
  );
}

String _formatGnot(int amountInUgnot) =>
    '${formatUgnotAsGnot(amountInUgnot)} GNOT';

/// The daily limit in large type, to type over or pick from suggestions.
class _LimitCard extends StatelessWidget {
  const _LimitCard({required this.controller, required this.focusNode});

  final TextEditingController controller;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) => _GreenCard(
    children: [
      Text(
        'Daily limit',
        textAlign: TextAlign.center,
        style: AppTextStyles.baseMedium(
          context,
          color: HomeColors.mutedTextOnGreen,
        ),
      ),
      TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.center,
        cursorColor: Colors.black,
        style: AppTextStyles.xxlSemiBold(context),
        decoration: InputDecoration.collapsed(
          hintText: '0',
          hintStyle: AppTextStyles.xxlSemiBold(
            context,
            color: HomeColors.palestGreen,
          ),
        ),
      ),
      Text(
        'GNOT in any 24 hours',
        textAlign: TextAlign.center,
        style: AppTextStyles.baseMedium(context),
      ),
      const SizedBox(height: 18),
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) => _buildChoices(context),
      ),
    ],
  );

  Widget _buildChoices(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final limitInGnot in _suggestedLimitsInGnot)
        _LimitChoice(
          label: limitInGnot,
          isSelected: controller.text == limitInGnot,
          onSelected: () {
            controller.text = limitInGnot;
            focusNode.unfocus();
          },
        ),
      _LimitChoice(
        label: 'Custom',
        isSelected: !_suggestedLimitsInGnot.contains(controller.text),
        onSelected: () {
          controller.clear();
          focusNode.requestFocus();
        },
      ),
    ],
  );
}

class _LimitChoice extends StatelessWidget {
  const _LimitChoice({
    required this.label,
    required this.isSelected,
    required this.onSelected,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    labelStyle: AppTextStyles.baseMedium(
      context,
      color: isSelected ? Colors.white : Colors.black,
    ),
    selected: isSelected,
    onSelected: (_) => onSelected(),
    showCheckmark: false,
    backgroundColor: HomeColors.palestGreen,
    selectedColor: Colors.black,
    side: BorderSide.none,
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
  );
}

/// What the user should know before choosing a limit.
class _VaultFacts extends StatelessWidget {
  const _VaultFacts();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Column(
      spacing: 16,
      children: [
        _VaultFact(
          icon: Icons.savings_outlined,
          title: 'Kept apart from your wallet',
          detail: 'You choose how much GNOT to move in, and when.',
        ),
        _VaultFact(
          icon: Icons.speed,
          title: 'Limited by gno.land itself',
          detail: 'No more than the limit can leave without your guardian.',
        ),
        _VaultFact(
          icon: Icons.lock_outline,
          title: 'Choose carefully',
          detail: 'The app cannot change the limit or the guardian later.',
        ),
      ],
    ),
  );
}

class _VaultFact extends StatelessWidget {
  const _VaultFact({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      CircleAvatar(
        radius: 21,
        backgroundColor: HomeColors.iconCircle,
        child: Icon(icon, color: Colors.black, size: 21),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(title, style: AppTextStyles.baseMedium(context)),
            Text(
              detail,
              style: AppTextStyles.smRegular(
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

/// The vault's green, as on its home card.
class _GreenCard extends StatelessWidget {
  const _GreenCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: HomeColors.paleGreen,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
