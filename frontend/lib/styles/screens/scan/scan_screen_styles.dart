// GUIDE: Look of the scan screen: colors, sizes, spacing, fonts. Change the design here, not in the screen file.
// TAGALOG: Itsura ng scan screen: kulay, laki, espasyo, font. Dito binabago ang disenyo.

import 'package:flutter/material.dart';

// All style values for this screen (Lahat ng style value)
abstract final class ScanScreenStyles {
  // ==========================================================
  // COLORS
  // ==========================================================

  static const Color backgroundColor = Color(0xFF020B16);
  static const Color headerColor = Color(0xFF020B16);
  static const Color controlPanelColor = Color(0xFF020B16);

  static const Color cameraBackgroundColor = Color(0xFF111820);

  static const Color primaryColor = Color(0xFF003797);
  static const Color primaryDarkColor = Color(0xFF00205C);
  static const Color primarySoftColor = Color(0xFFEDF3FB);

  static const Color surfaceColor = Colors.white;
  static const Color onPrimaryColor = Colors.white;

  static const Color primaryTextColor = Colors.white;
  static const Color secondaryTextColor = Color(0xFFD8E1ED);

  static const Color mutedTextColor = Color(0xFF9EABC0);

  static const Color controlBackgroundColor = Color(0xFF17202A);

  static const Color controlBorderColor = Color(0xFF728094);

  static const Color activeControlBorderColor = Color(0xFF165CC4);

  /// Soft navy tint outside the camera frame, so the frame stands out.
  static const Color outsideFrameOverlayColor = Color(0x47020B16);

  static const Color dialogBackgroundColor = Color(0xFFF8FBFF);

  static const Color destructiveColor = Color(0xFFE45050);

  // ==========================================================
  // HEADER
  // ==========================================================

  static const EdgeInsets headerPadding = EdgeInsets.fromLTRB(16, 14, 16, 18);

  static const double headerIconButtonSize = 48;
  static const double headerIconSize = 31;
  static const double helpIconSize = 30;
  static const double headerSideWidth = 52;

  static const double titleDescriptionSpacing = 6;

  static const TextStyle headerTitleStyle = TextStyle(
    color: primaryTextColor,
    fontSize: 24,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  );

  static const TextStyle headerDescriptionStyle = TextStyle(
    color: secondaryTextColor,
    fontSize: 14,
    height: 1.35,
    fontWeight: FontWeight.w400,
  );

  // ==========================================================
  // CAMERA PREVIEW
  // ==========================================================

  // Where the camera frame sits; its look is in ScanFrameStyles.
  static const double frameHorizontalInset = 23;
  static const double frameVerticalInset = 66;
  static const double frameCornerLength = 47;

  static const EdgeInsets cameraOverlayPadding = EdgeInsets.fromLTRB(
    12,
    4,
    12,
    4,
  );

  static const Duration orientationAnimationDuration = Duration(
    milliseconds: 450,
  );

  static const Curve orientationAnimationCurve = Curves.easeInOutCubic;

  static const double statusIconSize = 15;
  static const double statusIconDotSize = 26;
  static const double instructionIconSize = 20;

  static const EdgeInsets statusPillPadding = EdgeInsets.fromLTRB(7, 7, 18, 7);
  static const EdgeInsets instructionPillPadding = EdgeInsets.symmetric(
    horizontal: 18,
    vertical: 11,
  );
  static const double overlaySpacing = 9;

  /// The status bubble: light, with navy text.
  static const Color statusPillColor = Color(0xF2FFFFFF);

  /// The instruction bubble: soft navy, with white text.
  static const Color instructionPillColor = Color(0xD90B2552);
  static const Border instructionPillBorder = Border.fromBorderSide(
    BorderSide(color: Color(0x2EFFFFFF)),
  );
  static const Color instructionIconColor = Color(0xFFA9D2FF);

  static const BorderRadius overlayRadius = BorderRadius.all(
    Radius.circular(28),
  );

  static const TextStyle statusTextStyle = TextStyle(
    color: primaryColor,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle instructionTextStyle = TextStyle(
    color: primaryTextColor,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  static const List<BoxShadow> overlayShadow = <BoxShadow>[
    BoxShadow(color: Color(0x33000000), blurRadius: 16, offset: Offset(0, 6)),
  ];

  // ==========================================================
  // BOTTOM CONTROLS
  // ==========================================================

  static const EdgeInsets controlsPadding = EdgeInsets.fromLTRB(24, 20, 24, 22);
  static const EdgeInsets compactControlsPadding = EdgeInsets.fromLTRB(
    24,
    10,
    24,
    10,
  );

  static const double controlsHeight = 154;

  // A minimum, so large text can make the bar taller instead of
  // overflowing it.
  static const BoxConstraints controlsConstraints = BoxConstraints(
    minHeight: controlsHeight,
  );

  // Large text (1.3x or more) on a screen shorter than [shortHeight], or
  // any screen shorter than [veryShortHeight]: the header shows the title
  // only. Logical pixels of the area below the system bars.
  static const double largeTextScale = 1.3;
  static const double shortHeight = 700;
  static const double veryShortHeight = 420;
  static const int headerDescriptionMaxLines = 2;

  // Room for a side control's label, a little wider than its button.
  static const double sideControlLabelWidth = 84;

  static const double sideControlSize = 72;
  static const double sideControlIconSize = 31;

  static const double captureOuterSize = 100;
  static const double captureMiddleSize = 88;
  static const double captureInnerSize = 76;
  static const double captureIconSize = 39;

  static const double controlLabelSpacing = 9;

  static const double sideControlBorderWidth = 2;
  static const double captureOuterBorderWidth = 4;
  static const double captureInnerBorderWidth = 2;

  static const TextStyle controlLabelStyle = TextStyle(
    color: primaryTextColor,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  static const List<BoxShadow> captureShadow = <BoxShadow>[
    BoxShadow(color: Color(0x45003797), blurRadius: 20, offset: Offset(0, 7)),
  ];

  // ==========================================================
  // PROCESSING OVERLAY
  // ==========================================================

  static const Color processingOverlayColor = Color(0xB3000000);

  static const double processingIndicatorSize = 44;
  static const double processingIndicatorWidth = 4;

  static const double processingLabelSpacing = 18;

  // The shutter is dimmed while a scan runs; the overlay shows progress.
  static const double disabledCaptureOpacity = 0.5;

  static const TextStyle processingTextStyle = TextStyle(
    color: primaryTextColor,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );

  // ==========================================================
  // HELP SHEET
  // ==========================================================

  static const EdgeInsets helpSheetPadding = EdgeInsets.fromLTRB(
    24,
    16,
    24,
    28,
  );

  static const BorderRadius helpSheetRadius = BorderRadius.vertical(
    top: Radius.circular(28),
  );

  static const double helpHandleWidth = 46;
  static const double helpHandleHeight = 5;

  static const BorderRadius helpHandleRadius = BorderRadius.all(
    Radius.circular(10),
  );

  static const Color helpHandleColor = Color(0xFFD0DAE8);

  static const double helpTitleTopSpacing = 22;
  static const double helpDescriptionSpacing = 8;
  static const double helpTipTopSpacing = 20;
  static const double helpTipSpacing = 16;
  static const double helpTipIconSize = 24;
  static const double helpTipIconSpacing = 14;
  static const double helpButtonTopSpacing = 26;
  static const double helpButtonHeight = 52;

  static const TextStyle helpTitleStyle = TextStyle(
    color: Color(0xFF07143D),
    fontSize: 22,
    fontWeight: FontWeight.w800,
  );

  static const TextStyle helpDescriptionStyle = TextStyle(
    color: Color(0xFF53648F),
    fontSize: 14,
    height: 1.4,
  );

  static const TextStyle helpTipStyle = TextStyle(
    color: Color(0xFF26375E),
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w500,
  );

  static final ButtonStyle helpButtonStyle = ElevatedButton.styleFrom(
    backgroundColor: primaryColor,
    foregroundColor: onPrimaryColor,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(15)),
    ),
  );

  // ==========================================================
  // SCAN CONFIRMATION SHEET
  // ==========================================================

  static const Color confirmationSheetColor = Color(0xFFF8FBFF);

  static const Color confirmationTitleColor = Color(0xFF07143D);

  static const Color confirmationBodyColor = Color(0xFF53648F);

  static const Color confirmationIconBackgroundColor = Color(0xFFEDF3FB);

  static const Color confirmationHandleColor = Color(0xFFD1DCEB);

  static const BorderRadius confirmationSheetRadius = BorderRadius.vertical(
    top: Radius.circular(28),
  );

  static const BorderRadius confirmationIconRadius = BorderRadius.all(
    Radius.circular(20),
  );

  static const BorderRadius confirmationButtonRadius = BorderRadius.all(
    Radius.circular(15),
  );

  static const EdgeInsets confirmationSheetPadding = EdgeInsets.fromLTRB(
    24,
    14,
    24,
    28,
  );

  static const double confirmationHandleWidth = 46;
  static const double confirmationHandleHeight = 5;

  static const BorderRadius confirmationHandleRadius = BorderRadius.all(
    Radius.circular(10),
  );

  static const double confirmationIconContainerSize = 64;
  static const double confirmationIconSize = 32;

  static const IconData confirmationHeaderIcon =
      Icons.document_scanner_outlined;

  static const IconData selectedAreaIcon = Icons.crop_rounded;

  static const IconData recognitionIcon = Icons.text_fields_rounded;

  static const IconData brailleOutputIcon = Icons.translate_rounded;

  static const IconData processingTimeIcon = Icons.schedule_rounded;

  static const IconData adjustCropIcon = Icons.crop_free_rounded;

  static const IconData scanDocumentIcon = Icons.arrow_forward_rounded;

  static const double confirmationTopSpacing = 22;
  static const double confirmationTitleSpacing = 18;
  static const double confirmationDescriptionSpacing = 10;
  static const double confirmationDetailsSpacing = 24;

  static const double confirmationDetailSpacing = 16;
  static const double confirmationDetailIconSize = 22;
  static const double confirmationDetailIconSpacing = 13;

  static const double confirmationButtonsSpacing = 24;
  static const double confirmationButtonGap = 12;
  static const double confirmationButtonHeight = 52;
  static const double confirmationButtonIconSize = 20;
  static const double confirmationButtonIconSpacing = 8;

  static const TextStyle confirmationTitleStyle = TextStyle(
    color: confirmationTitleColor,
    fontSize: 23,
    height: 1.2,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.3,
  );

  static const TextStyle confirmationDescriptionStyle = TextStyle(
    color: confirmationBodyColor,
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
  );

  static const TextStyle confirmationDetailStyle = TextStyle(
    color: Color(0xFF293A61),
    fontSize: 13.5,
    height: 1.4,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle confirmationSecondaryButtonStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle confirmationPrimaryButtonStyle = TextStyle(
    color: onPrimaryColor,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  static final ButtonStyle adjustCropButtonStyle = OutlinedButton.styleFrom(
    foregroundColor: primaryColor,
    side: const BorderSide(color: primaryColor, width: 1.4),
    shape: const RoundedRectangleBorder(borderRadius: confirmationButtonRadius),
  );

  static final ButtonStyle scanDocumentButtonStyle = ElevatedButton.styleFrom(
    backgroundColor: primaryColor,
    foregroundColor: onPrimaryColor,
    elevation: 0,
    shape: const RoundedRectangleBorder(borderRadius: confirmationButtonRadius),
  );

  // ==========================================================
  // SCAN MODE (Online / On-device) AND ITS DIALOGS
  // ==========================================================

  static const IconData onlineModeIcon = Icons.cloud_outlined;
  static const IconData onDeviceModeIcon = Icons.smartphone_rounded;
  static const IconData privacyNoticeIcon = Icons.privacy_tip_outlined;
  static const IconData onlineFailedIcon = Icons.cloud_off_rounded;

  static const double scanModeSpacing = 10;
  static const double scanModeMinimumHeight = 48;

  static final ButtonStyle scanModeButtonStyle = SegmentedButton.styleFrom(
    selectedBackgroundColor: primaryColor,
    selectedForegroundColor: onPrimaryColor,
    foregroundColor: primaryColor,
    minimumSize: const Size.fromHeight(scanModeMinimumHeight),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
  );

  // Read-only mode label (the choice above is hidden by default).
  static const double scanModeLabelIconSize = 18;
  static const double scanModeLabelIconGap = 6;

  static const TextStyle scanModeLabelStyle = TextStyle(
    color: primaryColor,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle scanModeHintStyle = TextStyle(
    color: confirmationBodyColor,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle dialogTitleStyle = TextStyle(
    color: confirmationTitleColor,
    fontSize: 19,
    height: 1.25,
    fontWeight: FontWeight.w800,
  );

  static const TextStyle dialogBodyStyle = TextStyle(
    color: Color(0xFF293A61),
    fontSize: 14.5,
    height: 1.5,
    fontWeight: FontWeight.w400,
  );

  static final ButtonStyle dialogPrimaryButtonStyle = FilledButton.styleFrom(
    backgroundColor: primaryColor,
    foregroundColor: onPrimaryColor,
    minimumSize: const Size(64, 48),
  );

  static final ButtonStyle dialogSecondaryButtonStyle = TextButton.styleFrom(
    foregroundColor: primaryColor,
    minimumSize: const Size(64, 48),
  );

  // ==========================================================
  // SNACKBAR
  // ==========================================================

  static const Duration snackBarDuration = Duration(seconds: 3);

  /// The Cancel message is longer and must be readable (and heard).
  static const Duration cancelledSnackBarDuration = Duration(seconds: 10);

  static const EdgeInsets snackBarMargin = EdgeInsets.all(16);

  static const BorderRadius snackBarRadius = BorderRadius.all(
    Radius.circular(14),
  );

  static const TextStyle snackBarTextStyle = TextStyle(
    color: primaryTextColor,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  // On-device model problem banner (dark amber, white text: 10.1:1).
  static const Color modelProblemBackgroundColor = Color(0xFF5C3B00);
  static const Color modelProblemTextColor = Colors.white;
  static const IconData modelProblemIcon = Icons.error_outline_rounded;
  static const EdgeInsets modelProblemPadding = EdgeInsets.fromLTRB(
    16,
    10,
    16,
    10,
  );
  static const double modelProblemIconSpacing = 10;

  static const TextStyle modelProblemTitleStyle = TextStyle(
    color: modelProblemTextColor,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle modelProblemTextStyle = TextStyle(
    color: modelProblemTextColor,
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );
}
