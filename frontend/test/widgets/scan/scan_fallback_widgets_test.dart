import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/models/ai/scan_document_result.dart';
import 'package:mobile/models/ai/scan_processing_mode.dart';
import 'package:mobile/services/ai/ai_service.dart';
import 'package:mobile/widgets/scan/scan_mode_widgets.dart';

const ScanDocumentResult _result = ScanDocumentResult(
  model: 'test',
  pipelineVersion: 'test',
  device: 'test',
  pageCount: 1,
  processingTimeMs: 1,
  blocks: <DocumentBlock>[],
  pages: <DocumentPage>[],
);

const AIServiceException _hourlyLimit = AIServiceException(
  'You have reached the online scan limit for this hour.',
  code: 'scan_hourly_limit',
  statusCode: 429,
  fallbackRecommended: true,
  retryAfter: Duration(minutes: 30),
);

const AIServiceException _unavailable = AIServiceConnectionException(
  'The online OCR service is unavailable.',
  code: 'hosted_ocr_unavailable',
  statusCode: 503,
);

void main() {
  group('which mode processed the scan', () {
    // The fallback label is only reachable with the `hybrid` build mode.
    test('online, on the device, and on the device after a failure', () {
      expect(processedByLabel(_result), ScanModeText.processedOnline);

      expect(
        processedByLabel(
          _result.withProcessingMode(ScanProcessingMode.onDevice),
        ),
        ScanModeText.processedOnDevice,
      );

      expect(
        processedByLabel(
          _result.withProcessingMode(
            ScanProcessingMode.onDevice,
            fellBackFromOnline: true,
          ),
        ),
        ScanModeText.processedOnDeviceAfterOnline,
      );
    });
  });

  group('message after a failed online scan', () {
    test('a scan limit says when online scanning returns', () {
      final ({String title, String message}) text = onlineFailureText(
        _hourlyLimit,
      );

      expect(text.title, ScanModeText.scanLimitTitle);
      expect(
        text.message,
        'You have reached the online scan limit for this hour. Online '
        'scanning is available again in about 30 minutes.',
      );
    });

    test("Baidu's daily quota has its own title", () {
      const AIServiceException quota = AIServiceConnectionException(
        'The online OCR limit for today has been reached.',
        code: 'hosted_ocr_quota',
      );

      final ({String title, String message}) text = onlineFailureText(quota);

      expect(text.title, ScanModeText.hostedQuotaTitle);
      expect(text.message, 'The online OCR limit for today has been reached.');
    });

    test('other failures keep the server message and ask to try again', () {
      final ({String title, String message}) text = onlineFailureText(
        _unavailable,
      );

      expect(text.title, ScanModeText.onlineFailedTitle);
      expect(
        text.message,
        'The online OCR service is unavailable. '
        '${ScanModeText.tryAgainLater}',
      );
    });

    test('nothing offers to scan on this device', () {
      for (final AIServiceException error in <AIServiceException>[
        _hourlyLimit,
        _unavailable,
      ]) {
        expect(
          onlineFailureText(error).message,
          isNot(contains('this device')),
        );
      }
    });

    testWidgets('the dialog has only OK, and TalkBack reads it', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      bool closed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () async {
                  await showOnlineFailedDialog(context, _hourlyLimit);
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(ScanModeText.scanLimitTitle),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(onlineFailureText(_hourlyLimit).message),
        findsOneWidget,
      );
      expect(find.byType(TextButton), findsOneWidget); // only 'open'
      expect(
        tester.getSemantics(find.text(ScanModeText.ok)),
        isSemantics(isButton: true, label: ScanModeText.ok),
      );

      await tester.tap(find.text(ScanModeText.ok));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(find.text(ScanModeText.scanLimitTitle), findsNothing);

      semantics.dispose();
    });
  });
}
