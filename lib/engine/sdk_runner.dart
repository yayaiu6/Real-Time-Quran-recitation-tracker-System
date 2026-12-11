import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:quran_tarteel/quran_tarteel.dart';

/// Direct app-level push bridge connecting [AppAudioProcessor] PCM chunks to
/// `quranlab_tajweedformer`'s `TajweedClient` -> `TajweedModel` -> `TajweedSession`
/// and decoding via [TajweedTakeDecoder].
class AppSdkRunner {
  static const Duration _clientCreateTimeout = Duration(seconds: 35);
  static const Duration _storageTimeout = Duration(seconds: 12);
  // Generous deadlock guard above the native SDK's 30s multi-endpoint connect/
  // failover window so the SDK finishes retries and returns its typed TajweedError.
  static const Duration _modelConnectTimeout = Duration(seconds: 45);
  static const Duration _modelStallTimeout = Duration(seconds: 60);
  static const Duration _sessionOpenTimeout = Duration(seconds: 15);
  static const Duration _pushTimeout = Duration(seconds: 8);
  static const Duration _finishTimeout = Duration(seconds: 4);
  static const Duration _closeTimeout = Duration(seconds: 5);

  final String apiKey;
  final TajweedClientOptions? clientOptions;

  /// Process-wide lifecycle chain serializing native `TajweedClient`/`TajweedModel`
  /// creation and teardown so rapid fallback/recovery transitions never race on
  /// the singleton native `Host.client` / `Host.model`.
  static Future<void> _nativeLifecycleLock = Future<void>.value();
  static Future<void>? _pendingClientClose;

  static Future<void> _closeClientSafely(
    TajweedClient client, {
    Duration closeTimeout = _closeTimeout,
  }) {
    final prev = _pendingClientClose;
    final completer = Completer<void>();
    _pendingClientClose = completer.future;

    () async {
      try {
        if (prev != null) {
          await prev.catchError((_) {});
        }
        await client.close();
      } catch (_) {
      } finally {
        if (identical(_pendingClientClose, completer.future)) {
          _pendingClientClose = null;
        }
        if (!completer.isCompleted) {
          completer.complete();
        }
      }
    }();

    // Unblock teardown callers promptly while keeping _pendingClientClose live
    // until client.close() clears TajweedClient.current.
    return completer.future.timeout(closeTimeout, onTimeout: () {});
  }

  static Future<T> _withNativeLock<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _nativeLifecycleLock = _nativeLifecycleLock.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        if (!completer.isCompleted) {
          completer.completeError(e, st);
        }
      }
    });
    return completer.future;
  }

  TajweedClient? _client;
  TajweedModel? _model;
  TajweedSession? _session;
  TajweedTakeDecoder? _decoder;
  double? _calibratedQalqalahTau;
  ({int surah, int ayahFrom, int ayahTo})? _activeTakeRecitedRange;
  StreamSubscription<TajweedChunk>? _chunkSub;
  StreamSubscription<TajweedEvent>? _eventSub;

  Future<TajweedModel>? _initFuture;
  Completer<TajweedModel>? _activeModelCompleter;
  Future<void> _sessionOp = Future<void>.value();

  int _cancelEpoch = 0;
  int _streamEpoch = 0;
  int _minAcceptedEpoch = 0;
  bool _openedSessionInCancelEpoch = false;
  bool _sawFinalChunk = false;
  bool _endedWithError = false;
  bool _downloadCancelled = false;
  bool _disposed = false;

  final StreamController<TranscriptionResult> _transcriptController =
      StreamController<TranscriptionResult>.broadcast();

  final Future<TajweedClient> Function(
    String apiKey,
    TajweedClientOptions options,
  )? _clientFactory;
  final Duration _effectiveCloseTimeout;
  final Duration _effectiveModelConnectTimeout;
  final Duration _effectiveModelStallTimeout;
  final Duration _effectivePushTimeout;

  AppSdkRunner({
    required this.apiKey,
    this.clientOptions,
    @visibleForTesting
    Future<TajweedClient> Function(
      String apiKey,
      TajweedClientOptions options,
    )? clientFactory,
    @visibleForTesting Duration? closeTimeout,
    @visibleForTesting Duration? modelConnectTimeout,
    @visibleForTesting Duration? modelStallTimeout,
    @visibleForTesting Duration? pushTimeout,
  })  : _clientFactory = clientFactory,
        _effectiveCloseTimeout = closeTimeout ?? _closeTimeout,
        _effectiveModelConnectTimeout = modelConnectTimeout ??
            (modelStallTimeout != null &&
                    modelStallTimeout < _modelConnectTimeout
                ? modelStallTimeout
                : _modelConnectTimeout),
        _effectiveModelStallTimeout = modelStallTimeout ?? _modelStallTimeout,
        _effectivePushTimeout = pushTimeout ?? _pushTimeout;

  bool get isInitialized => _model != null && !_disposed;
  int get currentStreamEpoch => _streamEpoch;
  int get minAcceptedEpoch => _minAcceptedEpoch;
  double? get calibratedQalqalahTau => _calibratedQalqalahTau;
  TajweedClient? get client => _client;
  TajweedSharing? get sharing => _client?.sharing;

  /// Records the recited `(surah, ayahFrom..ayahTo)` range for the active take
  /// so SDK 4.1+ skips redundant post-take ayah searching.
  void setActiveTakeRecitedRange({
    required int surah,
    required int ayahFrom,
    required int ayahTo,
  }) {
    if (surah < 1 || surah > 114 || ayahFrom < 1 || ayahTo < ayahFrom) {
      return;
    }
    _activeTakeRecitedRange = (
      surah: surah,
      ayahFrom: ayahFrom,
      ayahTo: ayahTo,
    );
  }

  void clearActiveTakeRecitedRange() {
    _activeTakeRecitedRange = null;
  }

  Stream<TranscriptionResult> get transcriptionStream =>
      _transcriptController.stream;

  Future<TajweedClient> _ensureClientLocked() async {
    final pendingClose = _pendingClientClose;
    if (pendingClose != null) {
      await pendingClose.timeout(
        _clientCreateTimeout,
        onTimeout: () => throw TimeoutException(
          'Previous TajweedClient close did not finish in time.',
        ),
      );
    }
    if (_disposed) {
      throw const QuranTarteelException(QuranTarteelErrorCode.disposed);
    }
    final existing =
        _client ?? (_clientFactory == null ? TajweedClient.current : null);
    if (existing != null) {
      _client = existing;
      return existing;
    }
    final options = clientOptions ?? const TajweedClientOptions();
    final client = await (_clientFactory != null
            ? _clientFactory(apiKey, options)
            : TajweedClient.create(apiKey, options: options))
        .timeout(_clientCreateTimeout);
    if (_disposed) {
      await _closeClientSafely(client, closeTimeout: _effectiveCloseTimeout);
      throw const QuranTarteelException(QuranTarteelErrorCode.disposed);
    }
    _client = client;
    return client;
  }

  Future<bool> isModelCached() async {
    if (_disposed) return false;
    return _withNativeLock(() async {
      if (_disposed) return false;
      final client = await _ensureClientLocked();
      final storage = await client.storage().timeout(_storageTimeout);
      return storage.models.isNotEmpty;
    });
  }

  /// Removes locally cached SDK model files (e.g. after checksum/integrity
  /// corruption) so the next recovery attempt starts cleanly.
  Future<void> removeCachedModels() async {
    if (_disposed) return;
    try {
      await _withNativeLock(() async {
        if (_disposed) return;
        final client = await _ensureClientLocked();
        _model = null;
        _decoder = null;
        _calibratedQalqalahTau = null;
        _activeTakeRecitedRange = null;
        await client.removeModels().timeout(_storageTimeout);
      });
    } catch (_) {}
  }

  /// Cancels an in-flight `client.model()` download immediately by closing the
  /// native `TajweedClient` outside `_withNativeLock` per the SDK contract.
  Future<void> cancelPendingDownload() async {
    if (_disposed || _model != null) return;
    _downloadCancelled = true;
    final pendingModel = _activeModelCompleter;
    if (pendingModel != null && !pendingModel.isCompleted) {
      pendingModel.completeError(
        const TajweedError(
          TajweedErrorCode.cancelled,
          'TajweedFormer model download cancelled by user.',
        ),
      );
    }
    final client = _client ?? TajweedClient.current;
    _client = null;
    if (client != null) {
      await _closeClientSafely(client, closeTimeout: _effectiveCloseTimeout);
    }
  }

  Future<TajweedModel> initialize({
    void Function(int done, int total)? onDownloadProgress,
  }) => _initializeInternal(onDownloadProgress: onDownloadProgress);

  /// Runs the model's first bundled self-test clip in debug builds without a
  /// microphone and returns the final decoded text alongside `client.diagnose()`.
  Future<({String decodedText, String diagnosisJson})?>
      runDebugSampleClipAndDiagnose() async {
    if (!kDebugMode || _disposed) return null;
    final model = await initialize();
    final client = _client;
    if (client == null || _disposed) return null;
    var decodedText = '';
    if (model.sampleClips.isNotEmpty) {
      final session = await model.listenFrom(model.sampleClips.first);
      try {
        await for (final chunk in session.chunks) {
          decodedText = chunk.decoded.text;
          if (chunk.decoded.isFinal) break;
        }
      } finally {
        await session.cancel().catchError((_) {});
      }
    }
    final diagnosis = await client.diagnose();
    return (decodedText: decodedText, diagnosisJson: diagnosis.json);
  }

  Future<TajweedModel> _initializeInternal({
    void Function(int done, int total)? onDownloadProgress,
  }) {
    if (_disposed) {
      return Future<TajweedModel>.error(
        const QuranTarteelException(QuranTarteelErrorCode.disposed),
      );
    }
    final ready = _model;
    if (ready != null) return Future<TajweedModel>.value(ready);

    _downloadCancelled = false;
    return _initFuture ??= _doInitialize(onDownloadProgress).whenComplete(() {
      _initFuture = null;
    });
  }

  Future<TajweedModel> _doInitialize(
    void Function(int done, int total)? onDownloadProgress,
  ) {
    return _withNativeLock(() async {
      if (_disposed) {
        throw const QuranTarteelException(QuranTarteelErrorCode.disposed);
      }
      if (_downloadCancelled) {
        throw const TajweedError(
          TajweedErrorCode.cancelled,
          'TajweedFormer model download cancelled by user.',
        );
      }
      final ready = _model;
      if (ready != null) return ready;

      final client = await _ensureClientLocked();
      final model = await _awaitModelWithStallGuard(
        client,
        onDownloadProgress: onDownloadProgress,
      );
      if (_disposed || _downloadCancelled) {
        try {
          await model.close().timeout(_closeTimeout);
        } catch (_) {}
        if (_disposed) {
          throw const QuranTarteelException(QuranTarteelErrorCode.disposed);
        }
        throw const TajweedError(
          TajweedErrorCode.cancelled,
          'TajweedFormer model download cancelled by user.',
        );
      }
      _model = model;
      _decoder = TajweedTakeDecoder(vocab: model.tokens);
      _calibratedQalqalahTau = TajweedTakeDecoder.resolveValidatedQalqalahTau(
        model,
      );
      return model;
    });
  }

  Future<TajweedModel> _awaitModelWithStallGuard(
    TajweedClient client, {
    void Function(int done, int total)? onDownloadProgress,
  }) async {
    final modelCompleter = Completer<TajweedModel>();
    _activeModelCompleter = modelCompleter;
    var timedOut = false;
    var lastProgressBytes = -1;
    Timer? stallTimer;

    void resetStallTimer() {
      stallTimer?.cancel();
      final timeout = lastProgressBytes > 0
          ? _effectiveModelStallTimeout
          : _effectiveModelConnectTimeout;
      stallTimer = Timer(timeout, () {
        if (modelCompleter.isCompleted) return;
        timedOut = true;
        modelCompleter.completeError(
          TimeoutException(
            'TajweedFormer model open/download stalled.',
            timeout,
          ),
        );
        if (identical(_client, client)) {
          _client = null;
        }
        unawaited(
          _closeClientSafely(client, closeTimeout: _effectiveCloseTimeout),
        );
      });
    }

    resetStallTimer();
    unawaited(
      client
          .model(
            onProgress: onDownloadProgress == null
                ? null
                : (done, total) {
                    if (_disposed || _downloadCancelled || timedOut) return;
                    if (done > lastProgressBytes) {
                      lastProgressBytes = done;
                      resetStallTimer();
                    }
                    onDownloadProgress(done, total);
                  },
          )
          .then(
            (m) {
              if (!timedOut &&
                  !_disposed &&
                  !_downloadCancelled &&
                  !modelCompleter.isCompleted) {
                modelCompleter.complete(m);
              } else {
                unawaited(
                  m.close().timeout(_effectiveCloseTimeout).catchError((_) {}),
                );
              }
            },
            onError: (Object e, StackTrace st) {
              if (!timedOut && !modelCompleter.isCompleted) {
                modelCompleter.completeError(e, st);
              }
            },
          ),
    );

    try {
      return await modelCompleter.future;
    } finally {
      stallTimer?.cancel();
      if (identical(_activeModelCompleter, modelCompleter)) {
        _activeModelCompleter = null;
      }
    }
  }

  void _emitError(Object error, StackTrace stackTrace) {
    if (_disposed || _transcriptController.isClosed) return;
    _transcriptController.addError(error, stackTrace);
  }

  Future<T> _enqueueOp<T>(
    Future<T> Function() action, {
    int? activeEpoch,
  }) {
    final completer = Completer<T>();
    _sessionOp = _sessionOp.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        if (activeEpoch == null || activeEpoch == _cancelEpoch) {
          _emitError(e, st);
        }
        if (!completer.isCompleted) {
          completer.completeError(e, st);
        }
      }
    });
    return completer.future;
  }

  static bool _isSessionLifecycleCode(String code) =>
      code == TajweedErrorCode.sessionClosed ||
      code == TajweedErrorCode.sessionOpen ||
      code == TajweedErrorCode.cancelled;

  Future<void> _openPushSessionLocked(int cancelEpoch) async {
    final model = _model;
    if (model == null || _disposed || cancelEpoch != _cancelEpoch) return;

    await _chunkSub?.cancel();
    _chunkSub = null;
    await _eventSub?.cancel();
    _eventSub = null;

    final decoder = TajweedTakeDecoder(vocab: model.tokens);
    _decoder = decoder;
    _sawFinalChunk = false;
    _endedWithError = false;

    final session = await model
        .session(
          options: const TajweedSessionOptions(
            heads: TajweedTakeDecoder.activeHeads,
            topK: TajweedTakeDecoder.defaultTopK,
          ),
        )
        .timeout(_sessionOpenTimeout);
    if (_disposed || cancelEpoch != _cancelEpoch) {
      try {
        await session.cancel().timeout(_closeTimeout);
      } catch (_) {}
      return;
    }

    // Reopening after an unexpected session termination on the same control
    // epoch creates a fresh model stream starting at char 0, so advance
    // _streamEpoch for QuranScorer without cancelling queued chunks.
    if (_openedSessionInCancelEpoch) {
      _streamEpoch++;
    }
    _openedSessionInCancelEpoch = true;
    final int sessionEpoch = _streamEpoch;

    _session = session;
    _chunkSub = session.chunks.listen(
      (chunk) {
        if (_disposed || sessionEpoch != _streamEpoch) return;
        try {
          final result = decoder.decodeChunk(chunk, streamEpoch: sessionEpoch);
          if (result.isFinal) _sawFinalChunk = true;
          if (!_transcriptController.isClosed) {
            _transcriptController.add(result);
          }
        } catch (e, st) {
          _emitError(e, st);
        }
      },
      onError: (Object e, StackTrace st) {
        if (sessionEpoch == _streamEpoch) _emitError(e, st);
      },
    );
    _eventSub = session.events.listen(
      (event) {
        if (event is TajweedBackendChanged && event.fromChunk == 0) {
          decoder.resetTake();
        } else if (event is TajweedEnded) {
          if (identical(_session, session)) {
            _session = null;
            decoder.resetTake();
          }
          if (event.reason == TajweedEndReason.error &&
              sessionEpoch == _streamEpoch) {
            final rawErr = event.error;
            // If the SDK ended the active session with a transient lifecycle code
            // (cancelled/session_closed/session_open), leave _endedWithError false
            // so the next chunk can reopen a fresh session cleanly rather than
            // silently dropping audio while recording appears active.
            if (rawErr is TajweedError && _isSessionLifecycleCode(rawErr.code)) {
              return;
            }
            _endedWithError = true;
            final TajweedError err = rawErr ??
                const TajweedError(
                  TajweedErrorCode.engineFailed,
                  'TajweedFormer session ended with an error.',
                );
            _emitError(err, StackTrace.current);
          }
        }
      },
      onError: (Object e, StackTrace st) {
        if (sessionEpoch == _streamEpoch) _emitError(e, st);
      },
    );
  }

  Future<void> _closeCurrentSessionLocked({
    required bool flush,
    int? flushEpoch,
  }) async {
    final session = _session;
    final decoder = _decoder;
    final epoch = flushEpoch ?? _streamEpoch;
    _session = null;

    await _chunkSub?.cancel();
    _chunkSub = null;
    await _eventSub?.cancel();
    _eventSub = null;

    if (session == null) return;
    if (flush && epoch >= _minAcceptedEpoch) {
      final range = _activeTakeRecitedRange;
      _activeTakeRecitedRange = null;
      if (range != null) {
        try {
          await session
              .reportRecited(
                surah: range.surah,
                ayahFrom: range.ayahFrom,
                ayahTo: range.ayahTo,
              )
              .timeout(_finishTimeout);
        } catch (_) {}
      }
      try {
        final heads = await session.finish().timeout(_finishTimeout);
        if (!_sawFinalChunk &&
            epoch >= _minAcceptedEpoch &&
            decoder != null &&
            !_transcriptController.isClosed) {
          final finalResult =
              decoder.decodeFinishedHeads(heads, streamEpoch: epoch);
          _transcriptController.add(finalResult);
        }
      } on TajweedError catch (e) {
        if (e.code != TajweedErrorCode.cancelled &&
            e.code != TajweedErrorCode.sessionClosed) {
          rethrow;
        }
      } on TimeoutException {
        try {
          await session.cancel().timeout(_closeTimeout);
        } catch (_) {}
      }
    } else {
      _activeTakeRecitedRange = null;
      try {
        await session.cancel().timeout(_closeTimeout);
      } catch (_) {}
    }
  }

  void transcribe(Int16List audioChunk, {bool isFinal = false}) {
    if (_disposed || _model == null) return;
    final copy = Int16List.fromList(audioChunk);
    final int pushEpoch = _cancelEpoch;

    if (copy.isNotEmpty) {
      unawaited(_enqueueOp<void>(() async {
        if (_disposed ||
            _model == null ||
            pushEpoch != _cancelEpoch ||
            _endedWithError) {
          return;
        }
        try {
          if (_session == null) {
            for (var attempt = 0; ; attempt++) {
              try {
                await _openPushSessionLocked(pushEpoch);
                break;
              } on TajweedError catch (e) {
                if (e.code == TajweedErrorCode.sessionOpen &&
                    attempt < 2 &&
                    pushEpoch == _cancelEpoch &&
                    !_endedWithError &&
                    !_disposed) {
                  await Future<void>.delayed(
                    Duration(milliseconds: 120 * (attempt + 1)),
                  );
                  if (pushEpoch != _cancelEpoch ||
                      _endedWithError ||
                      _disposed ||
                      _session != null) {
                    break;
                  }
                  continue;
                }
                rethrow;
              }
            }
          }
          final session = _session;
          if (session == null ||
              pushEpoch != _cancelEpoch ||
              _endedWithError) {
            return;
          }
          try {
            await session.pushInt16(copy).timeout(_effectivePushTimeout);
          } on TajweedError catch (e) {
            if (e.code == TajweedErrorCode.sessionClosed &&
                identical(_session, session) &&
                pushEpoch == _cancelEpoch &&
                !_endedWithError &&
                !_disposed) {
              _session = null;
              await _openPushSessionLocked(pushEpoch);
              final reopened = _session;
              if (reopened != null &&
                  pushEpoch == _cancelEpoch &&
                  !_endedWithError &&
                  !_disposed) {
                await reopened.pushInt16(copy).timeout(_effectivePushTimeout);
              }
            } else {
              rethrow;
            }
          }
        } on TimeoutException {
          if (pushEpoch == _cancelEpoch && !_endedWithError && !_disposed) {
            _endedWithError = true;
          }
          final stalled = _session;
          _session = null;
          if (stalled != null) {
            unawaited(
              stalled.cancel().timeout(_effectiveCloseTimeout).catchError((_) {}),
            );
          }
          rethrow;
        } on TajweedError catch (e) {
          if (e.code == TajweedErrorCode.cancelled) {
            return;
          }
          // If an active-epoch session could not open or failed even after
          // reopening/retrying, promote to engineFailed instead of silently dropping chunks.
          if (pushEpoch == _cancelEpoch &&
              !_endedWithError &&
              !_disposed &&
              (e.code == TajweedErrorCode.sessionClosed ||
                  e.code == TajweedErrorCode.sessionOpen)) {
            _endedWithError = true;
            throw TajweedError(
              TajweedErrorCode.engineFailed,
              'TajweedFormer session remained unavailable (${e.code}): ${e.message}',
              fix: e.fix,
              docs: e.docs,
              cause: e.cause,
            );
          }
          rethrow;
        }
      }, activeEpoch: pushEpoch).catchError((_) {}));
    }

    if (isFinal) {
      flushThenReset();
    }
  }

  void resetBuffer() {
    if (_disposed) return;
    _cancelEpoch++;
    _streamEpoch++;
    _minAcceptedEpoch = _streamEpoch;
    _openedSessionInCancelEpoch = false;
    _endedWithError = false;
    _decoder?.resetTake();
    if (_model == null) return;
    unawaited(_enqueueOp<void>(() async {
      await _closeCurrentSessionLocked(flush: false);
    }).catchError((_) {}));
  }

  void flushThenReset() {
    if (_disposed || _model == null) return;
    final flushControlEpoch = _cancelEpoch;
    final flushStreamEpoch = _streamEpoch;
    _cancelEpoch++;
    _streamEpoch++;
    _openedSessionInCancelEpoch = false;
    unawaited(_enqueueOp<void>(() async {
      await _closeCurrentSessionLocked(
        flush: true,
        flushEpoch: flushStreamEpoch,
      );
    }, activeEpoch: flushControlEpoch).catchError((_) {}));
    _decoder?.resetTake();
  }

  /// Releases the active session, native model, and native client cleanly.
  Future<void> destroyAsync({bool closeClient = true}) async {
    if (_disposed) return;
    _disposed = true;
    _cancelEpoch++;
    _streamEpoch++;
    _minAcceptedEpoch = _streamEpoch;

    final pendingModel = _activeModelCompleter;
    if (pendingModel != null && !pendingModel.isCompleted) {
      pendingModel.completeError(
        const QuranTarteelException(QuranTarteelErrorCode.disposed),
      );
    }

    final chunkSub = _chunkSub;
    _chunkSub = null;
    final eventSub = _eventSub;
    _eventSub = null;
    final session = _session;
    _session = null;
    final model = _model;
    _model = null;
    _decoder = null;
    _calibratedQalqalahTau = null;
    _activeTakeRecitedRange = null;
    final client = _client;
    if (closeClient) {
      _client = null;
    }

    await chunkSub?.cancel();
    await eventSub?.cancel();
    if (session != null) {
      try {
        await session.cancel().timeout(_closeTimeout);
      } catch (_) {}
    }

    await _withNativeLock(() async {
      if (model != null) {
        try {
          await model.close().timeout(_closeTimeout);
        } catch (_) {}
      }
      if (closeClient && client != null) {
        await _closeClientSafely(client, closeTimeout: _effectiveCloseTimeout);
      }
    });

    if (!_transcriptController.isClosed) {
      await _transcriptController.close();
    }
  }

  void destroy() {
    unawaited(destroyAsync());
  }
}
