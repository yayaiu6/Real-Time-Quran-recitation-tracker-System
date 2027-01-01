import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:quran_tarteel/quran_tarteel.dart';

/// Coordinate resolved when hands-free page discovery locks onto a verse on
/// the visible Mushaf page.
typedef PageAnchorCoord = ({int surah, int ayah, int wordInAyah});

/// Event emitted when hands-free page discovery anchors onto a verse on the
/// visible Mushaf page.
typedef PageAnchorEvent = ({int surah, int ayah, int wordInAyah});

/// Result produced by [PageAnchorCoordinator] once a verse on the active Mushaf
/// page is uniquely identified.
class PageAnchorResolution {
  final PageAnchorCoord target;
  final int stripLeadingChars;
  final List<TranscriptionResult> replayTranscripts;
  final bool global;

  const PageAnchorResolution({
    required this.target,
    required this.stripLeadingChars,
    required this.replayTranscripts,
    this.global = false,
  });
}

/// Immutable scope of `(surah, ayah)` coordinates visible on a Mushaf page.
class PageAnchorScope {
  final int pageNumber;
  final Set<(int surah, int ayah)> ayahs;

  /// True when the page opens at least one non-Fatihah, non-Tawbah surah and
  /// does not contain `1:1` (so spoken Basmalah is a header, not a verse).
  final bool stripBasmalahPrefix;
  final bool global;

  const PageAnchorScope({
    required this.pageNumber,
    required this.ayahs,
    this.stripBasmalahPrefix = false,
    this.global = false,
  });

  const PageAnchorScope.quranWide()
    : this(pageNumber: 0, ayahs: const {}, global: true);

  bool get isEmpty => !global && ayahs.isEmpty;
  bool contains(int surah, int ayah) => ayahs.contains((surah, ayah));

  /// Builds a deduplicated [PageAnchorScope] from visible `(surah, ayah)` pairs.
  factory PageAnchorScope.fromAyahs({
    required int pageNumber,
    required Iterable<({int surah, int ayah})> coords,
  }) {
    final set = <(int, int)>{};
    bool hasSurahStart = false;
    for (final c in coords) {
      if (c.surah <= 0 || c.ayah <= 0) continue;
      set.add((c.surah, c.ayah));
      if (c.ayah == 1 && c.surah != 1 && c.surah != 9) hasSurahStart = true;
    }
    return PageAnchorScope(
      pageNumber: pageNumber,
      ayahs: set,
      stripBasmalahPrefix: hasSurahStart && !set.contains((1, 1)),
    );
  }

  /// Resolves the anchor coordinate to the start of the matched [match] span
  /// so playback highlights from the first matched word (including across
  /// multi-ayah Mutashabihat passages).
  static PageAnchorCoord extractAnchorCoord(AyahSearchMatch match) {
    final int ayah = match.startAyah > 0 ? match.startAyah : match.ayah;
    final int w = match.startWordIdx < 0 ? 0 : match.startWordIdx;
    return (surah: match.surah, ayah: ayah, wordInAyah: w);
  }
}

/// Coordinates page-scoped [VoiceSearchController] hands-free discovery using
/// `quran_tarteel` APIs only.
class PageAnchorCoordinator {
  static final RegExp _controlOrSpacePattern = RegExp(r'<[^>]+>|\||\s+');
  static const int _maxPendingEpochs = 5;
  static const int _maxPendingChars = 120;
  static const int _realtimeMinLength = 6;
  static const int _finalMinLength = 2;
  static const int _globalPreviewMinLength = 12;
  static const int _globalAnchorMinLength = 18;
  static const _globalOpeningScope = PageAnchorScope(
    pageNumber: 0,
    ayahs: {},
    stripBasmalahPrefix: true,
  );

  final QuranRepository repository;
  final List<String> ignorePrefixes;
  final VoiceSearchController _search;

  final List<({int streamEpoch, TranscriptionResult result, String phonemes})>
  _pendingEpochs = [];

  PageAnchorScope? _scope;
  bool _armed = false;
  final ValueNotifier<bool> _armedNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<AyahSearchMatch?> _preview = ValueNotifier(null);
  int _generation = 0;
  bool _disposed = false;
  String? _basmalahPhonemes;
  ({PageAnchorCoord target, String query})? _globalCandidate;
  bool _globalSearchInFlight = false;

  PageAnchorCoordinator({
    required this.repository,
    this.ignorePrefixes = const [],
    bool enableDebugLogs = false,
  }) : _search = VoiceSearchController(
         repository: repository,
         ignorePrefixes: ignorePrefixes,
         useAdaptiveErrorRatio: true,
         allowSuffixFallback: true,
         enableDebugLogs: enableDebugLogs,
       );

  Stream<QuranTarteelLog> get onLog => _search.onLog;
  bool get enableDebugLogs => _search.enableDebugLogs;
  set enableDebugLogs(bool value) => _search.enableDebugLogs = value;

  bool get isArmed => _armed && _scope != null && !_scope!.isEmpty;

  /// True while the coordinator is waiting for enough recitation to lock onto
  /// the reciter's place on the visible page. UI listens to this so it can
  /// prompt the reciter before the first anchor resolves.
  ValueListenable<bool> get armedListenable => _armedNotifier;
  ValueListenable<AyahSearchMatch?> get preview => _preview;

  /// Arms one-shot hands-free discovery scoped strictly to [scope].
  void arm(PageAnchorScope scope) {
    if (_disposed) return;
    _setScope(scope.isEmpty ? null : scope, armed: !scope.isEmpty);
    if (_armed) unawaited(_ensureIndexReady());
  }

  /// Clears armed discovery and active scope completely.
  void disarm() {
    if (_disposed) return;
    _setScope(null, armed: false);
  }

  /// Clears buffered transcripts while preserving armed state and scope.
  void resetBuffers() {
    if (_disposed) return;
    _clearBuffers();
  }

  void _clearBuffers() {
    _generation++;
    _preview.value = null;
    _pendingEpochs.clear();
    _globalCandidate = null;
    _globalSearchInFlight = false;
    _search.clear();
  }

  void _setArmed(bool value) {
    if (_armed == value) return;
    _armed = value;
    _armedNotifier.value = value;
  }

  void _setScope(PageAnchorScope? scope, {required bool armed}) {
    _scope = scope;
    _setArmed(armed);
    _clearBuffers();
  }

  Future<bool> _ensureIndexReady() async {
    if (_disposed || !repository.isLoaded) return false;
    if (_search.isLoaded) return true;
    try {
      await _search.preloadIndex();
    } catch (_) {
      return false;
    }
    return !_disposed && _search.isLoaded;
  }

  /// Extracts raw phoneme text from [res] without ASR control tokens.
  static String extractPhonemes(TranscriptionResult res) {
    if (res.tokens.isEmpty) {
      return res.text.replaceAll(_controlOrSpacePattern, '');
    }
    final buf = StringBuffer();
    for (final tok in res.tokens) {
      if (!PhoneticSymbols.isControlToken(tok)) buf.write(tok);
    }
    return buf.toString();
  }

  /// Returns leading non-verse prefix chars (Isti'adha and conditional Basmalah).
  int computePrefixStripLength(String query, PageAnchorScope scope) {
    if (query.isEmpty) return 0;
    int offset = 0;
    for (final p in ignorePrefixes) {
      final next = _matchOpeningEnd(query, offset, p);
      if (next > offset) {
        offset = next;
        break;
      }
    }
    if (scope.stripBasmalahPrefix && repository.isLoaded) {
      final basmalah = _basmalahPhonemes ??= repository
          .getVerse(1, 1)
          .phonemeWords
          .join();
      final full = _matchOpeningEnd(query, offset, basmalah);
      if (full > offset) return full;
      // A speaker may stop the opening early. Try canonical word boundaries,
      // longest first, so the next verse remains in the search evidence.
      final words = repository.getVerse(1, 1).phonemeWords;
      for (var count = words.length - 1; count >= 2; count--) {
        final end = _matchOpeningEnd(query, offset, words.take(count).join());
        if (end > offset) return end;
      }
    }
    return offset;
  }

  static int _matchOpeningEnd(String text, int start, String phrase) {
    if (text.startsWith(phrase, start)) return start + phrase.length;
    // Align the opening's consonants without changing the original stream:
    // the ASR can omit vowels, stretch them, or emit a restart hamza.
    final reference = String.fromCharCodes(
      phrase.codeUnits.where((code) => !PhoneticSymbols.isVowelChar(code)),
    );
    final consonants = <int>[];
    final offsets = <int>[];
    for (
      var i = start;
      i < text.length && consonants.length < reference.length + 2;
      i++
    ) {
      final code = text.codeUnitAt(i);
      if (PhoneticSymbols.isVowelChar(code)) continue;
      consonants.add(code);
      offsets.add(i);
    }
    final heard = String.fromCharCodes(consonants);
    for (final onset in [0, if (heard.startsWith('ء')) 1]) {
      for (var i = 0; i <= reference.length - 5; i++) {
        final suffix = reference.substring(i);
        if (!heard.startsWith(suffix, onset)) continue;
        final next = onset + suffix.length;
        return next < offsets.length ? offsets[next] : text.length;
      }
    }
    // A short fragment with a single interior consonant error can exceed the
    // raw character edit budget once its vowels are also misrecognized.
    for (var i = 0; i <= reference.length - 7; i++) {
      final length = reference.length - i;
      if (length > heard.length) continue;
      final suffix = reference.substring(i);
      if (!heard.startsWith(suffix.substring(0, 2)) ||
          !heard.startsWith(suffix.substring(length - 2), length - 2)) {
        continue;
      }
      var differences = 0;
      for (var j = 2; j < length - 2; j++) {
        if (heard.codeUnitAt(j) != suffix.codeUnitAt(j)) differences++;
      }
      if (differences == 1) {
        return length < offsets.length ? offsets[length] : text.length;
      }
    }
    final full = _matchPrefixEnd(text, start, phrase);
    if (full > start) return full;
    // Missing audio at capture startup removes a prefix of the phrase.
    // Require longer evidence for fuzzy suffixes; short ones must be exact.
    for (var i = 1; i <= phrase.length - 8; i++) {
      final suffix = phrase.substring(i);
      if (text.startsWith(suffix, start)) return start + suffix.length;
    }
    for (var i = 1; i <= phrase.length - 12; i++) {
      final end = _matchPrefixEnd(text, start, phrase.substring(i));
      if (end > start) return end;
    }
    return start;
  }

  /// Evaluates a transcript chunk for armed hands-free page discovery.
  Future<PageAnchorResolution?> evaluateDiscovery(
    TranscriptionResult res,
  ) async {
    final scope = _scope;
    if (_disposed || !_armed || scope == null || scope.isEmpty) {
      return null;
    }
    if (!repository.isLoaded) return null;

    final phonemes = extractPhonemes(res);
    if (phonemes.isEmpty) return null;

    _recordEpoch(res, phonemes);
    if (scope.global) return _evaluateGlobal();
    final combined = _combinedPhonemes();
    final int prefixStrip = computePrefixStripLength(combined, scope);
    final String query = prefixStrip < combined.length
        ? combined.substring(prefixStrip)
        : '';

    if (query.isEmpty) {
      if (res.isFinal && prefixStrip > 0) _pendingEpochs.clear();
      return null;
    }

    final int evalGen = _generation;
    final VoiceSearchResult? searchRes = await _queryScoped(
      query: query,
      scope: scope,
      isFinal: res.isFinal,
    );

    if (_disposed || !_armed || evalGen != _generation) {
      return null;
    }
    if (searchRes == null ||
        !searchRes.isUnique ||
        searchRes.topMatch == null) {
      final candidate = searchRes?.candidates.firstOrNull;
      if (candidate != null) _preview.value = candidate;
      return null;
    }

    final target = PageAnchorScope.extractAnchorCoord(searchRes.topMatch!);
    final replay = [for (final e in _pendingEpochs) e.result];
    _setScope(null, armed: false);

    return PageAnchorResolution(
      target: target,
      stripLeadingChars: prefixStrip,
      replayTranscripts: replay,
    );
  }

  Future<PageAnchorResolution?> _evaluateGlobal() async {
    if (_globalSearchInFlight) return null;
    final generation = _generation;
    _globalSearchInFlight = true;
    try {
      if (!await _ensureIndexReady() || generation != _generation) return null;
      final evidence = _pendingEpochs.last.phonemes;
      final openingEnd = computePrefixStripLength(
        evidence,
        _globalOpeningScope,
      );
      final query = evidence.substring(openingEnd);
      final epoch = _pendingEpochs.last.streamEpoch;
      if (query.length < _globalPreviewMinLength) return null;
      // The future carries only unique results. The same lookup publishes
      // ranked, non-unique matches on its stream for the dock preview.
      final previousResult = _search.currentResult;
      final result = await _search.processRealtime(
        query,
        minLength: _globalPreviewMinLength,
      );
      if (_disposed || generation != _generation) return null;
      if (_pendingEpochs.last.streamEpoch != epoch ||
          !_pendingEpochs.last.phonemes.startsWith(evidence)) {
        _globalCandidate = null;
        return null;
      }
      final latest = _search.currentResult;
      final candidate = identical(latest, previousResult)
          ? null
          : latest?.candidates.firstOrNull;
      if (candidate != null) _preview.value = candidate;
      // Do not let a shorter preview contribute to anchor confirmation.
      if (query.length < _globalAnchorMinLength) return null;
      final match = result?.topMatch;
      if (match == null ||
          !result!.isUnique ||
          result.queryText.length < _globalAnchorMinLength) {
        _globalCandidate = null;
        return null;
      }
      final target = PageAnchorScope.extractAnchorCoord(match);
      final verses = repository.getSurah(target.surah);
      if (target.ayah < 1 || target.ayah > verses.length) return null;
      final words = verses[target.ayah - 1].phonemeWords;
      if (target.wordInAyah >= words.length) return null;
      final previous = _globalCandidate;
      _globalCandidate = (target: target, query: query);
      if (previous == null ||
          previous.target != target ||
          query.length <= previous.query.length ||
          !query.startsWith(previous.query)) {
        return null;
      }
      final transcript = _pendingEpochs.last.result;
      final replay = findGlobalReplayStart(
        repository,
        match,
        transcript,
        minimumCut: openingEnd,
      );
      if (replay == null) return null;
      final istiAdhaEnd = computePrefixStripLength(
        evidence,
        const PageAnchorScope.quranWide(),
      );
      final includesFatihahOpening =
          replay.target == (surah: 1, ayah: 2, wordInAyah: 0) &&
          openingEnd - istiAdhaEnd >= _basmalahPhonemes!.length - 2 &&
          openingEnd == replay.cut;
      _setScope(null, armed: false);
      return PageAnchorResolution(
        target: includesFatihahOpening
            ? (surah: 1, ayah: 1, wordInAyah: 0)
            : replay.target,
        stripLeadingChars: includesFatihahOpening ? istiAdhaEnd : replay.cut,
        replayTranscripts: [transcript],
        global: true,
      );
    } finally {
      if (generation == _generation) _globalSearchInFlight = false;
    }
  }

  Future<VoiceSearchResult?> _queryScoped({
    required String query,
    required PageAnchorScope scope,
    required bool isFinal,
  }) async {
    if (!await _ensureIndexReady() || _disposed) return null;
    VoiceSearchResult? partial;
    if (query.length >= _realtimeMinLength) {
      partial = await _search.processRealtime(
        query,
        minLength: _realtimeMinLength,
        ayahFilter: scope.contains,
      );
      if (partial != null && partial.isUnique && partial.topMatch != null) {
        return partial;
      }
    }
    if (isFinal && query.length >= _finalMinLength) {
      return _search.stopSearch(
        query,
        minLength: _finalMinLength,
        requireUnique: true,
        ayahFilter: scope.contains,
      );
    }
    return partial;
  }

  void _recordEpoch(TranscriptionResult res, String phonemes) {
    final entry = (
      streamEpoch: res.streamEpoch,
      result: res,
      phonemes: phonemes,
    );
    if (_pendingEpochs.isNotEmpty &&
        _pendingEpochs.last.streamEpoch == res.streamEpoch) {
      _pendingEpochs[_pendingEpochs.length - 1] = entry;
    } else {
      _pendingEpochs.add(entry);
    }
    while (_pendingEpochs.length > _maxPendingEpochs) {
      _pendingEpochs.removeAt(0);
    }
    int total = _pendingEpochs.fold<int>(0, (s, e) => s + e.phonemes.length);
    while (_pendingEpochs.length > 1 && total > _maxPendingChars) {
      total -= _pendingEpochs.removeAt(0).phonemes.length;
    }
  }

  String _combinedPhonemes() {
    if (_pendingEpochs.isEmpty) return '';
    if (_pendingEpochs.length == 1) return _pendingEpochs.first.phonemes;
    return [for (final e in _pendingEpochs) e.phonemes].join();
  }

  static int _matchPrefixEnd(String text, int start, String prefix) {
    final int avail = text.length - start;
    if (prefix.isEmpty || avail <= 0) return start;
    if (text.startsWith(prefix, start)) return start + prefix.length;
    if (avail < (prefix.length * 0.78).floor()) return start;

    final int maxDist = max(1, (prefix.length * 0.20).floor());
    final int win = min(avail, prefix.length + maxDist);
    var prev = List<int>.generate(win + 1, (j) => j);
    var curr = List<int>.filled(win + 1, 0);
    for (var i = 1; i <= prefix.length; i++) {
      curr[0] = i;
      final pc = prefix.codeUnitAt(i - 1);
      for (var j = 1; j <= win; j++) {
        final cost = pc == text.codeUnitAt(start + j - 1) ? 0 : 1;
        curr[j] = min(min(prev[j] + 1, curr[j - 1] + 1), prev[j - 1] + cost);
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    int bestDist = maxDist + 1;
    int bestLen = 0;
    for (var j = 1; j <= win; j++) {
      if (prev[j] <= bestDist) {
        bestDist = prev[j];
        bestLen = j;
      }
    }
    return bestDist <= maxDist ? start + bestLen : start;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _setScope(null, armed: false);
    _search.dispose();
    _armedNotifier.dispose();
    _preview.dispose();
  }
}

/// Keeps the fuzzy match's scope but hands the scorer only verified audio.
/// If recording began mid-word, the match can start before the first
/// complete token-aligned pair. Advance within that match to find a safe cut.
({PageAnchorCoord target, int cut})? findGlobalReplayStart(
  QuranRepository repository,
  AyahSearchMatch match,
  TranscriptionResult transcript, {
  int minimumCut = 0,
}) {
  final start = PageAnchorScope.extractAnchorCoord(match);
  final verses = repository.getSurah(start.surah);
  final originalCut = findGlobalReplayCut(
    [transcript],
    verses[start.ayah - 1].phonemeWords.skip(start.wordInAyah).take(2).toList(),
    minimumCut: minimumCut,
  );
  if (originalCut != null) return (target: start, cut: originalCut);

  for (
    var ayah = start.ayah;
    ayah <= match.endAyah && ayah <= verses.length;
    ayah++
  ) {
    final words = verses[ayah - 1].phonemeWords;
    final first = ayah == start.ayah ? start.wordInAyah + 1 : 0;
    final last = ayah == match.endAyah
        ? min(match.endWordIdx, words.length - 1)
        : words.length - 1;
    for (var word = first; word < last; word++) {
      final cut = findGlobalReplayCut(
        [transcript],
        words.skip(word).take(2).toList(),
        minimumCut: minimumCut,
      );
      if (cut != null) {
        return (
          target: (surah: start.surah, ayah: ayah, wordInAyah: word),
          cut: cut,
        );
      }
    }
  }
  return null;
}

/// Finds a unique whole-word occurrence with original token boundaries.
int? findGlobalReplayCut(
  List<TranscriptionResult> transcripts,
  List<String> words, {
  int minimumCut = 0,
}) {
  String normalize(String text) {
    final out = StringBuffer();
    int? previous;
    for (final char in text.codeUnits) {
      if (char != previous) out.writeCharCode(char);
      previous = char;
    }
    return out.toString();
  }

  final expected = words.map(normalize).toList();
  if (expected.isEmpty || expected.any((word) => word.isEmpty)) return null;
  var offset = 0;
  int? found;
  for (final transcript in transcripts) {
    final tokens = transcript.tokens
        .where((token) => !PhoneticSymbols.isControlToken(token))
        .toList();
    final boundaries = [0];
    for (final token in tokens) {
      boundaries.add(boundaries.last + token.length);
    }
    Set<int> wordEnds(int start, String word) {
      final ends = <int>{};
      var evidence = '';
      for (var i = start; i < tokens.length; i++) {
        evidence = normalize(evidence + tokens[i]);
        if (!word.startsWith(evidence)) break;
        if (word == evidence) ends.add(i + 1);
      }
      return ends;
    }

    for (var start = 0; start < tokens.length; start++) {
      if (offset + boundaries[start] < minimumCut) continue;
      var heads = {start};
      for (final word in expected) {
        heads = {for (final head in heads) ...wordEnds(head, word)};
        if (heads.isEmpty) break;
      }
      if (heads.isEmpty) continue;
      if (found != null) return null;
      found = offset + boundaries[start];
    }
    offset += boundaries.last;
  }
  return found;
}
