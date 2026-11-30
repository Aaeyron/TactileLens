import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/scan/scan_mode_widgets.dart';

Widget _host(Widget child) {
  return MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('privacy notice', () {
    Future<bool> openAndChoose(
      WidgetTester tester,
      Future<void> Function() choose,
    ) async {
      late Future<bool> result;

      await tester.pumpWidget(
        _host(
          Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => result = showOnlinePrivacyNotice(context),
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.text('Online scans are processed by a third-party service.'),
        findsOneWidget,
      );

      await choose();
      await tester.pumpAndSettle();

      return result;
    }

    testWidgets('Continue online accepts', (WidgetTester tester) async {
      expect(
        await openAndChoose(
          tester,
          () => tester.tap(find.text(ScanModeText.continueOnline)),
        ),
        isTrue,
      );
    });

    testWidgets('Not now cancels the scan', (WidgetTester tester) async {
      expect(
        await openAndChoose(
          tester,
          () => tester.tap(find.text(ScanModeText.notNow)),
        ),
        isFalse,
      );
    });

    testWidgets('closing it cancels the scan', (WidgetTester tester) async {
      // A tap outside the dialog, on the barrier.
      expect(
        await openAndChoose(tester, () => tester.tapAt(const Offset(4, 4))),
        isFalse,
      );
    });

    testWidgets('TalkBack reads the notice and both buttons', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        _host(
          Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => showOnlinePrivacyNotice(context),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel(ScanModeText.privacyTitle), findsOneWidget);
      expect(
        find.bySemanticsLabel(ScanModeText.privacyMessage),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.text(ScanModeText.continueOnline)),
        isSemantics(isButton: true, label: ScanModeText.continueOnline),
      );
      expect(
        tester.getSemantics(find.text(ScanModeText.notNow)),
        isSemantics(isButton: true, label: ScanModeText.notNow),
      );

      semantics.dispose();
    });
  });

  group('read-only scan mode label', () {
    testWidgets('signed in: online, one label for screen readers', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();

      await tester.pumpWidget(_host(const ScanModeLabel(isGuest: false)));

      expect(find.text(ScanModeText.modeOnline), findsOneWidget);
      expect(find.text(ScanModeText.modeOnlineDetail), findsOneWidget);
      expect(
        find.bySemanticsLabel(ScanModeText.modeOnlineSemantics),
        findsOneWidget,
      );
      // Read-only: nothing to tap.
      expect(find.byType(InkWell), findsNothing);

      semantics.dispose();
    });

    testWidgets('guest: on this device', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();

      await tester.pumpWidget(_host(const ScanModeLabel(isGuest: true)));

      expect(find.text(ScanModeText.modeOnDevice), findsOneWidget);
      expect(find.text(ScanModeText.guestHint), findsOneWidget);
      expect(
        find.bySemanticsLabel(ScanModeText.modeGuestSemantics),
        findsOneWidget,
      );

      semantics.dispose();
    });
  });
}
