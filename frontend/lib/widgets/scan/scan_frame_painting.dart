// GUIDE: Shared drawing helpers for scan frames.
// TAGALOG: Pinagsasaluhang pang-drawing ng scan frame.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../styles/widgets/scan/scan_frame_styles.dart';

// Rounded corners of the frame (Bilog na sulok)
/// Rounded corner brackets with a soft glow around [frame], shared by the
/// camera frame and the crop frame.
///
/// [grow] scales the brackets around the frame's centre (1 is their place)
/// for the opening bounce; [active] makes the glow brighter while the
/// teacher drags the crop.
void paintFriendlyCorners(
  Canvas canvas,
  Rect frame, {
  double grow = 1,
  double opacity = 1,
  bool active = false,
}) {
  if (frame.isEmpty || opacity <= 0) {
    return;
  }

  final Rect box = Rect.fromCenter(
    center: frame.center,
    width: frame.width * grow,
    height: frame.height * grow,
  );

  final double length = ScanFrameStyles.cornerLength.clamp(
    0,
    box.shortestSide / 2,
  );
  final double radius = ScanFrameStyles.cornerRadius.clamp(0, length);

  final Path path = Path()
    // Top left
    ..moveTo(box.left, box.top + length)
    ..lineTo(box.left, box.top + radius)
    ..arcToPoint(
      Offset(box.left + radius, box.top),
      radius: Radius.circular(radius),
    )
    ..lineTo(box.left + length, box.top)
    // Top right
    ..moveTo(box.right - length, box.top)
    ..lineTo(box.right - radius, box.top)
    ..arcToPoint(
      Offset(box.right, box.top + radius),
      radius: Radius.circular(radius),
    )
    ..lineTo(box.right, box.top + length)
    // Bottom right
    ..moveTo(box.right, box.bottom - length)
    ..lineTo(box.right, box.bottom - radius)
    ..arcToPoint(
      Offset(box.right - radius, box.bottom),
      radius: Radius.circular(radius),
    )
    ..lineTo(box.right - length, box.bottom)
    // Bottom left
    ..moveTo(box.left + length, box.bottom)
    ..lineTo(box.left + radius, box.bottom)
    ..arcToPoint(
      Offset(box.left, box.bottom - radius),
      radius: Radius.circular(radius),
    )
    ..lineTo(box.left, box.bottom - length);

  final Color glow = active
      ? ScanFrameStyles.cornerGlowActiveColor
      : ScanFrameStyles.cornerGlowColor;

  final Paint glowPaint = Paint()
    ..color = glow.withValues(alpha: glow.a * opacity)
    ..strokeWidth = ScanFrameStyles.cornerGlowWidth
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke
    ..maskFilter = const MaskFilter.blur(
      BlurStyle.normal,
      ScanFrameStyles.cornerGlowBlur,
    );

  final Paint cornerPaint = Paint()
    ..color = ScanFrameStyles.cornerColor.withValues(alpha: opacity)
    ..strokeWidth = ScanFrameStyles.cornerStrokeWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  canvas.drawPath(path, glowPaint);
  canvas.drawPath(path, cornerPaint);
}

// Light border line (Manipis na gilid)
/// A thin, soft rounded border around [frame].
void paintSoftBorder(Canvas canvas, Rect frame, {double opacity = 1}) {
  final Paint paint = Paint()
    ..color = ScanFrameStyles.softBorderColor.withValues(
      alpha: ScanFrameStyles.softBorderColor.a * opacity,
    )
    ..strokeWidth = ScanFrameStyles.softBorderWidth
    ..style = PaintingStyle.stroke;

  canvas.drawRRect(
    RRect.fromRectAndRadius(
      frame,
      const Radius.circular(ScanFrameStyles.cornerRadius),
    ),
    paint,
  );
}

// Darkens outside the frame (Pinapadilim ang labas)
/// The darkened area outside [frame].
void paintOutsideMask(Canvas canvas, Size size, Rect frame, Color color) {
  final Path mask = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(
      RRect.fromRectAndRadius(
        frame,
        const Radius.circular(ScanFrameStyles.cornerRadius),
      ),
    );

  canvas.drawPath(mask, Paint()..color = color);
}

// Draws one Braille cell (Iginuguhit ang isang Braille cell)
/// The small gold Braille cell ("t", for TactileLens) with its top left at
/// [origin]. [lit] (0..1) lights the raised dots one after another.
void paintBrailleCell(Canvas canvas, Offset origin, {double lit = 1}) {
  const double r = ScanFrameStyles.brailleDotRadius;
  const double step = ScanFrameStyles.brailleDotSpacing;

  final List<bool> dots = ScanFrameStyles.brailleCellDots;
  final int raisedCount = dots.where((bool dot) => dot).length;

  int raisedIndex = 0;

  // Braille numbering: dots 1-3 down the left column, 4-6 down the right.
  for (int dot = 0; dot < 6; dot++) {
    final Offset center =
        origin + Offset(r + (dot ~/ 3) * step, r + (dot % 3) * step);

    if (!dots[dot]) {
      canvas.drawCircle(
        center,
        r * 0.75,
        Paint()..color = ScanFrameStyles.flatDotColor,
      );
      continue;
    }

    // Each raised dot fades in during its own share of [lit].
    final double start = raisedIndex / raisedCount;
    final double amount = ((lit - start) * raisedCount).clamp(0.0, 1.0);
    raisedIndex++;

    canvas.drawCircle(
      center,
      r * ui.lerpDouble(0.6, 1, amount)!,
      Paint()
        ..color = Color.lerp(
          ScanFrameStyles.flatDotColor,
          ScanFrameStyles.raisedDotColor,
          amount,
        )!,
    );
  }
}
