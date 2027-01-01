import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import 'package:the_great_quran/engine/page_anchor.dart';
import 'package:the_great_quran/engine/tarteel_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'vowel-rewritten clipped Isti’adha supplies no search evidence',
    () async {
      final repository = await QuranRepository.loadBundled();
      final coordinator = PageAnchorCoordinator(
        repository: repository,
        ignorePrefixes: const ['ءaعuuذuبiلaaهiمiنaشaيطaaنiرaجiiم'],
      );
      addTearDown(coordinator.dispose);
      const scope = PageAnchorScope.quranWide();
      final verse = repository.getVerse(67, 1).phonemeWords.join();
      for (final phonemes in [
        'ءaشaيطaنiرaجiiم',
        'شaيطaaنiرaجم',
        'شaيدaنiرaجم',
        'ءaعuuذuبiلaaهiمiنaشaيطaaنiرaجiiم',
      ]) {
        expect(
          coordinator.computePrefixStripLength(phonemes + verse, scope),
          phonemes.length,
        );
        coordinator.arm(scope);
        TranscriptionResult snapshot(String text) => TranscriptionResult(
          text: text,
          tokens: text.split(''),
          timestamps: List.generate(text.length, (i) => i * .08),
          durations: List.filled(text.length, .08),
          speech: true,
        );
        expect(await coordinator.evaluateDiscovery(snapshot(phonemes)), isNull);
        expect(coordinator.preview.value, isNull);
        PageAnchorResolution? anchor;
        for (var end = 18; end <= verse.length && anchor == null; end++) {
          anchor = await coordinator.evaluateDiscovery(
            snapshot(phonemes + verse.substring(0, end)),
          );
        }
        expect(anchor?.target, (surah: 67, ayah: 1, wordInAyah: 0));
        final replayed = <TranscriptionResult>[];
        TarteelRecitationEngine.replayResolvedTranscripts(
          anchor!.replayTranscripts,
          stripLeadingChars: anchor.stripLeadingChars,
          feed: replayed.add,
          onFinalFlushed: () {},
        );
        expect(replayed.single.timestamps.first, phonemes.length * .08);
        expect(replayed.single.text, startsWith(verse.substring(0, 18)));
      }
    },
  );

  test('clipped Basmala leaves subsequent Quran evidence intact', () async {
    final repository = await QuranRepository.loadBundled();
    final coordinator = PageAnchorCoordinator(repository: repository);
    addTearDown(coordinator.dispose);
    const scope = PageAnchorScope(
      pageNumber: 562,
      ayahs: {(67, 1)},
      stripBasmalahPrefix: true,
    );
    final words = repository.getVerse(1, 1).phonemeWords;
    final passage = repository.getVerse(67, 1).phonemeWords.join();
    for (final fragment in [
      words.take(2).join(),
      words.take(3).join(),
      words.skip(2).join(),
    ]) {
      expect(
        coordinator.computePrefixStripLength(fragment + passage, scope),
        fragment.length,
        reason: fragment,
      );
    }
  });

  test('global discovery acquires after an introductory Basmala', () async {
    final repository = await QuranRepository.loadBundled();
    final coordinator = PageAnchorCoordinator(repository: repository);
    addTearDown(coordinator.dispose);
    coordinator.arm(const PageAnchorScope.quranWide());
    final opening = repository.getVerse(1, 1).phonemeWords.join();
    TranscriptionResult transcript(String text) =>
        TranscriptionResult(text: text, tokens: text.split(''), speech: true);
    for (var end = 1; end <= opening.length; end++) {
      expect(
        await coordinator.evaluateDiscovery(
          transcript(opening.substring(0, end)),
        ),
        isNull,
      );
    }
    final verse = repository.getVerse(67, 1).phonemeWords.join();
    PageAnchorResolution? anchor;
    for (var end = 1; end <= verse.length && anchor == null; end++) {
      anchor = await coordinator.evaluateDiscovery(
        transcript(opening + verse.substring(0, end)),
      );
    }
    expect(anchor?.target, (surah: 67, ayah: 1, wordInAyah: 0));
    expect(anchor?.stripLeadingChars, opening.length);
  });

  test(
    'replay recovers after a clipped opening, inside the matched span',
    () async {
      final repository = await QuranRepository.loadBundled();
      final words = repository.getVerse(3, 2).phonemeWords;
      final clipped = words.first.substring(1);
      final text = clipped + words.skip(1).take(3).join();
      final transcript = TranscriptionResult(
        text: text,
        tokens: text.split(''),
      );
      AyahSearchMatch match(int end) => AyahSearchMatch(
        surah: 3,
        ayah: 2,
        score: .9,
        distance: 1,
        endWordIdx: end,
      );
      expect(findGlobalReplayStart(repository, match(1), transcript), isNull);
      expect(findGlobalReplayStart(repository, match(3), transcript), (
        target: (surah: 3, ayah: 2, wordInAyah: 1),
        cut: clipped.length,
      ));
    },
  );

  test(
    'short ambiguous evidence previews without accepting a location',
    () async {
      final repository = await QuranRepository.loadBundled();
      final coordinator = PageAnchorCoordinator(repository: repository);
      addTearDown(coordinator.dispose);
      coordinator.arm(const PageAnchorScope.quranWide());
      final text = repository
          .getVerse(2, 255)
          .phonemeWords
          .join()
          .substring(0, 13);
      final transcript = TranscriptionResult(
        text: text,
        tokens: text.split(''),
        timestamps: List.generate(text.length, (index) => index * .08),
        speech: true,
      );
      expect(await coordinator.evaluateDiscovery(transcript), isNull);
      expect(coordinator.preview.value?.surah, 2);
      expect(coordinator.preview.value?.ayah, 255);
      expect(coordinator.isArmed, isTrue);
      final sharedOpening = repository.getVerse(3, 2).phonemeWords.join();
      for (var end = 18; end <= sharedOpening.length; end++) {
        final partial = sharedOpening.substring(0, end);
        expect(
          await coordinator.evaluateDiscovery(
            TranscriptionResult(
              text: partial,
              tokens: partial.split(''),
              timestamps: List.generate(end, (index) => index * .08),
              speech: true,
            ),
          ),
          isNull,
          reason: 'The shared opening cannot distinguish 3:2 from 2:255.',
        );
      }
      coordinator.disarm();
      expect(coordinator.preview.value, isNull);
    },
  );

  test(
    'unscoped discovery replays original evidence to the real scorer',
    () async {
      final repository = await QuranRepository.loadBundled();
      final coordinator = PageAnchorCoordinator(repository: repository);
      addTearDown(coordinator.dispose);
      final previews = <AyahSearchMatch>[];
      coordinator.preview.addListener(() {
        final match = coordinator.preview.value;
        if (match != null) previews.add(match);
      });
      coordinator.arm(const PageAnchorScope.quranWide());
      final words = repository.getVerse(67, 1).phonemeWords;
      TranscriptionResult snapshot(int wordCount) {
        final text = words.take(wordCount).join();
        return TranscriptionResult(
          text: text,
          tokens: text.split(''),
          timestamps: List.generate(text.length, (i) => i * .08),
          durations: List.filled(text.length, .08),
          speech: true,
        );
      }

      PageAnchorResolution? resolution;
      expect(await coordinator.evaluateDiscovery(snapshot(2)), isNull);
      expect(await coordinator.evaluateDiscovery(snapshot(2)), isNull);
      for (
        var count = 2;
        count <= words.length && resolution == null;
        count++
      ) {
        resolution = await coordinator.evaluateDiscovery(snapshot(count));
      }
      final acquired = resolution!;
      expect(acquired.target.surah, 67);
      expect(acquired.target.ayah, 1);
      expect(previews, isNotEmpty);
      expect(previews.last.surah, 67);
      expect(previews.last.endWordIdx, greaterThanOrEqualTo(0));
      expect(coordinator.preview.value, isNull);
      final scorer = QuranScorer(repository: repository, isTajweed: false);
      await scorer.initialize();
      addTearDown(scorer.dispose);
      final verdict = scorer.onEvent.where((e) => e is WordVerdictEvent).first;
      scorer.setTargetWord((
        surah: acquired.target.surah,
        ayah: acquired.target.ayah,
        word: acquired.target.wordInAyah + 1,
      ));
      TarteelRecitationEngine.replayResolvedTranscripts(
        acquired.replayTranscripts,
        stripLeadingChars: acquired.stripLeadingChars,
        feed: scorer.feedTranscript,
        onFinalFlushed: scorer.resetBuffer,
      );
      expect(
        await verdict.timeout(const Duration(seconds: 4)),
        isA<WordVerdictEvent>(),
      );
    },
  );

  test('global replay requires a complete word at a token boundary', () {
    final transcript = TranscriptionResult(
      text: 'abcdef',
      tokens: ['ab', 'cd', 'ef'],
      timestamps: [0, 1, 2],
    );
    expect(findGlobalReplayCut([transcript], ['cd']), 2);
    expect(findGlobalReplayCut([transcript], ['bc']), isNull);
    expect(findGlobalReplayCut([transcript, transcript], ['cd']), isNull);
  });

  test(
    'normalized replay alignment maps length variants to original tokens',
    () {
      const transcript = TranscriptionResult(
        text: 'xkkaaab',
        tokens: ['x', 'kk', 'aaa', 'b'],
        timestamps: [0, 1, 2, 3],
      );
      expect(findGlobalReplayCut([transcript], ['ka', 'b']), 1);
      expect(findGlobalReplayCut([transcript], ['a', 'b']), 3);
    },
  );
}
