import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import 'package:the_great_quran/engine/tarteel_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const transcript = TranscriptionResult(
    text: 'abaacd',
    tokens: ['ab', 'aa', 'cd'],
    timestamps: [1, 2, 3],
    durations: [.5, .5, .5],
  );

  test(
    'surah handoff cuts after an exact original token and preserves its tail',
    () {
      final cut = TarteelRecitationEngine.findPlacementCut(
        transcript,
        endTimestamp: 2,
        heard: 'abaa',
      );
      expect(cut, 4);
      final tail = TarteelRecitationEngine.trimLeadingPhonemes(
        transcript,
        cut!,
      );
      expect(tail.tokens, ['cd']);
      expect(tail.timestamps, [3]);
      expect(tail.durations, [.5]);
    },
  );

  test('surah handoff rejects unmatched or partial token evidence', () {
    expect(
      TarteelRecitationEngine.findPlacementCut(
        transcript,
        endTimestamp: 2,
        heard: 'a',
      ),
      isNull,
    );
    expect(
      TarteelRecitationEngine.findPlacementCut(
        transcript,
        endTimestamp: 2.1,
        heard: 'abaa',
      ),
      isNull,
    );
  });

  test(
    'real scorer placement identifies the next Surah buffered evidence',
    () async {
      final repository = await QuranRepository.loadBundled();
      final scorer = QuranScorer(repository: repository, isTajweed: false);
      await scorer.initialize();
      addTearDown(scorer.dispose);
      final lastWord = repository.getVerse(112, 4).phonemeWords.last;
      final nextWords = repository.getVerse(113, 1).phonemeWords.join();
      final text = lastWord + nextWords;
      final snapshot = TranscriptionResult(
        text: text,
        tokens: text.split(''),
        timestamps: List.generate(text.length, (index) => (index + 1) * .08),
        durations: List.filled(text.length, .08),
        speech: true,
        isFinal: true,
      );
      final placed = scorer.onEvent.where((e) => e is WordPlacementEvent).first;
      scorer.setTargetWord((
        surah: 112,
        ayah: 4,
        word: repository.getVerse(112, 4).wordCount,
      ));
      scorer.feedTranscript(snapshot);
      final boundary =
          await placed.timeout(const Duration(seconds: 4))
              as WordPlacementEvent;
      final cut = TarteelRecitationEngine.findPlacementCut(
        snapshot,
        endTimestamp: boundary.endTimestamp,
        heard: boundary.cleanAsr,
      );
      expect(cut, lastWord.length);
      final nextPlacement = scorer.onEvent
          .where((e) => e is WordPlacementEvent)
          .first;
      scorer.setTargetAyah(113, 1);
      scorer.feedTranscript(
        TarteelRecitationEngine.trimLeadingPhonemes(snapshot, cut!),
      );
      final next =
          await nextPlacement.timeout(const Duration(seconds: 4))
              as WordPlacementEvent;
      expect(scorer.keyOf(next.wordIndex, trackId: next.trackId), (
        surah: 113,
        ayah: 1,
        word: 1,
      ));
    },
  );
}
