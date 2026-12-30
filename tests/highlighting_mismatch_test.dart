import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show WordEvaluationVerdict;
import 'package:the_great_quran/core/highlighting_controller.dart';

void main() {
  test('close mismatch evidence is stored for error detail; far evidence is not', () {
    final c = HighlightingController(initialSurah: 2, initialAyah: 10);
    addTearDown(c.dispose);

    c.applyWordVerdict(
      surah: 2,
      ayah: 10,
      wordInAyah: 3,
      verdict: WordEvaluationVerdict.skipped,
      generation: 1,
      revision: 1,
      isMismatch: true,
      heardPhonemes: 'لiغaضiu',
      expectedPhonemes: 'لiغaدi',
    );
    expect(c.mismatchDetail(2, 10, 3), ('لiغaضiu', 'لiغaدi'));

    // Long unrelated heard text is unsuitable for display (likely noise or
    // several words): retain only the generic skipped verdict.
    c.applyWordVerdict(
      surah: 2,
      ayah: 10,
      wordInAyah: 4,
      verdict: WordEvaluationVerdict.skipped,
      generation: 1,
      revision: 1,
      isMismatch: true,
      heardPhonemes: 'aaaaaaaaaaaaaaaaaaaaaaaa',
      expectedPhonemes: 'لiغaدi',
    );
    expect(c.mismatchDetail(2, 10, 4), isNull);

    // A later correct verdict removes stale mismatch detail.
    c.applyWordVerdict(
      surah: 2,
      ayah: 10,
      wordInAyah: 3,
      verdict: WordEvaluationVerdict.correct,
      generation: 2,
      revision: 1,
    );
    expect(c.mismatchDetail(2, 10, 3), isNull);
  });
}
