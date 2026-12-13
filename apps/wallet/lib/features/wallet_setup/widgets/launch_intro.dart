import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/shared/widgets/gnowt_mark.dart';

const launchIntroDuration = Duration(milliseconds: 1700);
const launchMarkSize = 92.0;

const _ribbonWidth = 62.0;

// When each part of the intro runs, as a share of its duration.
const _laneRise = Interval(0.22, 0.46, curve: Curves.easeOutCubic);
const _ribbonRise = Interval(0.26, 0.66, curve: Curves.easeInOutCubic);
const _ribbonWidening = Interval(0.46, 0.80, curve: Curves.easeInOutCubic);
const _fadeOut = Interval(0.82, 1, curve: Curves.easeOut);

/// The logo on lavender, wiped away by a painted ribbon that rises, fills
/// the screen and fades into what is below it.
class LaunchIntro extends StatelessWidget {
  const LaunchIntro({required this.animation, super.key});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween<double>(
      begin: 1,
      end: 0,
    ).animate(CurvedAnimation(parent: animation, curve: _fadeOut)),
    child: CustomPaint(
      size: Size.infinite,
      painter: _LaunchIntroPainter(animation),
    ),
  );
}

class _LaunchIntroPainter extends CustomPainter {
  _LaunchIntroPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final elapsed = animation.value;
    final widening = _ribbonWidening.transform(elapsed);
    final ribbonWidth =
        _ribbonWidth + (size.width + 2 - _ribbonWidth) * widening;
    // The head leaves the top of the screen at the end of its rise.
    final ribbonTop =
        size.height -
        (size.height + ribbonWidth) * _ribbonRise.transform(elapsed);
    final center = size.center(Offset.zero);

    canvas.drawRect(Offset.zero & size, Paint()..color = HomeColors.lavender);
    if (ribbonTop > center.dy - launchMarkSize / 2) {
      paintGnowtMark(
        canvas,
        center: center,
        radius: launchMarkSize / 2,
        ringColor: Colors.black,
        dotColor: HomeColors.green,
      );
    }

    if (elapsed < _laneRise.begin) return;
    final laneTop =
        size.height - size.height * 0.36 * _laneRise.transform(elapsed);
    if (laneTop < ribbonTop) {
      canvas.drawRRect(
        _buildLane(size, top: laneTop, width: _ribbonWidth),
        Paint()..color = Colors.black,
      );
    }
    _paintRibbon(canvas, size, top: ribbonTop, width: ribbonWidth);
  }

  void _paintRibbon(
    Canvas canvas,
    Size size, {
    required double top,
    required double width,
  }) {
    canvas
      ..save()
      ..clipRRect(_buildLane(size, top: top, width: width));
    _paintBrushwork(canvas, size);
    canvas.restore();

    final headRadius = min(width, _ribbonWidth * 1.6) / 2 - 5;
    final headCenter = Offset(size.width / 2, top + width / 2);
    final arrow = Path()
      ..moveTo(0, headRadius * 0.42)
      ..lineTo(0, -headRadius * 0.42)
      ..moveTo(-headRadius * 0.34, -headRadius * 0.08)
      ..lineTo(0, -headRadius * 0.42)
      ..lineTo(headRadius * 0.34, -headRadius * 0.08);
    canvas
      ..drawCircle(
        headCenter,
        headRadius,
        Paint()..color = HomeColors.lavender,
      )
      ..drawPath(
        arrow.shift(headCenter),
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = headRadius * 0.11,
      );
  }

  RRect _buildLane(Size size, {required double top, required double width}) =>
      RRect.fromRectAndCorners(
        Rect.fromLTRB(
          (size.width - width) / 2,
          top,
          (size.width + width) / 2,
          max(size.height, top) + 1,
        ),
        topLeft: Radius.circular(width / 2),
        topRight: Radius.circular(width / 2),
      );

  // Stays still on the screen while the ribbon uncovers it.
  void _paintBrushwork(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    canvas.drawRect(
      screen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            HomeColors.green,
            HomeColors.paleGreen,
            HomeColors.softViolet,
            HomeColors.violet,
          ],
          stops: [0, 0.32, 0.62, 1],
        ).createShader(screen),
    );
    const strokes = [
      (color: HomeColors.violet, start: 0.98, bend: 0.62, end: 0.74),
      (color: HomeColors.paleLavender, start: 0.80, bend: 0.36, end: 0.52),
      (color: HomeColors.green, start: 0.56, bend: 0.50, end: 0.16),
      (color: HomeColors.softViolet, start: 0.34, bend: 0.02, end: 0.24),
      (color: HomeColors.paleGreen, start: 0.16, bend: 0.22, end: -0.06),
    ];
    for (final (:color, :start, :bend, :end) in strokes) {
      canvas.drawPath(
        Path()
          ..moveTo(-size.width * 0.2, size.height * start)
          ..quadraticBezierTo(
            size.width * 0.5,
            size.height * bend,
            size.width * 1.2,
            size.height * end,
          ),
        Paint()
          ..color = color.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.height * 0.11
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }
  }

  @override
  bool shouldRepaint(_LaunchIntroPainter oldDelegate) =>
      animation != oldDelegate.animation;
}
