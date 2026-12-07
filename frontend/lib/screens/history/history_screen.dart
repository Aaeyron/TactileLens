// GUIDE: History tab: list of past scans with search, filter, sort, rename, delete and details.
// TAGALOG: History tab: listahan ng mga scan na may search, filter, sort, rename, delete at detalye.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../../models/ai/scan_document_result.dart';
import '../../models/ai/scan_processing_mode.dart';
import '../../models/braille/braille_mode.dart';
import '../../models/history/history_model.dart';
import '../../services/braille/braille_mode_translator.dart';
import '../../services/history/history_outbox.dart';
import '../../services/history/history_service.dart';
import '../../services/settings/braille_mode_settings.dart';
import '../../styles/screens/history/history_screen_styles.dart';
import '../../utils/braille_display.dart';
import '../../widgets/braille/braille_mode_section.dart';
import '../../widgets/common/skeleton.dart';
import '../../widgets/document/document_layout_view.dart';
import '../../widgets/history/history_scan_source.dart';
import '../../utils/form_keyboard.dart';
import '../../utils/session_manager.dart';
import '../main/tab_data_cache.dart';
import '../../widgets/common/header_braille_dots.dart';

// All words shown on this screen (Lahat ng salitang nasa screen)
abstract final class _HistoryText {
  static const String screenTitle = 'History';
  static const String screenDescription =
      'Review your processed scans and Braille translations.';
  static const String searchHint = 'Search history';

  static const String allFilterLabel = 'All';
  static const String textFilterLabel = 'Text';
  static const String mathFilterLabel = 'Math';

  static const String todayLabel = 'Today';
  static const String yesterdayLabel = 'Yesterday';

  static const String mathBadgeLabel = 'Math';
  static const String textBadgeLabel = 'Text';

  static const String nemethLabel = 'Nemeth';
  static const String uebLabel = 'UEB';

  static const String notAvailableLabel = 'not available';

  static const String newestLabel = 'Newest first';
  static const String oldestLabel = 'Oldest first';
  static const String titleSortLabel = 'Title A–Z';

  static const String emptyRecognizedContent =
      'No recognized content was saved.';

  static const String clearSearchTooltip = 'Clear history search';
  static const String sortTooltip = 'Sort scan history';

  static const String loadingLabel = 'Loading your scan history...';

  static const String emptyTitle = 'No scan history yet';
  static const String emptyDescription =
      'Your successful scans will appear here.';

  static const String emptySearchTitle = 'No matching scans';
  static const String emptySearchDescription =
      'Try another search word or filter.';

  static const String errorTitle = 'Unable to load history';
  static const String retryLabel = 'Try Again';

  static const String recognizedContentTitle = 'Recognized Content';

  static const String brailleContentTitle = 'Braille Output';

  static const String noBrailleContent =
      'No Braille output was saved for this scan.';

  static const String closeLabel = 'Close';

  static const String renameLabel = 'Rename';
  static const String deleteLabel = 'Delete';

  static const String moreActionsTooltip = 'More history actions';

  static const String renameDialogTitle = 'Rename Scan';
  static const String renameFieldLabel = 'Title';

  static const String cancelLabel = 'Cancel';
  static const String saveLabel = 'Save';

  static const String deleteDialogTitle = 'Delete Scan?';

  static const String deleteDialogDescription =
      'This scan will be permanently removed from your history.';

  static const String confirmDeleteLabel = 'Delete';

  static const String renameSuccessMessage = 'History title updated.';

  static const String deleteSuccessMessage = 'Scan removed from history.';

  /// Tooltip and TalkBack label of the trash button.
  static const String clearAllTooltip = 'Clear all history';

  /// On a scan kept on this phone because its save did not reach the server.
  static const String notSyncedLabel = 'Not synced yet';

  static const String clearAllDialogTitle = 'Clear all history?';

  /// Signed in: history is kept on the server, per account.
  static const String clearAllDialogDescriptionSignedIn =
      'Every scan listed here will be deleted from your account on the '
      'server, so it is gone on all your devices. This can\'t be undone.';

  /// Guest: history is kept only on this phone.
  static const String clearAllDialogDescriptionGuest =
      'Every scan listed here will be deleted from this phone. '
      'This can\'t be undone.';

  static const String confirmClearAllLabel = 'Clear';

  static const String clearAllSuccessMessage = 'All scan history was removed.';

  static const String historyListSemanticLabel = 'Saved scan history';
}

// Filter choices: all, text, math (Pagpipilian ng filter)
enum _HistoryFilter { all, text, math }

// Card menu choices (Pagpipilian sa menu ng card)
enum _HistoryAction { rename, delete }

// Sort choices (Pagpipilian ng sort)
enum _HistorySort { newest, oldest, title }

// History widget (Widget ng History)
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.cache,
    required this.onBack,
    this.historyService,
    this.historyOutbox,
  });

  /// Tests pass a fake; the app uses the default service.
  @visibleForTesting
  final HistoryService? historyService;

  /// Tests pass one with a temporary folder; the app uses the default.
  @visibleForTesting
  final HistoryOutbox? historyOutbox;

  /// Shown at once on return visits while fresh data loads.
  final TabDataCache cache;

  // Retained for compatibility with MainScreen.
  final VoidCallback onBack;

  @override
  State<HistoryScreen> createState() {
    return _HistoryScreenState();
  }
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final HistoryService _historyService =
      widget.historyService ?? HistoryService();
  late final HistoryOutbox _outbox =
      widget.historyOutbox ?? HistoryOutbox(historyService: _historyService);

  /// Cards of scans waiting on this phone: display id (negative) -> outbox id.
  final Map<int, String> _pendingIds = <int, String>{};
  final TextEditingController _searchController = TextEditingController();

  List<HistoryRecord> _records = <HistoryRecord>[];

  // The whole list rebuilds on every search keystroke, so per-record
  // checks are remembered. Renamed records are new objects, which keeps
  // the math cache correct; image checks reset whenever history reloads.
  final Expando<bool> _containsMathCache = Expando<bool>();
  final Map<String, bool> _imageExistsCache = <String, bool>{};

  static final RegExp _arithmeticPattern = RegExp(r'\d+\s*[+\-*/]\s*\d+');

  _HistoryFilter _selectedFilter = _HistoryFilter.all;
  _HistorySort _selectedSort = _HistorySort.newest;

  bool _isLoading = true;
  bool _isUpdating = false;

  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    _searchController.addListener(_handleSearchChanged);

    final List<HistoryRecord>? cached = widget.cache.history;

    if (cached == null) {
      _loadHistory();
      return;
    }

    // Return visit: show the last records now and refresh them quietly.
    // A failed refresh shows the existing message and keeps the records.
    _records = cached;
    _isLoading = false;

    _refreshHistory();
  }

  @override
  void dispose() {
    // Keep renames and deletions made during this visit.
    _storeInCache();

    _searchController
      ..removeListener(_handleSearchChanged)
      ..dispose();

    _historyService.dispose();

    super.dispose();
  }

  // Saves list for faster reopening (Itinatago para mabilis buksan ulit)
  void _storeInCache() {
    if (!_isLoading && _errorMessage == null) {
      // Waiting scans are read again from the phone on every visit.
      widget.cache.history = _records
          .where((HistoryRecord record) => !_isPending(record))
          .toList(growable: false);
    }
  }

  // Search box typing -> refresh list (Pag-type sa search -> update ng listahan)
  void _handleSearchChanged() {
    setState(() {});
  }

  // True if the scan has math (Totoo kung may math)
  bool _containsMath(HistoryRecord record) {
    return _containsMathCache[record] ??= _detectMath(record);
  }

  bool _detectMath(HistoryRecord record) {
    final String content = record.recognizedContent.toLowerCase();

    return content.contains(r'\frac') ||
        content.contains(r'\sqrt') ||
        content.contains(r'\sum') ||
        content.contains(r'\int') ||
        content.contains('=') ||
        content.contains('^') ||
        _arithmeticPattern.hasMatch(content);
  }

  bool _hasImageFile(String? imagePath) {
    final String normalizedPath = imagePath?.trim() ?? '';

    if (normalizedPath.isEmpty) {
      return false;
    }

    return _imageExistsCache.putIfAbsent(
      normalizedPath,
      () => File(normalizedPath).existsSync(),
    );
  }

  // True if the scan fits the filter (Totoo kung pasok sa filter)
  bool _matchesSelectedFilter(HistoryRecord record) {
    final bool containsMath = _containsMath(record);

    return switch (_selectedFilter) {
      _HistoryFilter.all => true,
      _HistoryFilter.text => !containsMath,
      _HistoryFilter.math => containsMath,
    };
  }

  // List after search + filter + sort (Listahan pagkatapos ng search, filter, sort)
  List<HistoryRecord> get _visibleRecords {
    final String searchQuery = _searchController.text.trim().toLowerCase();

    final List<HistoryRecord> records = _records
        .where((HistoryRecord record) {
          if (!_matchesSelectedFilter(record)) {
            return false;
          }

          if (searchQuery.isEmpty) {
            return true;
          }

          return record.title.toLowerCase().contains(searchQuery) ||
              record.recognizedContent.toLowerCase().contains(searchQuery) ||
              record.brailleContent.toLowerCase().contains(searchQuery);
        })
        .toList(growable: false);

    switch (_selectedSort) {
      case _HistorySort.newest:
        records.sort((HistoryRecord first, HistoryRecord second) {
          return second.createdAt.compareTo(first.createdAt);
        });

      case _HistorySort.oldest:
        records.sort((HistoryRecord first, HistoryRecord second) {
          return first.createdAt.compareTo(second.createdAt);
        });

      case _HistorySort.title:
        records.sort((HistoryRecord first, HistoryRecord second) {
          return first.title.toLowerCase().compareTo(
            second.title.toLowerCase(),
          );
        });
    }

    return records;
  }

  // Groups by date: Today, Yesterday... (Pinapangkat ayon sa petsa)
  Map<String, List<HistoryRecord>> _groupRecords(List<HistoryRecord> records) {
    final Map<String, List<HistoryRecord>> groups =
        <String, List<HistoryRecord>>{};

    for (final HistoryRecord record in records) {
      final String group = _dateGroupLabel(record.createdAt);

      groups.putIfAbsent(group, () => <HistoryRecord>[]);

      groups[group]!.add(record);
    }

    return groups;
  }

  String _dateGroupLabel(DateTime value) {
    final DateTime localDate = value.toLocal();
    final DateTime now = DateTime.now();

    final DateTime today = DateTime(now.year, now.month, now.day);

    final DateTime recordDate = DateTime(
      localDate.year,
      localDate.month,
      localDate.day,
    );

    final int difference = today.difference(recordDate).inDays;

    if (difference == 0) {
      return _HistoryText.todayLabel;
    }

    if (difference == 1) {
      return _HistoryText.yesterdayLabel;
    }

    return MaterialLocalizations.of(context).formatMediumDate(localDate);
  }

  // Small label on the card (Maliit na label sa card)
  String _recordBadge(HistoryRecord record) {
    return _containsMath(record)
        ? _HistoryText.mathBadgeLabel
        : _HistoryText.textBadgeLabel;
  }

  String _brailleCode(HistoryRecord record) {
    return _containsMath(record)
        ? _HistoryText.nemethLabel
        : _HistoryText.uebLabel;
  }

  // Gets scans: server + waiting scans, or phone database for guests (Kinukuha ang scan: server o phone)
  /// Sends scans kept on this phone first, then loads History. Scans still
  /// waiting are listed too, marked "Not synced yet"; when the server cannot
  /// be reached they are still shown, with the error as a message.
  Future<List<HistoryRecord>> _fetchRecords() async {
    try {
      await _outbox.sync();
    } catch (error) {
      debugPrint('Pending scans did not sync: $error');
    }

    List<PendingHistoryScan> pending = <PendingHistoryScan>[];
    try {
      pending = await _outbox.pending();
    } catch (error) {
      debugPrint('Pending scans could not be read: $error');
    }

    _pendingIds.clear();
    final List<HistoryRecord> local = <HistoryRecord>[];
    for (int i = 0; i < pending.length; i++) {
      final int displayId = -(i + 1);
      _pendingIds[displayId] = pending[i].id;
      local.add(pending[i].toRecord(displayId));
    }

    try {
      final HistoryPage page = await _historyService.getHistory(limit: 100);
      return <HistoryRecord>[...local, ...page.records];
    } on HistoryServiceException catch (error) {
      if (local.isEmpty) {
        rethrow;
      }
      if (mounted) {
        _showMessage(error.message);
      }
      return local;
    }
  }

  // True if not synced yet (Totoo kung hindi pa naka-sync)
  bool _isPending(HistoryRecord record) => _pendingIds.containsKey(record.id);

  // First load with loading skeleton (Unang load na may skeleton)
  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final List<HistoryRecord> fetched = await _fetchRecords();

      if (!mounted) {
        return;
      }

      setState(() {
        _imageExistsCache.clear();
        _records = fetched;
        _isLoading = false;
      });

      _storeInCache();
    } on HistoryServiceException catch (error) {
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
        _errorMessage = _HistoryText.errorTitle;
      });
    }
  }

  String _formatRecordDate(DateTime value) {
    final DateTime localDate = value.toLocal();
    final MaterialLocalizations localizations = MaterialLocalizations.of(
      context,
    );

    final String date = localizations.formatMediumDate(localDate);

    final String time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(localDate),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    return '$date · $time';
  }

  // Pull down to refresh (Hilahin pababa para i-refresh)
  Future<void> _refreshHistory() async {
    try {
      final List<HistoryRecord> fetched = await _fetchRecords();

      if (!mounted) {
        return;
      }

      setState(() {
        _imageExistsCache.clear();
        _records = fetched;
        _errorMessage = null;
      });

      _storeInCache();
    } on HistoryServiceException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(_HistoryText.errorTitle);
      }
    }
  }

  Future<T?> _showAnimatedDialog<T>({
    required WidgetBuilder builder,
    bool barrierDismissible = true,
  }) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0x66000000),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return builder(dialogContext);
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
              curve: Curves.easeOutBack,
              reverseCurve: Curves.easeInCubic,
            );

            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(
                  begin: 0.92,
                  end: 1,
                ).animate(curvedAnimation),
                child: child,
              ),
            );
          },
    );
  }

  // Rename a scan (Palitan ang pangalan)
  Future<void> _renameRecord(HistoryRecord record) async {
    if (_isUpdating) {
      return;
    }

    final String? newTitle = await _showAnimatedDialog<String>(
      // A tap outside must not throw away a half-typed title.
      barrierDismissible: FormKeyboard.closeOnTapOutside,
      builder: (BuildContext dialogContext) {
        return _RenameHistoryDialog(currentTitle: record.title);
      },
    );

    if (!mounted || newTitle == null) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      final HistoryRecord updatedRecord;
      if (_isPending(record)) {
        await _outbox.rename(_pendingIds[record.id]!, newTitle);
        updatedRecord = record.copyWith(title: newTitle.trim());
      } else {
        updatedRecord = await _historyService.renameHistory(
          historyId: record.id,
          title: newTitle,
        );
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _records = _records
            .map((HistoryRecord item) {
              return item.id == updatedRecord.id ? updatedRecord : item;
            })
            .toList(growable: false);

        _isUpdating = false;
      });

      _showMessage(_HistoryText.renameSuccessMessage);
    } on HistoryServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isUpdating = false;
      });

      _showMessage(error.message);
    }
  }

  // Delete a scan after asking (Burahin matapos magtanong)
  Future<void> _deleteRecord(HistoryRecord record) async {
    if (_isUpdating) {
      return;
    }

    final bool confirmed = await _showConfirmationDialog(
      title: _HistoryText.deleteDialogTitle,
      description: _HistoryText.deleteDialogDescription,
      confirmationLabel: _HistoryText.confirmDeleteLabel,
    );

    if (!mounted || !confirmed) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      await _deleteFromWhereItIs(record);

      if (!mounted) {
        return;
      }

      setState(() {
        _records = _records
            .where((HistoryRecord item) {
              return item.id != record.id;
            })
            .toList(growable: false);

        _isUpdating = false;
      });

      _showMessage(_HistoryText.deleteSuccessMessage);
    } on HistoryServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isUpdating = false;
      });

      _showMessage(error.message);
    }
  }

  // Delete from server, phone or waiting list (Burahin kung saan ito naka-save)
  /// A waiting scan is removed from this phone; a saved one from History.
  Future<void> _deleteFromWhereItIs(HistoryRecord record) async {
    final String? pendingId = _pendingIds[record.id];
    if (pendingId != null) {
      await _outbox.remove(pendingId);
      _pendingIds.remove(record.id);
      return;
    }
    await _historyService.deleteHistory(record.id);
  }

  // Delete all scans (Burahin lahat)
  Future<void> _clearAllHistory() async {
    if (_records.isEmpty || _isUpdating) {
      return;
    }

    final bool isGuest = await SessionManager.isGuest();

    if (!mounted) {
      return;
    }

    final bool confirmed = await _showConfirmationDialog(
      title: _HistoryText.clearAllDialogTitle,
      description: isGuest
          ? _HistoryText.clearAllDialogDescriptionGuest
          : _HistoryText.clearAllDialogDescriptionSignedIn,
      confirmationLabel: _HistoryText.confirmClearAllLabel,
    );

    if (!mounted || !confirmed) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      final List<HistoryRecord> recordsToDelete = List<HistoryRecord>.from(
        _records,
      );

      for (final HistoryRecord record in recordsToDelete) {
        await _deleteFromWhereItIs(record);
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _records = <HistoryRecord>[];
        _isUpdating = false;
      });

      _showMessage(_HistoryText.clearAllSuccessMessage);
    } on HistoryServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isUpdating = false;
      });

      _showMessage(error.message);
      await _refreshHistory();
    }
  }

  // "Are you sure?" dialog (Dialog na "Sigurado ka ba?")
  Future<bool> _showConfirmationDialog({
    required String title,
    required String description,
    required String confirmationLabel,
  }) async {
    final bool? confirmed = await _showAnimatedDialog<bool>(
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: HistoryScreenStyles.surfaceColor,
          shape: const RoundedRectangleBorder(
            borderRadius: HistoryScreenStyles.dialogRadius,
          ),
          title: Text(title, style: HistoryScreenStyles.dialogTitleStyle),
          content: Text(
            description,
            style: HistoryScreenStyles.dialogDescriptionStyle,
          ),
          actions: <Widget>[
            TextButton(
              // Cancel is the safe default: it has focus first.
              autofocus: true,
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text(_HistoryText.cancelLabel),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD92D20),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(confirmationLabel),
            ),
          ],
        );
      },
    );

    return confirmed ?? false;
  }

  // Pages of a saved scan (Mga page ng scan)
  List<DocumentPage> _readDocumentPages(HistoryRecord record) {
    return List<DocumentPage>.generate(record.documentPages.length, (
      int index,
    ) {
      return DocumentPage.fromJson(
        Map<String, dynamic>.from(record.documentPages[index]),
        fallbackPageIndex: index,
      );
    }, growable: false);
  }

  // Opens the scan details sheet (Binubuksan ang detalye ng scan)
  void _showRecordDetails(HistoryRecord record) {
    final List<DocumentPage> pages = _readDocumentPages(record);

    final String recognizedFallback = record.recognizedContent.trim().isEmpty
        ? _HistoryText.emptyRecognizedContent
        : record.recognizedContent;

    final String brailleFallback = record.brailleContent.trim().isEmpty
        ? _HistoryText.noBrailleContent
        : record.brailleContent;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HistoryScreenStyles.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: HistoryScreenStyles.detailSheetRadius,
      ),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: FractionallySizedBox(
            heightFactor: 0.82,
            child: SingleChildScrollView(
              padding: HistoryScreenStyles.detailSheetPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    record.title,
                    style: HistoryScreenStyles.detailTitleStyle,
                  ),
                  if (record.processingMode
                      case final ScanProcessingMode mode) ...<Widget>[
                    const SizedBox(
                      height: HistoryScreenStyles.cardMetadataSpacing,
                    ),
                    HistoryScanSource(mode: mode, detailed: true),
                  ],
                  const SizedBox(height: HistoryScreenStyles.sectionSpacing),
                  const Text(
                    _HistoryText.recognizedContentTitle,
                    style: HistoryScreenStyles.detailSectionTitleStyle,
                  ),
                  const SizedBox(height: 7),
                  DocumentLayoutView(
                    pages: pages,
                    useBraille: false,
                    fallbackText: recognizedFallback,
                    fallbackBraille: brailleFallback,
                  ),
                  const SizedBox(height: HistoryScreenStyles.sectionSpacing),
                  const Text(
                    _HistoryText.brailleContentTitle,
                    style: HistoryScreenStyles.detailSectionTitleStyle,
                  ),
                  const SizedBox(height: 7),
                  // History is saved in Braille 2; Braille 1 is only shown.
                  BrailleModeSection(
                    pages: pages,
                    initialMode: BrailleModeSettings.defaultMode.value,
                    savedMode: savedBrailleModeOf(pages),
                    builder:
                        (
                          BuildContext context,
                          BrailleModeView? view,
                          Widget selector,
                        ) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              selector,
                              const SizedBox(height: 7),
                              if (view == null)
                                const BrailleModeLoadingPlaceholder()
                              else
                                DocumentLayoutView(
                                  pages: view.pages,
                                  useBraille: true,
                                  fallbackText: recognizedFallback,
                                  fallbackBraille:
                                      view.mode == BrailleMode.contracted
                                      ? brailleFallback
                                      : view.combinedBraille,
                                ),
                            ],
                          );
                        },
                  ),
                  const SizedBox(height: HistoryScreenStyles.sectionSpacing),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                    },
                    style: HistoryScreenStyles.retryButtonStyle,
                    child: const Text(_HistoryText.closeLabel),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Shows a message at the bottom (Mensahe sa baba)
  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: HistoryScreenStyles.snackBarDuration,
          behavior: HistoryScreenStyles.snackBarBehavior,
          backgroundColor: HistoryScreenStyles.primaryColor,
          margin: HistoryScreenStyles.snackBarMargin,
          shape: const RoundedRectangleBorder(
            borderRadius: HistoryScreenStyles.snackBarRadius,
          ),
          content: Text(message, style: HistoryScreenStyles.snackBarTextStyle),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: HistoryScreenStyles.backgroundColor,
        body: RefreshIndicator(
          color: HistoryScreenStyles.primaryColor,
          backgroundColor: HistoryScreenStyles.surfaceColor,
          onRefresh: _refreshHistory,
          child: CustomScrollView(
            keyboardDismissBehavior: FormKeyboard.dismissBehavior,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverToBoxAdapter(child: _buildHeader(context)),
              SliverPadding(
                padding: HistoryScreenStyles.contentPadding,
                sliver: SliverMainAxisGroup(
                  slivers: <Widget>[
                    SliverToBoxAdapter(child: _buildHistoryToolbar()),
                    const SliverToBoxAdapter(
                      child: SizedBox(
                        height: HistoryScreenStyles.sectionSpacing,
                      ),
                    ),
                    _buildContent(),
                    const SliverToBoxAdapter(
                      child: SizedBox(
                        height: HistoryScreenStyles.bottomSpacing,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // UI parts below: each _build... draws one part of the screen (Bawat _build... ay gumuguhit ng isang bahagi)
  Widget _buildHeader(BuildContext context) {
    final double statusBarHeight = MediaQuery.paddingOf(context).top;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        HistoryScreenStyles.headerHorizontalPadding,
        statusBarHeight + HistoryScreenStyles.headerTopPadding,
        HistoryScreenStyles.headerHorizontalPadding,
        HistoryScreenStyles.headerBottomPadding,
      ),
      decoration: const BoxDecoration(
        gradient: HistoryScreenStyles.headerGradient,
        borderRadius: HistoryScreenStyles.headerContainerRadius,
      ),
      child: Stack(
        children: <Widget>[
          const Positioned(
            right: HistoryScreenStyles.headerDecorationRight,
            top: HistoryScreenStyles.headerDecorationTop,
            child: HeaderBrailleDots(),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                _HistoryText.screenTitle,
                style: HistoryScreenStyles.headerTitleStyle,
              ),
              const SizedBox(
                height: HistoryScreenStyles.headerDescriptionSpacing,
              ),
              const SizedBox(
                width: HistoryScreenStyles.headerDescriptionWidth,
                child: Text(
                  _HistoryText.screenDescription,
                  style: HistoryScreenStyles.headerDescriptionStyle,
                ),
              ),
              const SizedBox(height: HistoryScreenStyles.searchTopSpacing),
              _buildHeaderSearch(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderSearch() {
    return SizedBox(
      height: HistoryScreenStyles.searchHeight,
      child: TextField(
        controller: _searchController,
        style: HistoryScreenStyles.searchTextStyle,
        textInputAction: TextInputAction.search,
        decoration: HistoryScreenStyles.searchDecoration.copyWith(
          hintText: _HistoryText.searchHint,
          suffixIcon: _searchController.text.isEmpty
              ? PopupMenuButton<_HistorySort>(
                  tooltip: _HistoryText.sortTooltip,
                  initialValue: _selectedSort,
                  padding: EdgeInsets.zero,
                  onSelected: (_HistorySort sort) {
                    setState(() {
                      _selectedSort = sort;
                    });
                  },
                  icon: const Icon(
                    HistoryScreenStyles.sortIcon,
                    color: HistoryScreenStyles.textMutedColor,
                    size: HistoryScreenStyles.searchSuffixIconSize,
                  ),
                  itemBuilder: (BuildContext context) {
                    return const <PopupMenuEntry<_HistorySort>>[
                      PopupMenuItem<_HistorySort>(
                        value: _HistorySort.newest,
                        child: Text(_HistoryText.newestLabel),
                      ),
                      PopupMenuItem<_HistorySort>(
                        value: _HistorySort.oldest,
                        child: Text(_HistoryText.oldestLabel),
                      ),
                      PopupMenuItem<_HistorySort>(
                        value: _HistorySort.title,
                        child: Text(_HistoryText.titleSortLabel),
                      ),
                    ];
                  },
                )
              : IconButton(
                  tooltip: _HistoryText.clearSearchTooltip,
                  onPressed: _searchController.clear,
                  icon: const Icon(
                    HistoryScreenStyles.clearSearchIcon,
                    color: HistoryScreenStyles.textMutedColor,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildHistoryToolbar() {
    final bool canClearHistory = _records.isNotEmpty && !_isUpdating;

    // Filters take the free space and wrap onto a second line when they
    // don't fit (small phones, large text). The trash action keeps its
    // place at the end, set apart by a short divider.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(child: _buildFilters()),
        const SizedBox(width: HistoryScreenStyles.actionDividerGap),
        Container(
          width: 1,
          height: HistoryScreenStyles.actionDividerHeight,
          color: HistoryScreenStyles.actionDividerColor,
        ),
        const SizedBox(width: HistoryScreenStyles.actionDividerGap),
        IconButton(
          onPressed: canClearHistory ? _clearAllHistory : null,
          tooltip: _HistoryText.clearAllTooltip,
          // TalkBack reads this label (the tooltip is for long press).
          icon: const Icon(
            HistoryScreenStyles.clearAllIcon,
            semanticLabel: _HistoryText.clearAllTooltip,
          ),
          iconSize: HistoryScreenStyles.clearAllIconSize,
          color: HistoryScreenStyles.clearAllColor,
          disabledColor: HistoryScreenStyles.clearAllDisabledColor,
          constraints: const BoxConstraints.tightFor(
            width: HistoryScreenStyles.clearAllTapTarget,
            height: HistoryScreenStyles.clearAllTapTarget,
          ),
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }

  Widget _buildFilters() {
    const List<_HistoryFilter> visibleFilters = <_HistoryFilter>[
      _HistoryFilter.all,
      _HistoryFilter.text,
      _HistoryFilter.math,
    ];

    // Each chip's 48 dp touch area already leaves 10 dp between wrapped
    // lines, close to the 9 dp between chips.
    return Wrap(
      spacing: HistoryScreenStyles.filterSpacing,
      children: <Widget>[
        for (final _HistoryFilter filter in visibleFilters)
          _HistoryFilterButton(
            label: switch (filter) {
              _HistoryFilter.all => _HistoryText.allFilterLabel,
              _HistoryFilter.text => _HistoryText.textFilterLabel,
              _HistoryFilter.math => _HistoryText.mathFilterLabel,
            },
            isSelected: _selectedFilter == filter,
            onPressed: () {
              setState(() {
                _selectedFilter = filter;
              });
            },
          ),
      ],
    );
  }

  /// The list area as a sliver. Records are built lazily, so only cards
  /// on screen (and their formula previews) are built and laid out.
  Widget _buildContent() {
    if (_isLoading) {
      return const SliverToBoxAdapter(child: _HistoryListSkeleton());
    }

    if (_errorMessage != null) {
      return SliverToBoxAdapter(
        child: _HistoryStateView(
          icon: HistoryScreenStyles.errorIcon,
          title: _HistoryText.errorTitle,
          description: _errorMessage,
          actionLabel: _HistoryText.retryLabel,
          onActionPressed: _loadHistory,
        ),
      );
    }

    final List<HistoryRecord> visibleRecords = _visibleRecords;

    if (visibleRecords.isEmpty) {
      final bool hasSearchOrFilter =
          _searchController.text.trim().isNotEmpty ||
          _selectedFilter != _HistoryFilter.all;

      return SliverToBoxAdapter(
        child: _HistoryStateView(
          icon: hasSearchOrFilter
              ? HistoryScreenStyles.emptySearchIcon
              : HistoryScreenStyles.emptyIcon,
          title: hasSearchOrFilter
              ? _HistoryText.emptySearchTitle
              : _HistoryText.emptyTitle,
          description: hasSearchOrFilter
              ? _HistoryText.emptySearchDescription
              : _HistoryText.emptyDescription,
        ),
      );
    }

    // One flat list of date titles (String) and records, in display order.
    final List<Object> entries = <Object>[
      for (final MapEntry<String, List<HistoryRecord>> group in _groupRecords(
        visibleRecords,
      ).entries) ...<Object>[group.key, ...group.value],
    ];

    return SliverSemantics(
      label: _HistoryText.historyListSemanticLabel,
      sliver: SliverList.builder(
        itemCount: entries.length,
        itemBuilder: (BuildContext context, int index) {
          final Object entry = entries[index];

          if (entry is String) {
            return Padding(
              padding: const EdgeInsets.only(
                bottom: HistoryScreenStyles.groupTitleSpacing,
              ),
              child: Text(entry, style: HistoryScreenStyles.groupTitleStyle),
            );
          }

          final HistoryRecord record = entry as HistoryRecord;

          // The last card of a date group carries the group spacing.
          final bool isLastInGroup =
              index == entries.length - 1 || entries[index + 1] is String;

          return Padding(
            padding: EdgeInsets.only(
              bottom: isLastInGroup
                  ? HistoryScreenStyles.groupSpacing
                  : HistoryScreenStyles.cardSpacing,
            ),
            child: _HistoryCard(
              record: record,
              isPending: _isPending(record),
              hasImage: _hasImageFile(record.sourceImagePath),
              badge: _recordBadge(record),
              brailleCode: _brailleCode(record),
              formattedDate: _formatRecordDate(record.createdAt),
              onView: () {
                _showRecordDetails(record);
              },
              onRename: () {
                _renameRecord(record);
              },
              onDelete: () {
                _deleteRecord(record);
              },
            ),
          );
        },
      ),
    );
  }
}

// Small widgets below: filter button, card, thumbnail, preview, skeletons, dialog (Maliliit na widget sa baba)
class _HistoryFilterButton extends StatelessWidget {
  const _HistoryFilterButton({
    required this.label,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final Widget chip = Material(
      color: isSelected
          ? HistoryScreenStyles.primaryColor
          : HistoryScreenStyles.filterBackgroundColor,
      borderRadius: HistoryScreenStyles.filterRadius,
      child: InkWell(
        onTap: onPressed,
        borderRadius: HistoryScreenStyles.filterRadius,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: HistoryScreenStyles.filterHeight,
          ),
          padding: HistoryScreenStyles.filterPadding,
          // As wide as the label (not the whole row), centred vertically.
          child: Align(
            widthFactor: 1,
            child: Text(
              label,
              style: isSelected
                  ? HistoryScreenStyles.selectedFilterTextStyle
                  : HistoryScreenStyles.unselectedFilterTextStyle,
            ),
          ),
        ),
      ),
    );

    // The chip looks 38 dp tall but takes taps over 48 dp (like Material
    // chips): the margin above and below also selects it. TalkBack sees
    // one 48 dp button with its selected state.
    return Semantics(
      container: true,
      button: true,
      selected: isSelected,
      label: label,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onPressed,
          behavior: HitTestBehavior.opaque,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: HistoryScreenStyles.filterTapTarget,
            ),
            child: Align(widthFactor: 1, heightFactor: 1, child: chip),
          ),
        ),
      ),
    );
  }
}

// One scan card in the list (Isang card ng scan)
class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.record,
    this.isPending = false,
    required this.hasImage,
    required this.badge,
    required this.brailleCode,
    required this.formattedDate,
    required this.onView,
    required this.onRename,
    required this.onDelete,
  });

  final HistoryRecord record;

  /// Kept on this phone, not on the server yet.
  final bool isPending;
  final bool hasImage;
  final String badge;
  final String brailleCode;
  final String formattedDate;

  final VoidCallback onView;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  bool get _hasVisibleBraille {
    return record.brailleContent.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HistoryScreenStyles.cardBackgroundColor,
      borderRadius: HistoryScreenStyles.cardRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onView,
        borderRadius: HistoryScreenStyles.cardRadius,
        child: Container(
          padding: HistoryScreenStyles.cardPadding,
          decoration: const BoxDecoration(
            borderRadius: HistoryScreenStyles.cardRadius,
            border: HistoryScreenStyles.cardBorder,
            boxShadow: HistoryScreenStyles.cardShadow,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              _HistoryThumbnail(
                imagePath: record.sourceImagePath,
                hasImage: hasImage,
                recognizedContent: record.recognizedContent,
              ),
              const SizedBox(width: HistoryScreenStyles.cardContentSpacing),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      record.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HistoryScreenStyles.cardTitleStyle,
                    ),
                    const SizedBox(
                      height: HistoryScreenStyles.cardMetadataSpacing,
                    ),
                    Text(
                      '$badge · $brailleCode',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HistoryScreenStyles.cardMetadataStyle,
                    ),
                    const SizedBox(height: HistoryScreenStyles.cardDateSpacing),
                    Text(
                      formattedDate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HistoryScreenStyles.cardDateStyle,
                    ),
                    if (record.processingMode
                        case final ScanProcessingMode mode) ...<Widget>[
                      const SizedBox(
                        height: HistoryScreenStyles.cardSourceSpacing,
                      ),
                      HistoryScanSource(mode: mode),
                    ],
                    if (isPending) ...<Widget>[
                      const SizedBox(
                        height: HistoryScreenStyles.cardSourceSpacing,
                      ),
                      const Row(
                        children: <Widget>[
                          Icon(
                            HistoryScreenStyles.notSyncedIcon,
                            size: HistoryScreenStyles.notSyncedIconSize,
                            color: HistoryScreenStyles.notSyncedColor,
                          ),
                          SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _HistoryText.notSyncedLabel,
                              style: HistoryScreenStyles.notSyncedTextStyle,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(
                      height: HistoryScreenStyles.braillePreviewSpacing,
                    ),
                    if (_hasVisibleBraille)
                      Text(
                        // Wraps only between words.
                        brailleForDisplay(record.brailleContent),
                        maxLines: HistoryScreenStyles.brailleMaximumLines,
                        overflow: TextOverflow.ellipsis,
                        style: HistoryScreenStyles.brailleStyle,
                      )
                    else
                      Text(
                        '$brailleCode '
                        '${_HistoryText.notAvailableLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: HistoryScreenStyles.brailleUnavailableStyle,
                      ),
                  ],
                ),
              ),
              PopupMenuButton<_HistoryAction>(
                tooltip: _HistoryText.moreActionsTooltip,
                padding: EdgeInsets.zero,
                color: HistoryScreenStyles.surfaceColor,
                elevation: 8,
                position: PopupMenuPosition.under,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(
                    color: HistoryScreenStyles.outlineColor,
                  ),
                ),
                onSelected: (_HistoryAction action) {
                  switch (action) {
                    case _HistoryAction.rename:
                      onRename();

                    case _HistoryAction.delete:
                      onDelete();
                  }
                },
                icon: const Icon(
                  HistoryScreenStyles.moreActionsIcon,
                  color: HistoryScreenStyles.textMutedColor,
                  size: HistoryScreenStyles.moreActionIconSize,
                ),
                itemBuilder: (BuildContext context) {
                  return const <PopupMenuEntry<_HistoryAction>>[
                    PopupMenuItem<_HistoryAction>(
                      value: _HistoryAction.rename,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            HistoryScreenStyles.renameIcon,
                            color: HistoryScreenStyles.textSecondaryColor,
                            size: 20,
                          ),
                          SizedBox(width: 12),
                          Text(_HistoryText.renameLabel),
                        ],
                      ),
                    ),
                    PopupMenuItem<_HistoryAction>(
                      value: _HistoryAction.delete,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            HistoryScreenStyles.deleteIcon,
                            color: Color(0xFFD92D20),
                            size: 20,
                          ),
                          SizedBox(width: 12),
                          Text(
                            _HistoryText.deleteLabel,
                            style: TextStyle(color: Color(0xFFD92D20)),
                          ),
                        ],
                      ),
                    ),
                  ];
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryThumbnail extends StatelessWidget {
  const _HistoryThumbnail({
    required this.imagePath,
    required this.hasImage,
    required this.recognizedContent,
  });

  final String? imagePath;

  /// Whether [imagePath] pointed to an existing file when history loaded.
  final bool hasImage;
  final String recognizedContent;

  @override
  Widget build(BuildContext context) {
    final String normalizedPath = imagePath?.trim() ?? '';
    final File imageFile = File(normalizedPath);

    return Container(
      width: HistoryScreenStyles.previewWidth,
      height: HistoryScreenStyles.previewHeight,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: HistoryScreenStyles.previewBackgroundColor,
        borderRadius: HistoryScreenStyles.previewRadius,
        border: HistoryScreenStyles.previewBorder,
      ),
      child: hasImage
          ? Image.file(
              imageFile,
              // Decode near thumbnail size instead of full resolution. Twice
              // the long side keeps cover-cropped images sharp for wide
              // photos too.
              cacheWidth:
                  (HistoryScreenStyles.previewHeight *
                          MediaQuery.devicePixelRatioOf(context) *
                          2)
                      .round(),
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? stackTrace) {
                    return _buildFallback();
                  },
            )
          : _buildFallback(),
    );
  }

  Widget _buildFallback() {
    final String content = recognizedContent.trim();

    if (content.isEmpty) {
      return Padding(
        padding: HistoryScreenStyles.previewPadding,
        child: Text(
          _HistoryText.emptyRecognizedContent,
          maxLines: HistoryScreenStyles.previewMaximumLines,
          overflow: TextOverflow.ellipsis,
          style: HistoryScreenStyles.previewTextStyle,
        ),
      );
    }

    return Padding(
      padding: HistoryScreenStyles.previewPadding,
      child: ClipRect(child: _HistoryMathPreview(content: content)),
    );
  }
}

// Short preview of the scan (text or formula) (Maikling silip ng scan)
class _HistoryMathPreview extends StatelessWidget {
  const _HistoryMathPreview({required this.content});

  final String content;

  static final RegExp _mathPattern = RegExp(
    r'\$\$([\s\S]*?)\$\$'
    r'|\$([^$]+?)\$'
    r'|\\\[([\s\S]*?)\\\]'
    r'|\\\(([\s\S]*?)\\\)',
  );

  static final RegExp _mathCommandPattern = RegExp(
    r'\\(?:frac|dfrac|tfrac|sqrt|sum|int|prod|'
    r'leq|geq|neq|approx|times|div|cdot|'
    r'alpha|beta|theta|pi|infty)\b',
  );

  String _prepareFormula(String value) {
    String result = value.trim();

    result = result
        .replaceAll('```latex', '')
        .replaceAll('```math', '')
        .replaceAll('```', '')
        .trim();

    if (result.startsWith(r'$$') && result.endsWith(r'$$')) {
      result = result.substring(2, result.length - 2).trim();
    } else if (result.startsWith(r'$') && result.endsWith(r'$')) {
      result = result.substring(1, result.length - 1).trim();
    } else if (result.startsWith(r'\[') && result.endsWith(r'\]')) {
      result = result.substring(2, result.length - 2).trim();
    } else if (result.startsWith(r'\(') && result.endsWith(r'\)')) {
      result = result.substring(2, result.length - 2).trim();
    }

    return result;
  }

  String _readableFallback(String value) {
    return value
        .replaceAll(r'\leq', '≤')
        .replaceAll(r'\le', '≤')
        .replaceAll(r'\geq', '≥')
        .replaceAll(r'\ge', '≥')
        .replaceAll(r'\neq', '≠')
        .replaceAll(r'\ne', '≠')
        .replaceAll(r'\approx', '≈')
        .replaceAll(r'\times', '×')
        .replaceAll(r'\div', '÷')
        .replaceAll(r'\cdot', '·')
        .replaceAll(r'\pm', '±')
        .replaceAll(r'\pi', 'π')
        .replaceAll(r'\alpha', 'α')
        .replaceAll(r'\beta', 'β')
        .replaceAll(r'\theta', 'θ')
        .replaceAll(r'\infty', '∞')
        .replaceAll(r'\sum', '∑')
        .replaceAll(r'\int', '∫')
        .replaceAll(r'\prod', '∏')
        .replaceAll(r'\left', '')
        .replaceAll(r'\right', '')
        .replaceAll(r'\,', ' ')
        .replaceAll(r'\;', ' ')
        .replaceAll(r'\:', ' ')
        .replaceAll(r'\!', '')
        .trim();
  }

  String _previewContent(String value) {
    final String normalized = value
        .replaceAll('```latex', '')
        .replaceAll('```math', '')
        .replaceAll('```', '')
        .trim();

    // Only preview the first nonempty line.
    for (final String line in normalized.split('\n')) {
      if (line.trim().isNotEmpty) {
        return line.trim();
      }
    }

    return normalized;
  }

  Widget _buildText(String value) {
    return Text(
      _readableFallback(value),
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: HistoryScreenStyles.previewTextStyle,
    );
  }

  Widget _buildFormula(String value) {
    final String formula = _prepareFormula(value);

    if (formula.isEmpty) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: double.infinity,
      height: 38,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: Math.tex(
          formula,
          mathStyle: MathStyle.text,
          textStyle: HistoryScreenStyles.previewTextStyle,
          onErrorFallback: (_) => _buildText(formula),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String previewContent = _previewContent(content);

    if (previewContent.isEmpty) {
      return const SizedBox.shrink();
    }

    final RegExpMatch? match = _mathPattern.firstMatch(previewContent);

    if (match != null) {
      final String formula =
          match.group(1) ??
          match.group(2) ??
          match.group(3) ??
          match.group(4) ??
          '';

      final String precedingText = previewContent
          .substring(0, match.start)
          .trim();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (precedingText.isNotEmpty) _buildText(precedingText),
          if (precedingText.isNotEmpty) const SizedBox(height: 3),
          _buildFormula(formula),
        ],
      );
    }

    final bool looksLikeMath =
        _mathCommandPattern.hasMatch(previewContent) ||
        (RegExp(
              r'^[\s\dA-Za-z()+\-*/^_=<>≤≥≠√×÷.]+$',
            ).hasMatch(previewContent) &&
            RegExp(r'[=<>≤≥≠√^+\-*/]').hasMatch(previewContent));

    if (looksLikeMath) {
      return _buildFormula(previewContent);
    }

    return _buildText(previewContent);
  }
}

/// Placeholder with the same date title, card size and spacing as the
/// history list.
class _HistoryListSkeleton extends StatelessWidget {
  const _HistoryListSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _HistoryText.loadingLabel,
      child: SkeletonScope(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const SizedBox(
              width: double.infinity,
              child: SkeletonLine(
                style: HistoryScreenStyles.groupTitleStyle,
                widthFactor: 0.25,
                baseColor: HistoryScreenStyles.skeletonBaseColor,
                highlightColor: HistoryScreenStyles.skeletonHighlightColor,
              ),
            ),
            const SizedBox(height: HistoryScreenStyles.groupTitleSpacing),
            ...List<Widget>.generate(HistoryScreenStyles.skeletonCardCount, (
              int index,
            ) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == HistoryScreenStyles.skeletonCardCount - 1
                      ? 0
                      : HistoryScreenStyles.cardSpacing,
                ),
                child: const _HistoryCardSkeleton(),
              );
            }, growable: false),
          ],
        ),
      ),
    );
  }
}

class _HistoryCardSkeleton extends StatelessWidget {
  const _HistoryCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: HistoryScreenStyles.cardPadding,
      decoration: const BoxDecoration(
        color: HistoryScreenStyles.cardBackgroundColor,
        borderRadius: HistoryScreenStyles.cardRadius,
        border: HistoryScreenStyles.cardBorder,
        boxShadow: HistoryScreenStyles.cardShadow,
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SkeletonBox(
            width: HistoryScreenStyles.previewWidth,
            height: HistoryScreenStyles.previewHeight,
            borderRadius: HistoryScreenStyles.previewRadius,
            baseColor: HistoryScreenStyles.skeletonBaseColor,
            highlightColor: HistoryScreenStyles.skeletonHighlightColor,
          ),
          SizedBox(width: HistoryScreenStyles.cardContentSpacing),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonLine(
                  style: HistoryScreenStyles.cardTitleStyle,
                  widthFactor: 0.7,
                  baseColor: HistoryScreenStyles.skeletonBaseColor,
                  highlightColor: HistoryScreenStyles.skeletonHighlightColor,
                ),
                SizedBox(height: HistoryScreenStyles.cardMetadataSpacing),
                SkeletonLine(
                  style: HistoryScreenStyles.cardMetadataStyle,
                  widthFactor: 0.45,
                  baseColor: HistoryScreenStyles.skeletonBaseColor,
                  highlightColor: HistoryScreenStyles.skeletonHighlightColor,
                ),
                SizedBox(height: HistoryScreenStyles.cardDateSpacing),
                SkeletonLine(
                  style: HistoryScreenStyles.cardDateStyle,
                  widthFactor: 0.55,
                  baseColor: HistoryScreenStyles.skeletonBaseColor,
                  highlightColor: HistoryScreenStyles.skeletonHighlightColor,
                ),
                SizedBox(height: HistoryScreenStyles.braillePreviewSpacing),
                SkeletonLine(
                  style: HistoryScreenStyles.brailleStyle,
                  widthFactor: 0.85,
                  baseColor: HistoryScreenStyles.skeletonBaseColor,
                  highlightColor: HistoryScreenStyles.skeletonHighlightColor,
                ),
              ],
            ),
          ),
          // Keeps the space of the card's action menu button.
          SizedBox(width: kMinInteractiveDimension),
        ],
      ),
    );
  }
}

class _HistoryStateView extends StatelessWidget {
  const _HistoryStateView({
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
    return Padding(
      padding: HistoryScreenStyles.statePadding,
      child: Column(
        children: <Widget>[
          Icon(
            icon,
            size: HistoryScreenStyles.stateIconSize,
            color: HistoryScreenStyles.primaryColor,
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: HistoryScreenStyles.stateTitleStyle,
          ),
          if (description != null) ...<Widget>[
            const SizedBox(height: 7),
            Text(
              description!,
              textAlign: TextAlign.center,
              style: HistoryScreenStyles.stateDescriptionStyle,
            ),
          ],
          if (actionLabel != null && onActionPressed != null) ...<Widget>[
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onActionPressed,
              style: HistoryScreenStyles.retryButtonStyle,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

// Rename dialog (Dialog ng pagpalit ng pangalan)
class _RenameHistoryDialog extends StatefulWidget {
  const _RenameHistoryDialog({required this.currentTitle});

  final String currentTitle;

  @override
  State<_RenameHistoryDialog> createState() {
    return _RenameHistoryDialogState();
  }
}

class _RenameHistoryDialogState extends State<_RenameHistoryDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = TextEditingController(text: widget.currentTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String title = _controller.text.trim();

    if (title.isEmpty) {
      return;
    }

    Navigator.of(context).pop(title);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(
        borderRadius: HistoryScreenStyles.dialogRadius,
      ),
      title: const Text(
        _HistoryText.renameDialogTitle,
        style: HistoryScreenStyles.dialogTitleStyle,
      ),
      content: TextField(
        scrollPadding: FormKeyboard.scrollPadding,
        controller: _controller,
        autofocus: true,
        maxLength: 150,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          labelText: _HistoryText.renameFieldLabel,
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) {
          _submit();
        },
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text(_HistoryText.cancelLabel),
        ),
        FilledButton(
          onPressed: _submit,
          style: HistoryScreenStyles.retryButtonStyle,
          child: const Text(_HistoryText.saveLabel),
        ),
      ],
    );
  }
}
