import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:quran_tarteel/quran_tarteel.dart';

/// Coordinate resolved when hands-free page discovery locks onto a verse on
/// the visible Mushaf page.
typedef PageAnchorCoord = ({int surah, int ayah, int wordInAyah});

/// Event emitted when hands-free page discovery anchors onto a verse on the
/// visible Mushaf page.
typedef PageAnchorEvent = ({
  int surah,
  int ayah,
  int wordInAyah,
});

/// Result produced by [PageAnchorCoordinator] once a verse on the active Mushaf
/// page is uniquely identified.
class PageAnchorResolution {
  final PageAnchorCoord target;
  final int stripLeadingChars;
  final List<TranscriptionResult> replayTranscripts;

  const PageAnchorResolution({
    required this.target,
    required this.stripLeadingChars,
    required this.replayTranscripts,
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

/// Coordinates page-scoped [VoiceSearchController] hands-free discovery using
/// `quran_tarteel` APIs only.
class PageAnchorCoordinator {
  static final RegExp _controlOrSpacePattern = RegExp(r'<[^>]+>|\||\s+');
  static const int _maxPendingEpochs = 5;
  static const int _maxPendingChars = 120;
  static const int _realtimeMinLength = 6;
  static const int _finalMinLength = 2;

  final QuranRepository repository;
  final List<String> ignorePrefixes;
  final VoiceSearchController _search;

  final List<({int streamEpoch, TranscriptionResult result, String phonemes})>
      _pendingEpochs = [];

  PageAnchorScope? _scope;
  bool _armed = false;
  final ValueNotifier<bool> _armedNotifier = ValueNotifier<bool>(false);
  int _generation = 0;
  bool _disposed = false;
  String? _basmalahPhonemes;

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

  /// Arms one-shot hands-free discovery scoped strictly to [scope].
  void arm(PageAnchorScope scope) {
    if (_disposed) return;
    _setScope(
      scope.isEmpty ? null : scope,
      armed: !scope.isEmpty,
    );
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
    _pendingEpochs.clear();
    _search.clear();
  }

  void _setArmed(bool value) {
    if (_armed == value) return;
    _armed = value;
    _armedNotifier.value = value;
  }

  void _setScope(
    PageAnchorScope? scope, {
    required bool armed,
  }) {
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
      final next = _matchPrefixEnd(query, offset, p);
      if (next > offset) {
        offset = next;
        break;
      }
    }
    if (scope.stripBasmalahPrefix && repository.isLoaded) {
      final basmalah = _basmalahPhonemes ??=
          repository.getVerse(1, 1).phonemeWords.join();
      offset = _matchPrefixEnd(query, offset, basmalah);
    }
    return offset;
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
    final combined = _combinedPhonemes();
    final int prefixStrip = computePrefixStripLength(combined, scope);
    final String query =
        prefixStrip < combined.length ? combined.substring(prefixStrip) : '';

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
    if (searchRes == null || !searchRes.isUnique || searchRes.topMatch == null) {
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
    _setScope(null, armed: false);
    _search.dispose();
    _armedNotifier.dispose();
  }
}
