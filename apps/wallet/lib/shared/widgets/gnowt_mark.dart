import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wallet/core/theme/home_colors.dart';

// Angles of the outer arc in assets/logo/gnowt-mark.svg.
const double _arcStartAngle = -35.0 * pi / 180;
const double _arcSweepAngle = 175.0 * pi / 180;

/// The gnowt logo, drawn from the shapes in `assets/logo/gnowt-mark.svg`.
class GnowtMark extends StatelessWidget {
  const GnowtMark({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: const _GnowtMarkPainter(),
  );
}

class _GnowtMarkPainter extends CustomPainter {
  const _GnowtMarkPainter();

  @override
  void paint(Canvas canvas, Size size) => paintGnowtMark(
    canvas,
    center: size.center(Offset.zero),
    radius: size.shortestSide / 2,
    ringColor: Colors.black,
    dotColor: HomeColors.green,
  );

  @override
  bool shouldRepaint(_GnowtMarkPainter oldDelegate) => false;
}

/// Paints the logo around [center], reaching out to [radius].
///
/// [arcCompletion] closes the outer arc into a circle at 1, and
/// [arcRotation] turns it, in radians.
void paintGnowtMark(
  Canvas canvas, {
  required Offset center,
  required double radius,
  required Color ringColor,
  required Color dotColor,
  double arcCompletion = 0,
  double arcRotation = 0,
}) {
  // In the SVG the arc's outer edge is 171 units from the center.
  final unit = radius / 171;
  final ringPaint = Paint()
    ..color = ringColor
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 42 * unit;
  canvas
    ..drawCircle(center, 76 * unit, ringPaint)
    ..drawArc(
      Rect.fromCircle(center: center, radius: 150 * unit),
      _arcStartAngle + arcRotation,
      _arcSweepAngle + (2 * pi - _arcSweepAngle) * arcCompletion,
      false,
      ringPaint,
    )
    ..drawCircle(center, 24 * unit, Paint()..color = dotColor);
}
