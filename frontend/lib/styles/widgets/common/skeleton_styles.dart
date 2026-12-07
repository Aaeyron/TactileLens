// GUIDE: Look of the skeleton widget: colors, sizes, spacing, fonts. Change the design here, not in the screen file.
// TAGALOG: Itsura ng skeleton: kulay, laki, espasyo, font. Dito binabago ang disenyo.

import 'package:flutter/material.dart';

// All style values for this widget (Lahat ng style value)
abstract final class SkeletonStyles {
  // ==========================================================
  // SHIMMER
  // ==========================================================

  /// One sweep of the highlight from left to right.
  static const Duration shimmerDuration = Duration(milliseconds: 1400);

  /// Half-width of the highlight band, as a fraction of each shape.
  static const double shimmerBandHalfWidth = 0.35;

  // ==========================================================
  // SHAPES
  // ==========================================================

  static const BorderRadius lineRadius = BorderRadius.all(Radius.circular(5));

  /// Vertical inset of a text bar inside its line, as a fraction of the
  /// font size, so the bar looks like text rather than a full block.
  static const double lineInsetFactor = 0.18;

  static const double fallbackFontSize = 14;
}
