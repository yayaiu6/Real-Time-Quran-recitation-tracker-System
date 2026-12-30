import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';

import 'package:the_great_quran/ui/reader/reader_search.dart';

Future<void> _open(
  WidgetTester tester, {
  ReaderSearchVoice? voice,
  bool arabic = false,
  ValueChanged<int>? onPage,
  void Function(int, int, bool)? onVerse,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showReaderSearch(
            context,
            isArabic: arabic,
            voice: voice,
            startWithVoice: false,
            onPage: onPage ?? (_) {},
            onSelect: (surah, ayah, {required fromVoice}) =>
                onVerse?.call(surah, ayah, fromVoice),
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
  testWidgets('Arabic page search submits a canonical page number', (
    tester,
  ) async {
    int? page;
    await _open(tester, arabic: true, onPage: (value) => page = value);
    await tester.enterText(find.byType(TextField), '١٩');
    await tester.pump();
    expect(find.text('صفحة ١٩'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(page, 19);
  });

  testWidgets('closing Search cancels pending microphone startup', (
    tester,
  ) async {
    final startup = Completer<bool>();
    final active = ValueNotifier(false);
    final preparing = ValueNotifier(false);
    final results = ValueNotifier<VoiceSearchResult?>(null);
    var starts = 0;
    var cancels = 0;
    await _open(
      tester,
      voice: (
        active: active,
        preparing: preparing,
        results: results,
        start: () {
          starts++;
          return startup.future;
        },
        finish: () async {},
        cancel: () async {
          cancels++;
        },
      ),
    );
    await tester.tap(find.byTooltip('Voice search'));
    await tester.pump();
    expect(starts, 1);
    expect(find.text('Preparing voice search…'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(cancels, 1);
    startup.complete(false);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('typing leaves voice search and keeps the same search page', (
    tester,
  ) async {
    final active = ValueNotifier(false);
    final preparing = ValueNotifier(false);
    final results = ValueNotifier<VoiceSearchResult?>(null);
    var cancels = 0;
    await _open(
      tester,
      voice: (
        active: active,
        preparing: preparing,
        results: results,
        start: () async {
          active.value = true;
          return true;
        },
        finish: () async => active.value = false,
        cancel: () async {
          cancels++;
          active.value = false;
        },
      ),
    );
    await tester.tap(find.byTooltip('Voice search'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Listening'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '19');
    await tester.pumpAndSettle();
    expect(cancels, 1);
    expect(find.text('Page 19'), findsOneWidget);
    expect(find.byTooltip('Voice search'), findsOneWidget);
  });

  testWidgets('a voice match only navigates when selected in Search', (
    tester,
  ) async {
    final active = ValueNotifier(false);
    final preparing = ValueNotifier(false);
    final results = ValueNotifier<VoiceSearchResult?>(null);
    (int, int, bool)? selection;
    await _open(
      tester,
      onVerse: (surah, ayah, fromVoice) => selection = (surah, ayah, fromVoice),
      voice: (
        active: active,
        preparing: preparing,
        results: results,
        start: () async {
          active.value = true;
          return true;
        },
        finish: () async => active.value = false,
        cancel: () async => active.value = false,
      ),
    );
    await tester.tap(find.byTooltip('Voice search'));
    await tester.pumpAndSettle();
    const candidate = AyahSearchMatch(
      surah: 2,
      ayah: 255,
      score: 1,
      distance: 0,
    );
    results.value = const VoiceSearchResult(
      queryText: '',
      candidates: [candidate],
      isUnique: true,
      topMatch: candidate,
    );
    active.value = false;
    await tester.pump();
    expect(selection, isNull);
    await tester.tap(find.text('Verse 255'));
    await tester.pumpAndSettle();
    expect(selection, (2, 255, true));
  });
}
