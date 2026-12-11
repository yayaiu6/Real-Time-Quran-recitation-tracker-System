import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:quran_tarteel/quran_tarteel.dart';

import 'page_anchor.dart';

export 'page_anchor.dart';
export 'tarteel_engine.dart';

/// Unified ASR + word-scoring + voice-search contract implemented by
/// [TarteelRecitationEngine] and consumed by `main.dart`.
abstract class RecitationEngine {
  bool get isInitialized;
  TajweedSharing? get sharing;

  Stream<({String text, bool isFinal})> get onTranscript;
  Stream<WordMatchedEvent> get onWordEvaluated;
  Stream<AutoReanchorEvent> get onAutoReanchored;
  Stream<PageAnchorEvent> get onPageAnchored;
  Stream<bool> get onSearchLoadingChanged;
  Stream<VoiceSearchResult?> get onSearchResult;
  Stream<Object> get onEngineError;
  VoiceSearchResult? get currentSearchResult;

  bool get isPageAnchorArmed;

  /// Notifies while hands-free discovery waits for the reciter to recite
  /// enough of the visible page for the anchor to resolve.
  ValueListenable<bool> get pageAnchorArmedListenable;
  void armPageAnchor(PageAnchorScope scope);
  void updateActivePageScope(PageAnchorScope? scope);
  void cancelPageAnchor();

  Future<bool> isModelCached();

  /// Deletes cached SDK models so the next initialization starts cleanly.
  Future<void> removeCachedModels() async {}

  /// Cancels any in-flight model download / initialization cleanly.
  Future<void> cancelPendingDownload() async {}

  Future<void> initialize({void Function(int done, int total)? onDownloadProgress});

  /// Runs `model.sampleClips.first` + `client.diagnose()` in debug builds.
  Future<({String decodedText, String diagnosisJson})?>
      runDebugSampleClipAndDiagnose() async => null;
  Future<void> prepareTracker({
    int? surah,
    int? ayah,
    required TrackerConfig config,
    required bool isTajweed,
  });

  void transcribe(Int16List audioChunk, {bool isFinal = false});
  void resetBuffer();
  void flushThenReset();

  void setTarget({required int surah, int? ayah});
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
