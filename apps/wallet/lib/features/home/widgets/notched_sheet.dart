import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// A sheet whose top edge dips in the middle to hold its drag handle.
class NotchedSheet extends StatelessWidget {
  const NotchedSheet({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: _NotchClip(
          clipper: const _NotchedSheetClipper(),
          child: ColoredBox(color: HomeColors.sheet, child: child),
        ),
      ),
      // Touches on the handle pass through to the sheet, which drags.
      IgnorePointer(
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            width: 34,
            height: 6,
            decoration: const ShapeDecoration(
              color: HomeColors.sheetHandle,
              shape: StadiumBorder(),
            ),
          ),
        ),
      ),
    ],
  );
}

// A clip ignores touches outside its path, but the handle sits in the notch
// the path cuts out, so touches there must still reach the sheet.
class _NotchClip extends ClipPath {
  const _NotchClip({required super.clipper, required super.child});

  @override
  RenderClipPath createRenderObject(BuildContext context) =>
      _RenderNotchClip(clipper: clipper);
}

class _RenderNotchClip extends RenderClipPath {
  _RenderNotchClip({required super.clipper});

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      size.contains(position) && child!.hitTest(result, position: position);
}

class _NotchedSheetClipper extends CustomClipper<Path> {
  const _NotchedSheetClipper();

  static const _cornerRadius = 17.0;
  static const _notchDepth = 16.0;
  static const _notchHalfWidth = 46.0;
  static const _notchFloorHalfWidth = 16.0;

  @override
  Path getClip(Size size) {
    final center = size.width / 2;
    // Both ends of each slope are level, so it meets the edge and the
    // notch floor without a corner.
    const slopeMiddle = (_notchHalfWidth + _notchFloorHalfWidth) / 2;
    return Path()
      ..moveTo(0, size.height)
      ..lineTo(0, _cornerRadius)
      ..quadraticBezierTo(0, 0, _cornerRadius, 0)
      ..lineTo(center - _notchHalfWidth, 0)
      ..cubicTo(
        center - slopeMiddle,
        0,
        center - slopeMiddle,
        _notchDepth,
        center - _notchFloorHalfWidth,
        _notchDepth,
      )
      ..lineTo(center + _notchFloorHalfWidth, _notchDepth)
      ..cubicTo(
        center + slopeMiddle,
        _notchDepth,
        center + slopeMiddle,
        0,
        center + _notchHalfWidth,
        0,
      )
      ..lineTo(size.width - _cornerRadius, 0)
      ..quadraticBezierTo(size.width, 0, size.width, _cornerRadius)
      ..lineTo(size.width, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_NotchedSheetClipper oldClipper) => false;
}
