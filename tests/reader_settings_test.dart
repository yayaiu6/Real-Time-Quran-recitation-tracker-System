import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_great_quran/core/app_state.dart';
import 'package:the_great_quran/ui/reader/reader_settings_sheet.dart';
import 'package:the_great_quran/ui/widgets/dialogs/tajweed_rules_dialog.dart';

Future<void> _open(
  WidgetTester tester,
  void Function(BuildContext) show,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => show(context),
          child: const Text('Open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    // The repository keeps its Flutter tests in tests/ rather than test/.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    await AppState.instance.setLanguage(AppLanguage.en);
    await AppState.instance.setContinuousReading(false);
    AppState.instance.setTajweedConfig(AppState.defaultTajweedConfig);
  });

  testWidgets(
    'language switches in place and reading controls stay in Settings',
    (tester) async {
      await _open(tester, showReaderSettings);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Reading mode'), findsOneWidget);
      expect(find.text('Tajweed Rules'), findsOneWidget);
      expect(find.text('Voice search'), findsNothing);
      expect(find.text('Recite this page'), findsNothing);
      expect(find.text('Hide controls'), findsNothing);
      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();
      expect(find.text('الإعدادات'), findsOneWidget);
      expect(
        tester.getCenter(find.text('العربية')).dx,
        greaterThan(tester.getCenter(find.text('English')).dx),
      );
      expect(AppState.instance.languageNotifier.value, AppLanguage.ar);
    },
  );

  testWidgets('continuous reading and its size persist independently', (
    tester,
  ) async {
    final app = AppState.instance;
    await _open(tester, showReaderSettings);
    expect(app.continuousReading.value, isFalse);
    expect(find.text('Text size'), findsNothing);
    await tester.tap(find.text('Continuous'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Largest'));
    await tester.tap(find.text('Largest'));
    await tester.pumpAndSettle();
    await app.load();
    expect(app.continuousReading.value, isTrue);
    expect(app.readingTextSize.value, 3);
    await app.setContinuousReading(false);
    expect(app.readingTextSize.value, 3);
  });

  testWidgets('seven rule switches keep their defaults and apply on Start', (
    tester,
  ) async {
    await _open(tester, TajweedRulesDialog.show);
    final toggles = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.toggled != null,
    );
    expect(toggles, findsNWidgets(8));
    final enabled = tester
        .widgetList<Semantics>(toggles)
        .where((widget) => widget.properties.toggled == true);
    expect(enabled.length, 1);
    await tester.tap(find.text('Madd (Elongations)'));
    await tester.pumpAndSettle();
    expect(AppState.instance.tajweedConfig.checkMadd, isFalse);
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(AppState.instance.tajweedConfig.checkMadd, isTrue);
    expect(AppState.instance.tajweedConfig.checkTashkeel, isTrue);
    expect(AppState.instance.tajweedConfig.checkQalqalah, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool('tajweed_check_madd'),
      isTrue,
    );
    AppState.instance.dismissBanner();
  });
}
