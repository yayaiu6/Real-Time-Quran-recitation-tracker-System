import 'dart:async';
import 'dart:typed_data';

import 'package:quran_tarteel/quran_tarteel.dart';

export 'tarteel_engine.dart';

/// Unified ASR + word-scoring + voice-search contract implemented by
/// [TarteelRecitationEngine] and consumed by `main.dart`.
abstract class RecitationEngine {
  bool get isInitialized;
  TajweedSharing? get sharing;

  Stream<({String text, bool isFinal})> get onTranscript;
  Stream<WordMatchedEvent> get onWordEvaluated;
  Stream<AutoReanchorEvent> get onAutoReanchored;
  Stream<bool> get onSearchLoadingChanged;
  Stream<VoiceSearchResult?> get onSearchResult;
  Stream<Object> get onEngineError;
  VoiceSearchResult? get currentSearchResult;

  Future<bool> isModelCached();

  /// Deletes cached SDK models so the next initialization starts cleanly.
  Future<void> removeCachedModels() async {}

  /// Cancels any in-flight model download / initialization cleanly.
  Future<void> cancelPendingDownload() async {}

  Future<void> initialize({void Function(int done, int total)? onDownloadProgress});
  Future<void> prepareTracker({
    int? surah,
    int? ayah,
    required TrackerConfig config,
    required bool isTajweed,
  });

  void transcribe(Int16List audioChunk, {bool isFinal = false});
  void resetBuffer();
  void flushThenReset();

  Future<void> setTargetSurah(
    int surah, {
    bool preserveOtherSurahStates = false,
    bool clearTargetSurah = true,
  });
  void setTargetAyah(int surah, int ayah);
  void resumeTracking(int surah, int ayah);
  void finalize();
  void updateConfig(TrackerConfig config);
  void updateTajweedConfig(TajweedConfig config);
  void setTajweedMode(bool active);

  Future<void> startSearch();
  Future<({int surah, int ayah})?> processRealtimeSearch(String text);
  Future<({int surah, int ayah})?> stopSearch(String finalText);
  void clearSearch();

  void destroy();

  /// Async counterpart to [destroy] for callers that wait on native teardown.
  Future<void> destroyAsync({bool closeClient = true}) async => destroy();
}
