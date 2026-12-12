import 'dart:math';

import 'package:flutter/material.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/home/widgets/green_pill.dart';
import 'package:wallet/features/transfers/models/sent_transfer_summary.dart';

/// What this phone sent lately, as a curve and a total.
class SentTransferChartCard extends StatelessWidget {
  const SentTransferChartCard({required this.summary, super.key});

  final SentTransferSummary summary;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    padding: const EdgeInsets.fromLTRB(10, 11, 11, 10),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Last $summarizedDayCount Days',
                  style: AppTextStyles.xsRegular(
                    context,
                    color: HomeColors.mutedText,
                  ),
                ),
              ),
              const Icon(Icons.arrow_circle_up, color: Colors.black, size: 23),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: SizedBox(
            width: double.infinity,
            child: CustomPaint(
              painter: _SentAmountsPainter(summary.amountsInUgnot),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Row(
            spacing: 6,
            children: [
              Expanded(
                flex: 3,
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${formatUgnotAsGnot(summary.totalInUgnot)} GNOT',
                    style: AppTextStyles.lgMedium(context),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: FittedBox(
                  alignment: Alignment.centerRight,
                  fit: BoxFit.scaleDown,
                  child: GreenPill(
                    height: 23,
                    label: summary.transferCount == 1
                        ? '1 send'
                        : '${summary.transferCount} sends',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SentAmountsPainter extends CustomPainter {
  const _SentAmountsPainter(this.amountsInUgnot);

  final List<int> amountsInUgnot;

  @override
  void paint(Canvas canvas, Size size) {
    final largestAmountInUgnot = max(1, amountsInUgnot.reduce(max));
    final pointSpacing = size.width / (amountsInUgnot.length - 1);
    final points = [
      for (final (index, amountInUgnot) in amountsInUgnot.indexed)
        Offset(
          index * pointSpacing,
          size.height * (1 - amountInUgnot / largestAmountInUgnot),
        ),
    ];
    final curve = Path()..moveTo(points.first.dx, points.first.dy);
    for (var index = 1; index < points.length; index++) {
      final start = points[index - 1];
      final end = points[index];
      // Level at every point, so the curve never dips below zero.
      final middle = (start.dx + end.dx) / 2;
      curve.cubicTo(middle, start.dy, middle, end.dy, end.dx, end.dy);
    }
    final filledArea = Path.from(curve)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas
      ..drawPath(
        filledArea,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              HomeColors.green.withValues(alpha: 0.3),
              HomeColors.green.withValues(alpha: 0),
            ],
          ).createShader(Offset.zero & size),
      )
      ..drawPath(
        curve,
        Paint()
          ..color = HomeColors.green
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
  }

  @override
  bool shouldRepaint(_SentAmountsPainter oldPainter) =>
      oldPainter.amountsInUgnot != amountsInUgnot;
}
