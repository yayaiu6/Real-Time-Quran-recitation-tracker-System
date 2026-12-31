import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/core/app_state.dart';
import 'package:the_great_quran/core/highlighting_controller.dart';
import 'package:the_great_quran/mushaf/mushaf_view.dart';
import 'package:the_great_quran/ui/reader/reader_shell.dart';

void main() {
  test(
    'Material branding uses the reader green without recoloring recitation',
    () {
      final colors = AppState.instance.colors;
      expect(colors.primary, const Color(0xff00744e));
      expect(colors.secondary, const Color(0xff006b85));
      expect(colors.currentWord, const Color(0xff8f6c12));
    },
  );

  testWidgets('Mushaf keeps its page viewport without a duplicate page label', (
    tester,
  ) async {
    final page = AppState.instance.currentMushafPage;
    final previous = page.value;
    page.value = 567;
    final controller = HighlightingController();
    addTearDown(() {
      page.value = previous;
      controller.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(home: MushafView(controller: controller, isRecording: false)),
    );
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('٥٦٧'), findsNothing);
  });

  testWidgets('word taps preserve the controls and reader bounds', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ReaderShell(
          header: (_) => const Text('Header'),
          reader: GestureDetector(
            onTap: () => taps++,
            child: const Text('Page'),
          ),
          footer: const SizedBox(height: 104, child: Text('Footer')),
          restoreLabel: 'Show controls',
        ),
      ),
    );
    final viewport = find.byKey(const ValueKey('reader-viewport'));
    final bounds = tester.getRect(viewport);
    await tester.tap(find.text('Page'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('Header').hitTestable(), findsOneWidget);
    expect(tester.getRect(viewport), bounds);
  });

  testWidgets('explicitly hiding controls does not resize the page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: ReaderShell(
          header: (onHideControls) => TextButton(
            onPressed: onHideControls,
            child: const Text('Hide controls'),
          ),
          reader: const Text('Page'),
          footer: const Text('Footer'),
          restoreLabel: 'Show controls',
        ),
      ),
    );
    final viewport = find.byKey(const ValueKey('reader-viewport'));
    final bounds = tester.getRect(viewport);
    await tester.tap(find.text('Hide controls'));
    await tester.pumpAndSettle();
    expect(find.text('Hide controls').hitTestable(), findsNothing);
    expect(tester.getRect(viewport), bounds);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(find.text('Footer').hitTestable(), findsOneWidget);
    expect(tester.getRect(viewport), bounds);
  });
}
