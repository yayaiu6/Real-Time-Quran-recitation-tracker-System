import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/mushaf/continuous_page_strip.dart';

void main() {
  testWidgets('scrolls across variable-height pages in both directions', (
    tester,
  ) async {
    final strip = GlobalKey<ContinuousPageStripState>();
    final positions = <(int, double)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ContinuousPageStrip(
          key: strip,
          initialPage: 5,
          pageCount: 20,
          buildPage: (page) => SizedBox(
            height: page.isEven ? 840 : 730,
            child: Text('Page $page'),
          ),
          onPosition: (page, y) => positions.add((page, y)),
          onScrolling: (_) {},
        ),
      ),
    );
    strip.currentState!.reportPosition();
    expect(positions.last.$1, 5);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(strip.currentState!.reveal(6, 350), isTrue);
    expect(scrollable.position.pixels, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(scrollable.position.pixels, inExclusiveRange(0, 780));
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, closeTo(780, 1));
    strip.currentState!.goToPage(5);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView),
      const Offset(0, -780),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(positions.last.$1, 6);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(positions.last.$1, lessThan(6));
    strip.currentState!.goToPage(18);
    await tester.pumpAndSettle();
    strip.currentState!.reportPosition();
    expect(positions.last.$1, 18);
    expect(strip.currentState!.reveal(18, 200, align: true), isTrue);
    await tester.pumpAndSettle();
    strip.currentState!.reportPosition();
    expect(positions.last.$2, closeTo(201, 1));
  });
}
