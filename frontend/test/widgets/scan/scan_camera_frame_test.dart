import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/styles/screens/scan/scan_screen_styles.dart';
import 'package:mobile/widgets/scan/scan_camera_frame.dart';

Widget _host({bool disableAnimations = false}) {
  return MediaQuery(
    data: MediaQueryData(
      size: const Size(360, 640),
      disableAnimations: disableAnimations,
    ),
    child: const Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(width: 360, height: 480, child: ScanCameraFrame()),
    ),
  );
}

ScanCameraFramePainter _painter(WidgetTester tester) {
  final CustomPaint paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(ScanCameraFrame),
      matching: find.byType(CustomPaint),
    ),
  );

  return paint.painter! as ScanCameraFramePainter;
}

void main() {
  testWidgets('the opening animation plays once and settles', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host());

    expect(_painter(tester).progress.value, lessThan(1));

    await tester.pumpAndSettle();

    expect(_painter(tester).progress.value, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('no animation when the system asks for fewer animations', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(disableAnimations: true));

    expect(_painter(tester).progress.value, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the frame is decorative: no semantics, no touches', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(ScanCameraFrame),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );

    final HitTestResult result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      result,
      const Offset(180, 240),
      tester.view.viewId,
    );

    final RenderObject frame = tester.renderObject(
      find.descendant(
        of: find.byType(ScanCameraFrame),
        matching: find.byType(CustomPaint),
      ),
    );

    expect(
      result.path.any((HitTestEntry entry) => entry.target == frame),
      isFalse,
    );

    semantics.dispose();
  });

  test('the frame keeps its place on the preview', () {
    const Size size = Size(360, 480);

    expect(
      ScanCameraFramePainter.frameFor(size),
      Rect.fromLTRB(
        ScanScreenStyles.frameHorizontalInset,
        ScanScreenStyles.frameVerticalInset,
        size.width - ScanScreenStyles.frameHorizontalInset,
        size.height - ScanScreenStyles.frameVerticalInset,
      ),
    );

    // A very short preview: the frame still fits.
    final Rect short = ScanCameraFramePainter.frameFor(const Size(360, 100));
    expect(short.top, greaterThanOrEqualTo(0));
    expect(short.bottom, lessThanOrEqualTo(100));
  });
}
