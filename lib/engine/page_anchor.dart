import 'dart:math' show min;

import 'package:quran_tarteel/quran_tarteel.dart';
// Reuse AutoReanchorFinder & findNearMatches directly without modifying quran_tarteel.
// ignore: implementation_imports
import 'package:quran_tarteel/src/dictation/auto_reanchor.dart';
// ignore: implementation_imports
import 'package:quran_tarteel/src/search/fuzzy_matcher.dart';

typedef PageAnchorMatch = ({
  int surah,
  int ayah,
  int wordInAyah,
  int probeOffset,
  int dist,
  int wordIndex,
});

/// Page-scoped phonetic reference used for one-shot initial ayah anchoring
/// when recording starts without a selected ayah on the current Mushaf page.
class PageAnchorReference {
  final int pageNumber;
  final String fullPhonemes;
  final List<int> wordBoundaries;
  final List<({int surah, int ayah, int wordInAyah})> coords;

  /// Phonemes of Basmalah (`1:1`), populated only when this page starts at least
  /// one non-Fatihah/non-Tawbah surah whose Basmalah header is not in `coords`.
  final String? basmalahPhonemes;

  const PageAnchorReference({
    required this.pageNumber,
    required this.fullPhonemes,
    required this.wordBoundaries,
    required this.coords,
    this.basmalahPhonemes,
  });

  int get wordCount => coords.length;
  bool get isEmpty => coords.isEmpty || fullPhonemes.isEmpty;

  /// Builds a [PageAnchorReference] from an ordered list of `(surah, ayah, wordInAyah)`
  /// word coordinates on [pageNumber] using [repository].
  factory PageAnchorReference.fromWordCoords({
    required int pageNumber,
    required Iterable<({int surah, int ayah, int wordInAyah})> words,
    required QuranRepository repository,
  }) {
    final StringBuffer phonemeBuffer = StringBuffer();
    final List<int> boundaries = <int>[0];
    final List<({int surah, int ayah, int wordInAyah})> validCoords = [];
    final Map<(int, int), QuranVerse> verseCache = {};
    bool hasNonFatihahSurahStart = false;

    for (final w in words) {
      if (w.surah <= 0 || w.ayah <= 0 || w.wordInAyah < 0) continue;
      final verse = verseCache.putIfAbsent(
        (w.surah, w.ayah),
        () => repository.getVerse(w.surah, w.ayah),
      );
      if (w.wordInAyah >= verse.phonemeWords.length) continue;
      final String ph = verse.phonemeWords[w.wordInAyah];
      if (ph.isEmpty) continue;
      if (w.surah != 1 && w.surah != 9 && w.ayah == 1 && w.wordInAyah == 0) {
        hasNonFatihahSurahStart = true;
      }
      phonemeBuffer.write(ph);
      boundaries.add(phonemeBuffer.length);
      validCoords.add(w);
    }

    String? basmalah;
    if (hasNonFatihahSurahStart && repository.isLoaded) {
      final b = repository.getVerse(1, 1).textPhoneme;
      if (b.isNotEmpty) basmalah = b;
    }

    return PageAnchorReference(
      pageNumber: pageNumber,
      fullPhonemes: phonemeBuffer.toString(),
      wordBoundaries: boundaries,
      coords: validCoords,
      basmalahPhonemes: basmalah,
    );
  }

  /// Maps [spokenPhonemes] already consumed starting at [startWordIndex] to the
  /// enclosing word coordinate on this page.
  ({int surah, int ayah, int wordInAyah}) coordAfterPhonemes(
    int startWordIndex,
    int spokenPhonemes,
  ) {
    final safeStart = startWordIndex.clamp(0, coords.length - 1);
    if (spokenPhonemes <= 0) return coords[safeStart];
    final targetChar =
        (wordBoundaries[safeStart] + spokenPhonemes).clamp(0, fullPhonemes.length);
    final idx = AutoReanchorFinder.findWordIndexAtPhonemeOffset(
      wordBoundaries,
      wordCount,
      targetChar,
    ).clamp(0, coords.length - 1);
    return coords[idx];
  }

  /// Searches this page's words using [AutoReanchorFinder] from word 0 onward,
  /// plus app-side handling for long Mutashabihat (>64 chars), finalized short
  /// ayahs/Fawatih (<18 chars), and non-Fatihah Basmalah headers.
  PageAnchorMatch? findMatch(
    String rawQuery, {
    required TrackerConfig config,
    bool isFinal = false,
  }) {
    if (isEmpty || rawQuery.isEmpty) return null;

    PageAnchorMatch? probeAfter(int prefixEnd) {
      if (prefixEnd <= 0 || prefixEnd >= rawQuery.length) return null;
      final after = _probeStrategies(
        rawQuery.substring(prefixEnd),
        config: config,
        isFinal: isFinal,
      );
      return after == null ? null : _withOffset(after, prefixEnd);
    }

    // On pages opening a non-Fatihah/non-Tawbah surah, strip a leading
    // Basmalah first so AutoReanchorFinder's tail probe cannot bleed into the
    // end of the preceding verse on multi-surah pages.
    final leadingBasmalahEnd = _findBasmalahMatchEnd(
      rawQuery,
      config: config,
      requireAtQueryStart: true,
    );
    final afterLeading = probeAfter(leadingBasmalahEnd);
    if (afterLeading != null) return afterLeading;

    final direct = _probeStrategies(
      rawQuery,
      config: config,
      isFinal: isFinal,
    );
    if (direct != null) return direct;

    // Fallback: Isti'adha + Basmalah + short/normal Ayah 1.
    final laterBasmalahEnd = _findBasmalahMatchEnd(
      rawQuery,
      config: config,
      requireAtQueryStart: false,
    );
    if (laterBasmalahEnd <= leadingBasmalahEnd) return null;
    return probeAfter(laterBasmalahEnd);
  }

  PageAnchorMatch _withOffset(PageAnchorMatch m, int extraOffset) => (
        surah: m.surah,
        ayah: m.ayah,
        wordInAyah: m.wordInAyah,
        probeOffset: m.probeOffset + extraOffset,
        dist: m.dist,
        wordIndex: m.wordIndex,
      );

  PageAnchorMatch? _probeStrategies(
    String query, {
    required TrackerConfig config,
    required bool isFinal,
  }) {
    PageAnchorMatch? runFinder(
      String subQuery, {
      TrackerConfig? overrideConfig,
      int extraOffset = 0,
    }) {
      final candidate = AutoReanchorFinder.findForwardReanchor(
        rawQuery: subQuery,
        fullPhonemes: fullPhonemes,
        wordBoundaries: wordBoundaries,
        wordCount: wordCount,
        targetWordCursor: -1,
        config: overrideConfig ?? config,
      );
      return candidate == null
          ? null
          : _toMatch(candidate, extraOffset: extraOffset);
    }

    // 1. Standard AutoReanchorFinder pass (front + full up to 64 + tail 28).
    final direct = runFinder(query);
    if (direct != null) return direct;

    // 2. Sliding 64-char window when shared Mutashabihat opening > fullQueryMaxLen.
    final int maxFull = config.reanchor.fullQueryMaxLen;
    if (query.length > maxFull && maxFull > 0) {
      final int slideOffset = query.length - maxFull;
      final slid = runFinder(
        query.substring(slideOffset),
        extraOffset: slideOffset,
      );
      if (slid != null) return slid;
    }

    // 3. Finalized short verses (<18 chars): only when ASR segment has settled.
    if (isFinal) {
      final int minDefault = config.reanchorStallThreshold > 0
          ? min(config.reanchor.maxMinQueryLen, config.reanchorStallThreshold)
          : config.reanchor.minQueryLen;

      if (query.length >= 8 && query.length < minDefault) {
        final strictShortConfig = config.copyWith(
          reanchorStallThreshold: 0,
          reanchor: ReanchorPolicy(
            minQueryLen: 8,
            maxMinQueryLen: 8,
            maxDistRatio: 0.08, // 0 edits for 8..12 chars; <=1 for 13..17 chars
            ambiguityWordGap: config.reanchor.ambiguityWordGap,
            ambiguityDistGap: config.reanchor.ambiguityDistGap,
          ),
        );
        final shortCandidate = runFinder(
          query,
          overrideConfig: strictShortConfig,
        );
        if (shortCandidate != null) return shortCandidate;
      } else if (query.length >= 2 && query.length < 8) {
        return _findExactShortAyahMatch(query);
      }
    }

    return null;
  }

  PageAnchorMatch? _toMatch(
    ReanchorCandidate candidate, {
    int extraOffset = 0,
  }) {
    if (candidate.wordIndex < 0 || candidate.wordIndex >= coords.length) {
      return null;
    }
    final coord = coords[candidate.wordIndex];
    return (
      surah: coord.surah,
      ayah: coord.ayah,
      wordInAyah: coord.wordInAyah,
      probeOffset: candidate.probeOffset + extraOffset,
      dist: candidate.dist,
      wordIndex: candidate.wordIndex,
    );
  }

  PageAnchorMatch? _findExactShortAyahMatch(String query) {
    PageAnchorMatch? uniqueMatch;
    int i = 0;
    while (i < coords.length) {
      final s = coords[i].surah;
      final a = coords[i].ayah;
      int end = i + 1;
      while (end < coords.length &&
          coords[end].surah == s &&
          coords[end].ayah == a) {
        end++;
      }
      if (coords[i].wordInAyah == 0) {
        final ayahPhonemes = fullPhonemes.substring(
          wordBoundaries[i],
          wordBoundaries[end],
        );
        if (ayahPhonemes == query) {
          if (uniqueMatch != null) return null; // Ambiguous short ayah on page.
          uniqueMatch = (
            surah: s,
            ayah: a,
            wordInAyah: 0,
            probeOffset: 0,
            dist: 0,
            wordIndex: i,
          );
        }
      }
      i = end;
    }
    return uniqueMatch;
  }

  int _findBasmalahMatchEnd(
    String rawQuery, {
    required TrackerConfig config,
    required bool requireAtQueryStart,
  }) {
    final basmalah = basmalahPhonemes;
    if (basmalah == null || basmalah.isEmpty) return 0;
    if (rawQuery.length <= basmalah.length ~/ 2) return 0;
    if (requireAtQueryStart &&
        rawQuery.startsWith(basmalah) &&
        rawQuery.length > basmalah.length) {
      return basmalah.length;
    }

    final int maxDist = (basmalah.length * config.reanchor.maxDistRatio).toInt();
    final int prefixLen = requireAtQueryStart
        ? min(rawQuery.length, basmalah.length + 6)
        : min(rawQuery.length, basmalah.length + 36);
    final matches = findNearMatches(
      basmalah,
      rawQuery.substring(0, prefixLen),
      maxDist,
    );
    int bestEnd = 0;
    for (final m in matches) {
      if (requireAtQueryStart && m.start > 4) continue;
      if (m.end < rawQuery.length && m.end > bestEnd) {
        bestEnd = m.end;
      }
    }
    return bestEnd;
  }
}
