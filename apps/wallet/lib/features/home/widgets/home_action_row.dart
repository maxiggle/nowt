import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// Send, scan an address to pay, and request.
class HomeActionRow extends StatelessWidget {
  const HomeActionRow({
    required this.onSend,
    required this.onScanRecipient,
    required this.onRequest,
    super.key,
  });

  static const height = 58.0;

  final VoidCallback onSend;
  final VoidCallback onScanRecipient;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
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
              onPressed: onRequest,
              children: const [
                Icon(Icons.arrow_circle_down, size: 23),
                Text('Request'),
              ],
            ),
          ),
        ],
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
