import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// A transaction laid out as a paper receipt: its amount, then groups of
/// lines with a dashed rule above each.
class TransactionReceipt extends StatelessWidget {
  const TransactionReceipt({
    required this.heading,
    required this.amount,
    required this.lineGroups,
    super.key,
  });

  final String heading;
  final String amount;
  final List<List<ReceiptLine>> lineGroups;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _TornEdgeClipper(),
    child: ColoredBox(
      color: HomeColors.card,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              heading,
              textAlign: TextAlign.center,
              style: AppTextStyles.baseMedium(
                context,
                color: HomeColors.mutedText,
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(amount, style: AppTextStyles.headline(context)),
            ),
            for (final lines in lineGroups) ...[
              const SizedBox(height: 16),
              const CustomPaint(
                size: Size.fromHeight(1),
                painter: _DashedRulePainter(),
              ),
              const SizedBox(height: 6),
              ...lines,
            ],
          ],
        ),
      ),
    ),
  );
}

/// A label with its value on the right.
class ReceiptLine extends StatelessWidget {
  const ReceiptLine({
    required this.label,
    required this.value,
    this.isTotal = false,
    super.key,
  });

  final String label;
  final String value;
  final bool isTotal;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: isTotal
                ? AppTextStyles.baseSemiBold(context)
                : AppTextStyles.baseRegular(
                    context,
                    color: HomeColors.mutedText,
                  ),
          ),
        ),
        Expanded(
          flex: 3,
          child: SelectableText(
            value,
            textAlign: TextAlign.end,
            style: isTotal
                ? AppTextStyles.baseSemiBold(context)
                : AppTextStyles.baseMedium(context),
          ),
        ),
      ],
    ),
  );
}

class _DashedRulePainter extends CustomPainter {
  const _DashedRulePainter();

  static const _dashWidth = 5.0;
  static const _dashGap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = HomeColors.mutedText.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var dashStart = 0.0; dashStart < size.width;) {
      canvas.drawLine(
        Offset(dashStart, 0),
        Offset(dashStart + _dashWidth, 0),
        paint,
      );
      dashStart += _dashWidth + _dashGap;
    }
  }

  @override
  bool shouldRepaint(_DashedRulePainter oldDelegate) => false;
}

/// Rounds the top corners and cuts the bottom edge into teeth.
class _TornEdgeClipper extends CustomClipper<Path> {
  const _TornEdgeClipper();

  static const _cornerRadius = Radius.circular(12);
  static const _toothHeight = 7.0;
  static const _targetToothWidth = 14.0;

  @override
  Path getClip(Size size) {
    final toothCount = (size.width / _targetToothWidth).round();
    final toothWidth = size.width / toothCount;
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, _cornerRadius.y)
      ..arcToPoint(Offset(_cornerRadius.x, 0), radius: _cornerRadius)
      ..lineTo(size.width - _cornerRadius.x, 0)
      ..arcToPoint(Offset(size.width, _cornerRadius.y), radius: _cornerRadius)
      ..lineTo(size.width, size.height);
    for (var tooth = toothCount - 1; tooth >= 0; tooth--) {
      path
        ..lineTo((tooth + 0.5) * toothWidth, size.height - _toothHeight)
        ..lineTo(tooth * toothWidth, size.height);
    }
    return path..close();
  }

  @override
  bool shouldReclip(_TornEdgeClipper oldClipper) => false;
}
