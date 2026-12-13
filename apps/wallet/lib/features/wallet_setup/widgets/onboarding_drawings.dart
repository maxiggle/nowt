import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/shared/widgets/gnowt_mark.dart';

/// Every drawing is laid out on a board of this size and scaled to fit.
const _boardSize = Size(300, 280);
const _maximumScale = 1.5;

/// A looping drawing that shows what an onboarding page says. [loop] runs
/// from 0 to 1, over and over.
abstract class OnboardingDrawing extends CustomPainter {
  OnboardingDrawing(this.loop) : super(repaint: loop);

  final Animation<double> loop;

  void paintBoard(Canvas canvas, double elapsed);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = [
      size.width / _boardSize.width,
      size.height / _boardSize.height,
      _maximumScale,
    ].reduce(min);
    canvas
      ..save()
      ..translate(
        (size.width - _boardSize.width * scale) / 2,
        (size.height - _boardSize.height * scale) / 2,
      )
      ..scale(scale);
    paintBoard(canvas, loop.value);
    canvas.restore();
  }

  @override
  bool shouldRepaint(OnboardingDrawing oldDelegate) => loop != oldDelegate.loop;
}

/// GNOT falling into a wallet.
class WalletFillingDrawing extends OnboardingDrawing {
  WalletFillingDrawing(super.loop);

  static const List<({double x, double delay, int turns})> _coins = [
    (x: 112.0, delay: 0.0, turns: 2),
    (x: 188.0, delay: 0.34, turns: 3),
    (x: 148.0, delay: 0.67, turns: 2),
  ];

  @override
  void paintBoard(Canvas canvas, double elapsed) {
    final sway = sin(elapsed * 2 * pi);
    canvas
      ..translate(150, 190 + sway * 3)
      ..rotate(-0.07 + sway * 0.015)
      ..translate(-150, -190)
      ..drawRRect(
        RRect.fromLTRBR(52, 128, 248, 258, const Radius.circular(26)),
        Paint()..color = HomeColors.violet,
      );

    for (final (:x, :delay, :turns) in _coins) {
      final fall = (elapsed + delay) % 1;
      _paintCoin(
        canvas,
        center: Offset(x, 16 + 178 * Curves.easeIn.transform(fall)),
        radius: 21,
        turn: fall * turns * 2 * pi,
        opacity: (fall / 0.18).clamp(0, 1),
      );
    }

    // The front pocket, with the home sheet's notch, hides fallen coins.
    final pocket = Path()
      ..moveTo(44, 176)
      ..quadraticBezierTo(44, 156, 64, 156)
      ..lineTo(104, 156)
      ..cubicTo(122, 156, 120, 174, 140, 174)
      ..lineTo(160, 174)
      ..cubicTo(180, 174, 178, 156, 196, 156)
      ..lineTo(236, 156)
      ..quadraticBezierTo(256, 156, 256, 176)
      ..lineTo(256, 242)
      ..quadraticBezierTo(256, 270, 228, 270)
      ..lineTo(72, 270)
      ..quadraticBezierTo(44, 270, 44, 242)
      ..close();
    canvas.drawPath(pocket, Paint()..color = HomeColors.lavender);
    paintGnowtMark(
      canvas,
      center: const Offset(150, 224),
      radius: 28,
      ringColor: Colors.black,
      dotColor: HomeColors.green,
    );
  }
}

/// A face scan that closes the logo's arc, then approves.
class ApprovalDrawing extends OnboardingDrawing {
  ApprovalDrawing(super.loop);

  static const _center = Offset(150, 140);
  static const _scanning = Interval(0.05, 0.5, curve: Curves.easeInOut);
  static const _approving = Interval(0.5, 0.62, curve: Curves.easeOutBack);
  static const _resetting = Interval(0.9, 1, curve: Curves.easeIn);

  @override
  void paintBoard(Canvas canvas, double elapsed) {
    final scanned = _scanning.transform(elapsed);
    final reset = _resetting.transform(elapsed);
    final approval = _approving.transform(elapsed) * (1 - reset);
    final bracketColor = Color.lerp(
      HomeColors.lavender,
      HomeColors.green,
      approval.clamp(0, 1),
    )!;
    _paintBrackets(canvas, bracketColor, reach: 122 - 8 * approval);
    paintGnowtMark(
      canvas,
      center: _center,
      radius: 78,
      ringColor: HomeColors.lavender,
      dotColor: HomeColors.green,
      arcCompletion: scanned * (1 - reset),
      arcRotation: scanned * 2 * pi,
    );

    if (scanned > 0 && scanned < 1) {
      final scanLineY = _center.dy + 100 * sin((scanned * 2 - 0.5) * pi);
      canvas.drawLine(
        Offset(_center.dx - 104, scanLineY),
        Offset(_center.dx + 104, scanLineY),
        Paint()
          ..color = HomeColors.paleGreen
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3,
      );
    }
    if (approval > 0) _paintTick(canvas, approval);
  }

  void _paintBrackets(Canvas canvas, Color color, {required double reach}) {
    const cornerRadius = 30.0;
    const armLength = 24.0;
    final bracket = Path()
      ..moveTo(-reach, -reach + cornerRadius + armLength)
      ..lineTo(-reach, -reach + cornerRadius)
      ..quadraticBezierTo(-reach, -reach, -reach + cornerRadius, -reach)
      ..lineTo(-reach + cornerRadius + armLength, -reach);
    for (var quarterTurns = 0; quarterTurns < 4; quarterTurns++) {
      canvas
        ..save()
        ..translate(_center.dx, _center.dy)
        ..rotate(quarterTurns * pi / 2)
        ..drawPath(
          bracket,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 8,
        )
        ..restore();
    }
  }

  void _paintTick(Canvas canvas, double approval) => canvas
    ..save()
    ..translate(_center.dx, _center.dy)
    ..scale(approval)
    ..drawCircle(Offset.zero, 44, Paint()..color = HomeColors.green)
    ..drawPath(
      Path()
        ..moveTo(-17, 1)
        ..lineTo(-5, 14)
        ..lineTo(19, -12),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 8,
    )
    ..restore();
}

/// Payments filling a daily limit, until one is held back.
class DailyLimitDrawing extends OnboardingDrawing {
  DailyLimitDrawing(super.loop);

  static const _center = Offset(150, 146);
  static const _gaugeRadius = 104.0;
  static const double _gaugeStart = 0.75 * pi;
  static const double _gaugeSweep = 1.5 * pi;

  /// The first payments use up the limit, and the last is over it.
  static const _paymentStarts = [0.04, 0.22, 0.40, 0.60];
  static const _paymentLength = 0.18;
  static const _resetting = Interval(0.9, 1, curve: Curves.easeInOut);

  @override
  void paintBoard(Canvas canvas, double elapsed) {
    double readPaymentProgress(double start) =>
        ((elapsed - start) / _paymentLength).clamp(0, 1);

    final allowedStarts = _paymentStarts.take(_paymentStarts.length - 1);
    final usedPayments = allowedStarts.fold<double>(
      0,
      (total, start) =>
          total + Curves.easeInOut.transform(readPaymentProgress(start)),
    );
    final usedShare =
        usedPayments /
        allowedStarts.length *
        (1 - _resetting.transform(elapsed));
    final refusal = readPaymentProgress(_paymentStarts.last);
    final isRefusing = refusal > 0 && refusal < 1;
    _paintGauge(canvas, usedShare);

    for (final start in allowedStarts) {
      final progress = readPaymentProgress(start);
      if (progress == 0 || progress == 1) continue;
      _paintCoin(
        canvas,
        center: _center.translate(0, -128 * Curves.easeIn.transform(progress)),
        radius: 22,
        turn: progress * 2 * pi,
        opacity: ((1 - progress) / 0.3).clamp(0, 1),
      );
    }
    // The payment over the limit rises to the gauge and falls back.
    _paintCoin(
      canvas,
      center: _center.translate(
        isRefusing ? 4 * sin(refusal * 6 * pi) : 0,
        isRefusing ? -52 * sin(refusal * pi) : 0,
      ),
      radius: 34,
      turn: 0,
      opacity: 1,
    );
  }

  void _paintGauge(Canvas canvas, double usedShare) {
    final gauge = Rect.fromCircle(center: _center, radius: _gaugeRadius);
    final gaugePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 24;
    canvas.drawArc(
      gauge,
      _gaugeStart,
      _gaugeSweep,
      false,
      gaugePaint..color = HomeColors.charcoal,
    );
    if (usedShare > 0) {
      canvas.drawArc(
        gauge,
        _gaugeStart,
        _gaugeSweep * usedShare,
        false,
        gaugePaint..color = HomeColors.lavender,
      );
    }
    // Marks where the limit is.
    const limitAngle = _gaugeStart + _gaugeSweep;
    canvas.drawCircle(
      _center + Offset.fromDirection(limitAngle, _gaugeRadius),
      usedShare > 0.99 ? 9 : 7,
      Paint()..color = HomeColors.green,
    );
  }
}

/// A coin carrying the logo, turned around its upright axis by [turn].
void _paintCoin(
  Canvas canvas, {
  required Offset center,
  required double radius,
  required double turn,
  required double opacity,
}) {
  final visibleWidth = max(cos(turn).abs(), 0.12);
  final edgeOffset = radius * 0.16 * sin(turn);
  canvas
    ..save()
    ..translate(center.dx, center.dy);
  final face = Rect.fromCenter(
    center: Offset.zero,
    width: radius * 2 * visibleWidth,
    height: radius * 2,
  );
  canvas
    ..drawOval(
      face.shift(Offset(edgeOffset, 0)),
      Paint()..color = HomeColors.green.withValues(alpha: opacity),
    )
    ..drawOval(
      face,
      Paint()..color = HomeColors.paleGreen.withValues(alpha: opacity),
    )
    ..scale(visibleWidth, 1);
  paintGnowtMark(
    canvas,
    center: Offset.zero,
    radius: radius * 0.66,
    ringColor: Colors.black.withValues(alpha: opacity),
    dotColor: HomeColors.green.withValues(alpha: opacity),
  );
  canvas.restore();
}
