import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show WordEvaluationVerdict;
import 'package:the_great_quran/core/highlighting_controller.dart';

void main() {
  test('reanchor clear does not resurrect stale-generation verdicts', () {
    final c = HighlightingController(initialSurah: 2, initialAyah: 10);
    addTearDown(c.dispose);

    c.applyWordVerdict(
      surah: 2, ayah: 10, wordInAyah: 5,
      verdict: WordEvaluationVerdict.correct,
      generation: 2, revision: 1,
    );
    expect(c.wordVerdict(2, 10, 5), WordEvaluationVerdict.correct);

    // Reanchor clears from word 5 forward for re-evaluation.
    c.applyAutoReanchored(surah: 2, ayah: 10, wordInAyah: 5);
    expect(c.wordVerdict(2, 10, 5), isNull);

    // A stale generation-1 verdict arriving late must not resurrect.
    c.applyWordVerdict(
      surah: 2, ayah: 10, wordInAyah: 5,
      verdict: WordEvaluationVerdict.skipped,
      generation: 1, revision: 1,
    );
    expect(c.wordVerdict(2, 10, 5), isNull);

    // A fresh generation-3 verdict is accepted.
    c.applyWordVerdict(
      surah: 2, ayah: 10, wordInAyah: 5,
      verdict: WordEvaluationVerdict.tajweedWarning,
      generation: 3, revision: 1,
    );
    expect(c.wordVerdict(2, 10, 5), WordEvaluationVerdict.tajweedWarning);
  });

  test('new-take forward clear still accepts fresh first-generation verdicts', () {
    final c = HighlightingController(initialSurah: 2, initialAyah: 10);
    addTearDown(c.dispose);
    c.applyWordVerdict(
      surah: 2, ayah: 10, wordInAyah: 0,
      verdict: WordEvaluationVerdict.correct,
      generation: 5, revision: 1,
    );
    c.startRecordingAt(2, 10);
    c.applyWordVerdict(
      surah: 2, ayah: 10, wordInAyah: 0,
      verdict: WordEvaluationVerdict.correct,
      generation: 1, revision: 1,
    );
    expect(c.wordVerdict(2, 10, 0), WordEvaluationVerdict.correct);
  });
}
