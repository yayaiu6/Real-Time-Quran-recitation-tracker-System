import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:quran_tarteel/quran_tarteel.dart';
// Reuse TranscriptNormalizer directly without modifying the quran_tarteel package.
// ignore: implementation_imports
import 'package:quran_tarteel/src/dictation/transcript_normalizer.dart';

import 'sdk_runner.dart';
import 'recitation_engine.dart';

/// Primary recitation engine backed by `quran_tarteel` (`quranlab_tajweedformer`).
class TarteelRecitationEngine extends RecitationEngine {
  final QuranRepository repository;
  final AppSdkRunner _sdk;
  final QuranScorer _scorer;
  final VoiceSearchController _search;

  final _transcriptCtrl =
      StreamController<({String text, bool isFinal})>.broadcast();
  final _pageAnchorCtrl =
      StreamController<({int surah, int ayah, int wordInAyah})>.broadcast(
        sync: true,
      );
  final _errorCtrl = StreamController<Object>.broadcast();
  StreamSubscription<TranscriptionResult>? _transcriptSub;
  PageAnchorReference? _pageAnchor;
  int? _anchorSkipEpoch;
  int _anchorSkipChars = 0;
  String _pendingAnchorPhonemes = '';
  static const int _maxPendingAnchorPhonemes = 120;
  bool _disposed = false;

  TarteelRecitationEngine({
    required this.repository,
    required String apiKey,
    TajweedClientOptions? clientOptions,
    required TrackerConfig initialConfig,
    required bool initialTajweed,
    List<String> ignoreSearchPrefixes = const [],
  })  : _sdk = AppSdkRunner(apiKey: apiKey, clientOptions: clientOptions),
        _scorer = QuranScorer(
          repository: repository,
          config: initialConfig,
          isTajweed: initialTajweed,
        ),
        _search = VoiceSearchController(
          repository: repository,
          ignorePrefixes: ignoreSearchPrefixes,
        ) {
    _transcriptSub = _sdk.transcriptionStream.listen(
      (res) {
        if (!res.isFinal && res.streamEpoch != _sdk.currentStreamEpoch) return;
        if (!_transcriptCtrl.isClosed) {
          _transcriptCtrl.add((text: res.text, isFinal: res.isFinal));
        }
        var justAnchored = false;
        if (_pageAnchor != null) {
          justAnchored = _tryResolvePageAnchor(res);
          if (!justAnchored) {
            return;
          }
          // Fall through immediately to score the anchored transcript!
        }
        if (_scorer.isInitialized) {
          final TranscriptionResult toFeed =
              (_anchorSkipChars > 0 && _anchorSkipEpoch == res.streamEpoch)
              ? trimLeadingPhonemes(res, _anchorSkipChars)
              : res;
          if (toFeed.text.isNotEmpty || toFeed.tokens.isNotEmpty) {
            _scorer.feedTranscript(toFeed);
            if (justAnchored && toFeed.isFinal) {
              _scorer.resetBuffer();
            }
          }
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!_disposed && !_errorCtrl.isClosed) {
          _errorCtrl.add(error);
        }
      },
    );
  }

  @override
  bool get isInitialized => _sdk.isInitialized;
  @override
  TajweedSharing? get sharing => _sdk.sharing;

  @override
  Stream<({String text, bool isFinal})> get onTranscript =>
      _transcriptCtrl.stream;
  @override
  Stream<WordMatchedEvent> get onWordEvaluated => _scorer.onWordEvaluated;
  @override
  Stream<AutoReanchorEvent> get onAutoReanchored => _scorer.onAutoReanchored;
  @override
  Stream<({int surah, int ayah, int wordInAyah})> get onPageAnchored =>
      _pageAnchorCtrl.stream;
  @override
  Stream<bool> get onSearchLoadingChanged => _search.onIndexLoadingChanged;
  @override
  Stream<VoiceSearchResult?> get onSearchResult => _search.onSearchResult;
  @override
  Stream<Object> get onEngineError => _errorCtrl.stream;
  @override
  VoiceSearchResult? get currentSearchResult => _search.currentResult;

  @override
  bool get isPageAnchorArmed => _pageAnchor != null;

  @override
  void armPageAnchor(PageAnchorReference reference) {
    if (_disposed) return;
    _pageAnchor = reference.isEmpty ? null : reference;
    _clearAnchorSkip();
    if (_scorer.isInitialized) {
      _scorer.resetBuffer();
    }
  }

  @override
  void cancelPageAnchor() {
    _pageAnchor = null;
    _clearAnchorSkip();
  }

  void _clearAnchorSkip() {
    _anchorSkipEpoch = null;
    _anchorSkipChars = 0;
    _pendingAnchorPhonemes = '';
  }

  /// Resolves one page-anchor step across epochs, returning either the resolved
  /// target coordinate + current-epoch skip count or the updated pending buffer.
  @visibleForTesting
  static ({
    bool matched,
    ({int surah, int ayah, int wordInAyah})? target,
    int skipCharsInCurrent,
    String nextPendingPhonemes,
  }) resolveAnchorStep({
    required PageAnchorReference reference,
    required String priorPhonemes,
    required String currentQuery,
    required TrackerConfig config,
    required bool isFinal,
  }) {
    if (currentQuery.isEmpty) {
      return (
        matched: false,
        target: null,
        skipCharsInCurrent: 0,
        nextPendingPhonemes: priorPhonemes,
      );
    }

    final combined = '$priorPhonemes$currentQuery';
    final match = reference.findMatch(
      combined,
      config: config,
      isFinal: isFinal,
    );
    if (match == null) {
      final bounded = combined.length > _maxPendingAnchorPhonemes
          ? combined.substring(combined.length - _maxPendingAnchorPhonemes)
          : combined;
      return (
        matched: false,
        target: null,
        skipCharsInCurrent: 0,
        nextPendingPhonemes: isFinal ? bounded : priorPhonemes,
      );
    }

    final int priorLen = priorPhonemes.length;
    if (match.probeOffset >= priorLen) {
      return (
        matched: true,
        target: (
          surah: match.surah,
          ayah: match.ayah,
          wordInAyah: match.wordInAyah,
        ),
        skipCharsInCurrent: match.probeOffset - priorLen,
        nextPendingPhonemes: '',
      );
    }

    final int alreadySpokenChars = priorLen - match.probeOffset;
    final targetCoord = reference.coordAfterPhonemes(
      match.wordIndex,
      alreadySpokenChars,
    );
    return (
      matched: true,
      target: targetCoord,
      skipCharsInCurrent: 0,
      nextPendingPhonemes: '',
    );
  }

  bool _tryResolvePageAnchor(TranscriptionResult res) {
    final ref = _pageAnchor;
    if (ref == null || !repository.isLoaded || !_scorer.isInitialized) {
      return false;
    }

    final query = _normalizeQuery(res);
    if (query.isEmpty) return false;

    final step = resolveAnchorStep(
      reference: ref,
      priorPhonemes: _pendingAnchorPhonemes,
      currentQuery: query,
      config: _scorer.config,
      isFinal: res.isFinal,
    );
    if (!step.matched || step.target == null) {
      _pendingAnchorPhonemes = step.nextPendingPhonemes;
      return false;
    }

    final target = step.target!;

    // One-shot: disarm immediately once matched on this page.
    _pageAnchor = null;
    _pendingAnchorPhonemes = '';
    if (step.skipCharsInCurrent > 0) {
      _anchorSkipEpoch = res.streamEpoch;
      _anchorSkipChars = step.skipCharsInCurrent;
    } else {
      _anchorSkipEpoch = null;
      _anchorSkipChars = 0;
    }

    // Notify synchronously first so UI can sync controller state & clear forward
    // highlights before scorer emits WordMatchedEvents.
    if (!_pageAnchorCtrl.isClosed) {
      _pageAnchorCtrl.add(target);
    }

    _scorer.setTargetWord(
      surah: target.surah,
      ayah: target.ayah,
      wordIndex: target.wordInAyah,
    );
    return true;
  }

  String _normalizeQuery(TranscriptionResult res) {
    if (res.tokens.isEmpty) return res.text.trim();
    return TranscriptNormalizer(config: _scorer.config).normalize(res).text;
  }

  @visibleForTesting
  static TranscriptionResult trimLeadingPhonemes(
    TranscriptionResult res,
    int skipChars,
  ) {
    if (skipChars <= 0) return res;
    if (res.tokens.isEmpty) {
      final text = res.text.trim();
      return TranscriptionResult(
        text: text.length > skipChars ? text.substring(skipChars) : '',
        isFinal: res.isFinal,
        startTime: res.startTime,
        streamEpoch: res.streamEpoch,
        audioElapsedSeconds: res.audioElapsedSeconds,
      );
    }

    final keptTokens = <String>[];
    final keptTimestamps = <double>[];
    final keptDurations = <double>[];
    final keptAcoustics = <TokenNeuralAcoustics>[];
    var remaining = skipChars;

    for (var i = 0; i < res.tokens.length; i++) {
      final tok = res.tokens[i];
      if (PhoneticSymbols.isControlToken(tok)) {
        if (remaining == 0) {
          keptTokens.add(tok);
          if (i < res.timestamps.length) keptTimestamps.add(res.timestamps[i]);
          if (i < res.durations.length) keptDurations.add(res.durations[i]);
          if (i < res.neuralAcoustics.length) {
            keptAcoustics.add(res.neuralAcoustics[i]);
          }
        }
        continue;
      }
      if (remaining >= tok.length) {
        remaining -= tok.length;
        continue;
      }
      final keptTok = remaining > 0 ? tok.substring(remaining) : tok;
      final dur = i < res.durations.length ? res.durations[i] : 0.0;
      final scaledDur = remaining > 0 && tok.isNotEmpty
          ? dur * (keptTok.length / tok.length)
          : dur;
      remaining = 0;

      keptTokens.add(keptTok);
      if (i < res.timestamps.length) keptTimestamps.add(res.timestamps[i]);
      if (i < res.durations.length) keptDurations.add(scaledDur);
      if (i < res.neuralAcoustics.length) {
        keptAcoustics.add(res.neuralAcoustics[i]);
      }
    }

    return TranscriptionResult(
      text: keptTokens.join(''),
      isFinal: res.isFinal,
      startTime: res.startTime,
      tokens: keptTokens,
      timestamps: keptTimestamps,
      durations: keptDurations,
      neuralAcoustics: keptAcoustics,
      streamEpoch: res.streamEpoch,
      audioElapsedSeconds: res.audioElapsedSeconds,
    );
  }

  @override
  Future<bool> isModelCached() => _sdk.isModelCached();

  @override
  Future<void> removeCachedModels() => _sdk.removeCachedModels();

  @override
  Future<void> cancelPendingDownload() => _sdk.cancelPendingDownload();

  @override
  Future<void> initialize({
    void Function(int done, int total)? onDownloadProgress,
  }) =>
      _sdk.initialize(onDownloadProgress: onDownloadProgress);

  @override
  Future<void> prepareTracker({
    int? surah,
    int? ayah,
    required TrackerConfig config,
    required bool isTajweed,
  }) async {
    if (_disposed) return;
    if (!repository.isLoaded) await repository.loadAsset();
    if (_disposed) return;
    if (!_scorer.isInitialized && repository.isLoaded) {
      await _scorer.initialize();
    }
    if (_disposed) return;
    if (repository.isLoaded &&
        _scorer.isInitialized &&
        surah != null &&
        surah > 0) {
      _scorer.updateConfig(config);
      _scorer.setTajweedMode(isTajweed);
      _scorer.setTarget(surah: surah, ayah: ayah);
    }
  }

  @override
  void transcribe(Int16List audioChunk, {bool isFinal = false}) =>
      _sdk.transcribe(audioChunk, isFinal: isFinal);

  @override
  void resetBuffer() {
    _clearAnchorSkip();
    _sdk.resetBuffer();
  }

  @override
  void flushThenReset() {
    final bool wasArmed = _pageAnchor != null;
    cancelPageAnchor();
    if (wasArmed) {
      _sdk.resetBuffer();
    } else {
      _sdk.flushThenReset();
    }
  }

  @override
  void setTarget({required int surah, int? ayah}) {
    cancelPageAnchor();
    if (repository.isLoaded && _scorer.isInitialized) {
      _scorer.setTarget(surah: surah, ayah: ayah);
    }
    _sdk.resetBuffer();
    _scorer.resetBuffer();
  }

  @override
  void finalize() {
    cancelPageAnchor();
    _sdk.resetBuffer();
    _scorer.resetBuffer();
  }

  @override
  void updateConfig(TrackerConfig config) => _scorer.updateConfig(config);

  @override
  void updateTajweedConfig(TajweedConfig config) =>
      _scorer.updateTajweedConfig(config);

  @override
  void setTajweedMode(bool active) => _scorer.setTajweedMode(active);

  @override
  Future<void> startSearch() => _search.startSearch();

  @override
  Future<({int surah, int ayah})?> processRealtimeSearch(String text) async {
    final res = await _search.processRealtime(text);
    final top = res?.topMatch;
    return top != null ? (surah: top.surah, ayah: top.ayah) : null;
  }

  @override
  Future<({int surah, int ayah})?> stopSearch(String finalText) async {
    final res = await _search.stopSearch(finalText);
    final top = res?.topMatch;
    return top != null ? (surah: top.surah, ayah: top.ayah) : null;
  }

  @override
  void clearSearch() => _search.clear();

  /// Releases subscriptions, scorer, voice search, and native SDK handles cleanly.
  @override
  Future<void> destroyAsync({bool closeClient = true}) async {
    if (_disposed) return;
    _disposed = true;
    await _transcriptSub?.cancel();
    _transcriptSub = null;
    _search.dispose();
    _scorer.dispose();
    await _sdk.destroyAsync(closeClient: closeClient);
    if (!_transcriptCtrl.isClosed) {
      await _transcriptCtrl.close();
    }
    if (!_pageAnchorCtrl.isClosed) {
      await _pageAnchorCtrl.close();
    }
    if (!_errorCtrl.isClosed) {
      await _errorCtrl.close();
    }
  }

  @override
  void destroy() {
    unawaited(destroyAsync());
  }
}
