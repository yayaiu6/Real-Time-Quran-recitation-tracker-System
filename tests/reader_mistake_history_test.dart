import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import 'package:the_great_quran/core/highlighting_controller.dart';

void main() {
  test('manual navigation does not move the unrecited boundary', () {
    final controller = HighlightingController();
    addTearDown(controller.dispose);

    expect(controller.nextUnrecitedWord, (1, 1, 0));
    controller.applyPageAnchor(surah: 67, ayah: 1, wordInAyah: 0);
    controller.applyWordPlaced(surah: 67, ayah: 1, wordInAyah: 2);
    controller.selectCoordinate(2, 255);
    expect(controller.nextUnrecitedWord, (67, 1, 3));

    controller.resetMistakeHistory();
    expect(controller.nextUnrecitedWord, (1, 1, 0));
  });

  test('corrected history preserves the original reviewed evidence', () {
    final controller = HighlightingController();
    addTearDown(controller.dispose);
    controller.applyWordVerdict(
      surah: 2,
      ayah: 3,
      wordInAyah: 0,
      verdict: WordEvaluationVerdict.skipped,
      isMismatch: true,
      heardPhonemes: 'abc',
      expectedPhonemes: 'abd',
      generation: 1,
    );
    controller.applyWordVerdict(
      surah: 2,
      ayah: 3,
      wordInAyah: 0,
      verdict: WordEvaluationVerdict.correct,
      generation: 2,
    );
    expect(controller.takeMistakes.values.single, isTrue);
    expect(controller.mismatchDetail(2, 3, 0), isNull);
    expect(controller.mistakeDetails(2, 3, 0)?.heard, 'abc');
    expect(controller.mistakeDetails(2, 3, 0)?.expected, 'abd');
    expect(controller.mistakeRange?.first, (2, 3, 0));
    controller.applyWordVerdict(
      surah: 2,
      ayah: 4,
      wordInAyah: 2,
      verdict: WordEvaluationVerdict.correct,
    );
    expect(controller.mistakeRange?.last, (2, 4, 2));
    expect(controller.takeMistakes.length, 1);
    controller.resetMistakeHistory();
    expect(controller.mistakeRange, isNull);
    expect(controller.mistakeDetails(2, 3, 0), isNull);
  });
}
