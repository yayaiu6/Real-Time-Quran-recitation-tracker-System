/// بسم الله الرحمن الرحيم
///
/// Quran Tarteel (ترتيل القران) — Real-time Quran recitation tracking app.
///
/// Architecture:
///   main.dart → _Orchestrator (manages engine + audio + controller)
///            → TrackingScreen (UI)
///
/// The _Orchestrator initializes:
///   1. Microphone permissions
///   2. TajweedFormer V4 ASR engine (`TarteelRecitationEngine`)
///   3. Quran reference metadata (`words_phonemes.json`)
///   4. HighlightingController (bridges ASR → UI)
///
/// Recording flow:
///   AudioProcessor captures mic → feeds chunks to TarteelRecitationEngine →
///   gets transcription → scores words against expected Quran text →
///   emits HighlightPackets to HighlightingController → updates UI
library;

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_displaymode/flutter_displaymode.dart';
import 'package:quran_tarteel/quran_tarteel.dart';

import 'engine/recitation_engine.dart';
import 'core/app_state.dart';
import 'core/highlighting_controller.dart';
import 'ui/tracking_screen.dart';
import 'mushaf/mushaf_view.dart';
import 'core/app_audio_processor.dart';
import 'core/platform_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui/theme/app_theme.dart';
import 'ui/widgets/dialogs/dialog_service.dart';

void main() async {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      if (kReleaseMode) {
        debugPrint = (String? message, {int? wrapWidth}) {
          if (message != null) print(message);
        };
      }

      if (!PlatformCapabilities.isWeb) {
        // Transparent system bars for immersive experience
        SystemChrome.setSystemUIOverlayStyle(
          const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
          ),
        );
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      }

      await AppState.instance.load();
      runApp(const QuranApp());
    },
    (error, stack) {
      if (kDebugMode) {
        debugPrint('[Error] Uncaught Error: $error');
      }
    },
    zoneSpecification: ZoneSpecification(
      print: (Zone self, ZoneDelegate parent, Zone zone, String line) {
        if (!kReleaseMode || kIsWeb) {
          parent.print(zone, line);
        }
      },
    ),
  );
}

/// Root widget — rebuilds MaterialApp when theme/language changes.
class QuranApp extends StatelessWidget {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  const QuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance.themeNotifier,
      builder: (context, child) {
        final ThemeColors c = AppState.instance.colors;
        final isDark = AppState.instance.isDarkMode;
        return MaterialApp(
          navigatorKey: QuranApp.navigatorKey,
          debugShowCheckedModeBanner: false,
          navigatorObservers: [AppModalRouteObserver.instance],
          title: 'Quran Tarteel - ترتيل القران',
          theme: ThemeData(
            useMaterial3: true,
            brightness: isDark ? Brightness.dark : Brightness.light,
            scaffoldBackgroundColor: c.bg,
            colorScheme: ColorScheme(
              brightness: isDark ? Brightness.dark : Brightness.light,
              primary: c.primary,
              onPrimary: c.onPrimary,
              secondary: c.secondary,
              onSecondary: Colors.white,
              error: c.error,
              onError: Colors.white,
              surface: c.surface,
              onSurface: c.text,
              surfaceContainerHighest: c.surfaceHigh,
              outline: c.border,
            ),
            cardTheme: CardThemeData(
              color: c.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(
                  color: c.primary.withValues(alpha: 0.16),
                  width: 1,
                ),
              ),
            ),
            dialogTheme: DialogThemeData(
              backgroundColor: c.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
                side: BorderSide(
                  color: c.primary.withValues(alpha: 0.18),
                  width: 1,
                ),
              ),
            ),
            bottomSheetTheme: const BottomSheetThemeData(
              backgroundColor: Colors.transparent,
              modalBackgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
            ),
            dividerTheme: DividerThemeData(
              color: c.primary.withValues(alpha: 0.14),
              thickness: 0.7,
              space: 1,
            ),
            textSelectionTheme: TextSelectionThemeData(
              cursorColor: c.primary,
              selectionColor: c.primary.withValues(alpha: 0.20),
              selectionHandleColor: c.primary,
            ),
            splashFactory: InkRipple.splashFactory,
            fontFamily: 'cairo',
          ),
          builder: (context, child) {
            Widget appWidget = child ?? const SizedBox.shrink();
            if (kIsWeb) {
              final media = MediaQuery.of(context);
              final isWide = media.size.width > 480;
              final constrainedWidth = isWide ? 480.0 : media.size.width;

              appWidget = Scaffold(
                backgroundColor: isDark
                    ? const Color(0xFF080705)
                    : const Color(0xFFEFE7D6),
                body: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: c.bg,
                        boxShadow: isWide
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.18),
                                  blurRadius: 25,
                                  spreadRadius: 5,
                                ),
                              ]
                            : null,
                      ),
                      child: MediaQuery(
                        data: media.copyWith(
                          size: Size(constrainedWidth, media.size.height),
                        ),
                        child: appWidget,
                      ),
                    ),
                  ),
                ),
              );
            }
            return appWidget;
          },
          home: const _Orchestrator(),
        );
      },
    );
  }
}

/// The conductor — owns the ASR engine, audio processor, and controller.
/// Manages the full lifecycle of a recording session.
class _Orchestrator extends StatefulWidget {
  const _Orchestrator();
  @override
  State<_Orchestrator> createState() => _OrchestratorState();
}

class _OrchestratorState extends State<_Orchestrator> {
  static void _log(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[$tag] $message');
    }
  }

  static const String _quranLabKeyMobile = String.fromEnvironment(
    'QURANLAB_KEY',
  );
  static const String _quranLabKeyDesktop = String.fromEnvironment(
    'QURANLAB_KEY_DESKTOP',
  );
  static const String _quranLabKeyWeb = String.fromEnvironment(
    'QURANLAB_KEY_WEB',
  );

  static String get _quranLabKey {
    if (PlatformCapabilities.isWindows && _quranLabKeyDesktop.isNotEmpty) {
      return _quranLabKeyDesktop;
    }
    if (PlatformCapabilities.isWeb && _quranLabKeyWeb.isNotEmpty) {
      return _quranLabKeyWeb;
    }
    return _quranLabKeyMobile;
  }

  final AppAudioProcessor _audio = AppAudioProcessor();
  final QuranRepository _repo = QuranRepository();
  late final RecitationEngine _engine;
  final ValueNotifier<bool> _voiceSearchLoadingNotifier = ValueNotifier(false);
  final ValueNotifier<VoiceSearchResult?> _voiceSearchResultNotifier =
      ValueNotifier(null);
  StreamSubscription<bool>? _voiceSearchLoadingSub;
  StreamSubscription<VoiceSearchResult?>? _voiceSearchResultSub;
  StreamSubscription<WordMatchedEvent>? _wordEvalSub;
  StreamSubscription<AutoReanchorEvent>? _reanchorSub;
  StreamSubscription<Object>? _engineErrorSub;

  HighlightingController? _ctrl;
  int? _lastAdvancedSurah;

  bool _isInit = true;
  bool _isRecording = false;
  String _initStatus = 'Starting…';
  bool _isToggling = false; // Prevents double-tap hardware crashes
  bool _isEngineLoading =
      false; // Tracks if ASR is downloading/opening when user presses record
  bool _isCancellingEngineDownload = false;
  bool _isVoiceSearching = false;
  bool _isVoiceSearchPaused = false;
  bool _voiceSearchCancelRequested = false;
  final ValueNotifier<String> _voiceSearchAsrNotifier = ValueNotifier('');
  String get _voiceSearchAsrText => _voiceSearchAsrNotifier.value;
  StreamSubscription? _transcriptionSub;

  @override
  void initState() {
    super.initState();
    _engine = TarteelRecitationEngine(
      repository: _repo,
      apiKey: _quranLabKey,
      clientOptions: TajweedClientOptions(
        // TODO: Update appId when publishing the new Quran Tarteel app
        // (currently kept as com.recitequran.app for QuranLab API key compatibility).
        appId: PlatformCapabilities.isWindows ? 'com.recitequran.app' : null,
      ),
      initialConfig: AppState.instance.trackerConfig,
      initialTajweed: AppState.instance.currentMode == AppMode.tajweed,
      ignoreSearchPrefixes: const ['ءaعuuذuبiلaaهiمiنaشaيطaaنiرaجiiم'],
    );
    _engineErrorSub = _engine.onEngineError.listen((err) {
      if (!mounted) return;
      if (err is TajweedError &&
          (err.code == TajweedErrorCode.cancelled ||
              err.code == TajweedErrorCode.sessionClosed ||
              err.code == TajweedErrorCode.sessionOpen)) {
        return;
      }
      _resetActiveCaptureOnEngineError();
      if (err is TajweedError) {
        if (_isCorruptModelError(err)) {
          unawaited(_engine.removeCachedModels());
        }
        AppState.instance.showSdkErrorBanner(err);
      } else {
        AppState.instance.showEngineSetupErrorBanner();
      }
    });
    _voiceSearchLoadingSub = _engine.onSearchLoadingChanged.listen((loading) {
      _voiceSearchLoadingNotifier.value = loading;
    });
    _voiceSearchResultSub = _engine.onSearchResult.listen((res) {
      _voiceSearchResultNotifier.value = res;
    });
    _wordEvalSub = _engine.onWordEvaluated.listen(_onAsrWordEvaluated);
    _reanchorSub = _engine.onAutoReanchored.listen(_onAsrAutoReanchored);
    AppState.instance.tajweedConfigNotifier.addListener(
      _onTajweedConfigChanged,
    );
    AppState.instance.modeNotifier.addListener(_onAppModeChanged);

    // Global subscription for Voice Search text and Endpoint auto-stopping
    _transcriptionSub = _engine.onTranscript.listen((res) {
      if (_isVoiceSearching && !_isVoiceSearchPaused && mounted) {
        _voiceSearchAsrNotifier.value = res.text;

        // REAL-TIME SEARCH EVALUATION
        _engine.processRealtimeSearch(res.text).then((target) {
          if (target != null) {
            _stopVoiceSearch(precalculatedTarget: target);
          } else if (res.isFinal && _isVoiceSearching) {
            final current = _engine.currentSearchResult;
            if (current == null || !current.hasCandidates) {
              _log(
                'VoiceSearch',
                'Auto-stopping on VAD endpoint (no matches found)',
              );
              _stopVoiceSearch();
            }
          }
        });
      }
    });

    _init();
    // Defer update check so startup UI and SDK warm-up settle cleanly.
    Future.delayed(const Duration(seconds: 15), _checkForUpdates);

    if (PlatformCapabilities.supportsHighRefreshRate) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await FlutterDisplayMode.setHighRefreshRate();
        } catch (e) {
          _log('DisplayMode', 'Failed to set high refresh rate: $e');
        }
      });
    }
  }

  Future<void> _checkForUpdates() async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      // TODO: Update MethodChannel prefix when changing Android applicationId for the new Quran Tarteel app.
      const platform = MethodChannel('com.recitequran.app/playstore');
      final bool hasPlayStore = await platform.invokeMethod(
        'isPlayStoreInstalled',
      );

      if (!hasPlayStore) {
        _log(
          'Update',
          'Play Store missing (LineageOS). Bypassing Play Core API.',
        );
        return;
      }

      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability == UpdateAvailability.updateAvailable) {
        await InAppUpdate.performImmediateUpdate();
      }
    } catch (e) {
      _log('Update', "Play Core update check aborted safely: $e");
    }
  }

  void _onTajweedConfigChanged() {
    _engine.updateTajweedConfig(AppState.instance.tajweedConfig);
    _engine.updateConfig(AppState.instance.trackerConfig);
  }

  void _onAppModeChanged() {
    final bool isTajweed = AppState.instance.currentMode == AppMode.tajweed;
    _engine.setTajweedMode(isTajweed);
    _engine.updateConfig(AppState.instance.trackerConfig);
  }

  Future<void> _syncEngineWithController({int? surah}) {
    final int targetSurah =
        surah ?? (_ctrl?.targetSurah ?? AppState.instance.lastSurah);
    final int targetAyah =
        _ctrl?.activeAyah.value ?? AppState.instance.lastAyah;
    return _engine.prepareTracker(
      surah: targetSurah,
      ayah: targetAyah,
      config: AppState.instance.trackerConfig,
      isTajweed: AppState.instance.currentMode == AppMode.tajweed,
    );
  }

  void _onAsrWordEvaluated(WordMatchedEvent e) {
    if (!mounted || _ctrl == null || e.surah <= 0 || e.ayah <= 0) return;

    final HighlightVerdict verdict = switch (e.verdict) {
      WordEvaluationVerdict.skipped => HighlightVerdict.red,
      WordEvaluationVerdict.tajweedWarning => HighlightVerdict.yellow,
      WordEvaluationVerdict.correct => HighlightVerdict.green,
    };

    final int wordCount = _repo.isLoaded
        ? _repo.getAyahWordCount(e.surah, e.ayah)
        : 0;
    final bool ayahCompleted = wordCount > 0 && e.wordInAyah >= wordCount - 1;

    final int prevSurah = _ctrl!.targetSurah;
    final int? prevAyah = _ctrl!.activeAyah.value;

    _ctrl!.applyPacket(
      HighlightPacket(
        source: HighlightSource.asr,
        surah: e.surah,
        ayah: e.ayah,
        words: [
          HighlightWordUpdate(
            wordIndex: e.wordInAyah,
            verdict: verdict,
            errors: e.tajweedErrors,
          ),
        ],
        markAyahCompleted: ayahCompleted,
        updateCoordinate: true,
      ),
    );

    if (e.surah != prevSurah || e.ayah != prevAyah) {
      AppState.instance.saveLastPosition(e.surah, e.ayah);
    }

    if (ayahCompleted &&
        _isRecording &&
        QuranMetadata.isLastAyahInSurah(e.surah, e.ayah) &&
        e.surah < QuranMetadata.maxSurah &&
        _lastAdvancedSurah != e.surah) {
      _lastAdvancedSurah = e.surah;
      unawaited(_advanceToNextSurah(e.surah + 1));
    }
  }

  void _onAsrAutoReanchored(AutoReanchorEvent e) {
    if (!mounted || _ctrl == null || e.surah <= 0 || e.ayah <= 0) return;
    _ctrl!.applyPacket(
      HighlightPacket(
        source: HighlightSource.asr,
        cursorSurah: e.surah,
        cursorAyah: e.ayah,
        leadWord: e.wordInAyah,
        updateCoordinate: true,
      ),
    );
  }

  Future<void> _advanceToNextSurah(int nextSurah) async {
    if (!mounted || _ctrl == null || !_isRecording) return;
    if (!QuranMetadata.isValidSurah(nextSurah)) return;

    await _engine.setTargetSurah(
      nextSurah,
      preserveOtherSurahStates: true,
      clearTargetSurah: false,
    );
    _engine.setTargetAyah(nextSurah, 1);

    _ctrl!.setTargetSurah(
      nextSurah,
      preserveOtherSurahStates: true,
      clearTargetSurah: false,
      notifyCoordinator: false,
    );
    _ctrl!.setManualAyah(nextSurah, 1, notifyCoordinator: false);
    MushafProvider.instance.syncPositionAndPage(nextSurah, 1);
  }

  static bool _isCorruptModelError(TajweedError err) =>
      err.code == TajweedErrorCode.checksumMismatch ||
      err.code == TajweedErrorCode.modelInvalid ||
      err.code == TajweedErrorCode.signatureInvalid ||
      err.code == TajweedErrorCode.modelIncompatible;

  @override
  void dispose() {
    AppState.instance.tajweedConfigNotifier.removeListener(
      _onTajweedConfigChanged,
    );
    AppState.instance.modeNotifier.removeListener(_onAppModeChanged);
    _voiceSearchLoadingSub?.cancel();
    _voiceSearchResultSub?.cancel();
    _wordEvalSub?.cancel();
    _reanchorSub?.cancel();
    _engineErrorSub?.cancel();
    _voiceSearchLoadingNotifier.dispose();
    _voiceSearchResultNotifier.dispose();
    _transcriptionSub?.cancel();
    _audio.dispose();
    _ctrl?.dispose();
    _engine.destroy();
    _voiceSearchAsrNotifier.dispose();
    super.dispose();
  }

  /// Sequential initialization pipeline in the background.
  /// Does not block the splash screen for the heavy model extraction.
  Future<void> _init() async {
    try {
      // ASR engine initialization is deferred until user action so silent
      // Mushaf reading stays instant without forcing a first-run download.
      if (mounted) setState(() => _initStatus = 'Loading Quran database…');
      MushafProvider.instance.preloadData();
      final initialSurah = AppState.instance.lastSurah;
      final initialAyah = AppState.instance.lastAyah;

      _ctrl = HighlightingController(
        initialSurah: initialSurah,
        initialAyah: initialAyah,
      );
      _ctrl!.onCoordinateSelected =
          (
            surah,
            ayah, {
            bool preserveOtherSurahStates = false,
            bool clearTargetSurah = true,
          }) {
            unawaited(
              _engine
                  .setTargetSurah(
                    surah,
                    preserveOtherSurahStates: preserveOtherSurahStates,
                    clearTargetSurah: clearTargetSurah,
                  )
                  .then((_) {
                    if (ayah != null) {
                      _engine.setTargetAyah(surah, ayah);
                    }
                  }),
            );
            AppState.instance.saveLastPosition(surah, ayah ?? 1);
          };
      if (!_repo.isLoaded) {
        unawaited(_repo.loadAsset());
      }
      unawaited(_syncEngineWithController(surah: initialSurah));

      if (mounted) setState(() => _isInit = false);

      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (PlatformCapabilities.isWeb) {
          return; // Zero intro / popup interruptions on Web
        }
        final prefs = await SharedPreferences.getInstance();
        final hasChosenTheme = prefs.getBool('has_chosen_theme') ?? false;
        if (!hasChosenTheme && mounted) {
          await DialogService.showThemeSelection(
            context,
            onThemeSelected: () {
              prefs.setBool('has_chosen_theme', true);
              Navigator.of(context).pop();
            },
          );
          if (mounted) {
            await Future<void>.delayed(const Duration(milliseconds: 250));
            await _checkAndShowAppGuide();
          }
        } else {
          await _checkAndShowAppGuide();
        }
      });
    } catch (e) {
      _log('INIT', '❌ Error: $e');
      if (mounted) setState(() => _initStatus = 'Error: $e');
    }
  }

  Future<void> _checkAndShowAppGuide() async {
    final prefs = await SharedPreferences.getInstance();
    final hasSeen = prefs.getBool('has_seen_app_guide_v1') ?? false;
    if (!hasSeen && mounted) {
      DialogService.showAppGuide(context);
    }
  }

  Future<bool> _confirmPrimaryModelDownload() async {
    if (mounted) setState(() => _isEngineLoading = false);
    if (!mounted) return false;
    final accepted = await DialogService.showModelDownload(context);
    if (accepted && mounted) {
      setState(() => _isEngineLoading = true);
    }
    return accepted;
  }

  Future<bool> _ensureEngineReady() async {
    bool startedDownloadProgress = false;
    void handleDownloadProgress(int done, int total) {
      if (done <= 0 && total <= 0) return;
      if (!startedDownloadProgress && done > 0) {
        startedDownloadProgress = true;
        AppState.instance.startModelDownload();
      }
      AppState.instance.updateModelDownloadProgress(
        isDownloading: true,
        progress: total > 0 ? (done / total).clamp(0.0, 1.0) : null,
        loadedBytes: done,
        totalBytes: total,
      );
    }

    if (!_engine.isInitialized) {
      if (mounted) {
        setState(() => _isEngineLoading = true);
      }
      try {
        final bool cached = await _engine.isModelCached();
        if (!cached) {
          final accepted = await _confirmPrimaryModelDownload();
          if (!accepted) return false;
        }
        await _engine.initialize(onDownloadProgress: handleDownloadProgress);
        AppState.instance.resetModelDownload();
      } on TajweedError catch (e, stack) {
        AppState.instance.resetModelDownload();
        if (e.code == TajweedErrorCode.cancelled) {
          return false;
        }
        if (_isCorruptModelError(e)) {
          unawaited(_engine.removeCachedModels());
        }
        _log(
          'SDK',
          '❌ Quran Lab SDK initialization failed (${e.code}): ${e.message} | fix: ${e.fix}\n$stack',
        );
        AppState.instance.showSdkErrorBanner(e);
        return false;
      } catch (e, stack) {
        _log('SDK', '❌ Engine initialization failed: $e\n$stack');
        AppState.instance.resetModelDownload();
        AppState.instance.showEngineSetupErrorBanner();
        return false;
      } finally {
        if (mounted) {
          setState(() => _isEngineLoading = false);
        }
        _isCancellingEngineDownload = false;
      }
    }

    final int targetSurah = (_ctrl?.targetSurah ?? 0) > 0
        ? _ctrl!.targetSurah
        : AppState.instance.lastSurah;
    await _syncEngineWithController(surah: targetSurah);
    return _engine.isInitialized;
  }

  Future<bool> _ensureMicPermission(PermissionReason reason) async {
    if (!PlatformCapabilities.isMobile) {
      final granted = await _audio.hasPermission();
      if (!granted && mounted) {
        DialogService.showPermission(context, reason: reason);
      }
      return granted;
    }
    final status = await Permission.microphone.status;
    if (status.isGranted) return true;

    final request = await Permission.microphone.request();
    if (request.isGranted) return true;

    if (mounted) {
      DialogService.showPermission(context, reason: reason);
    }
    return false;
  }

  void _resetActiveCaptureOnEngineError() {
    final wasRecording = _isRecording;
    final wasVoiceSearching = _isVoiceSearching;
    if (!wasRecording && !wasVoiceSearching) {
      return;
    }
    _isVoiceSearchPaused = false;
    unawaited(_audio.stop().catchError((_) {}));
    if (wasVoiceSearching) {
      _engine.clearSearch();
    }
    if (mounted && (_isRecording || _isVoiceSearching)) {
      setState(() {
        _isRecording = false;
        _isVoiceSearching = false;
      });
    }
  }

  Future<void> _startAudioRecordingStream() async {
    try {
      await _audio.start(
        onChunk: (chunk, isFinal) {
          if (!_isRecording) return;
          _engine.transcribe(chunk, isFinal: isFinal);
        },
      );
    } catch (e) {
      _log('AUDIO', '❌ ERROR: $e');
      if (mounted) {
        setState(() => _isRecording = false);
        AppState.instance.showMicErrorBanner();
      }
    }
  }

  /// Toggles recording on/off with hardware-safe locking.
  Future<void> _toggleRecord() async {
    if (_isEngineLoading) {
      if (_isCancellingEngineDownload) return;
      _isCancellingEngineDownload = true;
      AppState.instance.resetModelDownload();
      unawaited(
        _engine.cancelPendingDownload().whenComplete(() {
          _isCancellingEngineDownload = false;
          if (mounted) {
            setState(() => _isEngineLoading = false);
          }
        }),
      );
      return;
    }
    if (_isToggling) return;
    _isToggling = true;

    try {
      if (_isRecording) {
        _lastAdvancedSurah = null;
        await _audio.stop();
        _engine.flushThenReset();
        if (mounted) {
          setState(() {
            _isRecording = false;
          });
        }
      } else {
        if (!await _ensureMicPermission(PermissionReason.tracking)) {
          _isToggling = false;
          return;
        }

        // Ensure engine is ready
        if (!await _ensureEngineReady()) {
          _isToggling = false;
          return;
        }

        _engine.resetBuffer();

        if (_ctrl != null) {
          final int currentPage = AppState.instance.currentMushafPage.value;
          final int? activeAyah = _ctrl!.activeAyah.value;
          final int activeSurah = _ctrl!.targetSurah != 0
              ? _ctrl!.targetSurah
              : AppState.instance.lastSurah;

          int selectedSurah = QuranMetadata.isValidSurah(activeSurah)
              ? activeSurah
              : 1;
          int selectedAyah = (activeAyah != null && activeAyah > 0)
              ? activeAyah
              : AppState.instance.lastAyah;

          if (AppState.instance.isMushafMode) {
            if (activeAyah == null ||
                !MushafProvider.instance.isAyahOnPage(
                  pageNumber: currentPage,
                  surah: selectedSurah,
                  ayah: activeAyah,
                )) {
              final firstOnPage = MushafProvider.instance.getFirstAyahOnPage(
                currentPage,
              );
              if (firstOnPage != null) {
                selectedSurah = firstOnPage.$1;
                selectedAyah = firstOnPage.$2;
              } else {
                selectedAyah = 1;
              }
            } else {
              selectedAyah = activeAyah;
            }
          } else {
            // In Verse List mode:
            // Verses are chosen manually in the active surah. Do not reset to first ayah of Mushaf page!
            selectedSurah = QuranMetadata.isValidSurah(_ctrl!.targetSurah)
                ? _ctrl!.targetSurah
                : AppState.instance.lastSurah;
            selectedAyah = (activeAyah != null && activeAyah > 0)
                ? activeAyah
                : (AppState.instance.lastAyah > 0
                      ? AppState.instance.lastAyah
                      : 1);
          }

          if (_ctrl!.targetSurah != selectedSurah) {
            _ctrl!.setTargetSurah(
              selectedSurah,
              preserveOtherSurahStates: true,
              clearTargetSurah: false,
            );
          }
          _ctrl!.setManualAyah(selectedSurah, selectedAyah);
          MushafProvider.instance.syncPositionAndPage(
            selectedSurah,
            selectedAyah,
          );

          // Only clear highlighting when the reciter presses the record button:
          // The current verse and any verse coming after it clears its coloring/highlighting
          // so it can be recolored by the new record. Verses before are strictly preserved.
          _ctrl!.clearHighlightsForwardFrom(selectedSurah, selectedAyah);

          _lastAdvancedSurah = null;

          _ctrl!.globalRevision.value++;

          _engine.resumeTracking(selectedSurah, selectedAyah);
          if (mounted) setState(() => _isRecording = true);
          await _startAudioRecordingStream();
        }
      }
    } catch (e) {
      _log('RECORD', '❌ ERROR: $e');
      if (mounted) {
        setState(() {
          _isRecording = false;
        });
      }
    } finally {
      _isToggling = false;
    }
  }

  /// Toggles global voice search across the Quran
  Future<void> _toggleVoiceSearch() async {
    if (_isToggling && !_isVoiceSearching) return;

    if (_isVoiceSearching) {
      await _stopVoiceSearch();
    } else {
      if (_isRecording) {
        await _toggleRecord();
      }
      await _startVoiceSearch();
    }
  }

  Future<void> _startVoiceSearch() async {
    if (_isVoiceSearching || _isToggling) return;
    _isToggling = true;
    _voiceSearchCancelRequested = false;

    try {
      if (!await _ensureMicPermission(PermissionReason.voiceSearch)) {
        return;
      }

      if (!await _ensureEngineReady()) {
        return;
      }

      // Suspend highlighting tracking while voice search uses the engine buffer.
      _engine.finalize();

      // SHOW UI IMMEDIATELY!
      if (mounted) {
        setState(() {
          _isVoiceSearching = true;
        });
      }
      _voiceSearchAsrNotifier.value = '';

      await _engine.startSearch();
      if (_voiceSearchCancelRequested || !mounted) {
        _engine.clearSearch();
        if (mounted && _isVoiceSearching) {
          setState(() => _isVoiceSearching = false);
        }
        return;
      }

      _engine.resetBuffer();
      _isVoiceSearchPaused = false;

      try {
        await _audio.start(
          onChunk: (chunk, isFinal) {
            if (!_isVoiceSearchPaused && !_voiceSearchCancelRequested) {
              _engine.transcribe(chunk, isFinal: isFinal);
            }
          },
        );
      } catch (e) {
        _log('AUDIO', '❌ ERROR in Voice Search: $e');
        _engine.clearSearch();
        if (mounted) {
          setState(() => _isVoiceSearching = false);
          AppState.instance.showMicErrorBanner();
        }
        return;
      }

      if (_voiceSearchCancelRequested || !mounted) {
        await _audio.stop().catchError((_) {});
        _engine.clearSearch();
        if (mounted && _isVoiceSearching) {
          setState(() => _isVoiceSearching = false);
        }
      }
    } catch (e) {
      _log('VOICE_SEARCH', '❌ START ERROR: $e');
      _engine.clearSearch();
      if (mounted) setState(() => _isVoiceSearching = false);
    } finally {
      _isToggling = false;
    }
  }

  Future<void> _stopVoiceSearch({
    ({int surah, int ayah})? precalculatedTarget,
  }) async {
    if (!_isVoiceSearching) return;
    if (_isToggling) {
      _voiceSearchCancelRequested = true;
      _isVoiceSearchPaused = false;
      if (mounted) {
        setState(() {
          _isVoiceSearching = false;
        });
      }
      return;
    }
    _isToggling = true;
    _isVoiceSearchPaused = false;

    try {
      await _audio.stop();
      _engine.resetBuffer();

      if (mounted) {
        setState(() {
          _isVoiceSearching = false;
        });
      }

      ({int surah, int ayah})? target = precalculatedTarget;
      target ??= await _engine.stopSearch(_voiceSearchAsrText);
      _engine.clearSearch();
      if (target != null && _ctrl != null) {
        _ctrl!.setTargetSurah(
          target.surah,
          preserveOtherSurahStates: true,
          clearTargetSurah: false,
        );
        _ctrl!.setManualAyah(target.surah, target.ayah);
        MushafProvider.instance.syncPositionAndPage(target.surah, target.ayah);
      } else {
        // Fallback: resume previous state if no Ayah was found
        _engine.resumeTracking(
          _ctrl?.targetSurah ?? AppState.instance.lastSurah,
          _ctrl?.activeAyah.value ?? AppState.instance.lastAyah,
        );

        AppState.instance.showAyahNotFoundBanner();
      }
    } catch (e) {
      _log('VOICE_SEARCH', '❌ STOP ERROR: $e');
    } finally {
      _isToggling = false;
    }
  }

  void _onVoiceSearchHoldChanged(bool isPaused) {
    _isVoiceSearchPaused = isPaused;
    if (!isPaused) {
      _engine.resetBuffer();
      _audio.clearBuffer();
    }
  }

  /// Warm, elegant splash screen with Quran ayah.
  Widget _loadingScreen() {
    final ThemeColors c = AppState.instance.colors;
    if (kIsWeb) {
      return Scaffold(backgroundColor: c.bg, body: const SizedBox.expand());
    }
    return Scaffold(
      backgroundColor: c.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(flex: 3),

            // ── Decorative top line ──
            const AppHairline(width: 64, height: 1.5, opacity: 0.6),
            const SizedBox(height: 24),

            // ── Quran Ayah ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'وَلَقَدْ يَسَّرْنَا الْقُرْآنَ لِلذِّكْرِ فَهَلْ مِن مُّدَّكِرٍ',
                  style: TextStyle(
                    color: c.text.withValues(alpha: 0.7),
                    fontSize: 24,
                  ),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                ),
              ),
            ),

            const SizedBox(height: 24),

            // ── Decorative bottom line ──
            const AppHairline(width: 64, height: 1.5, opacity: 0.6),

            const Spacer(flex: 2),

            // ── Loading indicator ──
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                valueColor: AlwaysStoppedAnimation(
                  c.gold.withValues(alpha: 0.5),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _initStatus,
              style: TextStyle(
                color: c.muted.withValues(alpha: 0.5),
                fontSize: 12,
              ),
            ),
            const Spacer(flex: 1),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isInit) return _loadingScreen();
    return TrackingScreen(
      controller: _ctrl!,
      repository: _repo,
      sharing: _engine.sharing,
      isRecording: _isRecording,
      isLoadingEngine: _isEngineLoading,
      isVoiceSearching: _isVoiceSearching,
      voiceSearchText: _voiceSearchAsrText,
      voiceSearchTextNotifier: _voiceSearchAsrNotifier,
      voiceSearchResultNotifier: _voiceSearchResultNotifier,
      onToggleRecord: _toggleRecord,
      onVoiceSearchToggle: _toggleVoiceSearch,
      isVoiceSearchLoading: _voiceSearchLoadingNotifier,
      onVoiceSearchHoldChanged: _onVoiceSearchHoldChanged,
      onSelectVoiceCandidate: (surah, ayah) {
        _stopVoiceSearch(precalculatedTarget: (surah: surah, ayah: ayah));
      },
      onClearBuffer: () {
        _engine.resetBuffer();
        _audio.clearBuffer();
      },
    );
  }
}
