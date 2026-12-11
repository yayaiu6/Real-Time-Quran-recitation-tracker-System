import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show ValueListenable, debugPrint, kDebugMode, visibleForTesting;
import 'package:quran_tarteel/quran_tarteel.dart';

import 'sdk_runner.dart';
import 'recitation_engine.dart';

/// Primary recitation engine backed by `quran_tarteel` (`quranlab_tajweedformer`).
class TarteelRecitationEngine extends RecitationEngine {
  final QuranRepository repository;
  final AppSdkRunner _sdk;
  final QuranScorer _scorer;
  final VoiceSearchController _search;
  final PageAnchorCoordinator _pageAnchor;

  final _transcriptCtrl =
      StreamController<({String text, bool isFinal})>.broadcast();
  final _pageAnchorCtrl = StreamController<PageAnchorEvent>.broadcast(
    sync: true,
  );
  final _errorCtrl = StreamController<Object>.broadcast();
  StreamSubscription<TranscriptionResult>? _transcriptSub;
  StreamSubscription<WordMatchedEvent>? _scorerProgressSub;
  StreamSubscription<AutoReanchorEvent>? _reanchorProgressSub;
  final List<StreamSubscription<QuranTarteelLog>> _logSubs = [];

  int _lockedSurah = 0;
  int _lockedAyah = 0;
  int _takeSurah = 0;
  int _takeMinAyah = 0;
  int _takeMaxAyah = 0;
  TajweedConfig _requestedTajweedConfig;
  double? _calibratedQalqalahTau;
  Future<void>? _repoLoadFuture;
  Future<void>? _scorerInitFuture;
  bool _disposed = false;

  TarteelRecitationEngine({
    required this.repository,
    required String apiKey,
    TajweedClientOptions? clientOptions,
    required TrackerConfig initialConfig,
    required bool initialTajweed,
    List<String> ignoreSearchPrefixes = const [],
  })  : _sdk = AppSdkRunner(apiKey: apiKey, clientOptions: clientOptions),
        _requestedTajweedConfig = initialConfig.tajweed,
        _scorer = QuranScorer(
          repository: repository,
          config: initialConfig,
          isTajweed: initialTajweed,
        ),
        _search = VoiceSearchController(
          repository: repository,
          ignorePrefixes: ignoreSearchPrefixes,
          enableDebugLogs: initialConfig.enableDebugLogs,
        ),
        _pageAnchor = PageAnchorCoordinator(
          repository: repository,
          ignorePrefixes: ignoreSearchPrefixes,
          enableDebugLogs: initialConfig.enableDebugLogs,
        ) {
    _logSubs.addAll([
      _scorer.onLog.listen(_emitPackageLog),
      _search.onLog.listen(_emitPackageLog),
      _pageAnchor.onLog.listen(_emitPackageLog),
    ]);
    _scorerProgressSub = _scorer.onWordEvaluated.listen((e) {
      if (e.surah > 0 && e.ayah > 0) {
        _lockedSurah = e.surah;
        _lockedAyah = e.ayah;
        _recordTakeAyah(e.surah, e.ayah);
      }
      _pageAnchor.noteScorerProgress();
    });
    _reanchorProgressSub = _scorer.onAutoReanchored.listen((e) {
      if (e.surah > 0 && e.ayah > 0) {
        _lockedSurah = e.surah;
        _lockedAyah = e.ayah;
        _recordTakeAyah(e.surah, e.ayah);
      }
      _pageAnchor.noteScorerProgress();
    });
    _transcriptSub = _sdk.transcriptionStream.listen(
      _handleTranscription,
      onError: (Object error, StackTrace stackTrace) {
        if (!_disposed && !_errorCtrl.isClosed) {
          _errorCtrl.add(error);
        }
      },
    );
  }

  void _handleTranscription(TranscriptionResult res) {
    if (!res.isFinal && res.streamEpoch != _sdk.currentStreamEpoch) return;
    if (!_transcriptCtrl.isClosed) {
      _transcriptCtrl.add((text: res.text, isFinal: res.isFinal));
    }

    if (_pageAnchor.isArmed) {
      unawaited(_applyResolvedAnchor(_pageAnchor.evaluateDiscovery(res)));
      return;
    }

    if (_scorer.isInitialized) {
      _scorer.feedTranscript(res);
      if (_pageAnchor.activeScope != null) {
        unawaited(
          _applyResolvedAnchor(
            _pageAnchor.evaluateStallRecovery(
              res,
              currentSurah: _lockedSurah,
              currentAyah: _lockedAyah,
            ),
          ),
        );
      }
    }
  }

  Future<void> _applyResolvedAnchor(Future<PageAnchorResolution?> pending) async {
    final resolution = await pending;
    if (_disposed || resolution == null) return;
    _applyAnchorResolution(resolution);
  }

  void _applyAnchorResolution(PageAnchorResolution resolution) {
    if (_disposed || !repository.isLoaded || !_scorer.isInitialized) return;
    final target = resolution.target;
    _lockedSurah = target.surah;
    _lockedAyah = target.ayah;
    _pageAnchor.noteScorerProgress();

    // Notify synchronously first so UI can sync controller state & clear forward
    // highlights before scorer emits WordMatchedEvents.
    if (!_pageAnchorCtrl.isClosed) {
      _pageAnchorCtrl.add((
        surah: target.surah,
        ayah: target.ayah,
        wordInAyah: target.wordInAyah,
        isStallRecovery: resolution.isStallRecovery,
      ));
    }

    _scorer.setTargetWord(
      surah: target.surah,
      ayah: target.ayah,
      wordIndex: target.wordInAyah,
    );
    replayResolvedTranscripts(
      resolution.replayTranscripts,
      stripLeadingChars: resolution.stripLeadingChars,
      feed: _scorer.feedTranscript,
      onFinalFlushed: _scorer.resetBuffer,
    );
  }

  @visibleForTesting
  static void replayResolvedTranscripts(
    List<TranscriptionResult> transcripts, {
    required int stripLeadingChars,
    required void Function(TranscriptionResult result) feed,
    required void Function() onFinalFlushed,
  }) {
    int remainingStrip = stripLeadingChars;
    for (final raw in transcripts) {
      TranscriptionResult toFeed = raw;
      if (remainingStrip > 0) {
        final int len = PageAnchorCoordinator.extractPhonemes(raw).length;
        if (remainingStrip >= len) {
          remainingStrip -= len;
          continue;
        }
        toFeed = trimLeadingPhonemes(raw, remainingStrip);
        remainingStrip = 0;
      }
      if (toFeed.text.isNotEmpty || toFeed.tokens.isNotEmpty) {
        feed(toFeed);
        if (toFeed.isFinal) {
          onFinalFlushed();
        }
      }
    }
  }

  @override
  bool get isInitialized => _sdk.isInitialized;
  @override
  TajweedSharing? get sharing => _sdk.sharing;

  @override
  Future<({String decodedText, String diagnosisJson})?>
      runDebugSampleClipAndDiagnose() =>
          _sdk.runDebugSampleClipAndDiagnose();

  @override
  Stream<({String text, bool isFinal})> get onTranscript =>
      _transcriptCtrl.stream;
  @override
  Stream<WordMatchedEvent> get onWordEvaluated => _scorer.onWordEvaluated;
  @override
  Stream<AutoReanchorEvent> get onAutoReanchored => _scorer.onAutoReanchored;
  @override
  Stream<PageAnchorEvent> get onPageAnchored => _pageAnchorCtrl.stream;
  @override
  Stream<bool> get onSearchLoadingChanged => _search.onIndexLoadingChanged;
  @override
  Stream<VoiceSearchResult?> get onSearchResult => _search.onSearchResult;
  @override
  Stream<Object> get onEngineError => _errorCtrl.stream;
  @override
  VoiceSearchResult? get currentSearchResult => _search.currentResult;

  @override
  bool get isPageAnchorArmed => _pageAnchor.isArmed;
  @override
  ValueListenable<bool> get pageAnchorArmedListenable =>
      _pageAnchor.armedListenable;

  @override
  void armPageAnchor(PageAnchorScope scope) {
    if (_disposed) return;
    _pageAnchor.arm(scope);
    if (_scorer.isInitialized) {
      _scorer.resetBuffer();
    }
  }

  @override
  void updateActivePageScope(PageAnchorScope? scope) {
    if (_disposed || _pageAnchor.isArmed) return;
    _pageAnchor.setLockedScope(scope);
  }

  @override
  void cancelPageAnchor() {
    _pageAnchor.disarm();
  }

  @visibleForTesting
  static TranscriptionResult trimLeadingPhonemes(
    TranscriptionResult res,
    int skipChars,
  ) {
    if (skipChars <= 0) return res;
    if (res.tokens.isEmpty) {
      final text = (res.text.contains('<') || res.text.contains('|'))
          ? PageAnchorCoordinator.extractPhonemes(res)
          : res.text.trim();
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

    void appendKept(String tok, double dur, int idx) {
      keptTokens.add(tok);
      if (idx < res.timestamps.length) keptTimestamps.add(res.timestamps[idx]);
      if (idx < res.durations.length) keptDurations.add(dur);
      if (idx < res.neuralAcoustics.length) {
        keptAcoustics.add(res.neuralAcoustics[idx]);
      }
    }

    for (var i = 0; i < res.tokens.length; i++) {
      final tok = res.tokens[i];
      if (PhoneticSymbols.isControlToken(tok)) {
        if (remaining == 0) {
          appendKept(tok, i < res.durations.length ? res.durations[i] : 0.0, i);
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
      appendKept(keptTok, scaledDur, i);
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

  void _recordTakeAyah(int surah, int ayah) {
    if (_takeSurah != surah) {
      _takeSurah = surah;
      _takeMinAyah = ayah;
      _takeMaxAyah = ayah;
    } else {
      if (ayah < _takeMinAyah) _takeMinAyah = ayah;
      if (ayah > _takeMaxAyah) _takeMaxAyah = ayah;
    }
    _sdk.setActiveTakeRecitedRange(
      surah: _takeSurah,
      ayahFrom: _takeMinAyah,
      ayahTo: _takeMaxAyah,
    );
  }

  void _resetTakeAyahRange() {
    _takeSurah = 0;
    _takeMinAyah = 0;
    _takeMaxAyah = 0;
    _sdk.clearActiveTakeRecitedRange();
  }

  TajweedConfig _resolveTajweedConfig(TajweedConfig base) {
    if (base.qalqalahTau != null || _calibratedQalqalahTau == null) {
      return base;
    }
    return base.copyWith(qalqalahTau: _calibratedQalqalahTau);
  }

  void _setDebugLogs(bool enabled) {
    _search.enableDebugLogs = enabled;
    _pageAnchor.enableDebugLogs = enabled;
  }

  static void _emitPackageLog(QuranTarteelLog entry) {
    if (kDebugMode) {
      debugPrint(entry.toString());
    }
  }

  @override
  Future<bool> isModelCached() => _sdk.isModelCached();

  @override
  Future<void> removeCachedModels() {
    _calibratedQalqalahTau = null;
    return _sdk.removeCachedModels();
  }

  @override
  Future<void> cancelPendingDownload() => _sdk.cancelPendingDownload();

  @override
  Future<void> initialize({
    void Function(int done, int total)? onDownloadProgress,
  }) async {
    await _sdk.initialize(onDownloadProgress: onDownloadProgress);
    _calibratedQalqalahTau = _sdk.calibratedQalqalahTau;
    if (!_disposed && _calibratedQalqalahTau != null) {
      _scorer.updateTajweedConfig(
        _resolveTajweedConfig(_requestedTajweedConfig),
      );
    }
  }

  @override
  Future<void> prepareTracker({
    int? surah,
    int? ayah,
    required TrackerConfig config,
    required bool isTajweed,
  }) async {
    if (_disposed) return;
    _requestedTajweedConfig = config.tajweed;
    _setDebugLogs(config.enableDebugLogs);
    if (!repository.isLoaded) {
      await (_repoLoadFuture ??= repository.loadAsset().whenComplete(() {
        _repoLoadFuture = null;
      }));
    }
    if (_disposed) return;
    if (!_scorer.isInitialized && repository.isLoaded) {
      await (_scorerInitFuture ??= _scorer.initialize().whenComplete(() {
        _scorerInitFuture = null;
      }));
    }
    if (_disposed) return;
    if (repository.isLoaded && _scorer.isInitialized) {
      _scorer.updateConfig(
        config.copyWith(tajweed: _resolveTajweedConfig(config.tajweed)),
      );
      _scorer.setTajweedMode(isTajweed);
      if (surah != null && surah >= 1 && surah <= 114) {
        final int? validAyah = _sanitizeTargetAyah(surah, ayah);
        _lockedSurah = surah;
        _lockedAyah = validAyah ?? 0;
        _pageAnchor.noteScorerProgress();
        _scorer.setTarget(surah: surah, ayah: validAyah);
      }
    }
  }

  @override
  void transcribe(Int16List audioChunk, {bool isFinal = false}) =>
      _sdk.transcribe(audioChunk, isFinal: isFinal);

  @override
  void resetBuffer() {
    _resetTakeAyahRange();
    _pageAnchor.resetBuffers();
    _sdk.resetBuffer();
  }

  @override
  void flushThenReset() {
    final bool wasArmed = _pageAnchor.isArmed;
    cancelPageAnchor();
    if (wasArmed) {
      _resetTakeAyahRange();
      _sdk.resetBuffer();
    } else {
      _sdk.flushThenReset();
      _takeSurah = 0;
      _takeMinAyah = 0;
      _takeMaxAyah = 0;
    }
  }

  @override
  void setTarget({required int surah, int? ayah}) {
    if (surah < 1 || surah > 114) return;
    cancelPageAnchor();
    _resetTakeAyahRange();
    final int? validAyah = _sanitizeTargetAyah(surah, ayah);
    _lockedSurah = surah;
    _lockedAyah = validAyah ?? 0;
    _pageAnchor.noteScorerProgress();
    if (repository.isLoaded && _scorer.isInitialized) {
      _scorer.setTarget(surah: surah, ayah: validAyah);
    }
    _sdk.resetBuffer();
    _scorer.resetBuffer();
  }

  int? _sanitizeTargetAyah(int surah, int? ayah) {
    if (ayah == null) return null;
    if (!repository.isLoaded) return ayah >= 1 ? ayah : null;
    final int maxAyah = repository.getSurah(surah).length;
    return (ayah >= 1 && ayah <= maxAyah) ? ayah : null;
  }

  @override
  void finalize() {
    cancelPageAnchor();
    _resetTakeAyahRange();
    _sdk.resetBuffer();
    _scorer.resetBuffer();
  }

  @override
  void updateConfig(TrackerConfig config) {
    _requestedTajweedConfig = config.tajweed;
    _setDebugLogs(config.enableDebugLogs);
    _scorer.updateConfig(
      config.copyWith(tajweed: _resolveTajweedConfig(config.tajweed)),
    );
  }

  @override
  void updateTajweedConfig(TajweedConfig config) {
    _requestedTajweedConfig = config;
    _scorer.updateTajweedConfig(_resolveTajweedConfig(config));
  }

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
    await _scorerProgressSub?.cancel();
    _scorerProgressSub = null;
    await _reanchorProgressSub?.cancel();
    _reanchorProgressSub = null;
    for (final sub in _logSubs) {
      await sub.cancel();
    }
    _logSubs.clear();
    _pageAnchor.dispose();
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
