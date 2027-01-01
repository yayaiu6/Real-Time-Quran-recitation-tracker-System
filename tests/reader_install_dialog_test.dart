import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_great_quran/core/app_state.dart';
import 'package:the_great_quran/core/pwa_install.dart';
import 'package:the_great_quran/ui/reader/reader_install_dialog.dart';

Future<void> openDialog(
  WidgetTester tester, {
  required InstallPlatform platform,
  bool manual = false,
  Future<String> Function()? prompt,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => ReaderInstallDialog(
              platform: platform,
              initiallyShowingGuide: manual,
              canPrompt: () => prompt != null,
              prompt: prompt ?? () async => 'unavailable',
            ),
          ),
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
    // This project uses tests/ rather than Flutter's test/ directory.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    await AppState.instance.setLanguage(AppLanguage.en);
  });

  testWidgets('Apple invitation opens a localized guide on the same route', (
    tester,
  ) async {
    await openDialog(tester, platform: InstallPlatform.ipad);
    expect(find.text('Use it offline'), findsOneWidget);
    await tester.ensureVisible(find.text('How to add the app'));
    await tester.tap(find.text('How to add the app'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.textContaining('Open as Web App'), findsOneWidget);
    await AppState.instance.setLanguage(AppLanguage.ar);
    await tester.pumpAndSettle();
    final heading = find.text('إضافة التطبيق إلى الشاشة الرئيسية');
    expect(heading, findsOneWidget);
    expect(Directionality.of(tester.element(heading)), TextDirection.rtl);
  });

  testWidgets('native cancellation dismisses the invitation after one click', (
    tester,
  ) async {
    var prompts = 0;
    await openDialog(
      tester,
      platform: InstallPlatform.android,
      prompt: () async {
        prompts++;
        return 'dismissed';
      },
    );
    await tester.ensureVisible(find.text('Add app'));
    await tester.tap(find.text('Add app'));
    expect(prompts, 1);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('clipboard failure exposes the selectable canonical URL', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(code: 'denied');
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await openDialog(
      tester,
      platform: InstallPlatform.appleEmbedded,
      manual: true,
    );
    await tester.ensureVisible(find.text('Copy link'));
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      'https://quran-tarteel.pages.dev/',
    );
  });

  testWidgets('narrow guide with large text stays scrollable and dismissible', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 430);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openDialog(tester, platform: InstallPlatform.iphone, manual: true);
    await tester.ensureVisible(find.text('Close'));
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
