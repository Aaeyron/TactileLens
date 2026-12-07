// GUIDE: Look of the material screen: colors, sizes, spacing, fonts. Change the design here, not in the screen file.
// TAGALOG: Itsura ng material screen: kulay, laki, espasyo, font. Dito binabago ang disenyo.

import 'dart:math' as math;

import 'package:flutter/material.dart';

// All style values for this screen (Lahat ng style value)
abstract final class MaterialScreenStyles {
  // ============================================================
  // COLORS
  // ============================================================

  static const Color backgroundColor = Color(0xFFF4F7FC);
  static const Color surfaceColor = Colors.white;

  static const Color primaryColor = Color(0xFF003797);
  static const Color primaryBrightColor = primaryColor;
  static const Color primaryDarkColor = Color(0xFF00205C);

  static const Color textPrimaryColor = Color(0xFF10213D);
  static const Color textSecondaryColor = Color(0xFF42526B);
  static const Color textMutedColor = Color(0xFF728096);

  static const Color outlineColor = Color(0xFFE4EBF5);
  static const Color strongOutlineColor = Color(0xFFD2DEED);

  static const Color filterBackgroundColor = Colors.white;
  static const Color recentCardBackgroundColor = Colors.white;
  static const Color thumbnailBackgroundColor = Color(0xFFF2F6FC);

  // Loading skeleton bars.
  static const Color skeletonBaseColor = outlineColor;
  static const Color skeletonHighlightColor = backgroundColor;

  /// Placeholder folder cards and material cards shown while loading.
  static const int skeletonFolderCount = 2;
  static const int skeletonMaterialCount = 3;

  static const Color blueFolderBackgroundColor = Colors.white;
  static const Color blueFolderOutlineColor = outlineColor;

  static const Color folderColor = primaryColor;
  static const Color folderSelectedColor = primaryDarkColor;

  static const Color folderIconBackgroundColor = Color(0xFFEDF3FB);
  static const Color addFolderOutlineColor = Color(0xFFCCD7EA);
  static const Color selectedFolderBackgroundColor = Color(0xFFEDF3FB);


  static const Color dangerColor = Color(0xFFDC2626);
  static const Color dangerBackgroundColor = Color(0xFFFFF5F5);
  static const Color dangerBorderColor = Color(0xFFFECACA);

  // ============================================================
  // ICONS
  // ============================================================

  static const IconData searchIcon = Icons.search_rounded;
  static const IconData clearSearchIcon = Icons.close_rounded;
  static const IconData sortIcon = Icons.tune_rounded;

  static const IconData folderIcon = Icons.folder_rounded;
  static const IconData addFolderIcon = Icons.create_new_folder_outlined;

  static const IconData deleteFolderIcon = Icons.delete_outline_rounded;
  static const IconData folderWarningIcon = Icons.warning_amber_rounded;

  static const IconData imageIcon = Icons.image_outlined;
  static const IconData documentIcon = Icons.description_outlined;

  static const IconData moreIcon = Icons.more_vert_rounded;
  static const IconData previewIcon = Icons.visibility_outlined;
  static const IconData deleteIcon = Icons.delete_outline_rounded;

  static const IconData errorIcon = Icons.cloud_off_outlined;
  static const IconData emptySearchIcon = Icons.search_off_rounded;

  static const IconData moveToFolderIcon = Icons.folder_open_rounded;
  static const IconData unfiledIcon = Icons.folder_off_outlined;
  static const IconData selectedFolderIcon = Icons.check_circle_rounded;

  // ============================================================
  // GENERAL
  // ============================================================

  static const int maximumFolderNameLength = 80;

  static const EdgeInsets contentPadding = EdgeInsets.fromLTRB(18, 22, 18, 30);

  static const double sectionSpacing = 24;
  static const double sectionContentSpacing = 9;
  static const double bottomSpacing = 26;

  // ============================================================
  // FULL-WIDTH HEADER
  // ============================================================

  
static const LinearGradient pageHeaderGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: <Color>[
    Color(0xFF165CC4),
    Color(0xFF003797),
  ],
);


  static const EdgeInsets pageHeaderPadding = EdgeInsets.zero;

  static const double headerHorizontalPadding = 20;
  static const double headerTopPadding = 20;
  static const double headerBottomPadding = 17;

  static const BorderRadius pageHeaderRadius = BorderRadius.only(
    bottomLeft: Radius.circular(30),
    bottomRight: Radius.circular(30),
  );

  static const Border pageHeaderBorder = Border();

  
static const List<BoxShadow> pageHeaderShadow = <BoxShadow>[
  BoxShadow(
    color: Color(0x22003797),
    blurRadius: 24,
    spreadRadius: -8,
    offset: Offset(0, 10),
  ),
];


  static const Color pageHeaderBackgroundColor = primaryColor;

  static const double pageDescriptionSpacing = 7;
  static const double pageDescriptionWidth = 250;

  static const double headerDecorationRight = 2;
  static const double headerDecorationTop = 25;

  // ============================================================
  // SEARCH
  // ============================================================

  static const double searchTopSpacing = 16;
  static const double searchHeight = 48;

  static const List<BoxShadow> searchShadow = <BoxShadow>[
    BoxShadow(
      color: Color(0x180C2D5A),
      blurRadius: 18,
      spreadRadius: -4,
      offset: Offset(0, 6),
    ),
  ];
  static const double sortButtonSpacing = 0;

  static const TextStyle searchTextStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 13.5,
  );

  static const InputDecoration searchDecoration = InputDecoration(
    hintStyle: TextStyle(color: textMutedColor, fontSize: 13.5),
    prefixIcon: Icon(searchIcon, color: textMutedColor, size: 21),
    filled: true,
    fillColor: surfaceColor,
    contentPadding: EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(13)),
      borderSide: BorderSide(color: outlineColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(13)),
      borderSide: BorderSide(color: outlineColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(13)),
      borderSide: BorderSide(color: primaryColor, width: 1.5),
    ),
  );

  // ============================================================
  // FILTERS — RETAINED FOR EXISTING LOGIC
  // ============================================================

  static const double filterTopSpacing = 12;
  static const double filterHeight = 38;
  static const double filterSpacing = 10;

  static const EdgeInsets filterPadding = EdgeInsets.symmetric(horizontal: 20);

  static const BorderRadius filterRadius = BorderRadius.all(Radius.circular(8));

  // ============================================================
  // FOLDERS
  // ============================================================

  static const double folderSectionContentSpacing = 9;

  static const BorderRadius folderSectionRadius = BorderRadius.all(
    Radius.circular(14),
  );

  static const double addFolderButtonSize = 34;
  static const double addFolderButtonIconSize = 25;

  static const double emptyFolderHeight = 76;

  static const double folderCardHeight = 112;
  static const double folderCardWidth = 94;
  static const double folderSpacing = 8;

  static const double folderIconContainerSize = 42;
  static const double folderIconSize = 29;
  static const double folderIconSpacing = 8;
  static const double folderCountSpacing = 5;

  static const EdgeInsets folderPadding = EdgeInsets.symmetric(
    horizontal: 8,
    vertical: 10,
  );

  static const BorderRadius folderRadius = BorderRadius.all(
    Radius.circular(16),
  );

  static const BorderRadius folderIconContainerRadius = BorderRadius.all(
    Radius.circular(12),
  );

  static const List<BoxShadow> folderCardShadow = <BoxShadow>[
    BoxShadow(
      color: Color(0x180F2748),
      blurRadius: 16,
      spreadRadius: -3,
      offset: Offset(0, 5),
    ), 
    BoxShadow(color: Color(0x08003797), blurRadius: 5, offset: Offset(0, 1))
  ];

  static const Color warmFolderBackgroundColor = surfaceColor;
  static const Color warmFolderOutlineColor = outlineColor;
  static const Color warmFolderColor = primaryColor;

  static const Color purpleFolderBackgroundColor = surfaceColor;
  static const Color purpleFolderOutlineColor = outlineColor;
  static const Color purpleFolderColor = primaryColor;

  static const Duration folderSelectionDuration = Duration(milliseconds: 220);

  static const double folderDeleteProgressSize = 18;

  static const double addFolderOutlineWidth = 1.4;
  static const double addFolderCardIconSize = 34;
  static const double addFolderLabelSpacing = 10;
  static const double addFolderProgressSize = 27;
  static const int addFolderLabelMaxLines = 2;

  // ============================================================
  // FOLDERS STRIP HEIGHT
  // ============================================================

  static const EdgeInsets folderStripPadding = EdgeInsets.only(
    left: 2,
    right: 2,
    top: 2,
    bottom: 14,
  );

  // The strip is a horizontal list, so it needs a fixed height. It is the
  // usual card height, or more when large text needs it: every text line
  // in a folder card is capped (name 1, count 1, "Add Folder" 2) and the
  // styles fix the line height, so the content height follows the text
  // scale. Rounding allowance per text line.
  static const double folderTextLineAllowance = 1;

  // A card's border is added to its padding (selected folders use 1.5).
  static const double folderCardBorderAllowance = 2 * 1.5;

  static double folderStripHeight(TextScaler textScaler) {
    double line(TextStyle style, int lines) {
      return lines *
          (textScaler.scale(style.fontSize!) * style.height! +
              folderTextLineAllowance);
    }

    final double folderContent =
        folderPadding.vertical +
        folderCardBorderAllowance +
        folderIconContainerSize +
        folderIconSpacing +
        line(folderTitleStyle, 1) +
        folderCountSpacing +
        line(folderCountStyle, 1);

    final double addFolderContent =
        folderPadding.vertical +
        folderCardBorderAllowance +
        math.max(addFolderCardIconSize, addFolderProgressSize) +
        addFolderLabelSpacing +
        line(addFolderTextStyle, addFolderLabelMaxLines);

    // 116 at normal text, as before.
    const double usualCardHeight = folderCardHeight + 4;

    return math.max(
          usualCardHeight,
          math.max(folderContent, addFolderContent),
        ) +
        folderStripPadding.vertical;
  }

  // ============================================================
  // MATERIAL CARDS
  // ============================================================

  static const double materialCardHeight = 100;

  // Rows grow with large text instead of overflowing.
  static const BoxConstraints materialCardConstraints = BoxConstraints(
    minHeight: materialCardHeight,
  );

  static const double materialCardSpacing = 12;
  static const double materialContentSpacing = 13;

  static const double thumbnailWidth = 66;
  static const double thumbnailHeight = 73;
  static const double thumbnailIconSize = 27;

  static const BoxFit thumbnailImageFit = BoxFit.cover;
  static const FilterQuality thumbnailFilterQuality = FilterQuality.medium;

  static const Border thumbnailBorder = Border.fromBorderSide(
    BorderSide(color: Color(0xFFDCE7F5), width: 1),
  );

  static const double categorySpacing = 4;
  static const double metadataSpacing = 4;

  static const EdgeInsets materialCardPadding = EdgeInsets.fromLTRB(
    12,
    10,
    8,
    10,
  );

  static const BorderRadius materialCardRadius = BorderRadius.all(
    Radius.circular(18),
  );

  static const BorderRadius thumbnailRadius = BorderRadius.all(
    Radius.circular(11),
  );

  static const BorderRadius categoryRadius = BorderRadius.all(
    Radius.circular(10),
  );

  static const Border cardBorder = Border.fromBorderSide(
    BorderSide(color: outlineColor, width: 1),
  );

  static const List<BoxShadow> cardShadow = <BoxShadow>[
    BoxShadow(
      color: Color(0x180F2748),
      blurRadius: 24,
      spreadRadius: -5,
      offset: Offset(0, 9),
    ),
    
BoxShadow(color: Color(0x0A003797), blurRadius: 7, offset: Offset(0, 2)),

  ];

  static const List<BoxShadow> subtleCardShadow = <BoxShadow>[
    BoxShadow(
      color: Color(0x140F2748),
      blurRadius: 18,
      spreadRadius: -4,
      offset: Offset(0, 6),
    ),
    BoxShadow(color: Color(0x080F2748), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const double materialMenuButtonSize = 38;
  static const double materialMenuIconSize = 22;

  // Three-dot "more" button on a material row, as on History rows.
  static const IconData materialMoreIcon = Icons.more_vert_rounded;
  static const double materialMenuTapTarget = 48;

  static const EdgeInsets materialMenuPadding = EdgeInsets.zero;

  static const BoxConstraints materialMenuConstraints = BoxConstraints.tightFor(
    width: materialMenuButtonSize,
    height: materialMenuButtonSize,
  );

  // ============================================================
  // STATES AND DIALOGS
  // ============================================================

  static const EdgeInsets statePadding = EdgeInsets.symmetric(
    horizontal: 24,
    vertical: 42,
  );

  static const double stateIconSize = 45;

  static const BorderRadius stateRadius = BorderRadius.all(Radius.circular(14));

  static const BorderRadius dialogRadius = BorderRadius.all(
    Radius.circular(18),
  );

  static const Color dialogBarrierColor = Color(0x73000000);

  static const Duration dialogAnimationDuration = Duration(milliseconds: 280);

  static const Curve dialogEntranceCurve = Curves.easeOutBack;
  static const Curve dialogExitCurve = Curves.easeInCubic;

  static const double dialogInitialScale = 0.90;
  static const double dialogButtonIconSize = 18;

  static const InputDecoration folderNameDecoration = InputDecoration(
    prefixIcon: Icon(folderIcon, color: primaryColor),
    filled: true,
    fillColor: Color(0xFFF8FAFC),
    counterStyle: TextStyle(color: textMutedColor, fontSize: 11),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide(color: outlineColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide(color: outlineColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide(color: primaryColor, width: 1.5),
    ),
  );

  static const double folderPickerMaximumHeight = 320;
  static const double folderPickerDescriptionSpacing = 16;
  static const double folderPickerOptionSpacing = 8;
  static const double folderPickerIconSpacing = 12;

  static const EdgeInsets folderPickerOptionPadding = EdgeInsets.symmetric(
    horizontal: 14,
    vertical: 12,
  );

  static const BorderRadius folderPickerOptionRadius = BorderRadius.all(
    Radius.circular(12),
  );

  static const Color folderPickerBackgroundColor = Color(0xFFF8FAFC);
static const Color folderPickerSelectedColor = Color(0xFFEDF3FB);


  // ============================================================
  // SNACKBAR
  // ============================================================

  static const Duration snackBarDuration = Duration(seconds: 2);

  // ============================================================
  // BUTTONS
  // ============================================================

  static final ButtonStyle viewAllButtonStyle = TextButton.styleFrom(
    foregroundColor: primaryColor,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
  );

  static final ButtonStyle sectionActionButtonStyle = TextButton.styleFrom(
    foregroundColor: primaryColor,
    disabledForegroundColor: primaryColor,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
  );

  static final ButtonStyle deleteButtonStyle = FilledButton.styleFrom(
    backgroundColor: primaryColor,
    foregroundColor: surfaceColor,
  );

  static final ButtonStyle createFolderButtonStyle = FilledButton.styleFrom(
    backgroundColor: primaryColor,
    foregroundColor: surfaceColor,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
  );

  static final ButtonStyle deleteFolderButtonStyle = FilledButton.styleFrom(
    backgroundColor: dangerColor,
    foregroundColor: surfaceColor,
    disabledBackgroundColor: dangerBorderColor,
    disabledForegroundColor: surfaceColor,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
  );

  // ============================================================
  // TYPOGRAPHY
  // ============================================================

  static const TextStyle pageTitleStyle = TextStyle(
    color: surfaceColor,
    fontSize: 25,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.35,
  );

  static const TextStyle pageDescriptionStyle = TextStyle(
    color: Color(0xFFE9F2FF),
    fontSize: 13.5,
    height: 1.42,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle sectionTitleStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 16,
    height: 1.2,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.15,
  );

  static const TextStyle selectedFilterTextStyle = TextStyle(
    color: surfaceColor,
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle filterTextStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 11,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle folderTitleStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle folderCountStyle = TextStyle(
    color: textSecondaryColor,
    fontSize: 10.5,
    height: 1.2,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle addFolderTextStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 11.5,
    height: 1.2,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle materialTitleStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 13.5,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle materialCategoryStyle = TextStyle(
    color: textSecondaryColor,
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle metadataStyle = TextStyle(
    color: textMutedColor,
    fontSize: 10.5,
    fontWeight: FontWeight.w400,
  );

  static const TextStyle stateTitleStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle stateDescriptionStyle = TextStyle(
    color: textSecondaryColor,
    fontSize: 13,
    height: 1.4,
  );

  static const TextStyle dialogTitleStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle dialogDescriptionStyle = TextStyle(
    color: textSecondaryColor,
    fontSize: 14,
    height: 1.5,
  );

  static const TextStyle folderDeleteWarningStyle = TextStyle(
    color: dangerColor,
    fontSize: 12.5,
    height: 1.4,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle emptyFolderStyle = TextStyle(
    color: textMutedColor,
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );

  static const TextStyle folderPickerTitleStyle = TextStyle(
    color: textPrimaryColor,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle folderPickerDescriptionStyle = TextStyle(
    color: textMutedColor,
    fontSize: 11,
    height: 1.35,
  );
}
