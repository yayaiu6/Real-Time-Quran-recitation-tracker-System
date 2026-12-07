import 'dart:async';
import 'dart:math' show max, min;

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

  /// Resolves the anchor word index for [match] using midpoint semantics on
  /// multi-ayah spans so playback locks safely into the matched passage.
  static PageAnchorCoord extractAnchorCoord(AyahSearchMatch match) {
    final int w = match.isMultiAyah ? match.wordIdx : match.startWordIdx;
    return (surah: match.surah, ayah: match.ayah, wordInAyah: w < 0 ? 0 : w);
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
  int _generation = 0;
  int _scorerProgressSeq = 0;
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

  /// Arms one-shot hands-free discovery scoped strictly to [scope].
  void arm(PageAnchorScope scope) {
    if (_disposed) return;
    _setScope(scope.isEmpty ? null : scope, armed: !scope.isEmpty);
    if (_armed) unawaited(_ensureIndexReady());
  }

  /// Updates the active Mushaf page while already locked so backward or
  /// cross-surah jumps can recover if `QuranScorer` stalls.
  void setLockedScope(PageAnchorScope? scope) {
    if (_disposed) return;
    _setScope(scope == null || scope.isEmpty ? null : scope, armed: false);
  }

  /// Clears armed discovery and active scope completely.
  void disarm() {
    if (_disposed) return;
    _setScope(null, armed: false);
  }

  /// Clears buffered transcripts while preserving armed state and scope.
  void resetBuffers() {
    if (_disposed) return;
    _generation++;
    _pendingEpochs.clear();
    _search.clear();
  }

  /// Marks active `QuranScorer` progress so stall recovery resets and yields.
  void noteScorerProgress() {
    _scorerProgressSeq++;
    if (!_armed) _pendingEpochs.clear();
  }

  void _setScope(PageAnchorScope? scope, {required bool armed}) {
    _generation++;
    _armed = armed;
    _scope = scope;
    _pendingEpochs.clear();
    _search.clear();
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

    _recordEpoch(res, phonemes);
    final combined = _combinedPhonemes();
    final int stripChars = computePrefixStripLength(combined, scope);
    final String query =
        stripChars < combined.length ? combined.substring(stripChars) : '';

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
    _armed = false;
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
    _armed = false;
    _scope = null;
    _pendingEpochs.clear();
    _search.dispose();
  }
}
