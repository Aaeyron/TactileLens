// GUIDE: Builds the PDF that shows text and Braille side by side.
// TAGALOG: Gumagawa ng PDF na may text at Braille.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../models/ai/scan_document_result.dart';
import '../../models/braille/braille_mode.dart';
import '../../utils/review_reason_text.dart';
import '../../widgets/document/document_layout_view.dart';
import 'formula_image_renderer.dart';

// Fonts used in the PDF (Mga font sa PDF)
/// The fonts the PDF embeds, so it looks the same on every device and
/// needs no network: Noto Sans for text, Noto Sans Math for math symbols
/// in readable text, Noto Sans Symbols 2 for the Braille cells.
class TextBraillePdfFonts {
  const TextBraillePdfFonts({
    required this.regular,
    required this.bold,
    required this.math,
    required this.braille,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.Font math;
  final pw.Font braille;

  static const String _folder = 'assets/fonts/pdf';

  static TextBraillePdfFonts? _loaded;

  /// The bundled fonts, read once.
  static Future<TextBraillePdfFonts> load() async {
    return _loaded ??= TextBraillePdfFonts(
      regular: await _font('NotoSans-Regular.ttf'),
      bold: await _font('NotoSans-Bold.ttf'),
      math: await _font('NotoSansMath-Regular.ttf'),
      braille: await _font('NotoSansSymbols2-Regular.ttf'),
    );
  }

  static Future<pw.Font> _font(String name) async {
    return pw.Font.ttf(await rootBundle.load('$_folder/$name'));
  }
}

/// Words used in the PDF.
abstract final class TextBraillePdfText {
  static const String subtitle = 'Text and Braille';
  static const String uncontracted = 'Braille 1 (Spell Out)';
  static const String contracted = 'Braille 2 (Contracted)';
  static const String nemethNote = 'Math is in Nemeth Braille.';
  static const String createdWith = 'Created with TactileLens';
  static const String recognizedTextTitle = 'Recognized text';
  static const String brailleTitle = 'Braille';

  static String modeLine(BrailleMode mode, {required bool hasNemeth}) {
    final String text = mode == BrailleMode.uncontracted
        ? uncontracted
        : contracted;

    return hasNemeth ? 'Text in $text. $nemethNote' : 'Text in $text.';
  }

  static String pageLabel(int number) => 'Page $number';

  static String footer(int page, int pages) =>
      '$createdWith  ·  page $page of $pages';
}

// Makes the PDF file name (Pangalan ng PDF file)
/// A file name for [title] made at [createdAt]: letters, digits, dashes
/// and underscores, then the date and time so two PDFs never share a name.
String textBraillePdfFileName(String title, DateTime createdAt) {
  final String safe = title
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9 _-]+'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_');

  final String base = safe.isEmpty ? 'TactileLens_Text_and_Braille' : safe;

  String two(int value) => value.toString().padLeft(2, '0');

  final String stamp =
      '${createdAt.year}${two(createdAt.month)}${two(createdAt.day)}'
      '_${two(createdAt.hour)}${two(createdAt.minute)}';

  return '${base.substring(0, math.min(base.length, 60))}_$stamp.pdf';
}

// Makes blank Braille cells print as spaces (Ginagawang espasyo ang blankong cell)
/// Braille ready for the PDF. Liblouis writes the space between words as
/// the blank cell U+2800; the PDF only wraps lines at real spaces, so each
/// blank cell becomes a space and a line never breaks inside a word.
String brailleForPdf(String braille) => braille.replaceAll('⠀', ' ');

// Main: builds the PDF bytes (Pangunahing paggawa ng PDF)
/// The Text and Braille view of [pages] as a PDF: every block laid out as
/// on screen ([TextBrailleBlockLayout]), with Braille in [mode].
///
/// Pages without Braille per block (older records) get [fallbackText] and
/// [fallbackBraille] as two sections instead.
Future<Uint8List> buildTextBraillePdf({
  required String title,
  required List<DocumentPage> pages,
  required BrailleMode mode,
  required TextBraillePdfFonts fonts,
  required FormulaImageRenderer renderFormula,
  required DateTime createdAt,
  String fallbackText = '',
  String fallbackBraille = '',
}) async {
  final _PdfStyles styles = _PdfStyles(fonts);

  final List<DocumentPage> visiblePages = textBrailleVisiblePages(pages);
  final bool perBlock = TextBrailleLayoutView.canDisplay(visiblePages);

  final bool hasNemeth = visiblePages.any(
    (DocumentPage page) => page.blocks.any(
      (DocumentBlock block) => block.hasBraille && block.isNemethBraille,
    ),
  );

  final List<pw.Widget> body = <pw.Widget>[
    pw.Text(title, style: styles.title),
    pw.SizedBox(height: 4),
    pw.Text(
      '${TextBraillePdfText.subtitle}  ·  ${_date(createdAt)}',
      style: styles.meta,
    ),
    pw.Text(
      TextBraillePdfText.modeLine(mode, hasNemeth: hasNemeth),
      style: styles.meta,
    ),
    pw.SizedBox(height: 10),
    pw.Divider(thickness: 0.6, color: _PdfStyles.rule),
    pw.SizedBox(height: 10),
  ];

  if (perBlock) {
    for (int index = 0; index < visiblePages.length; index++) {
      if (visiblePages.length > 1) {
        body.add(
          pw.Padding(
            padding: pw.EdgeInsets.only(top: index == 0 ? 0 : 14, bottom: 8),
            child: pw.Text(
              TextBraillePdfText.pageLabel(index + 1),
              style: styles.pageLabel,
            ),
          ),
        );
      }

      bool first = true;

      for (final DocumentBlock block in visiblePages[index].blocks) {
        if (!block.hasContent) {
          continue;
        }

        if (!first) {
          body.add(pw.SizedBox(height: 12));
        }

        first = false;

        body.addAll(
          await _blockWidgets(
            TextBrailleBlockLayout.of(block),
            styles,
            renderFormula,
          ),
        );
      }
    }
  } else {
    body.addAll(<pw.Widget>[
      pw.Text(TextBraillePdfText.recognizedTextTitle, style: styles.heading),
      pw.SizedBox(height: 6),
      pw.Text(fallbackText.trim(), style: styles.text),
      pw.SizedBox(height: 16),
      pw.Text(TextBraillePdfText.brailleTitle, style: styles.heading),
      pw.SizedBox(height: 6),
      pw.Text(brailleForPdf(fallbackBraille.trim()), style: styles.braille),
    ]);
  }

  final pw.Document document = pw.Document(
    title: title,
    author: 'TactileLens',
    creator: 'TactileLens',
    subject: TextBraillePdfText.subtitle,
  );

  document.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(48, 44, 48, 40),
        theme: pw.ThemeData.withFont(
          base: fonts.regular,
          bold: fonts.bold,
          fontFallback: <pw.Font>[fonts.math, fonts.braille],
        ),
      ),
      footer: (pw.Context context) {
        return pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 12),
          child: pw.Text(
            TextBraillePdfText.footer(context.pageNumber, context.pagesCount),
            style: styles.footer,
          ),
        );
      },
      build: (pw.Context context) => body,
    ),
  );

  return document.save();
}

// Date text for the PDF (Petsa sa PDF)
String _date(DateTime value) {
  const List<String> months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  return '${months[value.month - 1]} ${value.day}, ${value.year}';
}

/// One block as PDF widgets. Each returned widget is kept whole on a page;
/// word rows are separate widgets so a long paragraph can continue on the
/// next page.
Future<List<pw.Widget>> _blockWidgets(
  TextBrailleBlockLayout layout,
  _PdfStyles styles,
  FormulaImageRenderer renderFormula,
) async {
  final List<pw.Widget> widgets = switch (layout.kind) {
    TextBrailleBlockKind.heldForReview => <pw.Widget>[
      pw.Text(layout.content, style: styles.text),
      pw.SizedBox(height: 6),
      _reviewNote(heldForReviewNote, layout.block.reviewReason, styles),
    ],
    TextBrailleBlockKind.wordPairs => _wordRows(layout.wordLines, styles),
    TextBrailleBlockKind.table => <pw.Widget>[
      _table(layout, styles),
      ..._braille(layout.braille, styles),
    ],
    TextBrailleBlockKind.formula => <pw.Widget>[
      await _formula(layout.formula, styles, renderFormula),
      ..._braille(layout.braille, styles),
    ],
    TextBrailleBlockKind.mixedText => <pw.Widget>[
      await _mixedText(layout.content, styles, renderFormula),
      ..._braille(layout.braille, styles),
    ],
  };

  if (layout.isFlaggedForReview) {
    widgets.addAll(<pw.Widget>[
      pw.SizedBox(height: 6),
      _reviewNote(flaggedForReviewNote, layout.block.reviewReason, styles),
    ]);
  }

  return widgets;
}

/// Each line of words, every word with its Braille directly beneath. A
/// column moves to the next row as a whole.
List<pw.Widget> _wordRows(
  List<List<WordBraillePair>> lines,
  _PdfStyles styles,
) {
  return <pw.Widget>[
    for (int index = 0; index < lines.length; index++)
      pw.Padding(
        padding: pw.EdgeInsets.only(top: index == 0 ? 0 : 6),
        child: pw.Wrap(
          spacing: 10,
          runSpacing: 6,
          children: <pw.Widget>[
            for (final WordBraillePair pair in lines[index])
              pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Text(pair.word, style: styles.text),
                  pw.SizedBox(height: 2),
                  pw.Text(brailleForPdf(pair.braille), style: styles.braille),
                ],
              ),
          ],
        ),
      ),
  ];
}

List<pw.Widget> _braille(String braille, _PdfStyles styles) {
  if (braille.isEmpty) {
    return const <pw.Widget>[];
  }

  return <pw.Widget>[
    pw.SizedBox(height: 4),
    pw.Text(brailleForPdf(braille), style: styles.braille),
  ];
}

Future<pw.Widget> _formula(
  String latex,
  _PdfStyles styles,
  FormulaImageRenderer renderFormula,
) async {
  if (latex.isEmpty) {
    return pw.SizedBox();
  }

  final FormulaImage? image = await renderFormula(
    latex,
    display: true,
    fontSize: _PdfStyles.formulaSize,
  );

  if (image == null) {
    return pw.Text(readableFormulaText(latex), style: styles.formula);
  }

  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4),
    child: pw.Align(
      alignment: pw.Alignment.centerLeft,
      // Never wider than the page; long formulas are scaled down.
      child: pw.ConstrainedBox(
        constraints: pw.BoxConstraints(
          maxWidth: image.width,
          maxHeight: image.height,
        ),
        child: pw.Image(pw.MemoryImage(image.png), fit: pw.BoxFit.contain),
      ),
    ),
  );
}

Future<pw.Widget> _mixedText(
  String content,
  _PdfStyles styles,
  FormulaImageRenderer renderFormula,
) async {
  final List<List<MixedMathSegment>> lines = splitMixedMathContent(content);
  final List<pw.InlineSpan> spans = <pw.InlineSpan>[];

  for (int index = 0; index < lines.length; index++) {
    if (index > 0) {
      spans.add(const pw.TextSpan(text: '\n'));
    }

    for (final MixedMathSegment segment in lines[index]) {
      if (!segment.isFormula) {
        spans.add(pw.TextSpan(text: segment.text));
        continue;
      }

      final FormulaImage? image = await renderFormula(
        segment.text,
        display: false,
        fontSize: _PdfStyles.textSize,
      );

      if (image == null) {
        spans.add(pw.TextSpan(text: readableFormulaText(segment.text)));
        continue;
      }

      spans.add(
        pw.WidgetSpan(
          // Centre the formula on the text line.
          baseline: -(image.height - _PdfStyles.textSize) / 2,
          child: pw.SizedBox(
            width: image.width,
            height: image.height,
            child: pw.Image(pw.MemoryImage(image.png)),
          ),
        ),
      );
    }
  }

  return pw.RichText(
    text: pw.TextSpan(style: styles.text, children: spans),
  );
}

pw.Widget _table(TextBrailleBlockLayout layout, _PdfStyles styles) {
  final List<List<String>> rows = layout.block.tableRows;
  final int columns = rows.fold(
    0,
    (int count, List<String> row) => math.max(count, row.length),
  );

  if (columns == 0) {
    return pw.Text(layout.content, style: styles.text);
  }

  return pw.Table(
    border: pw.TableBorder.all(color: _PdfStyles.rule, width: 0.6),
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    children: <pw.TableRow>[
      for (int rowIndex = 0; rowIndex < rows.length; rowIndex++)
        pw.TableRow(
          decoration: rowIndex == 0
              ? const pw.BoxDecoration(color: _PdfStyles.tableHeader)
              : null,
          children: <pw.Widget>[
            for (int column = 0; column < columns; column++)
              pw.Padding(
                padding: const pw.EdgeInsets.all(5),
                child: pw.Text(
                  column < rows[rowIndex].length ? rows[rowIndex][column] : '',
                  style: rowIndex == 0 ? styles.tableHeaderText : styles.text,
                ),
              ),
          ],
        ),
    ],
  );
}

pw.Widget _reviewNote(String note, String reason, _PdfStyles styles) {
  return pw.Container(
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      color: _PdfStyles.noteBackground,
      border: pw.Border.all(color: _PdfStyles.noteBorder, width: 0.6),
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text(note, style: styles.note),
        if (reason.isNotEmpty)
          pw.Text('Reason: ${plainReviewReason(reason)}', style: styles.meta),
      ],
    ),
  );
}

// Text styles of the PDF (Estilo ng text sa PDF)
class _PdfStyles {
  _PdfStyles(TextBraillePdfFonts fonts)
    : title = pw.TextStyle(font: fonts.bold, fontSize: 18, color: ink),
      heading = pw.TextStyle(font: fonts.bold, fontSize: 13, color: primary),
      pageLabel = pw.TextStyle(font: fonts.bold, fontSize: 11, color: primary),
      meta = pw.TextStyle(font: fonts.regular, fontSize: 9.5, color: muted),
      text = pw.TextStyle(font: fonts.regular, fontSize: textSize, color: ink),
      formula = pw.TextStyle(
        font: fonts.regular,
        fontSize: formulaSize,
        color: ink,
      ),
      tableHeaderText = pw.TextStyle(
        font: fonts.bold,
        fontSize: textSize,
        color: ink,
      ),
      // Braille first in its own font; text font only for spaces.
      braille = pw.TextStyle(
        font: fonts.braille,
        fontSize: brailleSize,
        color: primary,
        lineSpacing: 2,
        fontFallback: <pw.Font>[fonts.regular],
      ),
      note = pw.TextStyle(font: fonts.bold, fontSize: 10, color: ink),
      footer = pw.TextStyle(font: fonts.regular, fontSize: 8.5, color: muted);

  static const double textSize = 12;
  static const double formulaSize = 15;
  static const double brailleSize = 17;

  static const PdfColor ink = PdfColor.fromInt(0xFF1A1C1E);
  static const PdfColor muted = PdfColor.fromInt(0xFF5F6368);
  static const PdfColor primary = PdfColor.fromInt(0xFF003797);
  static const PdfColor rule = PdfColor.fromInt(0xFFC9D3E3);
  static const PdfColor tableHeader = PdfColor.fromInt(0xFFEDF3FB);
  static const PdfColor noteBackground = PdfColor.fromInt(0xFFFFF8E1);
  static const PdfColor noteBorder = PdfColor.fromInt(0xFFE0C068);

  final pw.TextStyle title;
  final pw.TextStyle heading;
  final pw.TextStyle pageLabel;
  final pw.TextStyle meta;
  final pw.TextStyle text;
  final pw.TextStyle formula;
  final pw.TextStyle tableHeaderText;
  final pw.TextStyle braille;
  final pw.TextStyle note;
  final pw.TextStyle footer;
}
