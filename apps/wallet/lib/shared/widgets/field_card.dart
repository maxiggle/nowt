import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// A field under its label, with buttons to fill it in and a note below.
class FieldCard extends StatelessWidget {
  const FieldCard({
    required this.label,
    required this.child,
    this.buttons = const [],
    this.note,
    super.key,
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
