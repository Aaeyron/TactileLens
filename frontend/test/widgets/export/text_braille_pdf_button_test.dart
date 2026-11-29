import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/ai/scan_document_result.dart';
import 'package:mobile/models/braille/braille_mode.dart';
import 'package:mobile/services/export/formula_image_renderer.dart';
import 'package:mobile/styles/widgets/export/text_braille_pdf_button_styles.dart';
import 'package:mobile/widgets/export/text_braille_pdf_button.dart';

const String _sentence = 'Solve for the value of x and the answer.';
const String _sentenceBraille = '⠠⠎⠕⠇⠧⠑⠀⠿⠀⠮⠀⠧⠁⠇⠥⠑⠀⠷⠀⠰⠭⠀⠯⠀⠮⠀⠁⠝⠎⠺⠻⠲';

const List<DocumentPage> _pages = <DocumentPage>[
  DocumentPage(
    pageIndex: 0,
    width: 0,
    height: 0,
    blocks: <DocumentBlock>[
      DocumentBlock(
        id: 0,
        order: 0,
        type: 'text',
        rawContent: _sentence,
        normalizedContent: _sentence,
        boundingBox: <double>[],
        polygonPoints: <List<double>>[],
        isText: true,
        isFormula: false,
        isTable: false,
        tableRows: <List<String>>[],
        brailleContent: _sentenceBraille,
        brailleCode: 'ueb',
        brailleSuccess: true,
        brailleError: '',
      ),
    ],
  ),
];

Future<FormulaImage?> _noFormulas(
  String latex, {
  required bool display,
  required double fontSize,
}) async {
  return null;
}

void main() {
  testWidgets('Share PDF hands a PDF of the content to the share screen', (
    WidgetTester tester,
  ) async {
    final List<({Uint8List bytes, String name})> shared =
        <({Uint8List bytes, String name})>[];
    int printed = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextBraillePdfButton(
            title: 'Lesson 1',
            createdAt: DateTime(2026, 11, 29, 9, 30),
            content: () => const TextBraillePdfContent(
              pages: _pages,
              mode: BrailleMode.contracted,
            ),
            renderFormula: _noFormulas,
            share: (Uint8List bytes, String name) async {
              shared.add((bytes: bytes, name: name));
            },
            print: (Uint8List bytes, String name) async {
              printed++;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text(TextBraillePdfButtonStyles.buttonLabel));
    await tester.pumpAndSettle();

    expect(find.text(TextBraillePdfButtonStyles.shareLabel), findsOneWidget);
    expect(find.text(TextBraillePdfButtonStyles.printLabel), findsOneWidget);

    await tester.tap(find.text(TextBraillePdfButtonStyles.shareLabel));
    // Building the PDF reads fonts and does real work.
    await tester.runAsync(() async {
      for (int i = 0; i < 100 && shared.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();

    expect(shared, hasLength(1));
    expect(printed, 0);
    expect(shared.single.name, 'Lesson_1_20261129_0930.pdf');
    expect(ascii.decode(shared.single.bytes.sublist(0, 5)), '%PDF-');
    expect(find.text(TextBraillePdfButtonStyles.buttonLabel), findsOneWidget);
  });

  testWidgets('nothing is made while the Braille mode is being prepared', (
    WidgetTester tester,
  ) async {
    int shared = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextBraillePdfButton(
            title: 'Lesson 1',
            content: () => null,
            renderFormula: _noFormulas,
            share: (Uint8List bytes, String name) async {
              shared++;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text(TextBraillePdfButtonStyles.buttonLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(TextBraillePdfButtonStyles.shareLabel));
    await tester.pumpAndSettle();

    expect(shared, 0);
  });

  testWidgets('MathTexImageRenderer draws a formula and rejects bad LaTeX', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SizedBox());

    final MathTexImageRenderer renderer = MathTexImageRenderer(
      view: tester.view,
    );

    final ({FormulaImage? good, FormulaImage? bad})? images = await tester
        .runAsync(() async {
          return (
            good: await renderer(
              r'\frac{1}{2}x^{2}+3=7',
              display: true,
              fontSize: 15,
            ),
            bad: await renderer(r'\frac{1', display: true, fontSize: 15),
          );
        });

    expect(images, isNotNull);
    expect(images!.good, isNotNull);
    expect(images.good!.width, greaterThan(20));
    expect(images.good!.height, greaterThan(10));
    expect(ascii.decode(images.good!.png.sublist(1, 4)), 'PNG');
    expect(images.bad, isNull);
  });
}
