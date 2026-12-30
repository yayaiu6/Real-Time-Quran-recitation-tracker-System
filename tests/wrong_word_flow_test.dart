import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show WordEvaluationVerdict;
import 'package:the_great_quran/core/highlighting_controller.dart';

void main() {
  test('mismatch marks word incorrect, correction turns it green, stale verdicts dropped', () {
    final c = HighlightingController(initialSurah: 2, initialAyah: 286);
    addTearDown(c.dispose);

    // Expected word recited incorrectly (substitution): mismatch verdict.
    c.applyWordVerdict(
      surah: 2,
      ayah: 286,
      wordInAyah: 5,
      verdict: WordEvaluationVerdict.skipped,
      generation: 1,
      revision: 1,
      isMismatch: true,
      heardPhonemes: 'عaظiiمu',
      expectedPhonemes: 'ءaلiiمu',
    );
    expect(c.wordVerdict(2, 286, 5), WordEvaluationVerdict.skipped);
    expect(c.mismatchDetail(2, 286, 5), isNotNull);

    // Following words progress normally.
    c.applyWordVerdict(
      surah: 2,
      ayah: 286,
      wordInAyah: 6,
      verdict: WordEvaluationVerdict.correct,
      generation: 1,
      revision: 1,
    );
    expect(c.wordVerdict(2, 286, 6), WordEvaluationVerdict.correct);

    // Reader repeats the incorrect word correctly (new generation): green.
    c.applyWordVerdict(
      surah: 2,
      ayah: 286,
      wordInAyah: 5,
      verdict: WordEvaluationVerdict.correct,
      generation: 2,
      revision: 1,
    );
    expect(c.wordVerdict(2, 286, 5), WordEvaluationVerdict.correct);
    expect(c.mismatchDetail(2, 286, 5), isNull);

    // A stale duplicate of the old mismatch verdict must not regress it.
    c.applyWordVerdict(
      surah: 2,
      ayah: 286,
      wordInAyah: 5,
      verdict: WordEvaluationVerdict.skipped,
      generation: 1,
      revision: 1,
      isMismatch: true,
      heardPhonemes: 'عaظiiمu',
      expectedPhonemes: 'ءaلiiمu',
    );
    expect(c.wordVerdict(2, 286, 5), WordEvaluationVerdict.correct);
  });

  test('no verdict (silence/uncertain) leaves word unhighlighted', () {
    final c = HighlightingController(initialSurah: 2, initialAyah: 286);
    addTearDown(c.dispose);
    expect(c.wordVerdict(2, 286, 5), isNull);
    expect(c.mismatchDetail(2, 286, 5), isNull);
  });
}
