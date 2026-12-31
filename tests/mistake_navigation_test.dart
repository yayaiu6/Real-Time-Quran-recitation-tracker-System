import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import 'package:the_great_quran/core/highlighting_controller.dart';
import 'package:the_great_quran/ui/reader/reader_mistakes.dart';

void main() {
  testWidgets('the same panel shows the tapped mistake first', (tester) async {
    final controller = HighlightingController();
    addTearDown(controller.dispose);
    for (final (index, verdict) in [
      (0, WordEvaluationVerdict.skipped),
      (1, WordEvaluationVerdict.tajweedWarning),
      (2, WordEvaluationVerdict.skipped),
      (3, WordEvaluationVerdict.skipped),
    ]) {
      controller.applyWordVerdict(
        surah: 2,
        ayah: 3,
        wordInAyah: index,
        verdict: verdict,
      );
    }

    for (final (word, title) in [
      (null, 'Skipped word'),
      (1, 'Tajweed warning'),
      (3, 'Skipped words'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderMistakes(
              controller: controller,
              isArabic: false,
              isReciting: () => true,
              focusedWord: word == null
                  ? null
                  : (surah: 2, ayah: 3, word: word),
            ),
          ),
        ),
      );
      final firstCard = find.byType(Card).first;
      expect(
        find.descendant(of: firstCard, matching: find.text(title)),
        findsOneWidget,
      );
      expect(find.text('Mistakes'), findsOneWidget);
    }
  });
}
