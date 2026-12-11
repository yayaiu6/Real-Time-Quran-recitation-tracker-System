import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:quran_tarteel/quran_tarteel.dart';

/// Coordinate resolved when hands-free page discovery or stall recovery locks
/// onto a verse on the visible Mushaf page.
typedef PageAnchorCoord = ({int surah, int ayah, int wordInAyah});

/// Event emitted when hands-free page discovery or stall recovery anchors
/// onto a verse on the visible Mushaf page.
typedef PageAnchorEvent = ({
  int surah,
  int ayah,
  int wordInAyah,
  bool isStallRecovery,
});

/// Result produced by [PageAnchorCoordinator] once a verse on the active Mushaf
/// page is uniquely identified.
class PageAnchorResolution {
  final PageAnchorCoord target;
  final int stripLeadingChars;
  final List<TranscriptionResult> replayTranscripts;
  final bool isStallRecovery;

  const PageAnchorResolution({
    required this.target,
    required this.stripLeadingChars,
    required this.replayTranscripts,
    this.isStallRecovery = false,
  });
}

/// Immutable scope of `(surah, ayah)` coordinates visible on a Mushaf page.
class PageAnchorScope {
  final int pageNumber;
  final Set<(int surah, int ayah)> ayahs;

  /// True when the page opens at least one non-Fatihah, non-Tawbah surah and
  /// does not contain `1:1` (so spoken Basmalah is a header, not a verse).
  final bool stripBasmalahPrefix;

  const PageAnchorScope({
    required this.pageNumber,
    required this.ayahs,
    this.stripBasmalahPrefix = false,
  });

  bool get isEmpty => ayahs.isEmpty;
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

/// Coordinates page-scoped [VoiceSearchController] discovery and locked
/// backward/cross-surah stall recovery using `quran_tarteel` APIs only.
class PageAnchorCoordinator {
  static final RegExp _controlOrSpacePattern = RegExp(r'<[^>]+>|\||\s+');
  static const int _maxPendingEpochs = 5;
  static const int _maxPendingChars = 120;
  static const int _realtimeMinLength = 6;
  static const int _finalMinLength = 2;
  static const int _stallPartialMinChars = 30;
  static const int _stallFinalMinChars = 18;

  final QuranRepository repository;
  final List<String> ignorePrefixes;
  final VoiceSearchController _search;

  final List<({int streamEpoch, TranscriptionResult result, String phonemes})>
      _pendingEpochs = [];

  PageAnchorScope? _scope;
  bool _armed = false;
  final ValueNotifier<bool> _armedNotifier = ValueNotifier<bool>(false);
  int _generation = 0;
  int _scorerProgressSeq = 0;
  int? _latestSeenEpoch;
  int _latestSeenChars = 0;
  int? _consumedEpoch;
  int _consumedChars = 0;
  bool _disposed = false;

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

  PageAnchorScope? get activeScope => _scope;
  bool get isArmed => _armed && _scope != null && !_scope!.isEmpty;

  /// True while the coordinator is waiting for enough recitation to lock onto
  /// the reciter's place on the visible page. UI listens to this so it can
  /// prompt the reciter before the first anchor resolves.
  ValueListenable<bool> get armedListenable => _armedNotifier;

  /// Arms one-shot hands-free discovery scoped strictly to [scope].
  void arm(PageAnchorScope scope) {
    if (_disposed) return;
    _setScope(
      scope.isEmpty ? null : scope,
      armed: !scope.isEmpty,
      resetProgress: true,
    );
    if (_armed) unawaited(_ensureIndexReady());
  }

  /// Updates the active Mushaf page while already locked so backward or
  /// cross-surah jumps can recover if `QuranScorer` stalls.
  void setLockedScope(PageAnchorScope? scope) {
    if (_disposed) return;
    if (scope == null || scope.isEmpty) {
      _setScope(null, armed: false, resetProgress: true);
      return;
    }
    if (!_armed &&
        _scope != null &&
        _scope!.pageNumber == scope.pageNumber &&
        _scope!.ayahs.length == scope.ayahs.length) {
      _scope = scope;
      return;
    }
    _setScope(scope, armed: false, resetProgress: false);
  }

  /// Clears armed discovery and active scope completely.
  void disarm() {
    if (_disposed) return;
    _setScope(null, armed: false, resetProgress: true);
  }

  /// Clears buffered transcripts while preserving armed state and scope.
  void resetBuffers() {
    if (_disposed) return;
    _clearBuffers(resetProgress: true);
  }

  /// Marks active `QuranScorer` progress so stall recovery resets and yields.
  void noteScorerProgress() {
    _scorerProgressSeq++;
    if (!_armed) {
      if (_latestSeenEpoch != null) {
        _consumedEpoch = _latestSeenEpoch;
        _consumedChars = _latestSeenChars;
      }
      _pendingEpochs.clear();
    }
  }

  void _clearBuffers({required bool resetProgress}) {
    _generation++;
    _pendingEpochs.clear();
    _search.clear();
    if (resetProgress) {
      _latestSeenEpoch = null;
      _latestSeenChars = 0;
      _consumedEpoch = null;
      _consumedChars = 0;
    }
  }

  void _setArmed(bool value) {
    if (_armed == value) return;
    _armed = value;
    _armedNotifier.value = value;
  }

  void _setScope(
    PageAnchorScope? scope, {
    required bool armed,
    required bool resetProgress,
  }) {
    _scope = scope;
    _setArmed(armed);
    _clearBuffers(resetProgress: resetProgress);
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
      final next = _matchPrefixEnd(query, offset, p);
      if (next > offset) {
        offset = next;
        break;
      }
    }
    if (scope.stripBasmalahPrefix && repository.isLoaded) {
      final basmalah = repository.getVerse(1, 1).textPhoneme;
      offset = _matchPrefixEnd(query, offset, basmalah);
    }
    return offset;
  }

  /// Evaluates a transcript chunk for armed hands-free page discovery.
  Future<PageAnchorResolution?> evaluateDiscovery(TranscriptionResult res) =>
      _evaluate(res, isStall: false);

  /// Evaluates a transcript chunk while locked, recovering backward or
  /// cross-surah jumps on the page when `QuranScorer` stalls without interfering
  /// with `AutoReanchorFinder` forward recovery within the current surah.
  Future<PageAnchorResolution?> evaluateStallRecovery(
    TranscriptionResult res, {
    required int currentSurah,
    required int currentAyah,
  }) =>
      _evaluate(
        res,
        isStall: true,
        currentSurah: currentSurah,
        currentAyah: currentAyah,
      );

  Future<PageAnchorResolution?> _evaluate(
    TranscriptionResult res, {
    required bool isStall,
    int currentSurah = 0,
    int currentAyah = 0,
  }) async {
    final scope = _scope;
    if (_disposed || _armed == isStall || scope == null || scope.isEmpty) {
      return null;
    }
    if (!repository.isLoaded) return null;

    final phonemes = extractPhonemes(res);
    if (phonemes.isEmpty) return null;

    if (isStall && _consumedEpoch != null) {
      if (res.streamEpoch < _consumedEpoch!) return null;
      if (_pendingEpochs.isEmpty &&
          res.streamEpoch == _consumedEpoch! &&
          phonemes.length <= _consumedChars) {
        return null;
      }
    }

    _latestSeenEpoch = res.streamEpoch;
    _latestSeenChars = phonemes.length;
    _recordEpoch(res, phonemes);
    final combined = _combinedPhonemes();
    final int epochSkip = isStall ? _consumedOffsetInPending() : 0;
    final String unconsumed =
        epochSkip < combined.length ? combined.substring(epochSkip) : '';
    final int prefixStrip = computePrefixStripLength(unconsumed, scope);
    final int stripChars = epochSkip + prefixStrip;
    final String query =
        prefixStrip < unconsumed.length ? unconsumed.substring(prefixStrip) : '';

    if (query.isEmpty) {
      if (!isStall && res.isFinal && stripChars > 0) _pendingEpochs.clear();
      return null;
    }
    if (isStall) {
      final threshold =
          res.isFinal ? _stallFinalMinChars : _stallPartialMinChars;
      if (query.length < threshold) return null;
    }

    final int evalGen = _generation;
    final int seqBefore = _scorerProgressSeq;
    final VoiceSearchResult? searchRes = await _queryScoped(
      query: query,
      scope: scope,
      isFinal: res.isFinal,
    );

    if (_disposed ||
        _armed == isStall ||
        evalGen != _generation ||
        (isStall && seqBefore != _scorerProgressSeq)) {
      return null;
    }
    if (searchRes == null || !searchRes.isUnique || searchRes.topMatch == null) {
      return null;
    }

    final target = PageAnchorScope.extractAnchorCoord(searchRes.topMatch!);
    // Let QuranScorer's forward AutoReanchorFinder own same-surah forward jumps.
    if (isStall &&
        currentSurah > 0 &&
        target.surah == currentSurah &&
        target.ayah >= currentAyah) {
      return null;
    }

    final replay = [for (final e in _pendingEpochs) e.result];
    _consumedEpoch = _latestSeenEpoch;
    _consumedChars = _latestSeenChars;
    _setArmed(false);
    _generation++;
    _pendingEpochs.clear();
    _search.clear();

    return PageAnchorResolution(
      target: target,
      stripLeadingChars: stripChars,
      replayTranscripts: replay,
      isStallRecovery: isStall,
    );
  }

  Future<VoiceSearchResult?> _queryScoped({
    required String query,
    required PageAnchorScope scope,
    required bool isFinal,
  }) async {
    if (!await _ensureIndexReady() || _disposed) return null;
    if (query.length >= _realtimeMinLength) {
      final partial = await _search.processRealtime(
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
    return null;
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

  int _consumedOffsetInPending() {
    if (_pendingEpochs.isEmpty || _consumedEpoch == null) return 0;
    final first = _pendingEpochs.first;
    if (first.streamEpoch != _consumedEpoch) return 0;
    return min(_consumedChars, first.phonemes.length);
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
    _generation++;
    _setArmed(false);
    _scope = null;
    _clearBuffers(resetProgress: true);
    _search.dispose();
    _armedNotifier.dispose();
  }
}
