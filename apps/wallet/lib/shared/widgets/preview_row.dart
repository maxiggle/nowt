import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';

/// One line of a transaction the user checks before approving it.
class PreviewRow extends StatelessWidget {
  const PreviewRow({required this.label, required this.value, super.key});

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
