import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/ai/scan_document_result.dart';
import 'package:mobile/models/braille/braille_mode.dart';
import 'package:mobile/services/export/formula_image_renderer.dart';
import 'package:mobile/services/export/text_braille_pdf.dart';
import 'package:mobile/widgets/document/document_layout_view.dart';

// Real Liblouis output (en-ueb-g2.ctb with unicode.dis); each space between
// words is one blank cell (U+2800).
const String _sentence = 'Solve for the value of x and the answer.';
const String _sentenceBraille = '⠠⠎⠕⠇⠧⠑⠀⠿⠀⠮⠀⠧⠁⠇⠥⠑⠀⠷⠀⠰⠭⠀⠯⠀⠮⠀⠁⠝⠎⠺⠻⠲';

DocumentBlock _block({
  required String content,
  String braille = '',
  String type = 'text',
  String code = 'ueb',
  bool isFormula = false,
  bool isTable = false,
  List<List<String>> tableRows = const <List<String>>[],
  bool needsReview = false,
  String reviewReason = '',
}) {
  return DocumentBlock(
    id: 0,
    order: 0,
    type: type,
    rawContent: content,
    normalizedContent: content,
    boundingBox: const <double>[],
    polygonPoints: const <List<double>>[],
    isText: !isFormula && !isTable,
    isFormula: isFormula,
    isTable: isTable,
    tableRows: tableRows,
    brailleContent: braille,
    brailleCode: code,
    brailleSuccess: braille.isNotEmpty,
    brailleError: '',
    needsReview: needsReview,
    reviewReason: reviewReason,
  );
}

List<DocumentPage> _pages(List<List<DocumentBlock>> pages) {
  return <DocumentPage>[
    for (int index = 0; index < pages.length; index++)
      DocumentPage(pageIndex: index, width: 0, height: 0, blocks: pages[index]),
  ];
}

/// A 1x1 transparent PNG.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _FakeRenderer {
  final List<({String latex, bool display})> calls =
      <({String latex, bool display})>[];

  bool fail = false;

  Future<FormulaImage?> call(
    String latex, {
    required bool display,
    required double fontSize,
  }) async {
    calls.add((latex: latex, display: display));
    return fail ? null : FormulaImage(png: _png, width: 80, height: 20);
  }
}

/// Builds the PDF and returns it with everything the PDF library printed
/// (it prints a warning for each character no embedded font can draw).
Future<({Uint8List bytes, List<String> printed})> _build({
  required List<DocumentPage> pages,
  required _FakeRenderer renderer,
  BrailleMode mode = BrailleMode.contracted,
  String fallbackText = '',
  String fallbackBraille = '',
}) async {
  final TextBraillePdfFonts fonts = await TextBraillePdfFonts.load();
  final List<String> printed = <String>[];

  final Uint8List bytes = await runZoned(
    () => buildTextBraillePdf(
      title: 'Algebra worksheet',
      pages: pages,
      mode: mode,
      fonts: fonts,
      renderFormula: renderer.call,
      createdAt: DateTime(2026, 11, 29, 17, 5),
      fallbackText: fallbackText,
      fallbackBraille: fallbackBraille,
    ),
    zoneSpecification: ZoneSpecification(
      print: (Zone self, ZoneDelegate parent, Zone zone, String line) {
        printed.add(line);
      },
    ),
  );

  return (bytes: bytes, printed: printed);
}

bool _isPdf(Uint8List bytes) {
  return bytes.length > 1000 && ascii.decode(bytes.sublist(0, 5)) == '%PDF-';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TextBrailleBlockLayout', () {
    test('plain UEB text pairs each word with its Braille', () {
      final TextBrailleBlockLayout layout = TextBrailleBlockLayout.of(
        _block(content: _sentence, braille: _sentenceBraille),
      );

      expect(layout.kind, TextBrailleBlockKind.wordPairs);
      expect(layout.wordLines.single.first, (word: 'Solve', braille: '⠠⠎⠕⠇⠧⠑'));
      expect(layout.wordLines.single, hasLength(9));
    });

    test('a display formula is a formula without delimiters', () {
      final TextBrailleBlockLayout layout = TextBrailleBlockLayout.of(
        _block(
          content: r'x^{2}+3x-4=0',
          braille: '⠭⠘⠆⠐⠬⠒⠭⠤⠲⠀⠨⠅⠀⠼⠴',
          type: 'display_formula',
          code: 'nemeth',
          isFormula: true,
        ),
      );

      expect(layout.kind, TextBrailleBlockKind.formula);
      expect(layout.formula, r'x^{2}+3x-4=0');
    });

    test('a held block has no Braille', () {
      final TextBrailleBlockLayout layout = TextBrailleBlockLayout.of(
        _block(
          content: 'x = ?',
          needsReview: true,
          reviewReason: 'a root',
        ),
      );

      expect(layout.kind, TextBrailleBlockKind.heldForReview);
      expect(layout.braille, isEmpty);
    });

    test('a table block is a table', () {
      final TextBrailleBlockLayout layout = TextBrailleBlockLayout.of(
        _block(
          content: 'x y',
          braille: '⠭⠀⠽',
          isTable: true,
          tableRows: const <List<String>>[
            <String>['x', 'y'],
            <String>['1', '2'],
          ],
        ),
      );

      expect(layout.kind, TextBrailleBlockKind.table);
    });

    test('mixed text splits into readable text and inline formulas', () {
      final List<List<MixedMathSegment>> lines = splitMixedMathContent(
        r'Solve $x^{2}=9$ for x',
      );

      // Spacing around the formula is the screen's, not checked here.
      expect(
        lines.single.map(
          (MixedMathSegment segment) =>
              (text: segment.text.trim(), isFormula: segment.isFormula),
        ),
        <MixedMathSegment>[
          (text: 'Solve', isFormula: false),
          (text: 'x^{2}=9', isFormula: true),
          (text: 'for x', isFormula: false),
        ],
      );
    });
  });

  group('buildTextBraillePdf', () {
    test('writes every kind of block, drawing formulas as math', () async {
      final _FakeRenderer renderer = _FakeRenderer();

      final ({Uint8List bytes, List<String> printed}) pdf = await _build(
        renderer: renderer,
        pages: _pages(<List<DocumentBlock>>[
          <DocumentBlock>[
            _block(content: _sentence, braille: _sentenceBraille),
            _block(
              content: r'\frac{1}{2}x+3=7',
              braille: '⠹⠂⠌⠆⠼⠭⠐⠬⠒⠀⠨⠅⠀⠼⠶',
              type: 'display_formula',
              code: 'nemeth',
              isFormula: true,
            ),
            _block(
              content: r'Find $x^{2}$ when x = 3.',
              braille: '⠠⠋⠔⠙⠀⠭⠘⠆',
            ),
          ],
          <DocumentBlock>[
            _block(
              content: 'x y',
              braille: '⠭⠀⠽',
              isTable: true,
              tableRows: const <List<String>>[
                <String>['x', 'y'],
                <String>['1', '2'],
              ],
            ),
            _block(
              content: 'x = √9',
              needsReview: true,
              reviewReason: 'a root',
            ),
          ],
        ]),
      );

      expect(_isPdf(pdf.bytes), isTrue);
      expect(renderer.calls, <({String latex, bool display})>[
        (latex: r'\frac{1}{2}x+3=7', display: true),
        (latex: r'x^{2}', display: false),
      ]);
      expect(pdf.printed, isEmpty);
    });

    test('writes a formula as readable text when it cannot be drawn', () async {
      final _FakeRenderer renderer = _FakeRenderer()..fail = true;

      final ({Uint8List bytes, List<String> printed}) pdf = await _build(
        renderer: renderer,
        pages: _pages(<List<DocumentBlock>>[
          <DocumentBlock>[
            _block(
              content: r'\sqrt{x}+2=5',
              braille: '⠜⠭⠻⠐⠬⠆⠀⠨⠅⠀⠼⠢',
              type: 'display_formula',
              code: 'nemeth',
              isFormula: true,
            ),
          ],
        ]),
      );

      expect(_isPdf(pdf.bytes), isTrue);
      expect(renderer.calls, hasLength(1));
      expect(pdf.printed, isEmpty);
    });

    test('the embedded fonts draw all 256 Braille cells and math symbols', () async {
      final String allCells = String.fromCharCodes(
        List<int>.generate(256, (int index) => 0x2800 + index),
      );

      final ({Uint8List bytes, List<String> printed}) pdf = await _build(
        renderer: _FakeRenderer(),
        pages: const <DocumentPage>[],
        fallbackText: 'x² + y³ − 4 ≤ 9 ≥ 1 ≠ 2 ± √x × ÷ π ∞ · x₁ ½ ⅓',
        fallbackBraille: allCells,
      );

      expect(_isPdf(pdf.bytes), isTrue);
      expect(pdf.printed, isEmpty);
    });

    test('Braille 1 is named in the PDF header line', () {
      expect(
        TextBraillePdfText.modeLine(BrailleMode.uncontracted, hasNemeth: true),
        'Text in Braille 1 (Spell Out). Math is in Nemeth Braille.',
      );
      expect(
        TextBraillePdfText.modeLine(BrailleMode.contracted, hasNemeth: false),
        'Text in Braille 2 (Contracted).',
      );
    });
  });

  test('Braille wraps between words in the PDF', () {
    expect(brailleForPdf('⠮⠀⠡⠝'), '⠮ ⠡⠝');
  });

  test('the file name is safe and carries the date and time', () {
    final DateTime at = DateTime(2026, 11, 29, 7, 5);

    expect(
      textBraillePdfFileName('Algebra: Lesson 3/4', at),
      'Algebra_Lesson_34_20261129_0705.pdf',
    );
    expect(
      textBraillePdfFileName('  ', at),
      'TactileLens_Text_and_Braille_20261129_0705.pdf',
    );
  });
}
