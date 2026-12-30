import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import 'package:the_great_quran/engine/outside_context.dart';

VoiceSearchResult result({
  required bool unique,
  required int surah,
  required int ayah,
  double score = 0.9,
}) {
  final match = AyahSearchMatch(
    surah: surah,
    ayah: ayah,
    startAyah: ayah,
    endAyah: ayah,
    score: score,
    distance: 1,
    wordIdx: 0,
    startWordIdx: 0,
    endWordIdx: 5,
  );
  return VoiceSearchResult(
    queryText: 'x',
    candidates: [match],
    isUnique: unique,
    topMatch: match,
  );
}

void main() {
  test('unique confident match far outside expected window is flagged', () {
    expect(
      OutsideContextClassifier.isOutside(
        result(unique: true, surah: 2, ayah: 50),
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isTrue,
    );
    expect(
      OutsideContextClassifier.isOutside(
        result(unique: true, surah: 36, ayah: 1),
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isTrue,
    );
  });

  test('nearby, ambiguous, or weak matches abstain', () {
    expect(
      OutsideContextClassifier.isOutside(
        result(unique: true, surah: 2, ayah: 12),
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isFalse,
    );
    expect(
      OutsideContextClassifier.isOutside(
        result(unique: false, surah: 2, ayah: 50),
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isFalse,
    );
    expect(
      OutsideContextClassifier.isOutside(
        result(unique: true, surah: 2, ayah: 50, score: 0.7),
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isFalse,
    );
    expect(
      OutsideContextClassifier.isOutside(
        null,
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isFalse,
    );
  });

  test('stall check requires time without progress plus fresh recognition', () {
    final now = DateTime(2026, 1, 1, 12, 0, 20);
    bool check(DateTime? last, int chars, {bool recording = true}) =>
        StallDetector.shouldCheck(
          now: now,
          lastProgressAt: last,
          newCharsSinceProgress: chars,
          recording: recording,
        );
    // Continued recognition, no progression for 8s+ -> check.
    expect(check(now.subtract(const Duration(seconds: 9)), 24), isTrue);
    // Normal pause / silence: no new recognition chars -> no check.
    expect(check(now.subtract(const Duration(seconds: 30)), 0), isFalse);
    // Prolonged sound still progressing recently -> no check.
    expect(check(now.subtract(const Duration(seconds: 3)), 40), isFalse);
    // Small amount of new speech is insufficient evidence.
    expect(check(now.subtract(const Duration(seconds: 20)), 10), isFalse);
    expect(check(null, 40), isFalse);
    expect(
      check(now.subtract(const Duration(seconds: 20)), 40, recording: false),
      isFalse,
    );
  });

  test('segmentSince only returns evidence after last confirmed progress', () {
    expect(StallDetector.segmentSince('abc', 'abcdef'), 'def');
    expect(StallDetector.segmentSince('abc', 'abc'), '');
    // Stale/rewritten transcript does not reuse old text as fresh evidence.
    expect(StallDetector.segmentSince('abc', 'xyz'), 'xyz');
  });

  test('consistent outside evidence requires same outside location twice', () {
    final a = result(unique: true, surah: 2, ayah: 50);
    final same = result(unique: true, surah: 2, ayah: 50);
    final other = result(unique: true, surah: 2, ayah: 80);
    expect(
      StallDetector.agreesOutside(
        a,
        same,
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isTrue,
    );
    expect(
      StallDetector.agreesOutside(
        a,
        other,
        expectedSurah: 2,
        expectedAyah: 10,
      ),
      isFalse,
    );
  });
}
