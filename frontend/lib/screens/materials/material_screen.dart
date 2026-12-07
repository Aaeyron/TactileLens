// GUIDE: Materials tab: files and saved scans, folders, search, filter, move and delete.
// TAGALOG: Materials tab: mga file at scan, folder, search, filter, lipat at bura.

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../models/materials/material_model.dart';
import '../../models/materials/material_folder_model.dart';
import '../../services/materials/material_service.dart';
import '../../services/materials/material_folder_service.dart';
import '../../styles/screens/materials/material_screen_styles.dart';
import '../../widgets/materials/materials_empty_state.dart';
import 'material_preview_screen.dart';

import '../../utils/session_manager.dart';
import '../../widgets/common/skeleton.dart';
import '../../widgets/materials/material_file_image.dart';
import '../../utils/form_keyboard.dart';
import '../main/tab_data_cache.dart';
import '../../widgets/common/header_braille_dots.dart';

// All words shown on this screen (Lahat ng salitang nasa screen)
abstract final class _MaterialText {
  static const String pageTitle = 'Materials';
  static const String pageDescription =
      'Organize scanned lessons, worksheets, and accessible outputs.';
  static const String searchHint = 'Search materials';

  static const String allFilterLabel = 'All';
  static const String imagesFilterLabel = 'Images';
  static const String pdfFilterLabel = 'PDF';
  static const String documentsFilterLabel = 'Documents';

  static const String foldersTitle = 'Folders';
  static const String noFoldersLabel = 'No folders created yet.';
  static const String folderEmptyTitle = 'This folder is empty';
  static const String folderEmptyDescription =
      'Move scanned materials into this folder to keep them organized.';
  static const String closeFolderTooltip = 'Close folder';
  static const String recentMaterialsTitle = 'Recent Materials';
  static const String viewAllLabel = 'View all';
  static const String itemSingular = 'Item';
  static const String itemPlural = 'Items';
  static const String addFolderLabel = 'Add Folder';

  static const String deleteFolderLabel = 'Delete folder';

  static const String deleteFolderDialogTitle = 'Delete Folder';

  static const String deleteFolderDialogDescription =
      'Delete this folder? Materials inside it will not be deleted. '
      'They will be moved to Unfiled.';

  static const String deleteFolderDialogWarning =
      'The folder itself cannot be restored.';

  static const String deleteFolderSuccessMessage =
      'Folder deleted. Its materials are now Unfiled.';

  static const String deleteFolderFailureMessage =
      'Unable to delete the folder.';

  static const String mathNemethLabel = 'Math (Nemeth)';
  static const String textUebLabel = 'Text (UEB)';

  static const String loadingLabel = 'Loading your materials...';
  static const String errorTitle = 'Unable to load materials';
  static const String errorDescription = 'Check your connection and try again.';
  static const String emptySearchTitle = 'No matching materials';
  static const String emptySearchDescription =
      'Try another search term or material type.';
  static const String retryLabel = 'Try Again';

  static const String createFolderDialogTitle = 'Create Folder';
  static const String folderNameHint = 'Enter a folder name';
  static const String createFolderLabel = 'Create';
  static const String createFolderSuccessMessage =
      'Folder created successfully.';
  static const String createFolderFailureMessage =
      'Unable to create the folder.';

  static const String deleteDialogTitle = 'Delete Material';
  static const String deleteDialogDescription =
      'Are you sure you want to permanently delete this material? '
      'This action cannot be undone.';
  static const String cancelLabel = 'Cancel';
  static const String deleteLabel = 'Delete';
  static const String previewLabel = 'Preview';
  static const String deleteSuccessMessage = 'Material deleted successfully.';
  static const String deleteFailureMessage = 'Unable to delete the material.';

  static const String clearSearchTooltip = 'Clear material search';
  static const String sortTooltip = 'Sort materials';
  static const String moreOptionsTooltipPrefix = 'More options for';

  static const String detailSeparator = ' · ';
  static const String imageTypeLabel = 'Image';
  static const String pdfTypeLabel = 'PDF';
  static const String documentTypeLabel = 'Document';
  static const String newestSortLabel = 'Newest first';
  static const String oldestSortLabel = 'Oldest first';
  static const String titleSortLabel = 'Title A–Z';

  static const String moveToFolderLabel = 'Move to folder';
  static const String moveDialogTitle = 'Move to Folder';

  static const String moveDialogDescription =
      'Choose where you want to organize this material.';

  static const String unfiledLabel = 'Unfiled';
  static const String unfiledDescription = 'Keep this material outside folders';

  static const String moveLabel = 'Move';

  static const String moveSuccessMessage = 'Material moved successfully.';

  static const String removeFromFolderSuccessMessage =
      'Material removed from the folder.';

  static const String moveFailureMessage = 'Unable to move the material.';

  static const String noFoldersAvailableMessage =
      'Create a folder first before organizing this material.';
}

// Filter choices (Pagpipilian ng filter)
enum _MaterialFilter { all, images, pdf, documents }

// Sort choices (Pagpipilian ng sort)
enum _MaterialSort { newest, oldest, title }

// Card menu choices (Pagpipilian sa menu)
enum _MaterialMenuAction { preview, moveToFolder, delete }

// Folder picked in the move dialog (Napiling folder)
class _FolderSelectionResult {
  const _FolderSelectionResult({required this.folderId});

  final int? folderId;
}

// Materials widget (Widget ng Materials)
class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen({
    super.key,
    required this.cache,
    required this.onBack,
    this.materialService,
    this.folderService,
  });

  /// Shown at once on return visits while fresh data loads.
  final TabDataCache cache;

  final VoidCallback onBack;

  /// Replaced in tests; the screen creates its own when null.
  final MaterialService? materialService;
  final MaterialFolderService? folderService;

  @override
  State<MaterialsScreen> createState() {
    return _MaterialsScreenState();
  }
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  late final MaterialService _materialService =
      widget.materialService ?? MaterialService();
  late final MaterialFolderService _folderService =
      widget.folderService ?? MaterialFolderService();

  final TextEditingController _searchController = TextEditingController();

  List<MaterialModel> _materials = <MaterialModel>[];
  List<MaterialFolderModel> _folders = <MaterialFolderModel>[];

  _MaterialFilter _selectedFilter = _MaterialFilter.all;
  final _MaterialSort _selectedSort = _MaterialSort.newest;

  bool _isLoading = true;
  bool _isDeleting = false;
  bool _isCreatingFolder = false;
  bool _isMovingMaterial = false;

  int? _deletingFolderId;

  bool _isGuestSession = false;

  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    _searchController.addListener(_handleSearchChanged);

    final MaterialsTabData? cached = widget.cache.materials;

    if (cached == null) {
      _loadMaterials();
      return;
    }

    // Return visit: show the last materials now and refresh them quietly.
    // A failed refresh shows the existing message and keeps the data.
    _materials = cached.materials;
    _folders = cached.folders;
    _isGuestSession = cached.isGuest;
    _isLoading = false;

    _refreshMaterials();
  }

  // Saves data for faster reopening (Itinatago para mabilis buksan)
  void _storeInCache() {
    if (!_isLoading && _errorMessage == null) {
      widget.cache.materials = (
        materials: _materials,
        folders: _folders,
        isGuest: _isGuestSession,
      );
    }
  }

  @override
  void dispose() {
    // Keep moves and deletions made during this visit.
    _storeInCache();

    _searchController
      ..removeListener(_handleSearchChanged)
      ..dispose();

    _materialService.dispose();
    _folderService.dispose();

    super.dispose();
  }

  // Search typing -> refresh list (Pag-type sa search)
  void _handleSearchChanged() {
    setState(() {});
  }

  // True if it has math (Totoo kung may math)
  bool _containsMath(MaterialModel material) {
    final String content = material.recognizedContent.toLowerCase();

    return content.contains(r'\frac') ||
        content.contains(r'\sqrt') ||
        content.contains(r'\sum') ||
        content.contains(r'\int') ||
        content.contains('=') ||
        content.contains('^') ||
        RegExp(r'\d+\s*[+\-*/]\s*\d+').hasMatch(content);
  }

  // True if it fits the filter (Totoo kung pasok sa filter)
  bool _matchesSelectedFilter(MaterialModel material) {
    return switch (_selectedFilter) {
      _MaterialFilter.all => true,
      _MaterialFilter.images => _isImageMaterial(material),
      _MaterialFilter.pdf => _isPdfMaterial(material),
      _MaterialFilter.documents =>
        !_isImageMaterial(material) && !_isPdfMaterial(material),
    };
  }

  // List after search + filter + sort (Listahan pagkatapos ng search, filter, sort)
  List<MaterialModel> get _visibleMaterials {
    final String query = _searchController.text.trim().toLowerCase();

    final List<MaterialModel> filtered = _materials
        .where((MaterialModel material) {
          if (!_matchesSelectedFilter(material)) {
            return false;
          }

          if (query.isEmpty) {
            return true;
          }

          return material.title.toLowerCase().contains(query) ||
              material.subject.toLowerCase().contains(query) ||
              material.description.toLowerCase().contains(query) ||
              material.recognizedContent.toLowerCase().contains(query) ||
              material.fileName.toLowerCase().contains(query);
        })
        .toList(growable: false);

    switch (_selectedSort) {
      case _MaterialSort.newest:
        filtered.sort((MaterialModel first, MaterialModel second) {
          return second.uploadDate.compareTo(first.uploadDate);
        });

      case _MaterialSort.oldest:
        filtered.sort((MaterialModel first, MaterialModel second) {
          return first.uploadDate.compareTo(second.uploadDate);
        });

      case _MaterialSort.title:
        filtered.sort((MaterialModel first, MaterialModel second) {
          return first.title.toLowerCase().compareTo(
            second.title.toLowerCase(),
          );
        });
    }

    return filtered;
  }

  // Loads materials and folders (Nilo-load ang materials at folder)
  Future<void> _loadMaterials() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final List<MaterialModel> materials = await _materialService
          .getMaterials();

      final List<MaterialFolderModel> folders = await _folderService
          .getFolders();

      final bool isGuest = await SessionManager.isGuest();

      if (!mounted) {
        return;
      }

      setState(() {
        _materials = materials;
        _folders = folders;
        _isGuestSession = isGuest;
        _isLoading = false;
      });

      _storeInCache();
    } on MaterialServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoading = false;
        _errorMessage = error.message;
      });
    } on MaterialFolderServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoading = false;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoading = false;
        _errorMessage = _MaterialText.errorDescription;
      });
    }
  }

  // Pull down to refresh (Hilahin para i-refresh)
  Future<void> _refreshMaterials() async {
    try {
      final List<MaterialModel> materials = await _materialService
          .getMaterials();

      final List<MaterialFolderModel> folders = await _folderService
          .getFolders();

      if (!mounted) {
        return;
      }

      setState(() {
        _materials = materials;
        _folders = folders;
        _errorMessage = null;
      });

      _storeInCache();
    } on MaterialServiceException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } on MaterialFolderServiceException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(_MaterialText.errorDescription);
      }
    }
  }

  // Opens the details screen (Binubuksan ang detalye)
  Future<void> _openMaterialPreview(MaterialModel material) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return MaterialDetailScreen(material: material);
        },
      ),
    );

    if (mounted) {
      await _refreshMaterials();
    }
  }

  // Asks before deleting (Nagtatanong bago burahin)
  Future<void> _requestDelete(MaterialModel material) async {
    if (material.id == null || _isDeleting) {
      return;
    }

    final bool confirmed = await _showDeleteConfirmation();

    if (!mounted || !confirmed) {
      return;
    }

    await _deleteMaterial(material.id!);
  }

  Future<bool> _showDeleteConfirmation() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: MaterialScreenStyles.surfaceColor,
          shape: const RoundedRectangleBorder(
            borderRadius: MaterialScreenStyles.dialogRadius,
            side: BorderSide(color: MaterialScreenStyles.outlineColor),
          ),
          title: const Text(
            _MaterialText.deleteDialogTitle,
            style: MaterialScreenStyles.dialogTitleStyle,
          ),
          content: const Text(
            _MaterialText.deleteDialogDescription,
            style: MaterialScreenStyles.dialogDescriptionStyle,
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text(_MaterialText.cancelLabel),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: MaterialScreenStyles.deleteButtonStyle,
              icon: const Icon(
                MaterialScreenStyles.deleteIcon,
                size: MaterialScreenStyles.dialogButtonIconSize,
              ),
              label: const Text(_MaterialText.deleteLabel),
            ),
          ],
        );
      },
    );

    return confirmed ?? false;
  }

  // Deletes the material (Binubura ang material)
  Future<void> _deleteMaterial(int id) async {
    setState(() {
      _isDeleting = true;
    });

    try {
      await _materialService.deleteMaterial(id);

      if (!mounted) {
        return;
      }

      setState(() {
        _materials = _materials
            .where((MaterialModel material) => material.id != id)
            .toList(growable: false);
        _isDeleting = false;
      });

      await _refreshMaterials();

      if (!mounted) {
        return;
      }

      _showMessage(_MaterialText.deleteSuccessMessage);
    } on MaterialServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isDeleting = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isDeleting = false;
      });

      _showMessage(_MaterialText.deleteFailureMessage);
    }
  }

  // Shows a message at the bottom (Mensahe sa baba)
  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: MaterialScreenStyles.snackBarDuration,
          behavior: SnackBarBehavior.floating,
          backgroundColor: MaterialScreenStyles.primaryColor,
          content: Text(message),
        ),
      );
  }

  // Materials in one folder (Material sa isang folder)
  List<MaterialModel> _materialsInsideFolder(int folderId) {
    final List<MaterialModel> folderMaterials = _materials
        .where((MaterialModel material) => material.folderId == folderId)
        .toList(growable: false);

    folderMaterials.sort((MaterialModel first, MaterialModel second) {
      return second.uploadDate.compareTo(first.uploadDate);
    });

    return folderMaterials;
  }

  // Runs the chosen menu action (Pinapatakbo ang napili sa menu)
  Future<void> _handleMaterialMenuAction(
    MaterialModel material,
    _MaterialMenuAction action,
  ) async {
    switch (action) {
      case _MaterialMenuAction.preview:
        await _openMaterialPreview(material);

      case _MaterialMenuAction.moveToFolder:
        await _showMoveToFolderDialog(material);

      case _MaterialMenuAction.delete:
        await _requestDelete(material);
    }
  }

  Future<void> _closeFolderAndRunAction(
    BuildContext folderContext,
    Future<void> Function() action,
  ) async {
    Navigator.of(folderContext).pop();

    await Future<void>.delayed(MaterialScreenStyles.dialogAnimationDuration);

    if (!mounted) {
      return;
    }

    await action();
  }

  // Opens a folder sheet with its materials (Binubuksan ang laman ng folder)
  Future<void> _showFolderContents(MaterialFolderModel folder) async {
    final int? folderId = folder.id;

    if (folderId == null) {
      return;
    }

    final List<MaterialModel> folderMaterials = _materialsInsideFolder(
      folderId,
    );

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: MaterialScreenStyles.dialogBarrierColor,
      transitionDuration: MaterialScreenStyles.dialogAnimationDuration,
      pageBuilder:
          (
            BuildContext folderContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  widthFactor: 1,
                  heightFactor: 0.84,
                  child: Material(
                    color: MaterialScreenStyles.surfaceColor,
                    clipBehavior: Clip.antiAlias,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        const SizedBox(height: 10),
                        Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(
                            color: MaterialScreenStyles.outlineColor,
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 42,
                                height: 42,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEDF3FB),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  MaterialScreenStyles.folderIcon,
                                  color:
                                      MaterialScreenStyles.folderSelectedColor,
                                  size: 27,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      folder.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: MaterialScreenStyles
                                          .materialTitleStyle,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${folderMaterials.length} '
                                      '${folderMaterials.length == 1 ? _MaterialText.itemSingular : _MaterialText.itemPlural}',
                                      style: MaterialScreenStyles.metadataStyle,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: _MaterialText.deleteFolderLabel,
                                onPressed: _deletingFolderId == folder.id
                                    ? null
                                    : () async {
                                        await _closeFolderAndRunAction(
                                          folderContext,
                                          () => _requestDeleteFolder(folder),
                                        );
                                      },
                                icon: const Icon(
                                  MaterialScreenStyles.deleteFolderIcon,
                                  color: MaterialScreenStyles.dangerColor,
                                ),
                              ),
                              IconButton(
                                tooltip: _MaterialText.closeFolderTooltip,
                                onPressed: () {
                                  Navigator.of(folderContext).pop();
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        Expanded(
                          child: folderMaterials.isEmpty
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 32),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Icon(
                                          Icons.folder_open_rounded,
                                          size: 54,
                                          color:
                                              MaterialScreenStyles.folderColor,
                                        ),
                                        SizedBox(height: 14),
                                        Text(
                                          _MaterialText.folderEmptyTitle,
                                          textAlign: TextAlign.center,
                                          style: MaterialScreenStyles
                                              .stateTitleStyle,
                                        ),
                                        SizedBox(height: 7),
                                        Text(
                                          _MaterialText.folderEmptyDescription,
                                          textAlign: TextAlign.center,
                                          style: MaterialScreenStyles
                                              .stateDescriptionStyle,
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    18,
                                    16,
                                    30,
                                  ),
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: folderMaterials.length,
                                  separatorBuilder:
                                      (BuildContext context, int index) {
                                        return const SizedBox(
                                          height: MaterialScreenStyles
                                              .materialCardSpacing,
                                        );
                                      },
                                  itemBuilder:
                                      (BuildContext context, int index) {
                                        final MaterialModel material =
                                            folderMaterials[index];

                                        return _RecentMaterialCard(
                                          title: _materialTitle(material),
                                          subtitle: _materialSubtitle(material),
                                          details: _materialDetails(
                                            context,
                                            material,
                                          ),
                                          isImage: _isImageMaterial(material),
                                          filePath: material.filePath,
                                          materialId: material.id,
                                          isServerFile: !_isGuestSession,
                                          onPressed: () async {
                                            await _closeFolderAndRunAction(
                                              folderContext,
                                              () => _openMaterialPreview(
                                                material,
                                              ),
                                            );
                                          },
                                          onMenuSelected:
                                              (
                                                _MaterialMenuAction action,
                                              ) async {
                                                await _closeFolderAndRunAction(
                                                  folderContext,
                                                  () =>
                                                      _handleMaterialMenuAction(
                                                        material,
                                                        action,
                                                      ),
                                                );
                                              },
                                        );
                                      },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final Animation<double> curvedAnimation = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );

            final Animation<Offset> slideAnimation = Tween<Offset>(
              begin: const Offset(0, 0.08),
              end: Offset.zero,
            ).animate(curvedAnimation);

            return FadeTransition(
              opacity: curvedAnimation,
              child: SlideTransition(position: slideAnimation, child: child),
            );
          },
    );
  }

  // Dialog to choose a folder (Dialog para pumili ng folder)
  Future<void> _showMoveToFolderDialog(MaterialModel material) async {
    final int? materialId = material.id;

    if (materialId == null || _isMovingMaterial) {
      return;
    }

    final List<MaterialFolderModel> availableFolders = _folders
        .where((MaterialFolderModel folder) => folder.id != null)
        .toList(growable: false);

    if (availableFolders.isEmpty && material.folderId == null) {
      _showMessage(_MaterialText.noFoldersAvailableMessage);
      return;
    }

    int? selectedFolderId = material.folderId;

    final _FolderSelectionResult?
    result = await showGeneralDialog<_FolderSelectionResult>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: MaterialScreenStyles.dialogBarrierColor,
      transitionDuration: MaterialScreenStyles.dialogAnimationDuration,
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return StatefulBuilder(
              builder: (BuildContext context, StateSetter setDialogState) {
                final int optionCount = availableFolders.length + 1;

                return AlertDialog(
                  backgroundColor: MaterialScreenStyles.surfaceColor,
                  shape: const RoundedRectangleBorder(
                    borderRadius: MaterialScreenStyles.dialogRadius,
                    side: BorderSide(color: MaterialScreenStyles.outlineColor),
                  ),
                  title: const Text(
                    _MaterialText.moveDialogTitle,
                    style: MaterialScreenStyles.dialogTitleStyle,
                  ),
                  content: SizedBox(
                    width: double.maxFinite,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          _MaterialText.moveDialogDescription,
                          style: MaterialScreenStyles.dialogDescriptionStyle,
                        ),
                        const SizedBox(
                          height: MaterialScreenStyles
                              .folderPickerDescriptionSpacing,
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxHeight:
                                MaterialScreenStyles.folderPickerMaximumHeight,
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: optionCount,
                            separatorBuilder:
                                (BuildContext context, int index) {
                                  return const SizedBox(
                                    height: MaterialScreenStyles
                                        .folderPickerOptionSpacing,
                                  );
                                },
                            itemBuilder: (BuildContext context, int index) {
                              final bool isUnfiled = index == 0;

                              final int? folderId = isUnfiled
                                  ? null
                                  : availableFolders[index - 1].id;

                              final String title = isUnfiled
                                  ? _MaterialText.unfiledLabel
                                  : availableFolders[index - 1].name;

                              final bool isSelected =
                                  selectedFolderId == folderId;

                              return Material(
                                color: isSelected
                                    ? MaterialScreenStyles
                                          .folderPickerSelectedColor
                                    : MaterialScreenStyles
                                          .folderPickerBackgroundColor,
                                borderRadius: MaterialScreenStyles
                                    .folderPickerOptionRadius,
                                child: InkWell(
                                  onTap: () {
                                    setDialogState(() {
                                      selectedFolderId = folderId;
                                    });
                                  },
                                  borderRadius: MaterialScreenStyles
                                      .folderPickerOptionRadius,
                                  child: Container(
                                    padding: MaterialScreenStyles
                                        .folderPickerOptionPadding,
                                    decoration: BoxDecoration(
                                      borderRadius: MaterialScreenStyles
                                          .folderPickerOptionRadius,
                                      border: Border.all(
                                        color: isSelected
                                            ? MaterialScreenStyles.primaryColor
                                            : MaterialScreenStyles.outlineColor,
                                        width: isSelected ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Icon(
                                          isUnfiled
                                              ? MaterialScreenStyles.unfiledIcon
                                              : MaterialScreenStyles.folderIcon,
                                          color: isSelected
                                              ? MaterialScreenStyles
                                                    .primaryColor
                                              : MaterialScreenStyles
                                                    .folderColor,
                                        ),
                                        const SizedBox(
                                          width: MaterialScreenStyles
                                              .folderPickerIconSpacing,
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: MaterialScreenStyles
                                                    .folderPickerTitleStyle,
                                              ),
                                              if (isUnfiled)
                                                const Text(
                                                  _MaterialText
                                                      .unfiledDescription,
                                                  style: MaterialScreenStyles
                                                      .folderPickerDescriptionStyle,
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (isSelected)
                                          const Icon(
                                            MaterialScreenStyles
                                                .selectedFolderIcon,
                                            color: MaterialScreenStyles
                                                .primaryColor,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                      },
                      child: const Text(_MaterialText.cancelLabel),
                    ),
                    FilledButton(
                      style: MaterialScreenStyles.createFolderButtonStyle,
                      onPressed: () {
                        Navigator.of(dialogContext).pop(
                          _FolderSelectionResult(folderId: selectedFolderId),
                        );
                      },
                      child: const Text(_MaterialText.moveLabel),
                    ),
                  ],
                );
              },
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final CurvedAnimation curvedAnimation = CurvedAnimation(
              parent: animation,
              curve: MaterialScreenStyles.dialogEntranceCurve,
              reverseCurve: MaterialScreenStyles.dialogExitCurve,
            );

            final Animation<double> scaleAnimation = Tween<double>(
              begin: MaterialScreenStyles.dialogInitialScale,
              end: 1,
            ).animate(curvedAnimation);

            return FadeTransition(
              opacity: curvedAnimation,
              child: ScaleTransition(scale: scaleAnimation, child: child),
            );
          },
    );

    if (!mounted || result == null) {
      return;
    }

    if (result.folderId == material.folderId) {
      return;
    }

    await _moveMaterialToFolder(material: material, folderId: result.folderId);
  }

  // Moves the material (Inililipat ang material)
  Future<void> _moveMaterialToFolder({
    required MaterialModel material,
    required int? folderId,
  }) async {
    final int? materialId = material.id;

    if (materialId == null || _isMovingMaterial) {
      return;
    }

    setState(() {
      _isMovingMaterial = true;
    });

    try {
      final MaterialModel updatedMaterial = await _materialService
          .moveMaterialToFolder(materialId: materialId, folderId: folderId);

      final List<MaterialFolderModel> updatedFolders = await _folderService
          .getFolders();

      if (!mounted) {
        return;
      }

      setState(() {
        _materials = _materials
            .map((MaterialModel existing) {
              return existing.id == updatedMaterial.id
                  ? updatedMaterial
                  : existing;
            })
            .toList(growable: false);

        _folders = updatedFolders;
        _isMovingMaterial = false;
      });

      _showMessage(
        folderId == null
            ? _MaterialText.removeFromFolderSuccessMessage
            : _MaterialText.moveSuccessMessage,
      );
    } on MaterialServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isMovingMaterial = false;
      });

      _showMessage(error.message);
    } on MaterialFolderServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isMovingMaterial = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isMovingMaterial = false;
      });

      _showMessage(_MaterialText.moveFailureMessage);
    }
  }

  // Asks then deletes a folder (Nagtatanong tapos binubura ang folder)
  Future<void> _requestDeleteFolder(MaterialFolderModel folder) async {
    final int? folderId = folder.id;

    if (folderId == null || _deletingFolderId != null) {
      return;
    }

    final bool confirmed = await _showDeleteFolderConfirmation(folder);

    if (!mounted || !confirmed) {
      return;
    }

    setState(() {
      _deletingFolderId = folderId;
    });

    try {
      await _folderService.deleteFolder(folderId);

      if (!mounted) {
        return;
      }

      await _refreshMaterials();

      if (!mounted) {
        return;
      }

      setState(() {
        _deletingFolderId = null;
      });

      _showMessage(_MaterialText.deleteFolderSuccessMessage);
    } on MaterialFolderServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _deletingFolderId = null;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _deletingFolderId = null;
      });

      _showMessage(_MaterialText.deleteFolderFailureMessage);
    }
  }

  Future<bool> _showDeleteFolderConfirmation(MaterialFolderModel folder) async {
    final bool? confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: MaterialScreenStyles.dialogBarrierColor,
      transitionDuration: MaterialScreenStyles.dialogAnimationDuration,
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return AlertDialog(
              backgroundColor: MaterialScreenStyles.surfaceColor,
              shape: const RoundedRectangleBorder(
                borderRadius: MaterialScreenStyles.dialogRadius,
                side: BorderSide(color: MaterialScreenStyles.dangerBorderColor),
              ),
              title: const Row(
                children: <Widget>[
                  Icon(
                    MaterialScreenStyles.folderWarningIcon,
                    color: MaterialScreenStyles.dangerColor,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _MaterialText.deleteFolderDialogTitle,
                      style: MaterialScreenStyles.dialogTitleStyle,
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    folder.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: MaterialScreenStyles.folderTitleStyle,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    _MaterialText.deleteFolderDialogDescription,
                    style: MaterialScreenStyles.dialogDescriptionStyle,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    _MaterialText.deleteFolderDialogWarning,
                    style: MaterialScreenStyles.folderDeleteWarningStyle,
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(false);
                  },
                  child: const Text(_MaterialText.cancelLabel),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(true);
                  },
                  style: MaterialScreenStyles.deleteFolderButtonStyle,
                  icon: const Icon(
                    MaterialScreenStyles.deleteFolderIcon,
                    size: MaterialScreenStyles.dialogButtonIconSize,
                  ),
                  label: const Text(_MaterialText.deleteFolderLabel),
                ),
              ],
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final CurvedAnimation curvedAnimation = CurvedAnimation(
              parent: animation,
              curve: MaterialScreenStyles.dialogEntranceCurve,
              reverseCurve: MaterialScreenStyles.dialogExitCurve,
            );

            return FadeTransition(
              opacity: curvedAnimation,
              child: ScaleTransition(
                scale: Tween<double>(
                  begin: MaterialScreenStyles.dialogInitialScale,
                  end: 1,
                ).animate(curvedAnimation),
                child: child,
              ),
            );
          },
    );

    return confirmed ?? false;
  }

  // New folder dialog (Dialog ng bagong folder)
  Future<void> _showCreateFolderDialog() async {
    if (_isCreatingFolder) {
      return;
    }

    String enteredFolderName = '';

    final String? folderName = await showGeneralDialog<String>(
      context: context,
      // A tap outside must not throw away a half-typed folder name.
      barrierDismissible: FormKeyboard.closeOnTapOutside,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: MaterialScreenStyles.dialogBarrierColor,
      transitionDuration: MaterialScreenStyles.dialogAnimationDuration,
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return AlertDialog(
              backgroundColor: MaterialScreenStyles.surfaceColor,
              shape: const RoundedRectangleBorder(
                borderRadius: MaterialScreenStyles.dialogRadius,
                side: BorderSide(color: MaterialScreenStyles.outlineColor),
              ),
              title: const Text(
                _MaterialText.createFolderDialogTitle,
                style: MaterialScreenStyles.dialogTitleStyle,
              ),
              content: TextField(
                scrollPadding: FormKeyboard.scrollPadding,
                autofocus: true,
                maxLength: MaterialScreenStyles.maximumFolderNameLength,
                textCapitalization: TextCapitalization.words,
                // The only field: Done creates the folder.
                textInputAction: TextInputAction.done,
                decoration: MaterialScreenStyles.folderNameDecoration.copyWith(
                  hintText: _MaterialText.folderNameHint,
                ),
                onChanged: (String value) {
                  enteredFolderName = value;
                },
                onSubmitted: (String value) {
                  final String normalizedName = value.trim();

                  if (normalizedName.isEmpty) {
                    return;
                  }

                  Navigator.of(dialogContext).pop(normalizedName);
                },
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                  },
                  child: const Text(_MaterialText.cancelLabel),
                ),
                FilledButton(
                  style: MaterialScreenStyles.createFolderButtonStyle,
                  onPressed: () {
                    final String normalizedName = enteredFolderName.trim();

                    if (normalizedName.isEmpty) {
                      return;
                    }

                    Navigator.of(dialogContext).pop(normalizedName);
                  },
                  child: const Text(_MaterialText.createFolderLabel),
                ),
              ],
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final CurvedAnimation curvedAnimation = CurvedAnimation(
              parent: animation,
              curve: MaterialScreenStyles.dialogEntranceCurve,
              reverseCurve: MaterialScreenStyles.dialogExitCurve,
            );

            final Animation<double> scaleAnimation = Tween<double>(
              begin: MaterialScreenStyles.dialogInitialScale,
              end: 1,
            ).animate(curvedAnimation);

            return FadeTransition(
              opacity: curvedAnimation,
              child: ScaleTransition(scale: scaleAnimation, child: child),
            );
          },
    );

    if (!mounted || folderName == null || folderName.trim().isEmpty) {
      return;
    }

    await _createFolder(folderName);
  }

  // Creates the folder (Gumagawa ng folder)
  Future<void> _createFolder(String name) async {
    setState(() {
      _isCreatingFolder = true;
    });

    try {
      final MaterialFolderModel folder = await _folderService.createFolder(
        name,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _folders = <MaterialFolderModel>[..._folders, folder]
          ..sort((MaterialFolderModel first, MaterialFolderModel second) {
            return first.name.toLowerCase().compareTo(
              second.name.toLowerCase(),
            );
          });

        _isCreatingFolder = false;
      });

      _showMessage(_MaterialText.createFolderSuccessMessage);
    } on MaterialFolderServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isCreatingFolder = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isCreatingFolder = false;
      });

      _showMessage(_MaterialText.createFolderFailureMessage);
    }
  }

  // Text helpers for cards (Katulong sa text ng card)
  String _formatMaterialType(MaterialModel material) {
    if (_containsMath(material)) {
      return _MaterialText.mathNemethLabel;
    }

    return _MaterialText.textUebLabel;
  }

  String _formatDateTime(BuildContext context, DateTime value) {
    final DateTime localDate = value.toLocal();
    final MaterialLocalizations localizations = MaterialLocalizations.of(
      context,
    );

    final String date = localizations.formatMediumDate(localDate);
    final String time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(localDate),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    return '$date, $time';
  }

  /// Second row line: subject · Math/Text.
  String _materialSubtitle(MaterialModel material) {
    final String subject = material.subject.trim();
    final String type = _formatMaterialType(material);

    return subject.isEmpty
        ? type
        : '$subject${_MaterialText.detailSeparator}$type';
  }

  /// Third row line: file type · date.
  String _materialDetails(BuildContext context, MaterialModel material) {
    final String fileType = _isImageMaterial(material)
        ? _MaterialText.imageTypeLabel
        : _isPdfMaterial(material)
        ? _MaterialText.pdfTypeLabel
        : _MaterialText.documentTypeLabel;

    return '$fileType${_MaterialText.detailSeparator}'
        '${_formatDateTime(context, material.uploadDate)}';
  }

  String _materialTitle(MaterialModel material) {
    final String title = material.title.trim();

    return title.isEmpty ? material.fileName : title;
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: MaterialScreenStyles.backgroundColor,
        body: RefreshIndicator(
          color: MaterialScreenStyles.primaryColor,
          backgroundColor: MaterialScreenStyles.surfaceColor,
          onRefresh: _refreshMaterials,
          child: CustomScrollView(
            keyboardDismissBehavior: FormKeyboard.dismissBehavior,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverToBoxAdapter(child: _buildPageHeader(context)),
              SliverPadding(
                padding: MaterialScreenStyles.contentPadding,
                sliver: SliverList(
                  delegate: SliverChildListDelegate.fixed(<Widget>[
                    _buildFoldersSection(),
                    const SizedBox(height: MaterialScreenStyles.sectionSpacing),
                    _buildRecentHeader(),
                    const SizedBox(
                      height: MaterialScreenStyles.sectionContentSpacing,
                    ),
                    _buildContent(),
                    const SizedBox(height: MaterialScreenStyles.bottomSpacing),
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
  Widget _buildPageHeader(BuildContext context) {
    final double statusBarHeight = MediaQuery.paddingOf(context).top;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        MaterialScreenStyles.headerHorizontalPadding,
        statusBarHeight + MaterialScreenStyles.headerTopPadding,
        MaterialScreenStyles.headerHorizontalPadding,
        MaterialScreenStyles.headerBottomPadding,
      ),
      decoration: const BoxDecoration(
        gradient: MaterialScreenStyles.pageHeaderGradient,
        borderRadius: MaterialScreenStyles.pageHeaderRadius,
        boxShadow: MaterialScreenStyles.pageHeaderShadow,
      ),
      child: Stack(
        children: <Widget>[
          const Positioned(
            right: MaterialScreenStyles.headerDecorationRight,
            top: MaterialScreenStyles.headerDecorationTop,
            child: HeaderBrailleDots(),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                _MaterialText.pageTitle,
                style: MaterialScreenStyles.pageTitleStyle,
              ),
              const SizedBox(
                height: MaterialScreenStyles.pageDescriptionSpacing,
              ),
              const SizedBox(
                width: MaterialScreenStyles.pageDescriptionWidth,
                child: Text(
                  _MaterialText.pageDescription,
                  style: MaterialScreenStyles.pageDescriptionStyle,
                ),
              ),
              const SizedBox(height: MaterialScreenStyles.searchTopSpacing),
              _buildHeaderSearch(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderSearch() {
    return Container(
      height: MaterialScreenStyles.searchHeight,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        boxShadow: MaterialScreenStyles.searchShadow,
      ),
      child: TextField(
        controller: _searchController,
        style: MaterialScreenStyles.searchTextStyle,
        textInputAction: TextInputAction.search,
        decoration: MaterialScreenStyles.searchDecoration.copyWith(
          hintText: _MaterialText.searchHint,
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  tooltip: _MaterialText.clearSearchTooltip,
                  onPressed: _searchController.clear,
                  icon: const Icon(
                    MaterialScreenStyles.clearSearchIcon,
                    color: MaterialScreenStyles.textMutedColor,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _MaterialFilter.values
            .map((_MaterialFilter filter) {
              final bool isSelected = filter == _selectedFilter;

              final String label = switch (filter) {
                _MaterialFilter.all => _MaterialText.allFilterLabel,
                _MaterialFilter.images => _MaterialText.imagesFilterLabel,
                _MaterialFilter.pdf => _MaterialText.pdfFilterLabel,
                _MaterialFilter.documents => _MaterialText.documentsFilterLabel,
              };

              return Padding(
                padding: const EdgeInsets.only(
                  right: MaterialScreenStyles.filterSpacing,
                ),
                child: _FilterButton(
                  label: label,
                  isSelected: isSelected,
                  onPressed: () {
                    setState(() {
                      _selectedFilter = filter;
                    });
                  },
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }

  Widget _buildFoldersSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // A Wrap, so with large text "View all" moves below the title
        // instead of the title breaking mid-word.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            const Text(
              _MaterialText.foldersTitle,
              style: MaterialScreenStyles.sectionTitleStyle,
            ),
            TextButton(
              onPressed: null,
              style: MaterialScreenStyles.sectionActionButtonStyle,
              child: const Text(_MaterialText.viewAllLabel),
            ),
          ],
        ),
        const SizedBox(
          height: MaterialScreenStyles.folderSectionContentSpacing,
        ),
        SizedBox(
          height: MaterialScreenStyles.folderStripHeight(
            MediaQuery.textScalerOf(context),
          ),
          child: ListView.separated(
            padding: MaterialScreenStyles.folderStripPadding,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: _isLoading
                ? MaterialScreenStyles.skeletonFolderCount + 1
                : _folders.length + 1,
            separatorBuilder: (BuildContext context, int index) {
              return const SizedBox(width: MaterialScreenStyles.folderSpacing);
            },
            itemBuilder: (BuildContext context, int index) {
              // While loading, placeholder folders sit before the real
              // "Add folder" card, which stays usable.
              if (_isLoading &&
                  index < MaterialScreenStyles.skeletonFolderCount) {
                return const _FolderCardSkeleton();
              }

              if (index ==
                  (_isLoading
                      ? MaterialScreenStyles.skeletonFolderCount
                      : _folders.length)) {
                return _AddFolderCard(
                  isCreating: _isCreatingFolder,
                  onPressed: _showCreateFolderDialog,
                );
              }

              final MaterialFolderModel folder = _folders[index];

              return _FolderCard(
                folder: folder,
                cardIndex: index,
                isSelected: false,
                isDeleting: _deletingFolderId == folder.id,
                onPressed: () {
                  _showFolderContents(folder);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecentHeader() {
    return Row(
      children: <Widget>[
        const Expanded(
          child: Text(
            _MaterialText.recentMaterialsTitle,
            style: MaterialScreenStyles.sectionTitleStyle,
          ),
        ),
        if (_searchController.text.isNotEmpty ||
            _selectedFilter != _MaterialFilter.all)
          TextButton(
            onPressed: () {
              setState(() {
                _selectedFilter = _MaterialFilter.all;
                _searchController.clear();
              });
            },
            style: MaterialScreenStyles.viewAllButtonStyle,
            child: const Text(_MaterialText.viewAllLabel),
          ),
      ],
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return const _MaterialListSkeleton();
    }

    if (_errorMessage != null) {
      return _MaterialStateView(
        icon: MaterialScreenStyles.errorIcon,
        title: _MaterialText.errorTitle,
        description: _errorMessage,
        actionLabel: _MaterialText.retryLabel,
        onActionPressed: _loadMaterials,
      );
    }

    if (_materials.isEmpty) {
      return const MaterialsEmptyState();
    }

    final List<MaterialModel> materials = _visibleMaterials;

    if (materials.isEmpty) {
      return const _MaterialStateView(
        icon: MaterialScreenStyles.emptySearchIcon,
        title: _MaterialText.emptySearchTitle,
        description: _MaterialText.emptySearchDescription,
      );
    }

    return Column(
      children: List<Widget>.generate(materials.length, (int index) {
        final MaterialModel material = materials[index];

        return Padding(
          padding: EdgeInsets.only(
            bottom: index == materials.length - 1
                ? 0
                : MaterialScreenStyles.materialCardSpacing,
          ),
          child: _RecentMaterialCard(
            title: _materialTitle(material),
            subtitle: _materialSubtitle(material),
            details: _materialDetails(context, material),
            isImage: _isImageMaterial(material),
            filePath: material.filePath,
            materialId: material.id,
            isServerFile: !_isGuestSession,
            onPressed: () {
              _openMaterialPreview(material);
            },
            onMenuSelected: (_MaterialMenuAction action) {
              switch (action) {
                case _MaterialMenuAction.preview:
                  _openMaterialPreview(material);

                case _MaterialMenuAction.moveToFolder:
                  _showMoveToFolderDialog(material);

                case _MaterialMenuAction.delete:
                  _requestDelete(material);
              }
            },
          ),
        );
      }, growable: false),
    );
  }

  bool _isImageMaterial(MaterialModel material) {
    final String type = material.fileType.toLowerCase();

    return type.contains('image') ||
        type.contains('jpg') ||
        type.contains('jpeg') ||
        type.contains('png');
  }

  bool _isPdfMaterial(MaterialModel material) {
    final String type = material.fileType.toLowerCase();

    return type.contains('pdf');
  }
}

// Small widgets below: buttons, folder cards, material cards, skeletons (Maliliit na widget sa baba)
class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? MaterialScreenStyles.primaryColor
          : MaterialScreenStyles.filterBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: MaterialScreenStyles.filterRadius,
        side: BorderSide(
          color: isSelected
              ? MaterialScreenStyles.primaryColor
              : MaterialScreenStyles.outlineColor,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        borderRadius: MaterialScreenStyles.filterRadius,
        child: Container(
          height: MaterialScreenStyles.filterHeight,
          padding: MaterialScreenStyles.filterPadding,
          alignment: Alignment.center,
          child: Text(
            label,
            style: isSelected
                ? MaterialScreenStyles.selectedFilterTextStyle
                : MaterialScreenStyles.filterTextStyle,
          ),
        ),
      ),
    );
  }
}

class _AddFolderCard extends StatelessWidget {
  const _AddFolderCard({required this.isCreating, required this.onPressed});

  final bool isCreating;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: MaterialScreenStyles.folderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isCreating ? null : onPressed,
        borderRadius: MaterialScreenStyles.folderRadius,
        child: Container(
          width: MaterialScreenStyles.folderCardWidth,
          padding: MaterialScreenStyles.folderPadding,
          decoration: BoxDecoration(
            color: MaterialScreenStyles.surfaceColor,
            borderRadius: MaterialScreenStyles.folderRadius,
            border: Border.all(
              color: MaterialScreenStyles.addFolderOutlineColor,
              width: MaterialScreenStyles.addFolderOutlineWidth,
            ),
            boxShadow: MaterialScreenStyles.folderCardShadow,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (isCreating)
                const SizedBox(
                  width: MaterialScreenStyles.addFolderProgressSize,
                  height: MaterialScreenStyles.addFolderProgressSize,
                  child: CircularProgressIndicator(
                    color: MaterialScreenStyles.primaryColor,
                    strokeWidth: 2.5,
                  ),
                )
              else
                const Icon(
                  Icons.add_rounded,
                  color: MaterialScreenStyles.primaryColor,
                  size: MaterialScreenStyles.addFolderCardIconSize,
                ),
              const SizedBox(
                height: MaterialScreenStyles.addFolderLabelSpacing,
              ),
              const Text(
                _MaterialText.addFolderLabel,
                maxLines: MaterialScreenStyles.addFolderLabelMaxLines,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: MaterialScreenStyles.addFolderTextStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// One folder card (Isang folder card)
class _FolderCard extends StatelessWidget {
  const _FolderCard({
    required this.folder,
    required this.cardIndex,
    required this.isSelected,
    required this.isDeleting,
    required this.onPressed,
  });

  final MaterialFolderModel folder;
  final int cardIndex;
  final bool isSelected;
  final bool isDeleting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label:
          '${folder.name}, ${folder.itemCount} '
          '${folder.itemCount == 1 ? _MaterialText.itemSingular : _MaterialText.itemPlural}',
      child: Material(
        color: Colors.transparent,
        borderRadius: MaterialScreenStyles.folderRadius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isDeleting ? null : onPressed,
          borderRadius: MaterialScreenStyles.folderRadius,
          child: AnimatedContainer(
            duration: MaterialScreenStyles.folderSelectionDuration,
            width: MaterialScreenStyles.folderCardWidth,
            padding: MaterialScreenStyles.folderPadding,
            decoration: BoxDecoration(
              color: isSelected
                  ? MaterialScreenStyles.selectedFolderBackgroundColor
                  : MaterialScreenStyles.surfaceColor,
              borderRadius: MaterialScreenStyles.folderRadius,
              border: Border.all(
                color: isSelected
                    ? MaterialScreenStyles.primaryColor
                    : MaterialScreenStyles.outlineColor,
                width: isSelected ? 1.5 : 1,
              ),
              boxShadow: MaterialScreenStyles.folderCardShadow,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Container(
                  width: MaterialScreenStyles.folderIconContainerSize,
                  height: MaterialScreenStyles.folderIconContainerSize,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: MaterialScreenStyles.folderIconBackgroundColor,
                    borderRadius:
                        MaterialScreenStyles.folderIconContainerRadius,
                    border: Border.fromBorderSide(
                      BorderSide(color: Color(0xFFCCD7EA), width: 1),
                    ),
                  ),
                  child: isDeleting
                      ? const SizedBox(
                          width: MaterialScreenStyles.folderDeleteProgressSize,
                          height: MaterialScreenStyles.folderDeleteProgressSize,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: MaterialScreenStyles.primaryColor,
                          ),
                        )
                      : const Icon(
                          MaterialScreenStyles.folderIcon,
                          size: MaterialScreenStyles.folderIconSize,
                          color: MaterialScreenStyles.primaryColor,
                        ),
                ),
                const SizedBox(height: MaterialScreenStyles.folderIconSpacing),
                Text(
                  folder.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: MaterialScreenStyles.folderTitleStyle,
                ),
                const SizedBox(height: MaterialScreenStyles.folderCountSpacing),
                Text(
                  '${folder.itemCount} '
                  '${folder.itemCount == 1 ? _MaterialText.itemSingular : _MaterialText.itemPlural}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: MaterialScreenStyles.folderCountStyle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// One material card (Isang material card)
/// One material in the Recent Materials list and in a folder's contents.
///
/// Tapping the card always opens the preview. The three-dot button opens
/// Preview, Move to folder and Delete. For TalkBack the row is a single
/// focus stop (title and details) whose double tap opens the preview, with
/// Move to folder and Delete as custom actions; the button itself is left
/// out of the accessibility tree so the row is not two stops.
class _RecentMaterialCard extends StatelessWidget {
  const _RecentMaterialCard({
    required this.title,
    required this.subtitle,
    required this.details,
    required this.isImage,
    required this.filePath,
    required this.materialId,
    required this.isServerFile,
    required this.onPressed,
    required this.onMenuSelected,
  });

  final String title;

  /// Subject · Math/Text.
  final String subtitle;

  /// File type · date.
  final String details;

  final bool isImage;
  final String filePath;
  final int? materialId;
  final bool isServerFile;
  final VoidCallback onPressed;
  final ValueChanged<_MaterialMenuAction> onMenuSelected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: '$title. $subtitle. $details',
      onTap: onPressed,
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        const CustomSemanticsAction(
          label: _MaterialText.moveToFolderLabel,
        ): () =>
            onMenuSelected(_MaterialMenuAction.moveToFolder),
        const CustomSemanticsAction(label: _MaterialText.deleteLabel): () =>
            onMenuSelected(_MaterialMenuAction.delete),
      },
      child: ConstrainedBox(
        constraints: MaterialScreenStyles.materialCardConstraints,
        child: Material(
          color: MaterialScreenStyles.recentCardBackgroundColor,
          borderRadius: MaterialScreenStyles.materialCardRadius,
          elevation: 3,
          shadowColor: const Color(0x260F2748),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            borderRadius: MaterialScreenStyles.materialCardRadius,
            child: Container(
              constraints: MaterialScreenStyles.materialCardConstraints,
              padding: MaterialScreenStyles.materialCardPadding,
              decoration: const BoxDecoration(
                borderRadius: MaterialScreenStyles.materialCardRadius,
                border: MaterialScreenStyles.cardBorder,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  _MaterialThumbnail(
                    isImage: isImage,
                    filePath: filePath,
                    materialId: materialId,
                    isServerFile: isServerFile,
                  ),
                  const SizedBox(
                    width: MaterialScreenStyles.materialContentSpacing,
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: MaterialScreenStyles.materialTitleStyle,
                        ),
                        const SizedBox(
                          height: MaterialScreenStyles.categorySpacing,
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: MaterialScreenStyles.materialCategoryStyle,
                        ),
                        const SizedBox(
                          height: MaterialScreenStyles.metadataSpacing,
                        ),
                        Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: MaterialScreenStyles.metadataStyle,
                        ),
                      ],
                    ),
                  ),
                  _buildMenuButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMenuButton() {
    return SizedBox.square(
      dimension: MaterialScreenStyles.materialMenuTapTarget,
      child: PopupMenuButton<_MaterialMenuAction>(
        tooltip: '${_MaterialText.moreOptionsTooltipPrefix} $title',
        padding: MaterialScreenStyles.materialMenuPadding,
        position: PopupMenuPosition.under,
        onSelected: onMenuSelected,
        icon: const Icon(
          MaterialScreenStyles.materialMoreIcon,
          size: MaterialScreenStyles.materialMenuIconSize,
          color: MaterialScreenStyles.textMutedColor,
        ),
        itemBuilder: (BuildContext context) {
          return const <PopupMenuEntry<_MaterialMenuAction>>[
            PopupMenuItem<_MaterialMenuAction>(
              value: _MaterialMenuAction.preview,
              child: ListTile(
                leading: Icon(MaterialScreenStyles.previewIcon),
                title: Text(_MaterialText.previewLabel),
              ),
            ),
            PopupMenuItem<_MaterialMenuAction>(
              value: _MaterialMenuAction.moveToFolder,
              child: ListTile(
                leading: Icon(MaterialScreenStyles.moveToFolderIcon),
                title: Text(_MaterialText.moveToFolderLabel),
              ),
            ),
            PopupMenuItem<_MaterialMenuAction>(
              value: _MaterialMenuAction.delete,
              child: ListTile(
                leading: Icon(
                  MaterialScreenStyles.deleteIcon,
                  color: MaterialScreenStyles.primaryColor,
                ),
                title: Text(_MaterialText.deleteLabel),
              ),
            ),
          ];
        },
      ),
    );
  }
}

class _MaterialThumbnail extends StatelessWidget {
  const _MaterialThumbnail({
    required this.isImage,
    required this.filePath,
    required this.materialId,
    required this.isServerFile,
  });

  final bool isImage;
  final String filePath;
  final int? materialId;
  final bool isServerFile;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: MaterialScreenStyles.thumbnailWidth,
      height: MaterialScreenStyles.thumbnailHeight,
      decoration: const BoxDecoration(
        color: MaterialScreenStyles.thumbnailBackgroundColor,
        borderRadius: MaterialScreenStyles.thumbnailRadius,
        border: MaterialScreenStyles.thumbnailBorder,
      ),
      clipBehavior: Clip.antiAlias,
      child: isImage ? _buildImage(context) : _buildFallback(),
    );
  }

  Widget _buildImage(BuildContext context) {
    // Decode near thumbnail size instead of full resolution. Twice the
    // long side keeps cover-cropped images sharp for wide photos too.
    final int cacheWidth =
        (MaterialScreenStyles.thumbnailHeight *
                MediaQuery.devicePixelRatioOf(context) *
                2)
            .round();

    if (isServerFile && materialId != null) {
      return MaterialFileImage(
        materialId: materialId!,
        cacheWidth: cacheWidth,
        fit: MaterialScreenStyles.thumbnailImageFit,
        errorBuilder:
            (BuildContext context, Object error, StackTrace? stackTrace) {
              return _buildFallback();
            },
      );
    }

    return Image.file(
      File(filePath),
      cacheWidth: cacheWidth,
      fit: MaterialScreenStyles.thumbnailImageFit,
      alignment: Alignment.center,
      filterQuality: MaterialScreenStyles.thumbnailFilterQuality,
      gaplessPlayback: true,
      errorBuilder:
          (BuildContext context, Object error, StackTrace? stackTrace) {
            return _buildFallback();
          },
    );
  }

  Widget _buildFallback() {
    return const Center(
      child: Icon(
        MaterialScreenStyles.documentIcon,
        color: MaterialScreenStyles.primaryBrightColor,
        size: MaterialScreenStyles.thumbnailIconSize,
      ),
    );
  }
}

/// Placeholder with the same size, padding and border as a folder card.
class _FolderCardSkeleton extends StatelessWidget {
  const _FolderCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _MaterialText.loadingLabel,
      child: Container(
        width: MaterialScreenStyles.folderCardWidth,
        padding: MaterialScreenStyles.folderPadding,
        decoration: BoxDecoration(
          color: MaterialScreenStyles.surfaceColor,
          borderRadius: MaterialScreenStyles.folderRadius,
          border: Border.all(color: MaterialScreenStyles.outlineColor),
          boxShadow: MaterialScreenStyles.folderCardShadow,
        ),
        child: const SkeletonScope(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              SkeletonBox(
                width: MaterialScreenStyles.folderIconContainerSize,
                height: MaterialScreenStyles.folderIconContainerSize,
                borderRadius: MaterialScreenStyles.folderIconContainerRadius,
                baseColor: MaterialScreenStyles.skeletonBaseColor,
                highlightColor: MaterialScreenStyles.skeletonHighlightColor,
              ),
              SizedBox(height: MaterialScreenStyles.folderIconSpacing),
              SkeletonLine(
                style: MaterialScreenStyles.folderTitleStyle,
                widthFactor: 0.75,
                baseColor: MaterialScreenStyles.skeletonBaseColor,
                highlightColor: MaterialScreenStyles.skeletonHighlightColor,
              ),
              SizedBox(height: MaterialScreenStyles.folderCountSpacing),
              SkeletonLine(
                style: MaterialScreenStyles.folderCountStyle,
                widthFactor: 0.5,
                baseColor: MaterialScreenStyles.skeletonBaseColor,
                highlightColor: MaterialScreenStyles.skeletonHighlightColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder with the same card height, spacing and shape as the
/// recent materials list.
class _MaterialListSkeleton extends StatelessWidget {
  const _MaterialListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _MaterialText.loadingLabel,
      child: SkeletonScope(
        child: Column(
          children: List<Widget>.generate(
            MaterialScreenStyles.skeletonMaterialCount,
            (int index) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom:
                      index == MaterialScreenStyles.skeletonMaterialCount - 1
                      ? 0
                      : MaterialScreenStyles.materialCardSpacing,
                ),
                child: const _MaterialCardSkeleton(),
              );
            },
            growable: false,
          ),
        ),
      ),
    );
  }
}

class _MaterialCardSkeleton extends StatelessWidget {
  const _MaterialCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MaterialScreenStyles.materialCardHeight,
      child: Material(
        color: MaterialScreenStyles.recentCardBackgroundColor,
        borderRadius: MaterialScreenStyles.materialCardRadius,
        elevation: 3,
        shadowColor: const Color(0x260F2748),
        clipBehavior: Clip.antiAlias,
        child: Container(
          padding: MaterialScreenStyles.materialCardPadding,
          decoration: const BoxDecoration(
            borderRadius: MaterialScreenStyles.materialCardRadius,
            border: MaterialScreenStyles.cardBorder,
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              SkeletonBox(
                width: MaterialScreenStyles.thumbnailWidth,
                height: MaterialScreenStyles.thumbnailHeight,
                borderRadius: MaterialScreenStyles.thumbnailRadius,
                baseColor: MaterialScreenStyles.skeletonBaseColor,
                highlightColor: MaterialScreenStyles.skeletonHighlightColor,
              ),
              SizedBox(width: MaterialScreenStyles.materialContentSpacing),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SkeletonLine(
                      style: MaterialScreenStyles.materialTitleStyle,
                      widthFactor: 0.7,
                      baseColor: MaterialScreenStyles.skeletonBaseColor,
                      highlightColor:
                          MaterialScreenStyles.skeletonHighlightColor,
                    ),
                    SizedBox(height: MaterialScreenStyles.categorySpacing),
                    SkeletonLine(
                      style: MaterialScreenStyles.materialCategoryStyle,
                      widthFactor: 0.4,
                      baseColor: MaterialScreenStyles.skeletonBaseColor,
                      highlightColor:
                          MaterialScreenStyles.skeletonHighlightColor,
                    ),
                    SizedBox(height: MaterialScreenStyles.metadataSpacing),
                    SkeletonLine(
                      style: MaterialScreenStyles.metadataStyle,
                      widthFactor: 0.55,
                      baseColor: MaterialScreenStyles.skeletonBaseColor,
                      highlightColor:
                          MaterialScreenStyles.skeletonHighlightColor,
                    ),
                  ],
                ),
              ),
              // Keeps the space of the card's menu button.
              SizedBox(width: kMinInteractiveDimension),
            ],
          ),
        ),
      ),
    );
  }
}

class _MaterialStateView extends StatelessWidget {
  const _MaterialStateView({
    required this.icon,
    required this.title,
    this.description,
    this.actionLabel,
    this.onActionPressed,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onActionPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: MaterialScreenStyles.statePadding,
      decoration: const BoxDecoration(
        color: MaterialScreenStyles.surfaceColor,
        borderRadius: MaterialScreenStyles.stateRadius,
        border: MaterialScreenStyles.cardBorder,
      ),
      child: Column(
        children: <Widget>[
          Icon(
            icon,
            size: MaterialScreenStyles.stateIconSize,
            color: MaterialScreenStyles.primaryColor,
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: MaterialScreenStyles.stateTitleStyle,
          ),
          if (description != null) ...<Widget>[
            const SizedBox(height: 7),
            Text(
              description!,
              textAlign: TextAlign.center,
              style: MaterialScreenStyles.stateDescriptionStyle,
            ),
          ],
          if (actionLabel != null && onActionPressed != null) ...<Widget>[
            const SizedBox(height: 18),
            FilledButton(onPressed: onActionPressed, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
