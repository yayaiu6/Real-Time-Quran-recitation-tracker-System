import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_great_quran/core/app_state.dart';
import 'package:the_great_quran/ui/widgets/dialogs/dialog_service.dart';

void main() {
  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
  });
  for (final language in AppLanguage.values) {
    testWidgets('model download stays in one dialog in ${language.name}', (
      tester,
    ) async {
      await tester.runAsync(() => AppState.instance.setLanguage(language));
      final isArabic = language == AppLanguage.ar;
      final attempts = <Completer<void>>[];
      late void Function(int, int) reportProgress;
      bool? ready;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  ready = await DialogService.showModelDownload(
                    context,
                    initialize: (callback) {
                      reportProgress = callback;
                      final attempt = Completer<void>();
                      attempts.add(attempt);
                      return attempt.future;
                    },
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final dialog = find.byType(Dialog).evaluate().single;
      final download = find.text(isArabic ? 'تحميل' : 'Download');
      await tester.tap(download);
      await tester.tap(download);
      await tester.pump();
      expect(attempts, hasLength(1));
      expect(find.byType(Dialog).evaluate().single, same(dialog));
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        isNull,
      );

      reportProgress(125, 1000);
      await tester.pump();
      expect(find.text(isArabic ? '١٢٪' : '12%'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .125,
      );

      reportProgress(1000, 1000);
      await tester.pump();
      expect(
        find.text(
          isArabic ? 'جارٍ تجهيز نموذج التلاوة' : 'Preparing recitation model',
        ),
        findsOneWidget,
      );
      expect(find.text(isArabic ? '١٠٠٪' : '100%'), findsNothing);
      expect(ready, isNull);

      attempts.single.completeError(StateError('download failed'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog).evaluate().single, same(dialog));
      await tester.tap(find.text(isArabic ? 'إعادة المحاولة' : 'Retry'));
      await tester.pump();
      expect(attempts, hasLength(2));
      attempts.last.complete();
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(ready, isTrue);
    });
  }
}
