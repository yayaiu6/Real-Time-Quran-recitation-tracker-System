import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show ValueListenable, debugPrint, kDebugMode;
import 'package:quran_tarteel/quran_tarteel.dart';

import 'outside_context.dart';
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
  final _recitationCtrl = StreamController<RecitationEvent>.broadcast();
  final _errorCtrl = StreamController<Object>.broadcast();
  int _pageAnchorToken = 0;
  ({int epoch, String prefix})? _acquisitionCut;
  TranscriptionResult? _latestScoringEvidence;
  StreamSubscription<TranscriptionResult>? _transcriptSub;
  StreamSubscription<RecitationEvent>? _scorerEventSub;
  final List<StreamSubscription<QuranTarteelLog>> _logSubs = [];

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
  }) : _sdk = AppSdkRunner(apiKey: apiKey, clientOptions: clientOptions),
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
    _scorerEventSub = _scorer.onEvent.listen(
      (RecitationEvent event) {
        if (_disposed) return;
        if (event is WordPlacementEvent) {
          final key = _scorer.keyOf(event.wordIndex, trackId: event.trackId);
          if (key != null) {
            _recordTakeAyah(key.surah, key.ayah);
          }
        } else if (event is AutoReanchorEvent) {
          final key = _scorer.keyOf(event.newWordIndex, trackId: event.trackId);
          if (key != null) {
            _recordTakeAyah(key.surah, key.ayah);
          }
        }
        if (!_recitationCtrl.isClosed) {
          _recitationCtrl.add(event);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!_disposed && !_errorCtrl.isClosed) {
          _errorCtrl.add(error);
        }
      },
    );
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
    if (_disposed) return;
    if (res.streamEpoch < _sdk.minAcceptedEpoch) return;
    if (!res.isFinal && res.streamEpoch != _sdk.currentStreamEpoch) return;
    if (!_transcriptCtrl.isClosed) {
      _transcriptCtrl.add((text: res.text, isFinal: res.isFinal));
    }

    if (_pageAnchor.isArmed) {
      final int token = _pageAnchorToken;
      unawaited(
        _applyResolvedAnchor(_pageAnchor.evaluateDiscovery(res), token),
      );
      return;
    }

    if (_scorer.isInitialized) {
      _latestScoringEvidence = res;
      final cut = _acquisitionCut;
      if (cut != null && res.streamEpoch == cut.epoch) {
        if (PageAnchorCoordinator.extractPhonemes(res).startsWith(cut.prefix)) {
          _scorer.feedTranscript(trimLeadingPhonemes(res, cut.prefix.length));
        }
      } else {
        _acquisitionCut = null;
        _scorer.feedTranscript(res);
      }
    }
  }

  Future<void> _applyResolvedAnchor(
    Future<PageAnchorResolution?> pending,
    int token,
  ) async {
    final resolution = await pending;
    if (_disposed || resolution == null || token != _pageAnchorToken) return;
    _applyAnchorResolution(resolution);
  }

  void _applyAnchorResolution(PageAnchorResolution resolution) {
    if (_disposed || !repository.isLoaded || !_scorer.isInitialized) return;
    final target = resolution.target;

    // Notify synchronously first so UI can sync controller state & clear forward
    // highlights before scorer emits WordPlacementEvents.
    if (!_pageAnchorCtrl.isClosed) {
      _pageAnchorCtrl.add((
        surah: target.surah,
        ayah: target.ayah,
        wordInAyah: target.wordInAyah,
      ));
    }

    _scorer.setTargetWord((
      surah: target.surah,
      ayah: target.ayah,
      word: target.wordInAyah + 1,
    ));
    if (resolution.global && !resolution.replayTranscripts.last.isFinal) {
      _acquisitionCut = (
        epoch: resolution.replayTranscripts.last.streamEpoch,
        prefix: PageAnchorCoordinator.extractPhonemes(
          resolution.replayTranscripts.last,
        ).substring(0, resolution.stripLeadingChars),
      );
    }
    replayResolvedTranscripts(
      resolution.replayTranscripts,
      stripLeadingChars: resolution.stripLeadingChars,
      feed: _scorer.feedTranscript,
      onFinalFlushed: _scorer.resetBuffer,
    );
  }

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
  runDebugSampleClipAndDiagnose() => _sdk.runDebugSampleClipAndDiagnose();

  @override
  Stream<({String text, bool isFinal})> get onTranscript =>
      _transcriptCtrl.stream;
  @override
  Stream<RecitationEvent> get onRecitationEvent => _recitationCtrl.stream;
  @override
  QuranWordKey? wordKeyOf(int wordIndex, {int? trackId}) =>
      _scorer.keyOf(wordIndex, trackId: trackId);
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
  ValueListenable<bool> get pageAnchorArmedListenable =>
      _pageAnchor.armedListenable;
  @override
  ValueListenable<AyahSearchMatch?> get pageAnchorPreview =>
      _pageAnchor.preview;

  @override
  void armPageAnchor(PageAnchorScope scope) {
    if (_disposed) return;
    _acquisitionCut = null;
    _pageAnchorToken++;
    _pageAnchor.arm(scope);
    if (_scorer.isInitialized) {
      _scorer.resetBuffer();
    }
  }

  @override
  void cancelPageAnchor() {
    _pageAnchorToken++;
    _pageAnchor.disarm();
  }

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
        speech: res.speech,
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
      speech: res.speech,
    );
  }

  static int? findPlacementCut(
    TranscriptionResult transcript, {
    required double endTimestamp,
    required String heard,
  }) {
    if (!endTimestamp.isFinite || endTimestamp <= 0 || heard.isEmpty)
      return null;
    final text = StringBuffer();
    final boundaries = <int>{0};
    int? cut;
    for (var i = 0; i < transcript.tokens.length; i++) {
      if (i >= transcript.timestamps.length) return null;
      final token = transcript.tokens[i];
      if (PhoneticSymbols.isControlToken(token)) continue;
      text.write(token);
      final end = text.length;
      if ((transcript.timestamps[i] - endTimestamp).abs() < 0.000001 &&
          boundaries.contains(end - heard.length) &&
          text.toString().endsWith(heard)) {
        if (cut != null) return null;
        cut = end;
      }
      boundaries.add(end);
    }
    return cut;
  }

  @override
  void advanceSurah(int surah, WordPlacementEvent boundary) {
    final evidence = _latestScoringEvidence;
    final cut =
        evidence == null ||
            boundary.isStructuralSkip ||
            evidence.streamEpoch != _sdk.currentStreamEpoch
        ? null
        : findPlacementCut(
            evidence,
            endTimestamp: boundary.endTimestamp,
            heard: boundary.cleanAsr,
          );
    if (evidence == null || cut == null) {
      setTarget(surah: surah, ayah: 1);
      return;
    }
    _resetTakeAyahRange();
    _scorer.setTargetAyah(surah, 1);
    _acquisitionCut = (
      epoch: evidence.streamEpoch,
      prefix: PageAnchorCoordinator.extractPhonemes(evidence).substring(0, cut),
    );
    _scorer.feedTranscript(trimLeadingPhonemes(evidence, cut));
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
    if (base.qalqalahTau != null) return base;
    return _calibratedQalqalahTau == null
        ? base.copyWith(checkQalqalah: false)
        : base.copyWith(qalqalahTau: _calibratedQalqalahTau);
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
      _scorer.updateConfig(
        _scorer.config.copyWith(
          tajweed: _resolveTajweedConfig(_requestedTajweedConfig),
        ),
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
        _applyScorerTarget(surah, validAyah);
      }
    }
  }

  @override
  void transcribe(Int16List audioChunk, {bool isFinal = false}) =>
      _sdk.transcribe(audioChunk, isFinal: isFinal);

  @override
  void resetBuffer() {
    _resetTakeAyahRange();
    _acquisitionCut = null;
    _latestScoringEvidence = null;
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
    _acquisitionCut = null;
    _latestScoringEvidence = null;
    cancelPageAnchor();
    _resetTakeAyahRange();
    final int? validAyah = _sanitizeTargetAyah(surah, ayah);
    if (repository.isLoaded && _scorer.isInitialized) {
      _applyScorerTarget(surah, validAyah);
    }
    _sdk.resetBuffer();
    _scorer.resetBuffer();
  }

  void _applyScorerTarget(int surah, int? ayah) {
    if (ayah != null) {
      _scorer.setTargetAyah(surah, ayah);
    } else {
      _scorer.setTargetSurah(surah);
    }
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
  Future<bool> isOutsideContextPassage(
    String text, {
    required int expectedSurah,
    required int expectedAyah,
  }) async {
    if (_disposed || _pageAnchor.isArmed) return false;
    if (text.length < 36) return false;
    // Realtime search only returns a result when it is unique; weakly
    // supported or ambiguous evidence abstains here. Require the tail half
    // of the same segment to independently agree on the same outside
    // location before reporting it.
    final result = await _search.processRealtime(text, minLength: 18);
    if (!OutsideContextClassifier.isOutside(
      result,
      expectedSurah: expectedSurah,
      expectedAyah: expectedAyah,
    )) {
      return false;
    }
    final tail = text.substring(text.length ~/ 2);
    final tailResult = await _search.processRealtime(tail, minLength: 18);
    return StallDetector.agreesOutside(
      result,
      tailResult,
      expectedSurah: expectedSurah,
      expectedAyah: expectedAyah,
    );
  }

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
    await _scorerEventSub?.cancel();
    _scorerEventSub = null;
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
    if (!_recitationCtrl.isClosed) {
      await _recitationCtrl.close();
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
