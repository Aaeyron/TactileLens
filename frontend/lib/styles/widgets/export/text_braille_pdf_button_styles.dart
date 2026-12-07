// GUIDE: Look of the text braille pdf button widget: colors, sizes, spacing, fonts. Change the design here, not in the screen file.
// TAGALOG: Itsura ng text braille pdf button: kulay, laki, espasyo, font. Dito binabago ang disenyo.

import 'package:flutter/material.dart';

// All style values for this widget (Lahat ng style value)
abstract final class TextBraillePdfButtonStyles {
  // ============================================================
  // TEXT
  // ============================================================

  static const String buttonLabel = 'Save as PDF';
  static const String preparingLabel = 'Preparing PDF...';
  static const String buttonTooltip =
      'Make a PDF of the text and Braille shown above';

  static const String sheetTitle = 'Text and Braille PDF';
  static const String shareLabel = 'Share PDF';
  static const String shareDescription =
      'Send it to Files, Drive, email or a chat app.';
  static const String printLabel = 'Print or save PDF';
  static const String printDescription =
      'Preview it, then print or choose "Save as PDF".';

  static const String failedMessage =
      'The PDF could not be created. Please try again.';

  // ============================================================
  // COLORS (app palette)
  // ============================================================

  static const Color primaryColor = Color(0xFF003797);
  static const Color surfaceColor = Colors.white;
  static const Color textSecondaryColor = Color(0xFF42526B);
  static const Color outlineColor = Color(0xFFDCE4EE);

  // ============================================================
  // ICONS
  // ============================================================

  static const IconData pdfIcon = Icons.picture_as_pdf_outlined;
  static const IconData shareIcon = Icons.share_outlined;
  static const IconData printIcon = Icons.print_outlined;

  // ============================================================
  // SIZES
  // ============================================================

  static const double buttonHeight = 54;
  static const double iconSize = 22;
  static const double progressSize = 20;
  static const double progressStrokeWidth = 2.4;

  static const EdgeInsets buttonPadding = EdgeInsets.symmetric(
    horizontal: 18,
    vertical: 14,
  );

  static const BorderRadius buttonRadius = BorderRadius.all(
    Radius.circular(14),
  );

  static const EdgeInsets sheetPadding = EdgeInsets.fromLTRB(8, 16, 8, 16);
  static const EdgeInsets sheetTitlePadding = EdgeInsets.fromLTRB(16, 0, 16, 8);

  // ============================================================
  // TEXT STYLES
  // ============================================================

  static const TextStyle buttonTextStyle = TextStyle(
    fontFamily: 'Poppins',
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle sheetTitleStyle = TextStyle(
    fontFamily: 'Poppins',
    fontSize: 16,
    fontWeight: FontWeight.w700,
    color: primaryColor,
  );

  // ============================================================
  // BUTTON STYLE
  // ============================================================

  static final ButtonStyle buttonStyle = OutlinedButton.styleFrom(
    minimumSize: const Size(double.infinity, buttonHeight),
    foregroundColor: primaryColor,
    backgroundColor: surfaceColor,
    disabledForegroundColor: textSecondaryColor,
    side: const BorderSide(color: primaryColor, width: 1.4),
    padding: buttonPadding,
    shape: const RoundedRectangleBorder(borderRadius: buttonRadius),
    textStyle: buttonTextStyle,
  );
}
