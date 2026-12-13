import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// Sends from an account, to a scanned address or any other, and fills it.
class HomeActionRow extends StatelessWidget {
  const HomeActionRow({
    required this.onSend,
    required this.onScanRecipient,
    required this.fillLabel,
    required this.onFill,
    super.key,
  });

  static const height = 58.0;

  final VoidCallback onSend;
  final VoidCallback onScanRecipient;

  /// Names how the account is filled, such as "Request".
  final String fillLabel;
  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) => _ActionRowFrame(
    children: [
      Expanded(
        child: _ActionButton(
          onPressed: onSend,
          children: const [
            Text('Send'),
            Icon(Icons.arrow_circle_up, size: 23),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Scan an address to send to',
        onPressed: onScanRecipient,
        style: IconButton.styleFrom(
          backgroundColor: HomeColors.lavender,
          foregroundColor: Colors.black,
          fixedSize: const Size.square(height),
          shape: _buttonShape,
        ),
        icon: const Icon(Icons.qr_code_scanner, size: 25),
      ),
      Expanded(
        child: _ActionButton(
          onPressed: onFill,
          children: [
            const Icon(Icons.arrow_circle_down, size: 23),
            Text(fillLabel),
          ],
        ),
      ),
    ],
  );
}

/// Stands in for [HomeActionRow] while the user has no vault.
class OpenVaultButton extends StatelessWidget {
  const OpenVaultButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _ActionRowFrame(
    children: [
      Expanded(
        child: _ActionButton(
          onPressed: onPressed,
          children: const [Text('Open a vault')],
        ),
      ),
    ],
  );
}

class _ActionRowFrame extends StatelessWidget {
  const _ActionRowFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: HomeActionRow.height,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: children,
      ),
    ),
  );
}

const _buttonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(12)),
);

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.onPressed, required this.children});

  final VoidCallback onPressed;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: HomeColors.charcoal,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: _buttonShape,
      textStyle: AppTextStyles.lgMedium(context),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(spacing: 11, children: children),
    ),
  );
}
