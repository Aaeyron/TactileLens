// GUIDE: Look of the scan frame widget: colors, sizes, spacing, fonts. Change the design here, not in the screen file.
// TAGALOG: Itsura ng scan frame: kulay, laki, espasyo, font. Dito binabago ang disenyo.

import 'package:flutter/material.dart';

// All style values for this widget (Lahat ng style value)
/// The look shared by the camera frame and the crop frame: soft rounded
/// corners with a light glow, bubble handles, and a small gold Braille
/// cell as the TactileLens touch.
abstract final class ScanFrameStyles {
  // Colors
  static const Color cornerColor = Color(0xFFA9D2FF);
  static const Color cornerGlowColor = Color(0x669CCBFF);
  static const Color cornerGlowActiveColor = Color(0xAA9CCBFF);
  static const Color softBorderColor = Color(0x59FFFFFF);
  static const Color raisedDotColor = Color(0xFFF2B84B);
  static const Color flatDotColor = Color(0x40FFFFFF);

  // Corners
  static const double cornerLength = 44;
  static const double cornerRadius = 22;
  static const double cornerStrokeWidth = 6;
  static const double cornerGlowWidth = 14;
  static const double cornerGlowBlur = 6;
  static const double softBorderWidth = 1.2;

  // Braille cell: "t" (dots 2, 3, 4, 5), for TactileLens.
  static const List<bool> brailleCellDots = <bool>[
    false, // dot 1
    true, // dot 2
    true, // dot 3
    true, // dot 4
    true, // dot 5
    false, // dot 6
  ];
  static const double brailleDotRadius = 3.2;
  static const double brailleDotSpacing = 9;

  /// Width and height of the Braille cell.
  static const Size brailleCellSize = Size(
    brailleDotSpacing + brailleDotRadius * 2,
    brailleDotSpacing * 2 + brailleDotRadius * 2,
  );

  /// Distance of the Braille cell from the frame's edges, inside the
  /// rounded corner.
  static const double brailleCellInset = 18;

  // Opening animation: the corners settle in with a small bounce, then the
  // Braille dots light up one by one. Plays once.
  static const Duration introDuration = Duration(milliseconds: 1400);
  static const double introCornerScale = 0.08;
}
