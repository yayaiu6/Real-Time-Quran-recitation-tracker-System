import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/ui/reader/reader_index.dart';

void main() {
  testWidgets('an unavailable atlas has an explicit failure state', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showReaderIndex(
              context,
              isArabic: false,
              atlas: null,
              currentPage: 19,
              currentSurah: 2,
              bookmarks: {},
              selection: ReaderIndexSelection(),
            ),
            child: const Text('Open index'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open index'));
    await tester.pumpAndSettle();
    expect(find.text('Chapter and part data is unavailable'), findsOneWidget);
  });

  testWidgets('bookmarks share the Quran sort order and return a page', (
    tester,
  ) async {
    ReaderIndexTarget? target;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              target = await showReaderIndex(
                context,
                isArabic: false,
                atlas: null,
                currentPage: 19,
                currentSurah: 2,
                bookmarks: {19, 2},
                selection: ReaderIndexSelection(),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookmarks'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Page 2')).dy,
      lessThan(tester.getTopLeft(find.text('Page 19').last).dy),
    );
    await tester.tap(find.text('Ascending'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Page 2')).dy,
      greaterThan(tester.getTopLeft(find.text('Page 19').last).dy),
    );
    await tester.tap(find.text('Page 2'));
    await tester.pumpAndSettle();
    expect(target, (page: 2, ayah: null));
  });

  testWidgets('Arabic index uses RTL tabs and Escape dismisses the sheet', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showReaderIndex(
              context,
              isArabic: true,
              atlas: null,
              currentPage: 19,
              currentSurah: 2,
              bookmarks: {},
              selection: ReaderIndexSelection(),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    for (final label in ['السور', 'الأجزاء', 'العلامات']) {
      expect(
        DefaultTextStyle.of(tester.element(find.text(label))).style.fontFamily,
        'cairo',
      );
    }
    expect(
      tester.getCenter(find.text('السور')).dx,
      greaterThan(tester.getCenter(find.text('العلامات')).dx),
    );
    await tester.tap(find.text('العلامات'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لا توجد علامات بعد'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('الفهرس'), findsNothing);
  });

  testWidgets('index fades and rises over 220 ms', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showReaderIndex(
              context,
              isArabic: false,
              atlas: null,
              currentPage: 19,
              currentSurah: 2,
              bookmarks: {},
              selection: ReaderIndexSelection(),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    final transition = find.ancestor(
      of: find.text('Index'),
      matching: find.byWidgetPredicate(
        (widget) => widget is Opacity && widget.child is Transform,
      ),
    );
    final halfway = tester.widget<Opacity>(transition);
    final progress = Curves.easeOut.transform(.5);
    expect(halfway.opacity, closeTo(progress, .001));
    final move = halfway.child! as Transform;
    expect(move.transform.storage[13], closeTo(40 * (1 - progress), .01));
    await tester.pump(const Duration(milliseconds: 110));
    expect(tester.widget<Opacity>(transition).opacity, 1);
    await tester.tap(find.byTooltip('Close index'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect(tester.widget<Opacity>(transition).opacity, closeTo(progress, .001));
    await tester.pumpAndSettle();
    expect(find.text('Index'), findsNothing);
  });
}
