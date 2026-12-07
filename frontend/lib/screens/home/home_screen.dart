// GUIDE: Home tab: greeting, quick scan button, shortcuts, and recent materials.
// TAGALOG: Home tab: pagbati, mabilis na scan, shortcut, at bagong materials.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/materials/material_model.dart';
import '../../services/materials/material_service.dart';
import '../../styles/screens/home/home_screen_styles.dart';
import '../../utils/session_manager.dart';
import '../../widgets/common/skeleton.dart';
import '../../widgets/materials/material_file_image.dart';
import '../main/tab_data_cache.dart';
import '../../widgets/common/header_braille_dots.dart';

abstract final class _HomeText {
  static const String greetingPrefix = 'Hi';
  static const String defaultUserName = 'Learner';
  static const String defaultRole = 'Student';
  static const String educatorRole = 'educator';

  static const String greetingDescription =
      'Make every lesson more accessible.';

  static const String educatorGreetingDescription =
      'Make every lesson more accessible.';

  static const String quickScanTitle = 'Quick Scan';
  static const String quickScanDescription =
      'Capture a document and generate accessible text and Braille output.';
  static const String startScanningLabel = 'Start Scanning';

  static const String materialsActionTitle = 'Materials';
  static const String materialsActionDescription =
      'View and organize saved learning materials.';

  static const String historyActionTitle = 'History';
  static const String historyActionDescription =
      'Review previous scans and translations.';

  static const String recentActivityTitle = 'Recent Activity';
  static const String viewAllLabel = 'View all';

  static const String mathNemethLabel = 'Math (Nemeth)';
  static const String textUebLabel = 'Text (UEB)';

  static const String loadingTitle = 'Loading activity';
  static const String loadingDescription =
      'Your recent materials are being prepared.';

  static const String errorTitle = 'Activity unavailable';
  static const String loadFailureMessage =
      'Unable to load your recent activity.';

  static const String retryLabel = 'Try Again';

  static const String emptyTitle = 'No recent activity';
  static const String emptyDescription =
      'Scan your first learning material to see it here.';

  static const String scanNowLabel = 'Scan Now';

  static const String justNowLabel = 'Now';
  static const String minuteSuffix = 'm ago';
  static const String hourSuffix = 'h ago';
  static const String daySuffix = 'd ago';

  static const String pdfFileType = 'pdf';
  static const String imageFileType = 'image';
  static const String jpgFileType = 'jpg';
  static const String jpegFileType = 'jpeg';
  static const String pngFileType = 'png';
}

// Home widget (Widget ng Home)
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.cache,
    required this.onScanPressed,
    required this.onMaterialsPressed,
    required this.onHistoryPressed,
  });

  /// Shown at once on return visits while fresh data loads.
  final TabDataCache cache;

  final VoidCallback onScanPressed;
  final VoidCallback onMaterialsPressed;
  final VoidCallback onHistoryPressed;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final MaterialService _materialService = MaterialService();

  List<MaterialModel> _materials = <MaterialModel>[];

  String _displayName = _HomeText.defaultUserName;
  String _role = _HomeText.defaultRole;

  bool _isLoading = true;
  bool _isGuestSession = false;
  String? _errorMessage;

  // Loads data on open (uses cache first) (Nilo-load ang data, cache muna)
  @override
  void initState() {
    super.initState();

    final HomeTabData? cached = widget.cache.home;

    if (cached == null) {
      _loadHomeData();
      return;
    }

    // Return visit: show the last data now and refresh it quietly.
    _displayName = cached.displayName;
    _role = cached.role;
    _isGuestSession = cached.isGuest;
    _materials = cached.materials;
    _isLoading = false;

    _loadHomeData(showLoading: false);
  }

  @override
  void dispose() {
    _materialService.dispose();
    super.dispose();
  }

  // Saves data for faster reopening (Itinatago para mabilis buksan ulit)
  void _storeInCache() {
    widget.cache.home = (
      displayName: _displayName,
      role: _role,
      isGuest: _isGuestSession,
      materials: _materials,
    );
  }

  // Loads user name and recent materials (Kinukuha ang pangalan at bagong materials)
  /// With [showLoading] false (a background refresh of cached data), the
  /// current content stays visible and a failed refresh keeps it.
  Future<void> _loadHomeData({bool showLoading = true}) async {
    if (mounted && showLoading) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final bool isGuest = await SessionManager.isGuest();

      final String? storedName = isGuest
          ? await SessionManager.getGuestNickname()
          : await SessionManager.getFirstName();

      final String? storedRole = await SessionManager.getRole();

      final List<MaterialModel> materials = await _materialService
          .getMaterials();

      if (!mounted) {
        return;
      }

      setState(() {
        _displayName = _normalizeValue(storedName, _HomeText.defaultUserName);

        _role = _normalizeValue(storedRole, _HomeText.defaultRole);

        _isGuestSession = isGuest;
        _materials = materials;
        _isLoading = false;
        _errorMessage = null;
      });

      _storeInCache();
    } on MaterialServiceException catch (error) {
      if (!mounted || !showLoading) {
        return;
      }

      setState(() {
        _isLoading = false;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted || !showLoading) {
        return;
      }

      setState(() {
        _isLoading = false;
        _errorMessage = _HomeText.loadFailureMessage;
      });
    }
  }

  String _normalizeValue(String? value, String fallback) {
    final String normalizedValue = value?.trim() ?? '';

    return normalizedValue.isEmpty ? fallback : normalizedValue;
  }

  // Newest materials first (Pinakabago muna)
  List<MaterialModel> get _recentMaterials {
    final List<MaterialModel> materials = List<MaterialModel>.from(_materials);

    materials.sort((MaterialModel first, MaterialModel second) {
      return second.uploadDate.compareTo(first.uploadDate);
    });

    return materials
        .take(HomeStyles.maximumRecentMaterials)
        .toList(growable: false);
  }

  // Time like "2h ago" (Oras tulad ng "2h ago")
  String _formatRelativeTime(DateTime value) {
    final DateTime date = value.toLocal();
    final DateTime now = DateTime.now();
    final Duration difference = now.difference(date);

    if (difference.isNegative || difference.inMinutes < 1) {
      return _HomeText.justNowLabel;
    }

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}${_HomeText.minuteSuffix}';
    }

    if (difference.inHours < 24) {
      return '${difference.inHours}${_HomeText.hourSuffix}';
    }

    if (difference.inDays < 7) {
      return '${difference.inDays}${_HomeText.daySuffix}';
    }

    return MaterialLocalizations.of(context).formatMediumDate(date);
  }

  // Helpers below pick label, icon and preview (Pumipili ng label, icon, preview)
  String _getMaterialCategory(MaterialModel material) {
    final String content = material.recognizedContent.toLowerCase();

    final bool containsMath =
        content.contains(r'\frac') ||
        content.contains(r'\sqrt') ||
        content.contains('=') ||
        content.contains('^');

    return containsMath ? _HomeText.mathNemethLabel : _HomeText.textUebLabel;
  }

  IconData _getMaterialIcon(MaterialModel material) {
    final String type = material.fileType.toLowerCase();

    if (type.contains(_HomeText.pdfFileType)) {
      return HomeStyles.pdfIcon;
    }

    if (_isImageMaterial(material)) {
      return HomeStyles.imageIcon;
    }

    return HomeStyles.documentIcon;
  }

  bool _isImageMaterial(MaterialModel material) {
    final String type = material.fileType.toLowerCase();

    return type.contains(_HomeText.imageFileType) ||
        type.contains(_HomeText.jpgFileType) ||
        type.contains(_HomeText.jpegFileType) ||
        type.contains(_HomeText.pngFileType);
  }

  bool _hasImagePreview(MaterialModel material) {
    if (!_isImageMaterial(material)) {
      return false;
    }

    if (!_isGuestSession) {
      return material.id != null;
    }

    return material.filePath.trim().isNotEmpty;
  }

  // Greeting text under the name (Text ng pagbati)
  String _greetingDescription() {
    if (_role.toLowerCase() == _HomeText.educatorRole) {
      return _HomeText.educatorGreetingDescription;
    }

    return _HomeText.greetingDescription;
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: HomeStyles.backgroundColor,
        body: RefreshIndicator(
          color: HomeStyles.primaryColor,
          backgroundColor: HomeStyles.surfaceColor,
          onRefresh: _loadHomeData,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverToBoxAdapter(child: _buildHeaderSection(context)),
              SliverPadding(
                padding: HomeStyles.contentPadding,
                sliver: SliverList(
                  delegate: SliverChildListDelegate.fixed(<Widget>[
                    _buildSecondaryActions(),
                    const SizedBox(height: HomeStyles.sectionSpacing),
                    _buildRecentHeader(),
                    const SizedBox(height: HomeStyles.recentHeaderSpacing),
                    _buildRecentActivity(),
                    const SizedBox(height: HomeStyles.bottomSpacing),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // UI parts below: each _build... draws one part of the screen (Bawat _build... ay gumuguhit ng isang bahagi)
  Widget _buildHeaderSection(BuildContext context) {
    final double statusBarHeight = MediaQuery.viewPaddingOf(context).top;

    // With large text the greeting and the card do not fit the designed
    // heights, so they are stacked instead of overlapping.
    final bool largeText =
        MediaQuery.textScalerOf(context).scale(10) >
        HomeStyles.stackedHeaderTextScale * 10;

    if (largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildGreetingHeader(statusBarHeight, fixedHeight: false),
          const SizedBox(height: HomeStyles.stackedCardSpacing),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: HomeStyles.headerHorizontalPadding,
            ),
            child: _buildQuickScanCard(),
          ),
        ],
      );
    }

    return SizedBox(
      height: statusBarHeight + HomeStyles.headerSectionHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          _buildGreetingHeader(statusBarHeight, fixedHeight: true),
          Positioned(
            left: HomeStyles.headerHorizontalPadding,
            right: HomeStyles.headerHorizontalPadding,
            top: statusBarHeight + HomeStyles.quickScanCardTop,
            child: _buildQuickScanCard(),
          ),
        ],
      ),
    );
  }

  /// The blue greeting header. With [fixedHeight] it has the designed
  /// height and the Quick Scan card overlaps its bottom; without, it grows
  /// with its text (large text sizes).
  Widget _buildGreetingHeader(
    double statusBarHeight, {
    required bool fixedHeight,
  }) {
    return Container(
      width: double.infinity,
      height: fixedHeight
          ? statusBarHeight + HomeStyles.blueHeaderHeight
          : null,
      padding: EdgeInsets.fromLTRB(
        HomeStyles.headerHorizontalPadding,
        statusBarHeight + HomeStyles.headerTopPadding,
        HomeStyles.headerHorizontalPadding,
        fixedHeight
            ? HomeStyles.headerBottomPadding
            : HomeStyles.stackedHeaderBottomPadding,
      ),
      decoration: const BoxDecoration(
        gradient: HomeStyles.greetingGradient,
        borderRadius: HomeStyles.blueHeaderRadius,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(0x22003797),
            blurRadius: 24,
            spreadRadius: -8,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: <Widget>[
          const Positioned(
            right: HomeStyles.headerBrailleRight,
            bottom: HomeStyles.headerBrailleBottom,
            child: HeaderBrailleDots(),
          ),
          Column(
            mainAxisSize: fixedHeight ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Keeps the header's spacing. There is no
              // notifications feature, so no bell button.
              const SizedBox(height: HomeStyles.notificationButtonSize),
              if (fixedHeight) const Spacer(),
              if (_isLoading)
                const _GreetingSkeleton()
              else ...<Widget>[
                Text(
                  '${_HomeText.greetingPrefix}, $_displayName!',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HomeStyles.greetingStyle,
                ),
                const SizedBox(height: HomeStyles.greetingSubtitleSpacing),
                Text(
                  _greetingDescription(),
                  style: HomeStyles.greetingDescriptionStyle,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickScanCard() {
    return Container(
      width: double.infinity,
      padding: HomeStyles.quickScanCardPadding,
      decoration: const BoxDecoration(
        color: HomeStyles.surfaceColor,
        borderRadius: HomeStyles.quickScanCardRadius,
        border: HomeStyles.cardBorder,
        boxShadow: HomeStyles.cardShadow,
      ),
      child: Column(
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      _HomeText.quickScanTitle,
                      style: HomeStyles.quickScanTitleStyle,
                    ),
                    const SizedBox(
                      height: HomeStyles.quickScanDescriptionSpacing,
                    ),
                    const Text(
                      _HomeText.quickScanDescription,
                      style: HomeStyles.quickScanDescriptionStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: HomeStyles.quickScanIconSpacing),
              Container(
                width: HomeStyles.quickScanIconContainerSize,
                height: HomeStyles.quickScanIconContainerSize,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: HomeStyles.quickScanIconBackgroundColor,
                  borderRadius: HomeStyles.quickScanIconRadius,
                  border: Border.fromBorderSide(
                    BorderSide(color: Color(0xFFD7E8FF), width: 1),
                  ),
                ),
                child: const Icon(
                  HomeStyles.scanIcon,
                  color: HomeStyles.primaryColor,
                  size: HomeStyles.quickScanIconSize,
                ),
              ),
            ],
          ),
          const SizedBox(height: HomeStyles.quickScanButtonSpacing),
          SizedBox(
            width: double.infinity,
            height: HomeStyles.quickScanButtonHeight,
            child: FilledButton.icon(
              onPressed: widget.onScanPressed,
              style: HomeStyles.quickScanButtonStyle,
              icon: const Icon(
                HomeStyles.cameraIcon,
                size: HomeStyles.quickScanButtonIconSize,
              ),
              label: const Text(_HomeText.startScanningLabel),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecondaryActions() {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: _CompactActionCard(
              icon: HomeStyles.materialsIcon,
              title: _HomeText.materialsActionTitle,
              description: _HomeText.materialsActionDescription,
              onPressed: widget.onMaterialsPressed,
            ),
          ),
          const SizedBox(width: HomeStyles.secondaryActionSpacing),
          Expanded(
            child: _CompactActionCard(
              icon: HomeStyles.historyIcon,
              title: _HomeText.historyActionTitle,
              description: _HomeText.historyActionDescription,
              onPressed: widget.onHistoryPressed,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentHeader() {
    return Row(
      children: <Widget>[
        const Expanded(
          child: Text(
            _HomeText.recentActivityTitle,
            style: HomeStyles.sectionTitleStyle,
          ),
        ),
        TextButton(
          onPressed: widget.onHistoryPressed,
          style: HomeStyles.viewAllButtonStyle,
          child: const Text(_HomeText.viewAllLabel),
        ),
      ],
    );
  }

  Widget _buildRecentActivity() {
    if (_isLoading) {
      return const _RecentActivitySkeleton();
    }

    if (_errorMessage != null) {
      return _StateCard(
        icon: HomeStyles.errorIcon,
        title: _HomeText.errorTitle,
        description: _errorMessage!,
        actionLabel: _HomeText.retryLabel,
        onActionPressed: _loadHomeData,
      );
    }

    final List<MaterialModel> materials = _recentMaterials;

    if (materials.isEmpty) {
      return _StateCard(
        icon: HomeStyles.emptyIcon,
        title: _HomeText.emptyTitle,
        description: _HomeText.emptyDescription,
        actionLabel: _HomeText.scanNowLabel,
        onActionPressed: widget.onScanPressed,
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: HomeStyles.surfaceColor,
        borderRadius: HomeStyles.recentListRadius,
        border: HomeStyles.cardBorder,
        boxShadow: HomeStyles.subtleCardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: List<Widget>.generate(materials.length, (int index) {
          final MaterialModel material = materials[index];

          return Column(
            children: <Widget>[
              _RecentActivityCard(
                material: material,
                icon: _getMaterialIcon(material),
                category: _getMaterialCategory(material),
                relativeTime: _formatRelativeTime(material.uploadDate),
                showImagePreview: _hasImagePreview(material),
                materialId: material.id,
                isServerFile: !_isGuestSession,
                onPressed: widget.onMaterialsPressed,
              ),
              if (index < materials.length - 1)
                const Divider(
                  height: HomeStyles.recentDividerHeight,
                  thickness: HomeStyles.recentDividerThickness,
                  indent: HomeStyles.recentDividerIndent,
                  color: HomeStyles.dividerColor,
                ),
            ],
          );
        }, growable: false),
      ),
    );
  }
}

// Small widgets below: cards, thumbnails, loading skeletons (Maliliit na widget: card, thumbnail, loading)
class _CompactActionCard extends StatelessWidget {
  const _CompactActionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: HomeStyles.surfaceColor,
        borderRadius: HomeStyles.secondaryActionRadius,
        border: HomeStyles.cardBorder,
        boxShadow: HomeStyles.subtleCardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: HomeStyles.secondaryActionRadius,
        child: InkWell(
          onTap: onPressed,
          borderRadius: HomeStyles.secondaryActionRadius,
          child: Padding(
            padding: HomeStyles.secondaryActionPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: HomeStyles.secondaryActionIconContainerSize,
                      height: HomeStyles.secondaryActionIconContainerSize,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: HomeStyles.secondaryActionIconBackgroundColor,
                        borderRadius: HomeStyles.secondaryActionIconRadius,
                      ),
                      child: Icon(
                        icon,
                        size: HomeStyles.secondaryActionIconSize,
                        color: HomeStyles.primaryColor,
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      HomeStyles.forwardIcon,
                      size: HomeStyles.secondaryActionArrowSize,
                      color: HomeStyles.mutedColor,
                    ),
                  ],
                ),
                const SizedBox(height: HomeStyles.secondaryActionTitleSpacing),
                Text(title, style: HomeStyles.secondaryActionTitleStyle),
                const SizedBox(
                  height: HomeStyles.secondaryActionDescriptionSpacing,
                ),
                Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: HomeStyles.secondaryActionDescriptionStyle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentActivityCard extends StatelessWidget {
  const _RecentActivityCard({
    required this.material,
    required this.icon,
    required this.category,
    required this.relativeTime,
    required this.showImagePreview,
    required this.materialId,
    required this.isServerFile,
    required this.onPressed,
  });

  final MaterialModel material;
  final IconData icon;
  final String category;
  final String relativeTime;
  final bool showImagePreview;
  final int? materialId;
  final bool isServerFile;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final String title = material.title.trim().isEmpty
        ? material.fileName
        : material.title.trim();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: HomeStyles.recentCardPadding,
          child: Row(
            children: <Widget>[
              _MaterialThumbnail(
                material: material,
                fallbackIcon: icon,
                showImagePreview: showImagePreview,
                materialId: materialId,
                isServerFile: isServerFile,
              ),
              const SizedBox(width: HomeStyles.recentContentSpacing),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HomeStyles.recentTitleStyle,
                    ),
                    const SizedBox(height: HomeStyles.recentMetadataSpacing),
                    Text(
                      category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HomeStyles.recentMetadataStyle,
                    ),
                    const SizedBox(height: HomeStyles.recentDateSpacing),
                    Text(relativeTime, style: HomeStyles.relativeTimeStyle),
                  ],
                ),
              ),
              const SizedBox(width: HomeStyles.recentTrailingSpacing),
              const Icon(
                HomeStyles.forwardIcon,
                color: HomeStyles.recentArrowColor,
                size: HomeStyles.recentArrowSize,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MaterialThumbnail extends StatelessWidget {
  const _MaterialThumbnail({
    required this.material,
    required this.fallbackIcon,
    required this.showImagePreview,
    required this.materialId,
    required this.isServerFile,
  });

  final MaterialModel material;
  final IconData fallbackIcon;
  final bool showImagePreview;
  final int? materialId;
  final bool isServerFile;

  @override
  Widget build(BuildContext context) {
    final Widget preview;

    // Decode near thumbnail size instead of full resolution. Twice the
    // long side keeps cover-cropped images sharp for wide photos too.
    final int cacheWidth =
        (HomeStyles.thumbnailHeight *
                MediaQuery.devicePixelRatioOf(context) *
                2)
            .round();

    if (!showImagePreview) {
      preview = _ThumbnailFallback(icon: fallbackIcon);
    } else if (isServerFile && materialId != null) {
      preview = MaterialFileImage(
        materialId: materialId!,
        cacheWidth: cacheWidth,
        fit: BoxFit.cover,
        errorBuilder:
            (BuildContext context, Object error, StackTrace? stackTrace) {
              return _ThumbnailFallback(icon: fallbackIcon);
            },
      );
    } else {
      preview = Image.file(
        File(material.filePath),
        cacheWidth: cacheWidth,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        errorBuilder:
            (BuildContext context, Object error, StackTrace? stackTrace) {
              return _ThumbnailFallback(icon: fallbackIcon);
            },
      );
    }

    return Container(
      width: HomeStyles.thumbnailWidth,
      height: HomeStyles.thumbnailHeight,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: HomeStyles.thumbnailBackgroundColor,
        borderRadius: HomeStyles.thumbnailRadius,
        border: HomeStyles.thumbnailBorder,
      ),
      child: preview,
    );
  }
}

class _ThumbnailFallback extends StatelessWidget {
  const _ThumbnailFallback({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(
        icon,
        color: HomeStyles.primaryColor,
        size: HomeStyles.thumbnailIconSize,
      ),
    );
  }
}

/// Placeholder for the greeting and its description on the blue header.
class _GreetingSkeleton extends StatelessWidget {
  const _GreetingSkeleton();

  @override
  Widget build(BuildContext context) {
    return const SkeletonScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SkeletonLine(
            style: HomeStyles.greetingStyle,
            widthFactor: 0.55,
            baseColor: HomeStyles.headerSkeletonBaseColor,
            highlightColor: HomeStyles.headerSkeletonHighlightColor,
          ),
          SizedBox(height: HomeStyles.greetingSubtitleSpacing),
          SkeletonLine(
            style: HomeStyles.greetingDescriptionStyle,
            widthFactor: 0.75,
            baseColor: HomeStyles.headerSkeletonBaseColor,
            highlightColor: HomeStyles.headerSkeletonHighlightColor,
          ),
        ],
      ),
    );
  }
}

/// Placeholder with the same list card, rows and dividers as the recent
/// activity list.
class _RecentActivitySkeleton extends StatelessWidget {
  const _RecentActivitySkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${_HomeText.loadingTitle}. ${_HomeText.loadingDescription}',
      child: SkeletonScope(
        child: Container(
          decoration: const BoxDecoration(
            color: HomeStyles.surfaceColor,
            borderRadius: HomeStyles.recentListRadius,
            border: HomeStyles.cardBorder,
            boxShadow: HomeStyles.subtleCardShadow,
          ),
          child: Column(
            children: List<Widget>.generate(HomeStyles.maximumRecentMaterials, (
              int index,
            ) {
              return Column(
                children: <Widget>[
                  const _RecentActivityRowSkeleton(),
                  if (index < HomeStyles.maximumRecentMaterials - 1)
                    const Divider(
                      height: HomeStyles.recentDividerHeight,
                      thickness: HomeStyles.recentDividerThickness,
                      indent: HomeStyles.recentDividerIndent,
                      color: HomeStyles.dividerColor,
                    ),
                ],
              );
            }, growable: false),
          ),
        ),
      ),
    );
  }
}

class _RecentActivityRowSkeleton extends StatelessWidget {
  const _RecentActivityRowSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: HomeStyles.recentCardPadding,
      child: Row(
        children: <Widget>[
          SkeletonBox(
            width: HomeStyles.thumbnailWidth,
            height: HomeStyles.thumbnailHeight,
            borderRadius: HomeStyles.thumbnailRadius,
            baseColor: HomeStyles.skeletonBaseColor,
            highlightColor: HomeStyles.skeletonHighlightColor,
          ),
          SizedBox(width: HomeStyles.recentContentSpacing),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonLine(
                  style: HomeStyles.recentTitleStyle,
                  widthFactor: 0.7,
                  baseColor: HomeStyles.skeletonBaseColor,
                  highlightColor: HomeStyles.skeletonHighlightColor,
                ),
                SizedBox(height: HomeStyles.recentMetadataSpacing),
                SkeletonLine(
                  style: HomeStyles.recentMetadataStyle,
                  widthFactor: 0.45,
                  baseColor: HomeStyles.skeletonBaseColor,
                  highlightColor: HomeStyles.skeletonHighlightColor,
                ),
                SizedBox(height: HomeStyles.recentDateSpacing),
                SkeletonLine(
                  style: HomeStyles.relativeTimeStyle,
                  widthFactor: 0.3,
                  baseColor: HomeStyles.skeletonBaseColor,
                  highlightColor: HomeStyles.skeletonHighlightColor,
                ),
              ],
            ),
          ),
          SizedBox(width: HomeStyles.recentTrailingSpacing),
          Icon(
            HomeStyles.forwardIcon,
            color: HomeStyles.recentArrowColor,
            size: HomeStyles.recentArrowSize,
          ),
        ],
      ),
    );
  }
}

class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.icon,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onActionPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onActionPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: HomeStyles.stateCardPadding,
      decoration: const BoxDecoration(
        color: HomeStyles.surfaceColor,
        borderRadius: HomeStyles.recentListRadius,
        border: HomeStyles.cardBorder,
        boxShadow: HomeStyles.subtleCardShadow,
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: HomeStyles.stateIconContainerSize,
            height: HomeStyles.stateIconContainerSize,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: HomeStyles.secondaryActionIconBackgroundColor,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: HomeStyles.stateIconSize,
              color: HomeStyles.primaryColor,
            ),
          ),
          const SizedBox(height: HomeStyles.stateContentSpacing),
          Text(
            title,
            textAlign: TextAlign.center,
            style: HomeStyles.stateTitleStyle,
          ),
          const SizedBox(height: HomeStyles.stateDescriptionSpacing),
          Text(
            description,
            textAlign: TextAlign.center,
            style: HomeStyles.stateDescriptionStyle,
          ),
          if (actionLabel != null && onActionPressed != null) ...<Widget>[
            const SizedBox(height: HomeStyles.stateActionSpacing),
            FilledButton(
              onPressed: onActionPressed,
              style: HomeStyles.stateActionButtonStyle,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
