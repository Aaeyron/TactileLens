// GUIDE: Scan result screen: shows the photo, text, Braille, PDF and Save to Materials.
// TAGALOG: Resulta ng scan: litrato, text, Braille, PDF at pag-save sa Materials.

import 'dart:io';

import 'package:image/image.dart' as img;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../widgets/document/document_layout_view.dart';
import 'package:flutter/services.dart';

import '../../models/ai/scan_document_result.dart';
import '../../models/braille/braille_mode.dart';
import '../../models/materials/material_model.dart';
import '../../services/braille/braille_mode_translator.dart';
import '../../services/braille/braille_save_payload.dart';
import '../../services/materials/material_service.dart';
import '../../services/settings/braille_mode_settings.dart';
import '../../widgets/braille/braille_mode_section.dart';
import '../../widgets/braille/braille_mode_selector.dart';
import '../../widgets/scan/scan_mode_widgets.dart';
import '../../styles/screens/scan/scan_result_screen_styles.dart';
import '../../utils/form_keyboard.dart';
import '../../widgets/common/header_braille_dots.dart';
import '../../widgets/export/text_braille_pdf_button.dart';

// All words shown on this screen (Lahat ng salita sa screen)
abstract final class _ScanResultText {
  static const String appBarTitle = 'Scan Result';

  static const String headerDescription =
      'Review recognized content and accessible Braille output.';

  static const String backTooltip = 'Go back';
  static const String newScanLabel = 'New Scan';

  static const String successTitle = 'Scan Successful!';

  static const String successDescription =
      'Your scanned content is ready for review.';

  static const String imageSectionNumber = '1';

  static const String imageSectionTitle = 'Scanned Image';

  static const String contentSectionNumber = '2';

  static const String contentSectionTitle = 'Scanned Content (Preview)';

  static const String brailleSectionNumber = '3';

  static const String brailleSectionTitle = 'Braille Output (Translation)';

  static const String imageErrorText = 'Unable to display the scanned image.';

  static const String contentBlockSeparator = '\n\n';

  static const String brailleUnavailableTitle = 'Braille output unavailable';

  static const String brailleUnavailableDescription =
      'No Braille translation was returned for this scan.';

  static const String brailleTranslationFailedDescription =
      'The recognized content could not be translated into Braille. Please try scanning again.';

  static const String emptyResultTitle = 'No content recognized';

  static const String emptyResultDescription =
      'Try scanning again with clearer lighting and a sharper image.';

  static const String saveMaterialLabel = 'Save to Materials';

  static const String savingMaterialLabel = 'Saving...';

  static const String savedMaterialLabel = 'Saved to Materials';

  static const String saveMaterialTooltip = 'Save this scan to your materials';

  static const String saveDialogTitle = 'Save as Material';

  static const String saveDialogDescription =
      'Enter the material details so you can easily find it later.';

  static const String saveTitleLabel = 'Title';

  static const String saveTitleHint = 'Untitled Scan';

  static const String saveSubjectLabel = 'Subject';

  static const String saveSubjectHint = 'Example: General Algebra';

  static const String saveDescriptionLabel = 'Description (Optional)';

  static const String saveDescriptionHint =
      'Add a short description of this material.';

  static const String defaultMaterialSubject = 'General Algebra';

  static const String defaultMaterialDescription =
      'Scanned General Algebra material.';

  static const String cancelLabel = 'Cancel';

  static const String confirmSaveLabel = 'Save';

  static const String emptyMaterialTitleError = 'Please enter a title.';

  static const String materialSavedMessage = 'Scan saved to your materials.';

  static const String materialSaveFailedMessage =
      'Unable to save this scan to materials.';

  static const String imageSemanticLabel = 'Image processed by PaddleOCR-VL';

  static const String resultSemanticLabel = 'Recognized document content';

  static const String brailleSemanticLabel = 'Braille translation output';

  static const String textAndBrailleSectionTitle = 'Text and Braille';

  static const String pdfTitle = 'TactileLens Scan';

  static const String textAndBrailleSemanticLabel =
      'Recognized text with Braille beneath each word';
}

// Result widget (Widget ng resulta)
class ScanResultScreen extends StatefulWidget {
  const ScanResultScreen({
    super.key,
    required this.result,
    required this.scannedImage,
    this.initialBrailleView,
  });

  final ScanDocumentResult result;
  final File scannedImage;

  /// The default Braille mode, prepared before this screen opened.
  final BrailleModeView? initialBrailleView;

  @override
  State<ScanResultScreen> createState() => _ScanResultScreenState();
}

class _ScanResultScreenState extends State<ScanResultScreen> {
  ScanDocumentResult get result => widget.result;
  File get scannedImage => widget.scannedImage;

  late final List<DocumentPage> _documentPages = result.displayPages;

  final DateTime _scannedAt = DateTime.now();

  /// The Braille mode on screen; Save to Materials follows it. Older
  /// results without per-block Braille stay Braille 2.
  late BrailleModeView _shownBraille =
      widget.initialBrailleView ??
      BrailleModeView(pages: _documentPages, mode: BrailleMode.contracted);

  // Text + Braille with mode switch (Text at Braille na may mode)
  /// Text with its Braille beneath each word, in one section, with the
  /// Braille mode selector.
  Widget _buildTextAndBrailleSection(BuildContext context) {
    return BrailleModeSection(
      pages: _documentPages,
      initialMode:
          widget.initialBrailleView?.mode ??
          BrailleModeSettings.defaultMode.value,
      initialView: widget.initialBrailleView,
      onViewChanged: (BrailleModeView view) {
        // Read when saving; the section rebuilds itself.
        _shownBraille = view;
      },
      selectorLayout: BrailleModeSelectorLayout.buttons,
      builder: (BuildContext context, BrailleModeView? view, Widget selector) {
        return _ResultSection(
          number: _ScanResultText.contentSectionNumber,
          title: _ScanResultText.textAndBrailleSectionTitle,
          actions: <Widget>[selector],
          child: view == null
              ? const BrailleModeLoadingPlaceholder()
              : TextBrailleLayoutView(
                  pages: view.pages,
                  semanticLabel: _ScanResultText.textAndBrailleSemanticLabel,
                ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: ScanResultScreenStyles.backgroundColor,
        body: ListView(
          padding: EdgeInsets.zero,
          physics: const ClampingScrollPhysics(),
          children: <Widget>[
            _buildPageHeader(context),
            Padding(
              padding: ScanResultScreenStyles.screenPadding,
              child: Column(
                children: <Widget>[
                  _buildSuccessBanner(),
                  const SizedBox(height: ScanResultScreenStyles.sectionSpacing),
                  _ResultSection(
                    number: _ScanResultText.imageSectionNumber,
                    title: _ScanResultText.imageSectionTitle,
                    child: _buildImagePreview(),
                  ),
                  const SizedBox(height: ScanResultScreenStyles.sectionSpacing),
                  if (TextBrailleLayoutView.canDisplay(_documentPages))
                    _buildTextAndBrailleSection(context)
                  else ...<Widget>[
                    _ResultSection(
                      number: _ScanResultText.contentSectionNumber,
                      title: _ScanResultText.contentSectionTitle,
                      child: result.hasContent
                          ? _buildRecognizedContent()
                          : _buildEmptyResult(),
                    ),
                    const SizedBox(
                      height: ScanResultScreenStyles.sectionSpacing,
                    ),
                    _ResultSection(
                      number: _ScanResultText.brailleSectionNumber,
                      title: _ScanResultText.brailleSectionTitle,
                      child: result.hasBraille
                          ? _buildBrailleOutput()
                          : _buildBrailleUnavailable(),
                    ),
                  ],
                  if (result.hasContent) ...<Widget>[
                    const SizedBox(
                      height: ScanResultScreenStyles.sectionSpacing,
                    ),
                    TextBraillePdfButton(
                      title: _ScanResultText.pdfTitle,
                      createdAt: _scannedAt,
                      // The Braille mode on screen.
                      content: () => TextBraillePdfContent(
                        pages: _shownBraille.pages,
                        mode: _shownBraille.mode,
                        fallbackText: result.combinedContent,
                        fallbackBraille: result.combinedBraille,
                      ),
                    ),
                    const SizedBox(
                      height: ScanResultScreenStyles.compactSpacing,
                    ),
                    _SaveMaterialButton(
                      result: result,
                      scannedImage: scannedImage,
                      shownBraille: () => _shownBraille,
                    ),
                  ],
                  const SizedBox(height: ScanResultScreenStyles.bottomSpacing),
                ],
              ),
            ),
          ],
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
        ScanResultScreenStyles.headerHorizontalPadding,
        statusBarHeight + ScanResultScreenStyles.headerTopPadding,
        ScanResultScreenStyles.headerHorizontalPadding,
        ScanResultScreenStyles.headerBottomPadding,
      ),
      decoration: const BoxDecoration(
        gradient: ScanResultScreenStyles.headerGradient,
        borderRadius: ScanResultScreenStyles.headerRadius,
      ),
      child: Stack(
        children: <Widget>[
          const Positioned(
            right: ScanResultScreenStyles.headerDecorationRight,
            bottom: ScanResultScreenStyles.headerDecorationBottom,
            child: HeaderBrailleDots(),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconButton(
                    tooltip: _ScanResultText.backTooltip,
                    onPressed: () {
                      Navigator.maybePop(context);
                    },
                    style: ScanResultScreenStyles.backButtonStyle,
                    icon: const Icon(
                      ScanResultScreenStyles.backIcon,
                      size: ScanResultScreenStyles.headerIconSize,
                    ),
                  ),
                  const SizedBox(
                    width: ScanResultScreenStyles.headerBackSpacing,
                  ),
                  const Expanded(
                    child: Text(
                      _ScanResultText.appBarTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ScanResultScreenStyles.appBarTitleStyle,
                    ),
                  ),
                  // Shrinks with large text instead of pushing the row
                  // past the screen edge.
                  Flexible(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.maybePop(context);
                      },
                      icon: const Icon(
                        ScanResultScreenStyles.newScanIcon,
                        size: ScanResultScreenStyles.actionIconSize,
                      ),
                      label: const Text(
                        _ScanResultText.newScanLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: ScanResultScreenStyles.headerActionStyle,
                    ),
                  ),
                ],
              ),
              const SizedBox(
                height: ScanResultScreenStyles.headerDescriptionSpacing,
              ),
              const Padding(
                padding: ScanResultScreenStyles.headerDescriptionPadding,
                child: SizedBox(
                  width: ScanResultScreenStyles.headerDescriptionWidth,
                  child: Text(
                    _ScanResultText.headerDescription,
                    style: ScanResultScreenStyles.headerDescriptionStyle,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBanner() {
    return Container(
      padding: ScanResultScreenStyles.successBannerPadding,
      decoration: const BoxDecoration(
        color: ScanResultScreenStyles.successBackgroundColor,
        borderRadius: ScanResultScreenStyles.cardRadius,
        border: ScanResultScreenStyles.successBorder,
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: ScanResultScreenStyles.successIconContainerSize,
            height: ScanResultScreenStyles.successIconContainerSize,
            decoration: const BoxDecoration(
              color: ScanResultScreenStyles.successIconBackgroundColor,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              ScanResultScreenStyles.successDocumentIcon,
              color: ScanResultScreenStyles.successColor,
              size: ScanResultScreenStyles.successDocumentIconSize,
            ),
          ),
          const SizedBox(width: ScanResultScreenStyles.itemSpacing),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  _ScanResultText.successTitle,
                  style: ScanResultScreenStyles.successTitleStyle,
                ),
                const SizedBox(height: ScanResultScreenStyles.compactSpacing),
                const Text(
                  _ScanResultText.successDescription,
                  style: ScanResultScreenStyles.successDescriptionStyle,
                ),
                const SizedBox(height: ScanResultScreenStyles.compactSpacing),
                // Always says which mode processed the scan.
                Text(
                  processedByLabel(widget.result),
                  style: ScanResultScreenStyles.successDescriptionStyle,
                ),
              ],
            ),
          ),
          const SizedBox(width: ScanResultScreenStyles.compactSpacing),
          const Icon(
            ScanResultScreenStyles.successCheckIcon,
            color: ScanResultScreenStyles.successColor,
            size: ScanResultScreenStyles.successCheckIconSize,
          ),
        ],
      ),
    );
  }

  Widget _buildImagePreview() {
    return _ScannedImagePreview(scannedImage: scannedImage);
  }

  Widget _buildRecognizedContent() {
    return DocumentLayoutView(
      pages: result.pages,
      useBraille: false,
      fallbackText: result.combinedContent,
      fallbackBraille: result.combinedBraille,
      semanticLabel: _ScanResultText.resultSemanticLabel,
    );
  }

  Widget _buildBrailleOutput() {
    return DocumentLayoutView(
      pages: result.pages,
      useBraille: true,
      fallbackText: result.combinedContent,
      fallbackBraille: result.combinedBraille,
      semanticLabel: _ScanResultText.brailleSemanticLabel,
    );
  }

  Widget _buildBrailleUnavailable() {
    final String message = result.hasBrailleErrors
        ? _ScanResultText.brailleTranslationFailedDescription
        : _ScanResultText.brailleUnavailableDescription;

    return Padding(
      padding: ScanResultScreenStyles.emptyResultPadding,
      child: Column(
        children: <Widget>[
          const Icon(
            ScanResultScreenStyles.brailleUnavailableIcon,
            size: ScanResultScreenStyles.brailleUnavailableIconSize,
            color: ScanResultScreenStyles.primaryColor,
          ),
          const SizedBox(height: ScanResultScreenStyles.itemSpacing),
          const Text(
            _ScanResultText.brailleUnavailableTitle,
            textAlign: TextAlign.center,
            style: ScanResultScreenStyles.emptyResultTitleStyle,
          ),
          const SizedBox(height: ScanResultScreenStyles.compactSpacing),
          Text(
            message,
            textAlign: TextAlign.center,
            style: ScanResultScreenStyles.emptyResultDescriptionStyle,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyResult() {
    return const Padding(
      padding: ScanResultScreenStyles.emptyResultPadding,
      child: Column(
        children: <Widget>[
          Icon(
            ScanResultScreenStyles.emptyResultIcon,
            size: ScanResultScreenStyles.emptyResultIconSize,
            color: ScanResultScreenStyles.primaryColor,
          ),
          SizedBox(height: ScanResultScreenStyles.itemSpacing),
          Text(
            _ScanResultText.emptyResultTitle,
            textAlign: TextAlign.center,
            style: ScanResultScreenStyles.emptyResultTitleStyle,
          ),
          SizedBox(height: ScanResultScreenStyles.compactSpacing),
          Text(
            _ScanResultText.emptyResultDescription,
            textAlign: TextAlign.center,
            style: ScanResultScreenStyles.emptyResultDescriptionStyle,
          ),
        ],
      ),
    );
  }
}

// "Save to Materials" button (Button ng pag-save sa Materials)
class _SaveMaterialButton extends StatefulWidget {
  const _SaveMaterialButton({
    required this.result,
    required this.scannedImage,
    required this.shownBraille,
  });

  final ScanDocumentResult result;
  final File scannedImage;

  /// The Braille mode on screen when the user saves.
  final BrailleModeView Function() shownBraille;

  @override
  State<_SaveMaterialButton> createState() => _SaveMaterialButtonState();
}

class _SaveMaterialButtonState extends State<_SaveMaterialButton> {
  final MaterialService _materialService = MaterialService();

  bool _isSaving = false;
  bool _isSaved = false;

  @override
  void dispose() {
    _materialService.dispose();
    super.dispose();
  }

  // Asks for a title then saves (Nagtatanong ng title tapos sine-save)
  Future<void> _saveToMaterials() async {
    if (_isSaving || _isSaved) {
      return;
    }

    final _MaterialDetails? details = await _requestMaterialDetails();

    if (!mounted || details == null) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final String recognizedContent = widget.result.blocks
        .map((DocumentBlock block) => block.normalizedContent.trim())
        .where((String content) => content.isNotEmpty)
        .join(_ScanResultText.contentBlockSeparator);

    // The combined Braille follows the mode on screen; every block keeps
    // its Braille 2 and records the saved mode.
    final BrailleSavePayload braille = BrailleSavePayload.forMaterial(
      widget.result,
      widget.shownBraille(),
    );

    try {
      await _materialService.uploadMaterial(
        file: widget.scannedImage,
        title: details.title,
        subject: details.subject,
        description: details.description,
        sourceType: MaterialModel.scanResultSourceType,
        recognizedContent: recognizedContent,
        brailleContent: braille.brailleContent,
        documentBlocks: braille.documentBlocks,
        documentPages: braille.documentPages,
        modelName: widget.result.model,
        pipelineVersion: widget.result.pipelineVersion,
        processingTimeMs: widget.result.processingTimeMs,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _isSaving = false;
        _isSaved = true;
      });

      _showMessage(_ScanResultText.materialSavedMessage);
    } on MaterialServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isSaving = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isSaving = false;
      });

      _showMessage(_ScanResultText.materialSaveFailedMessage);
    }
  }

  // Opens the title dialog (Binubuksan ang dialog ng title)
  Future<_MaterialDetails?> _requestMaterialDetails() {
    return showGeneralDialog<_MaterialDetails>(
      context: context,
      // A tap outside must not throw away the typed title and details.
      barrierDismissible: FormKeyboard.closeOnTapOutside,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: ScanResultScreenStyles.saveDialogBarrierColor,
      transitionDuration: ScanResultScreenStyles.saveDialogAnimationDuration,
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return const _MaterialDetailsDialog();
          },
      transitionBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final Animation<double> curvedAnimation = CurvedAnimation(
              parent: animation,
              curve: ScanResultScreenStyles.saveDialogEntranceCurve,
              reverseCurve: ScanResultScreenStyles.saveDialogExitCurve,
            );

            final Animation<double> scaleAnimation = Tween<double>(
              begin: ScanResultScreenStyles.saveDialogInitialScale,
              end: 1,
            ).animate(curvedAnimation);

            final Animation<Offset> slideAnimation = Tween<Offset>(
              begin: ScanResultScreenStyles.saveDialogInitialOffset,
              end: Offset.zero,
            ).animate(curvedAnimation);

            return FadeTransition(
              opacity: curvedAnimation,
              child: SlideTransition(
                position: slideAnimation,
                child: ScaleTransition(
                  scale: scaleAnimation,
                  alignment: Alignment.center,
                  child: child,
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
          duration: ScanResultScreenStyles.snackBarDuration,
          behavior: ScanResultScreenStyles.snackBarBehavior,
          backgroundColor: ScanResultScreenStyles.snackBarBackgroundColor,
          margin: ScanResultScreenStyles.snackBarMargin,
          shape: const RoundedRectangleBorder(
            borderRadius: ScanResultScreenStyles.snackBarRadius,
          ),
          content: Text(
            message,
            style: ScanResultScreenStyles.snackBarTextStyle,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final String label = _isSaving
        ? _ScanResultText.savingMaterialLabel
        : _isSaved
        ? _ScanResultText.savedMaterialLabel
        : _ScanResultText.saveMaterialLabel;

    return SizedBox(
      width: double.infinity,
      child: Tooltip(
        message: _ScanResultText.saveMaterialTooltip,
        child: FilledButton.icon(
          onPressed: _isSaving || _isSaved ? null : _saveToMaterials,
          style: ScanResultScreenStyles.saveMaterialButtonStyle,
          icon: _isSaving
              ? const SizedBox(
                  width: ScanResultScreenStyles.saveProgressIndicatorSize,
                  height: ScanResultScreenStyles.saveProgressIndicatorSize,
                  child: CircularProgressIndicator(
                    strokeWidth:
                        ScanResultScreenStyles.saveProgressIndicatorStrokeWidth,
                    color: ScanResultScreenStyles.surfaceColor,
                  ),
                )
              : Icon(
                  _isSaved
                      ? ScanResultScreenStyles.savedMaterialIcon
                      : ScanResultScreenStyles.saveMaterialIcon,
                  size: ScanResultScreenStyles.saveMaterialIconSize,
                ),
          label: Text(label),
        ),
      ),
    );
  }
}

// Title and description typed by user (Title at description)
class _MaterialDetails {
  const _MaterialDetails({
    required this.title,
    required this.subject,
    required this.description,
  });

  final String title;
  final String subject;
  final String description;
}

// The title dialog (Dialog ng title)
class _MaterialDetailsDialog extends StatefulWidget {
  const _MaterialDetailsDialog();

  @override
  State<_MaterialDetailsDialog> createState() => _MaterialDetailsDialogState();
}

class _MaterialDetailsDialogState extends State<_MaterialDetailsDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _subjectController;
  late final TextEditingController _descriptionController;

  String? _titleError;

  @override
  void initState() {
    super.initState();

    _titleController = TextEditingController();

    _subjectController = TextEditingController();

    _descriptionController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    final String title = _titleController.text.trim();

    final String enteredSubject = _subjectController.text.trim();

    final String enteredDescription = _descriptionController.text.trim();

    final String subject = enteredSubject.isEmpty
        ? _ScanResultText.defaultMaterialSubject
        : enteredSubject;

    final String description = enteredDescription.isEmpty
        ? _ScanResultText.defaultMaterialDescription
        : enteredDescription;

    if (title.isEmpty) {
      setState(() {
        _titleError = _ScanResultText.emptyMaterialTitleError;
      });

      return;
    }

    Navigator.of(context).pop(
      _MaterialDetails(
        title: title,
        subject: subject,
        description: description,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(
        borderRadius: ScanResultScreenStyles.saveDialogRadius,
      ),
      title: const Text(
        _ScanResultText.saveDialogTitle,
        style: ScanResultScreenStyles.saveDialogTitleStyle,
      ),
      contentPadding: ScanResultScreenStyles.saveDialogContentPadding,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              _ScanResultText.saveDialogDescription,
              style: ScanResultScreenStyles.saveDialogDescriptionStyle,
            ),
            const SizedBox(
              height: ScanResultScreenStyles.saveDialogFieldSpacing,
            ),
            TextField(
              scrollPadding: FormKeyboard.scrollPadding,
              controller: _titleController,
              autofocus: true,
              maxLength: ScanResultScreenStyles.maximumMaterialTitleLength,
              textInputAction: TextInputAction.next,
              style: ScanResultScreenStyles.saveInputTextStyle,
              decoration: ScanResultScreenStyles.saveTitleInputDecoration
                  .copyWith(
                    labelText: _ScanResultText.saveTitleLabel,
                    hintText: _ScanResultText.saveTitleHint,
                    errorText: _titleError,
                  ),
              onChanged: (_) {
                if (_titleError == null) {
                  return;
                }

                setState(() {
                  _titleError = null;
                });
              },
            ),
            const SizedBox(
              height: ScanResultScreenStyles.saveDialogFieldSpacing,
            ),
            TextField(
              scrollPadding: FormKeyboard.scrollPadding,
              controller: _subjectController,
              maxLength: ScanResultScreenStyles.maximumMaterialSubjectLength,
              textInputAction: TextInputAction.next,
              style: ScanResultScreenStyles.saveInputTextStyle,
              decoration: ScanResultScreenStyles.saveSubjectInputDecoration
                  .copyWith(
                    labelText: _ScanResultText.saveSubjectLabel,
                    hintText: _ScanResultText.saveSubjectHint,
                  ),
            ),
            const SizedBox(
              height: ScanResultScreenStyles.saveDialogFieldSpacing,
            ),
            TextField(
              scrollPadding: FormKeyboard.scrollPadding,
              controller: _descriptionController,
              maxLength:
                  ScanResultScreenStyles.maximumMaterialDescriptionLength,
              minLines: 2,
              maxLines: 4,
              textInputAction: TextInputAction.newline,
              style: ScanResultScreenStyles.saveInputTextStyle,
              decoration: ScanResultScreenStyles.saveDescriptionInputDecoration
                  .copyWith(
                    labelText: _ScanResultText.saveDescriptionLabel,
                    hintText: _ScanResultText.saveDescriptionHint,
                  ),
            ),
          ],
        ),
      ),
      actionsPadding: ScanResultScreenStyles.saveDialogActionsPadding,
      actions: <Widget>[
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          style: ScanResultScreenStyles.saveDialogCancelStyle,
          child: const Text(_ScanResultText.cancelLabel),
        ),
        FilledButton(
          onPressed: _submit,
          style: ScanResultScreenStyles.saveDialogConfirmStyle,
          child: const Text(_ScanResultText.confirmSaveLabel),
        ),
      ],
    );
  }
}

// Section card (Card ng seksyon)
class _ResultSection extends StatelessWidget {
  const _ResultSection({
    required this.number,
    required this.title,
    required this.child,
    this.actions = const <Widget>[],
  });

  final String number;
  final String title;
  final Widget child;

  /// Several actions, shown in a wrapping row under the title so they
  /// still fit at large system font sizes.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: ScanResultScreenStyles.sectionCardPadding,
      decoration: const BoxDecoration(
        color: ScanResultScreenStyles.surfaceColor,
        borderRadius: ScanResultScreenStyles.cardRadius,
        border: ScanResultScreenStyles.cardBorder,
        boxShadow: ScanResultScreenStyles.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: ScanResultScreenStyles.sectionNumberSize,
                height: ScanResultScreenStyles.sectionNumberSize,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: ScanResultScreenStyles.primaryColor,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  number,
                  style: ScanResultScreenStyles.sectionNumberStyle,
                ),
              ),
              const SizedBox(width: ScanResultScreenStyles.itemSpacing),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: ScanResultScreenStyles.sectionTitleStyle,
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(height: ScanResultScreenStyles.compactSpacing),
            Wrap(
              spacing: ScanResultScreenStyles.compactSpacing,
              runSpacing: ScanResultScreenStyles.compactSpacing,
              children: actions,
            ),
          ],
          const SizedBox(height: ScanResultScreenStyles.sectionHeaderSpacing),
          child,
        ],
      ),
    );
  }
}

// Background job: reads the photo size (Sa background: laki ng litrato)
/// Runs in a background isolate: returns the EXIF-corrected image size.
Size? _readOrientedImageSizeInBackground(String path) {
  final img.Image? decodedImage = img.decodeImage(File(path).readAsBytesSync());

  if (decodedImage == null) {
    return null;
  }

  final img.Image orientedImage = img.bakeOrientation(decodedImage);

  return Size(orientedImage.width.toDouble(), orientedImage.height.toDouble());
}

// Shows the scanned photo (Ipinapakita ang litrato)
class _ScannedImagePreview extends StatefulWidget {
  const _ScannedImagePreview({required this.scannedImage});

  final File scannedImage;

  @override
  State<_ScannedImagePreview> createState() {
    return _ScannedImagePreviewState();
  }
}

class _ScannedImagePreviewState extends State<_ScannedImagePreview> {
  late Future<Size> _imageSizeFuture;

  @override
  void initState() {
    super.initState();

    _imageSizeFuture = _readOrientedImageSize();
  }

  @override
  void didUpdateWidget(covariant _ScannedImagePreview oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.scannedImage.path != widget.scannedImage.path) {
      _imageSizeFuture = _readOrientedImageSize();
    }
  }

  Future<Size> _readOrientedImageSize() async {
    if (!await widget.scannedImage.exists()) {
      throw const FormatException('The scanned image could not be found.');
    }

    // The full decode only provides the size, so keep it off the UI isolate.
    final Size? imageSize = await compute(
      _readOrientedImageSizeInBackground,
      widget.scannedImage.path,
    );

    if (imageSize == null) {
      throw const FormatException('The scanned image could not be decoded.');
    }

    return imageSize;
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: _ScanResultText.imageSemanticLabel,
      child: FutureBuilder<Size>(
        future: _imageSizeFuture,
        builder: (BuildContext context, AsyncSnapshot<Size> snapshot) {
          if (snapshot.hasError) {
            return const SizedBox(
              height: ScanResultScreenStyles.imageLoadingHeight,
              child: _ImageErrorState(),
            );
          }

          final Size? imageSize = snapshot.data;

          if (imageSize == null || imageSize.isEmpty) {
            return const SizedBox(
              height: ScanResultScreenStyles.imageLoadingHeight,
              child: Center(
                child: CircularProgressIndicator(
                  color: ScanResultScreenStyles.primaryColor,
                ),
              ),
            );
          }

          final double aspectRatio = imageSize.width / imageSize.height;

          return Align(
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxHeight: ScanResultScreenStyles.maximumImagePreviewHeight,
              ),
              child: AspectRatio(
                aspectRatio: aspectRatio,
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: ScanResultScreenStyles.imagePreviewBackgroundColor,
                    borderRadius: ScanResultScreenStyles.imagePreviewRadius,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.file(
                    widget.scannedImage,
                    key: ValueKey<String>(widget.scannedImage.path),
                    // The preview is never wider than the screen.
                    cacheWidth:
                        (MediaQuery.sizeOf(context).width *
                                MediaQuery.devicePixelRatioOf(context))
                            .round(),
                    fit: ScanResultScreenStyles.imagePreviewFit,
                    alignment: Alignment.center,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder:
                        (
                          BuildContext context,
                          Object error,
                          StackTrace? stackTrace,
                        ) {
                          return const _ImageErrorState();
                        },
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// Shown if the photo cannot load (Kapag hindi ma-load)
class _ImageErrorState extends StatelessWidget {
  const _ImageErrorState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: ScanResultScreenStyles.emptyResultPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              ScanResultScreenStyles.imageErrorIcon,
              size: ScanResultScreenStyles.imageErrorIconSize,
              color: ScanResultScreenStyles.primaryColor,
            ),
            SizedBox(height: ScanResultScreenStyles.itemSpacing),
            Text(
              _ScanResultText.imageErrorText,
              textAlign: TextAlign.center,
              style: ScanResultScreenStyles.emptyResultDescriptionStyle,
            ),
          ],
        ),
      ),
    );
  }
}
