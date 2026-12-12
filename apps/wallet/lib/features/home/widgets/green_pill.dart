import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// A short figure in white on green.
class GreenPill extends StatelessWidget {
  const GreenPill({required this.label, required this.height, super.key});

  final String label;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: const ShapeDecoration(
      color: HomeColors.green,
      shape: StadiumBorder(),
    ),
    child: Center(
      widthFactor: 1,
      child: Text(
        label,
        style: AppTextStyles.xsMedium(context, color: Colors.white),
      ),
    ),
  );
}
