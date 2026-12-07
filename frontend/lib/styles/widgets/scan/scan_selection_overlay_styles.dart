// GUIDE: Look of the scan selection overlay widget: colors, sizes, spacing, fonts. Change the design here, not in the screen file.
// TAGALOG: Itsura ng scan selection overlay: kulay, laki, espasyo, font. Dito binabago ang disenyo.

import 'package:flutter/material.dart';

// All style values for this widget (Lahat ng style value)
/// The crop frame. Its corners and the shared look are in ScanFrameStyles.
abstract final class ScanSelectionOverlayStyles {
  // Colors
  static const Color primaryColor = Color(0xFF003797);
  static const Color surfaceColor = Colors.white;

  /// Soft navy tint outside the crop, so the page stands out.
  static const Color outsideMaskColor = Color(0x8C020B16);
  static const Color cropBorderColor = Color(0xD9FFFFFF);
  static const Color gridColor = Color(0x4DFFFFFF);

  static const Color handleFillColor = Colors.white;
  static const Color handleBorderColor = Color(0xFF7DB8FF);
  static const Color handleCentreColor = primaryColor;
  static const Color handleShadowColor = Color(0x59000000);

  /// The Reset bubble: light, with navy text, like the status bubble.
  static const Color resetBackgroundColor = Color(0xF2FFFFFF);
  static const Color resetForegroundColor = primaryColor;

  // Default frame
  static const double defaultHorizontalInset = 23;
  static const double defaultVerticalInset = 66;

  static const double minimumSelectionWidth = 96;
  static const double minimumSelectionHeight = 96;

  // Crop border
  static const double cropBorderWidth = 1.2;

  // Handles
  static const double handleRadius = 10;
  static const double handleActiveRadius = 12;
  static const double handleCentreRadius = 3.2;
  static const double handleBorderWidth = 3;
  static const double handleTouchRadius = 30;

  // Grid
  static const double gridStrokeWidth = 0.8;
  static const int gridDivisionCount = 3;

  // Reset button
  // Left of the bottom right corner bracket (frame inset 23 + bracket
  // 44 + a small gap), so it never covers the corner the teacher drags.
  static const double resetRight = 76;
  static const double resetBottom = 84;

  static const double resetIconSize = 18;
  static const double resetIconSpacing = 6;

  /// Minimum touch target around the Reset pill.
  static const BoxConstraints resetTapTarget = BoxConstraints(
    minWidth: 48,
    minHeight: 48,
  );

  static const EdgeInsets resetButtonPadding = EdgeInsets.symmetric(
    horizontal: 13,
    vertical: 9,
  );

  static const BorderRadius resetButtonRadius = BorderRadius.all(
    Radius.circular(22),
  );

  static const TextStyle resetButtonTextStyle = TextStyle(
    color: resetForegroundColor,
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );

  static const List<BoxShadow> resetButtonShadow = <BoxShadow>[
    BoxShadow(color: Color(0x52000000), blurRadius: 12, offset: Offset(0, 5)),
  ];
}
