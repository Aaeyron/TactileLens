// GUIDE: Animated frame drawn over the camera.
// TAGALOG: Gumagalaw na frame sa ibabaw ng camera.

import 'package:flutter/material.dart';

import '../../styles/screens/scan/scan_screen_styles.dart';
import '../../styles/widgets/scan/scan_frame_styles.dart';
import 'scan_frame_painting.dart';

/// The frame over the live camera: soft rounded corners with a light
/// glow, and a small gold Braille cell outside two corners.
///
/// When the camera opens, the corners settle in with a small bounce and
/// the Braille dots light up one by one. It plays once, and not at all
/// when the system asks for fewer animations. Decorative: hidden from
/// screen readers and never tappable.
class ScanCameraFrame extends StatefulWidget {
  const ScanCameraFrame({super.key});

  @override
  State<ScanCameraFrame> createState() => _ScanCameraFrameState();
}

class _ScanCameraFrameState extends State<ScanCameraFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: ScanFrameStyles.introDuration,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_started) {
      return;
    }

    _started = true;

    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: ScanCameraFramePainter(progress: _intro),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

// Paints the frame corners (Pinipinta ang mga sulok)
/// Paints the camera frame at [progress] of the opening animation (1 is
/// the resting frame).
@visibleForTesting
class ScanCameraFramePainter extends CustomPainter {
  ScanCameraFramePainter({required this.progress}) : super(repaint: progress);

  final Animation<double> progress;

  // The corners bounce in during the first 60 %, the dots light up after.
  static const Interval _cornerInterval = Interval(
    0,
    0.6,
    curve: Curves.elasticOut,
  );
  static const Interval _fadeInterval = Interval(
    0,
    0.25,
    curve: Curves.easeOut,
  );
  static const Interval _dotsInterval = Interval(
    0.45,
    1,
    curve: Curves.easeInOut,
  );

  // Size and place of the frame (Laki at puwesto ng frame)
  /// The frame for a preview of [size]; the same place as before the
  /// redesign, so the crop the teacher sees does not move.
  static Rect frameFor(Size size) {
    final double maximumVerticalInset =
        (size.height - ScanScreenStyles.frameCornerLength * 2) / 2;

    final double verticalInset = ScanScreenStyles.frameVerticalInset.clamp(
      0.0,
      maximumVerticalInset < 0 ? 0.0 : maximumVerticalInset,
    );

    return Rect.fromLTRB(
      ScanScreenStyles.frameHorizontalInset,
      verticalInset,
      size.width - ScanScreenStyles.frameHorizontalInset,
      size.height - verticalInset,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final Rect frame = frameFor(size);

    if (frame.isEmpty) {
      return;
    }

    final double t = progress.value;
    final double corners = _cornerInterval.transform(t);
    final double fade = _fadeInterval.transform(t);

    paintOutsideMask(
      canvas,
      size,
      frame,
      ScanScreenStyles.outsideFrameOverlayColor,
    );
    paintSoftBorder(canvas, frame, opacity: fade);
    paintFriendlyCorners(
      canvas,
      frame,
      grow: 1 + ScanFrameStyles.introCornerScale * (1 - corners),
      opacity: fade,
    );

    // The Braille cells sit inside the top right and bottom left corners,
    // clear of the message pills above and below the frame. Only where the
    // frame has room for them.
    const Size cell = ScanFrameStyles.brailleCellSize;
    const double inset = ScanFrameStyles.brailleCellInset;

    if (frame.width >= (cell.width + inset) * 4 &&
        frame.height >= (cell.height + inset) * 4) {
      final double lit = _dotsInterval.transform(t);

      paintBrailleCell(
        canvas,
        Offset(frame.right - inset - cell.width, frame.top + inset),
        lit: lit,
      );
      paintBrailleCell(
        canvas,
        Offset(frame.left + inset, frame.bottom - inset - cell.height),
        lit: lit,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ScanCameraFramePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
