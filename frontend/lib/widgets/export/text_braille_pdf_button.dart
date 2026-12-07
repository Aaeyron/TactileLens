// GUIDE: Button to share or print the text + Braille PDF.
// TAGALOG: Button para i-share o i-print ang PDF.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../models/ai/scan_document_result.dart';
import '../../models/braille/braille_mode.dart';
import '../../services/export/formula_image_renderer.dart';
import '../../services/export/text_braille_pdf.dart';
import '../../styles/widgets/export/text_braille_pdf_button_styles.dart';

// What goes into the PDF (Laman ng PDF)
/// What the PDF shows: the pages and Braille mode on screen.
class TextBraillePdfContent {
  const TextBraillePdfContent({
    required this.pages,
    required this.mode,
    this.fallbackText = '',
    this.fallbackBraille = '',
  });

  final List<DocumentPage> pages;
  final BrailleMode mode;

  /// For records without Braille per block.
  final String fallbackText;
  final String fallbackBraille;
}

/// Hands a finished PDF to the user.
typedef PdfDelivery = Future<void> Function(Uint8List bytes, String fileName);

// The PDF button (Ang PDF button)
/// "Save as PDF": makes a PDF of the Text and Braille view and lets the
/// user share it or print it (Android's print screen can also save it as
/// a PDF file).
class TextBraillePdfButton extends StatefulWidget {
  const TextBraillePdfButton({
    super.key,
    required this.title,
    required this.content,
    this.createdAt,
    this.renderFormula,
    this.share = _sharePdf,
    this.print = _printPdf,
  });

  /// The PDF's title and file name.
  final String title;

  /// Read when the user asks for the PDF, so it follows the Braille mode on
  /// screen. Null while that mode is still being prepared.
  final TextBraillePdfContent? Function() content;

  /// Shown under the title; now when null.
  final DateTime? createdAt;

  /// Draws formulas; the screen's math renderer when null.
  final FormulaImageRenderer? renderFormula;

  final PdfDelivery share;
  final PdfDelivery print;

  // Share the PDF (I-share)
  static Future<void> _sharePdf(Uint8List bytes, String fileName) async {
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  }

  // Print the PDF (I-print)
  static Future<void> _printPdf(Uint8List bytes, String fileName) async {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: fileName);
  }

  @override
  State<TextBraillePdfButton> createState() => _TextBraillePdfButtonState();
}

enum _PdfAction { share, print }

class _TextBraillePdfButtonState extends State<TextBraillePdfButton> {
  bool _isPreparing = false;

  // Asks share or print, then builds the PDF (Tanong kung share o print, tapos gagawa ng PDF)
  Future<void> _start() async {
    if (_isPreparing) {
      return;
    }

    final _PdfAction? action = await showModalBottomSheet<_PdfAction>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => const _PdfActionSheet(),
    );

    if (!mounted || action == null) {
      return;
    }

    final TextBraillePdfContent? content = widget.content();

    if (content == null) {
      return;
    }

    setState(() {
      _isPreparing = true;
    });

    try {
      final FormulaImageRenderer renderFormula =
          widget.renderFormula ??
          MathTexImageRenderer(view: View.of(context)).call;

      final DateTime createdAt = widget.createdAt ?? DateTime.now();

      final Uint8List bytes = await buildTextBraillePdf(
        title: widget.title,
        pages: content.pages,
        mode: content.mode,
        fonts: await TextBraillePdfFonts.load(),
        renderFormula: renderFormula,
        createdAt: createdAt,
        fallbackText: content.fallbackText,
        fallbackBraille: content.fallbackBraille,
      );

      final String fileName = textBraillePdfFileName(widget.title, createdAt);

      // The spinner stops before the share or print screen opens.
      if (mounted) {
        setState(() {
          _isPreparing = false;
        });
      }

      await switch (action) {
        _PdfAction.share => widget.share(bytes, fileName),
        _PdfAction.print => widget.print(bytes, fileName),
      };
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(TextBraillePdfButtonStyles.failedMessage),
          ),
        );
    } finally {
      if (mounted && _isPreparing) {
        setState(() {
          _isPreparing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Tooltip(
        message: TextBraillePdfButtonStyles.buttonTooltip,
        child: OutlinedButton.icon(
          onPressed: _isPreparing ? null : _start,
          style: TextBraillePdfButtonStyles.buttonStyle,
          icon: _isPreparing
              ? const SizedBox(
                  width: TextBraillePdfButtonStyles.progressSize,
                  height: TextBraillePdfButtonStyles.progressSize,
                  child: CircularProgressIndicator(
                    strokeWidth: TextBraillePdfButtonStyles.progressStrokeWidth,
                  ),
                )
              : const Icon(
                  TextBraillePdfButtonStyles.pdfIcon,
                  size: TextBraillePdfButtonStyles.iconSize,
                ),
          label: Text(
            _isPreparing
                ? TextBraillePdfButtonStyles.preparingLabel
                : TextBraillePdfButtonStyles.buttonLabel,
          ),
        ),
      ),
    );
  }
}

// Share / Print choice sheet (Pagpipilian)
class _PdfActionSheet extends StatelessWidget {
  const _PdfActionSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: TextBraillePdfButtonStyles.sheetPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: TextBraillePdfButtonStyles.sheetTitlePadding,
              child: Semantics(
                header: true,
                child: const Text(
                  TextBraillePdfButtonStyles.sheetTitle,
                  style: TextBraillePdfButtonStyles.sheetTitleStyle,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(
                TextBraillePdfButtonStyles.shareIcon,
                color: TextBraillePdfButtonStyles.primaryColor,
              ),
              title: const Text(TextBraillePdfButtonStyles.shareLabel),
              subtitle: const Text(TextBraillePdfButtonStyles.shareDescription),
              onTap: () => Navigator.pop(context, _PdfAction.share),
            ),
            ListTile(
              leading: const Icon(
                TextBraillePdfButtonStyles.printIcon,
                color: TextBraillePdfButtonStyles.primaryColor,
              ),
              title: const Text(TextBraillePdfButtonStyles.printLabel),
              subtitle: const Text(TextBraillePdfButtonStyles.printDescription),
              onTap: () => Navigator.pop(context, _PdfAction.print),
            ),
          ],
        ),
      ),
    );
  }
}
