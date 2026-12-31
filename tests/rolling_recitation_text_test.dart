import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/ui/tracking_screen.dart';

void main() {
  test('Arabic dock startup messages are stored as UTF-8', () {
    final dock = File('lib/ui/tracking_screen.dart').readAsStringSync();
    final app = File('lib/main.dart').readAsStringSync();
    expect(dock, contains('جارٍ تهيئة المحرك…'));
    expect(dock, contains('جارٍ تشغيل الميكروفون…'));
    expect(app, contains('اتلُ لتحديد موضعك…'));
  });
  for (final direction in TextDirection.values) {
    testWidgets('keeps newest whole words RTL in $direction', (tester) async {
      Future<void> show(String text) => tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: direction,
            child: Center(
              child: SizedBox(width: 55, child: RollingRecitationText(text)),
            ),
          ),
        ),
      );

      await show('الكلمةالقديمةالطويلة هو');
      final display = find.text('هو');
      expect(display, findsOneWidget);
      expect(tester.widget<Text>(display).textDirection, TextDirection.rtl);
      expect(tester.widget<Text>(display).maxLines, 1);
      await show('الكلمةالقديمةالطويلة الحيۚ');
      expect(display, findsNothing);
      expect(find.text('الحي'), findsOneWidget);
      expect(tester.getSize(find.byType(RollingRecitationText)).height, 20);
    });
  }
}
