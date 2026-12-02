import 'dart:async';
import 'dart:typed_data';

import 'package:quran_tarteel/quran_tarteel.dart';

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
  final _errorCtrl = StreamController<Object>.broadcast();
  StreamSubscription<TranscriptionResult>? _transcriptSub;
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
        if (_scorer.isInitialized) {
          _scorer.feedTranscript(res);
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
  Stream<bool> get onSearchLoadingChanged => _search.onIndexLoadingChanged;
  @override
  Stream<VoiceSearchResult?> get onSearchResult => _search.onSearchResult;
  @override
  Stream<Object> get onEngineError => _errorCtrl.stream;
  @override
  VoiceSearchResult? get currentSearchResult => _search.currentResult;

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
      if (ayah != null && ayah > 0) {
        _scorer.setTargetAyah(surah, ayah);
      } else {
        _scorer.setTargetSurah(surah);
      }
    }
  }

  @override
  void transcribe(Int16List audioChunk, {bool isFinal = false}) =>
      _sdk.transcribe(audioChunk, isFinal: isFinal);

  @override
  void resetBuffer() => _sdk.resetBuffer();

  @override
  void flushThenReset() => _sdk.flushThenReset();

  @override
  Future<void> setTargetSurah(
    int surah, {
    bool preserveOtherSurahStates = false,
    bool clearTargetSurah = true,
  }) async {
    if (_scorer.isInitialized) _scorer.setTargetSurah(surah);
  }

  @override
  void setTargetAyah(int surah, int ayah) {
    if (repository.isLoaded && _scorer.isInitialized) {
      _scorer.setTargetAyah(surah, ayah);
    }
    _sdk.resetBuffer();
    _scorer.resetBuffer();
  }

  @override
  void resumeTracking(int surah, int ayah) {
    if (repository.isLoaded && _scorer.isInitialized) {
      _scorer.jumpToWord(repository.getAyahStartGlobalIndex(surah, ayah));
    }
    _sdk.resetBuffer();
    _scorer.resetBuffer();
  }

  @override
  void finalize() {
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
    if (!_errorCtrl.isClosed) {
      await _errorCtrl.close();
    }
  }

  @override
  void destroy() {
    unawaited(destroyAsync());
  }
}
