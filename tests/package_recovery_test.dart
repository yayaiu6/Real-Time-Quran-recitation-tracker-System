import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';

/// Feeds synthetic cumulative recognition evidence through the real
/// quran_tarteel 2.1.0 scorer (public API) and records emitted events.
Future<List<RecitationEvent>> runSubstitutionScenario({
  required int maxLookaheadWords,
  required int reanchorStallThreshold,
  int substituteIndex = 1,
  String noiseBetweenWords = '',
  int substituteCount = 1,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = QuranRepository();
  await repo.loadAsset();
  final config = TrackerConfig(
    policy: MatchingPolicy(
      maxLookaheadWords: maxLookaheadWords,
      maxLookbackWords: 30,
    ),
    enableAutoReanchor: true,
    reanchorStallThreshold: reanchorStallThreshold,
    reanchor: const ReanchorPolicy(allowBackward: false),
  );
  final scorer = QuranScorer(repository: repo, config: config, isTajweed: false);
  await scorer.initialize();
  final events = <RecitationEvent>[];
  final sub = scorer.onEvent.listen(events.add);
  addTearDown(sub.cancel);
  addTearDown(scorer.dispose);

  scorer.setTargetSurah(112);
  // Al-Ikhlas 112:1-2 words (phonemes from the repository itself).
  final ayah1 = repo.getVerse(112, 1).phonemeWords;
  final ayah2 = repo.getVerse(112, 2).phonemeWords;
  // Recite ayah 1 correctly, substitute word(s) with an unrelated word,
  // then continue with the remaining correct words.
  final heard = StringBuffer()
    ..write(ayah1[0])
    ..write('عaظiiمu')
    ..write(ayah1.skip(2).join())
    ..write(ayah2.join());
  assert(heard.isNotEmpty);
  var t = 0.0;
  TranscriptionResult resultFor(String text) {
    final tokens = <String>[];
    final timestamps = <double>[];
    final durations = <double>[];
    for (final ch in text.split('')) {
      tokens.add(ch);
      t += 0.08;
      timestamps.add(t);
      durations.add(0.08);
    }
    return TranscriptionResult(
      text: text,
      isFinal: false,
      tokens: tokens,
      timestamps: timestamps,
      durations: durations,
      streamEpoch: 0,
      speech: true,
    );
  }

  // Stream word-by-word cumulatively, like live partial recognition.
  final allWords = <String>[...ayah1, ...ayah2];
  final words = <String>[];
  for (var i = 0; i < allWords.length; i++) {
    if (noiseBetweenWords.isNotEmpty && i > 0) words.add(noiseBetweenWords);
    if (i >= substituteIndex && i < substituteIndex + substituteCount) {
      words.add('عaظiiمu');
    } else {
      words.add(allWords[i]);
    }
  }
  final cumulative = StringBuffer();
  for (final w in words) {
    cumulative.write(w);
    scorer.feedTranscript(resultFor(cumulative.toString()));
    await Future<void>.delayed(Duration.zero);
  }
  await Future<void>.delayed(const Duration(milliseconds: 50));
  return events;
}

void main() {
  test('substituted word: scorer advances past it once following words arrive', () async {
    final events = await runSubstitutionScenario(
      maxLookaheadWords: 3,
      reanchorStallThreshold: 100,
    );
    final placed = events.whereType<WordPlacementEvent>().map((e) => e.wordIndex).toSet();
    final verdicts = events.whereType<WordVerdictEvent>().toList();
    // Word index 1 (substituted) should be adjudicated one way or another,
    // and later words (index >= 4) should be placed.
    expect(placed.any((i) => i >= 4), isTrue,
        reason: 'events: ${events.map((e) => e.runtimeType).toList()}');
    expect(verdicts.any((v) => v.wordIndex == 1), isTrue,
        reason: 'no verdict emitted for substituted word');
  });

  test('substitution at ayah end still advances into next ayah', () async {
    final events = await runSubstitutionScenario(
      maxLookaheadWords: 3,
      reanchorStallThreshold: 100,
      substituteIndex: 3, // last word of ayah 1 in surah 112
    );
    final placed = events.whereType<WordPlacementEvent>().map((e) => e.wordIndex).toSet();
    final verdicts = events.whereType<WordVerdictEvent>().toList();
    expect(placed.any((i) => i >= 5), isTrue,
        reason: 'events: ${events.map((e) => e.runtimeType).toList()}');
    expect(verdicts.any((v) => v.wordIndex == 3), isTrue,
        reason: 'no verdict for substituted ayah-final word');
  });

  test('two consecutive substitutions recovered by wider lookahead', () async {
    final events = await runSubstitutionScenario(
      maxLookaheadWords: 6,
      reanchorStallThreshold: 48,
      substituteIndex: 1,
      substituteCount: 2,
    );
    final placed = events.whereType<WordPlacementEvent>().map((e) => e.wordIndex).toSet();
    final verdicts = events.whereType<WordVerdictEvent>().toList();
    expect(placed.any((i) => i >= 4), isTrue,
        reason: 'tracker did not advance past two substituted words');
    expect(verdicts.any((v) => v.wordIndex == 1), isTrue);
    expect(verdicts.any((v) => v.wordIndex == 2), isTrue);
    expect(
      verdicts.where((v) => v.wordIndex <= 2).every((v) => v.verdict != WordEvaluationVerdict.correct || v.wordIndex == 0),
      isTrue,
      reason: 'substituted words must not all be graded correct',
    );
  });

  test('noise phonemes between words do not permanently stall tracking', () async {
    final events = await runSubstitutionScenario(
      maxLookaheadWords: 3,
      reanchorStallThreshold: 100,
      noiseBetweenWords: 'ءa',
    );
    final placed = events.whereType<WordPlacementEvent>().map((e) => e.wordIndex).toSet();
    expect(placed.any((i) => i >= 4), isTrue,
        reason: 'events: ${events.map((e) => e.runtimeType).toList()}');
  });
}
