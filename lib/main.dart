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
import 'ui/notifications/dock_notice.dart';
import 'mushaf/mushaf_view.dart';
import 'core/app_audio_processor.dart';
import 'core/audio_cues.dart';
import 'core/platform_utils.dart';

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
    final ThemeColors c = AppState.instance.colors;
    return MaterialApp(
      navigatorKey: QuranApp.navigatorKey,
      debugShowCheckedModeBanner: false,
      navigatorObservers: [AppModalRouteObserver.instance],
      title: 'Quran Tarteel - ترتيل القران',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: c.bg,
        colorScheme: ColorScheme(
          brightness: Brightness.light,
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
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDesign.rLg),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: c.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDesign.rSheet),
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Colors.transparent,
          modalBackgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        dividerTheme: DividerThemeData(
          color: c.border,
          thickness: 0.7,
          space: 1,
        ),
        progressIndicatorTheme: ProgressIndicatorThemeData(
          color: c.gold,
          linearTrackColor: c.border.withValues(alpha: 0.55),
          circularTrackColor: c.border.withValues(alpha: 0.40),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppDesign.ink,
          contentTextStyle: const TextStyle(
            fontFamily: 'cairo',
            color: AppDesign.cream,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppDesign.rMd),
          ),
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
          final double framePadding = isWide ? 16.0 : 0.0;
          final double availableWidth = media.size.width - framePadding * 2;
          final double constrainedWidth = availableWidth > 480
              ? 480.0
              : availableWidth;
          final double constrainedHeight = media.size.height - framePadding * 2;

          appWidget = Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFF4F2ED), Color(0xFFE8E5DE)],
              ),
            ),
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: framePadding,
                  horizontal: framePadding,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: c.bg,
                      borderRadius: BorderRadius.circular(
                        isWide ? AppDesign.rLg : 0,
                      ),
                      boxShadow: isWide
                          ? AppDesign.lift(blur: 40, y: 14, alpha: 0.14)
                          : null,
                    ),
                    child: MediaQuery(
                      data: media.copyWith(
                        size: Size(constrainedWidth, constrainedHeight),
                      ),
                      child: appWidget,
                    ),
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
  static const bool _quranLabSample = bool.fromEnvironment('QURANLAB_SAMPLE');

  static String get _quranLabKey {
    if (PlatformCapabilities.isWindows && _quranLabKeyDesktop.isNotEmpty) {
      return _quranLabKeyDesktop;
    }
    if (PlatformCapabilities.isWeb && _quranLabKeyWeb.isNotEmpty) {
      return _quranLabKeyWeb;
    }
    return _quranLabKeyMobile;
  }

  // ── Dock notices ──────────────────────────────────────────────────────
  // Data only. The dock owns layout, tone colours, persistence and throttling.

  /// Shown while hands-free discovery waits for the reciter's place.
  static const DockNotice _pageAnchorWaitingNotice = DockNotice(
    id: 'page_anchor_waiting',
    messageAr: 'اتلُ لتحديد موضعك…',
    messageEn: 'Recite to find your place…',
    icon: Icons.my_location_rounded,
    tone: DockNoticeTone.info,
  );

  /// A skipped or wrong word turns red on the page; the dock says why.
  static const DockNotice _wordSkippedNotice = DockNotice(
    id: 'word_skipped',
    messageAr: 'أخطأت',
    messageEn: 'Mistake',
    icon: Icons.error_rounded,
    tone: DockNoticeTone.error,
  );

  /// Yellow words carry tap-to-inspect diagnostics, so point at them.
  static const DockNotice _tajweedWarningNotice = DockNotice(
    id: 'tajweed_warning',
    messageAr: 'اضغط على الكلمة الصفراء لمعرفة الخطأ',
    messageEn: 'Tap the yellow word to see the mistake',
    icon: Icons.touch_app_rounded,
    tone: DockNoticeTone.warning,
    visibleFor: Duration(milliseconds: 3200),
  );

  final AppAudioProcessor _audio = AppAudioProcessor();
  final AudioCues _cues = AudioCues();
  final QuranRepository _repo = QuranRepository();
  late final RecitationEngine _engine;
  final ValueNotifier<bool> _voiceSearchLoadingNotifier = ValueNotifier(false);
  final ValueNotifier<VoiceSearchResult?> _voiceSearchResultNotifier =
      ValueNotifier(null);
  late final DockNoticeController _dockNotices;
  StreamSubscription<bool>? _voiceSearchLoadingSub;
  StreamSubscription<VoiceSearchResult?>? _voiceSearchResultSub;
  StreamSubscription<RecitationEvent>? _recitationSub;
  StreamSubscription<PageAnchorEvent>? _pageAnchorSub;
  StreamSubscription<Object>? _engineErrorSub;

  HighlightingController? _ctrl;
  int? _lastAdvancedSurah;
  bool _clearOnFirstPageAnchor = false;

  bool _isInit = true;
  bool _isRecording = false;

  /// True from the record press until stop or a capture failure. The waiting
  /// prompt is scoped to this window so it can never leak into idle reading.
  bool _recordingSessionActive = false;
  String _initStatus = 'Starting…';
  bool _isToggling = false; // Prevents double-tap hardware crashes
  bool _isEngineLoading =
      false; // Tracks if ASR is downloading/opening when user presses record
  Future<void>? _engineWarmUp;
  bool _isEngineWarmUpRunning = false;
  bool _isCancellingEngineDownload = false;
  bool _isVoiceSearching = false;
  bool _isVoiceSearchPaused = false;
  bool _voiceSearchCancelRequested = false;
  String _voiceSearchAsrText = '';
  bool _voiceSearchEvalInFlight = false;
  String? _pendingVoiceSearchText;
  bool _pendingVoiceSearchFinal = false;
  int _voiceSearchSession = 0;
  StreamSubscription? _transcriptionSub;

  void _resetVoiceSearchEval() {
    _voiceSearchSession++;
    _pendingVoiceSearchText = null;
    _pendingVoiceSearchFinal = false;
  }

  @override
  void initState() {
    super.initState();
    _dockNotices = DockNoticeController(onPresent: _onDockNoticePresented);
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
    _recitationSub = _engine.onRecitationEvent.listen(_onRecitationEvent);
    _pageAnchorSub = _engine.onPageAnchored.listen(_onPageAnchored);
    _engine.pageAnchorArmedListenable.addListener(_onPageAnchorArmedChanged);
    AppState.instance.tajweedConfigNotifier.addListener(
      _onTajweedConfigChanged,
    );
    AppState.instance.matchingStrictnessNotifier.addListener(
      _onMatchingStrictnessChanged,
    );
    AppState.instance.modeNotifier.addListener(_onAppModeChanged);

    // Global subscription for Voice Search text and Endpoint auto-stopping
    _transcriptionSub = _engine.onTranscript.listen((res) {
      if (!mounted || !_isVoiceSearching || _isVoiceSearchPaused) return;
      _voiceSearchAsrText = res.text;
      _pendingVoiceSearchText = res.text;
      _pendingVoiceSearchFinal = _pendingVoiceSearchFinal || res.isFinal;
      if (!_voiceSearchEvalInFlight) unawaited(_drainVoiceSearchEval());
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

  void _onMatchingStrictnessChanged() {
    _engine.updateConfig(AppState.instance.trackerConfig);
  }

  void _onAppModeChanged() {
    final bool isTajweed = AppState.instance.currentMode == AppMode.tajweed;
    _engine.setTajweedMode(isTajweed);
    _engine.updateConfig(AppState.instance.trackerConfig);
  }

  Future<void> _syncEngineWithController({int? surah, bool syncTarget = true}) {
    final int? targetSurah = syncTarget
        ? QuranMetadata.clampSurah(
            surah ??
                (_ctrl != null && _ctrl!.targetSurah != 0
                    ? _ctrl!.targetSurah
                    : AppState.instance.lastSurah),
          )
        : null;
    final int? targetAyah =
        syncTarget && _ctrl != null && _ctrl!.targetSurah == targetSurah
        ? _ctrl!.activeAyah.value
        : null;
    return _engine.prepareTracker(
      surah: targetSurah,
      ayah: targetAyah,
      config: AppState.instance.trackerConfig,
      isTajweed: AppState.instance.currentMode == AppMode.tajweed,
    );
  }

  void _onRecitationEvent(RecitationEvent e) {
    switch (e) {
      case WordPlacementEvent():
        _onAsrWordPlaced(e);
      case WordVerdictEvent():
        _onAsrWordVerdict(e);
      case AutoReanchorEvent():
        _onAsrAutoReanchored(e);
      case AyahCompletedEvent() || TrackCompletedEvent():
        // Completion already drives the cursor via placement events.
        break;
    }
  }

  void _onAsrWordPlaced(WordPlacementEvent e) {
    if (!mounted || _ctrl == null) return;
    final key = _engine.wordKeyOf(e.wordIndex, trackId: e.trackId);
    if (key == null) return;
    final int surah = key.surah;
    final int ayah = key.ayah;
    final int wordInAyah = key.word - 1;

    final int wordCount = _repo.isLoaded
        ? _repo.getVerse(surah, ayah).wordCount
        : 0;
    final bool ayahCompleted = wordCount > 0 && wordInAyah >= wordCount - 1;
    final bool isLastInSurah = QuranMetadata.isLastAyahInSurah(surah, ayah);
    final (int, int)? nextAyah = ayahCompleted && !isLastInSurah
        ? QuranMetadata.getNextAyah(surah, ayah)
        : null;

    final int prevSurah = _ctrl!.targetSurah;
    final int? prevAyah = _ctrl!.activeAyah.value;

    _ctrl!.applyWordPlaced(
      surah: surah,
      ayah: ayah,
      wordInAyah: wordInAyah,
      ayahWordCount: wordCount,
      nextAyah: nextAyah,
    );

    final (int curSurah, int? curAyah) = _ctrl!.recitationCoordinate;
    if (curAyah != null && (curSurah != prevSurah || curAyah != prevAyah)) {
      AppState.instance.saveLastPosition(curSurah, curAyah);
    }

    if (ayahCompleted &&
        _isRecording &&
        isLastInSurah &&
        surah < QuranMetadata.maxSurah &&
        _lastAdvancedSurah != surah) {
      _lastAdvancedSurah = surah;
      _advanceToNextSurah(surah + 1);
    }
  }

  void _onAsrWordVerdict(WordVerdictEvent e) {
    if (!mounted || _ctrl == null) return;
    final key = _engine.wordKeyOf(e.wordIndex, trackId: e.trackId);
    if (key == null) return;

    _ctrl!.applyWordVerdict(
      surah: key.surah,
      ayah: key.ayah,
      wordInAyah: key.word - 1,
      verdict: e.verdict,
      errors: e.tajweedErrors,
    );

    // The dock reflects the strongest signal of this word. The controller
    // throttles bursts to one calm notice every two seconds. Events outside a
    // live take (flush/replay after stop) are dropped.
    final DockNotice? notice = switch (e.verdict) {
      WordEvaluationVerdict.skipped => _wordSkippedNotice,
      WordEvaluationVerdict.tajweedWarning => _tajweedWarningNotice,
      WordEvaluationVerdict.correct => null,
    };
    if (notice != null && _recordingSessionActive) {
      _dockNotices.showTransient(notice);
    }
  }

  void _onAsrAutoReanchored(AutoReanchorEvent e) {
    if (!mounted || _ctrl == null) return;
    final key = _engine.wordKeyOf(e.newWordIndex, trackId: e.trackId);
    if (key == null) return;
    _ctrl!.applyAutoReanchored(
      surah: key.surah,
      ayah: key.ayah,
      wordInAyah: key.word - 1,
    );
  }

  /// Plays the mistake cue whenever a red or yellow notice actually takes the
  /// dock. The controller's 2-second gate means a burst produces one sound.
  void _onDockNoticePresented(DockNotice notice) {
    if (!_recordingSessionActive) return;
    if (notice.tone != DockNoticeTone.error &&
        notice.tone != DockNoticeTone.warning) {
      return;
    }
    _audio.muteFor(AudioCues.mistakeLength);
    _cues.mistake();
  }

  void _onPageAnchorArmedChanged() {
    if (!_engine.pageAnchorArmedListenable.value) {
      _dockNotices.clearPersistent();
      return;
    }
    // The waiting prompt belongs to a recording take: never before the user
    // presses record, never after stop.
    if (!_recordingSessionActive) return;
    _dockNotices.showPersistent(_pageAnchorWaitingNotice);
  }

  void _onPageAnchored(PageAnchorEvent e) {
    if (!mounted || _ctrl == null || !_isRecording) return;
    if (e.surah <= 0 || e.ayah <= 0) return;
    _dockNotices.clearPersistent();
    final bool clearForward = _clearOnFirstPageAnchor;
    _clearOnFirstPageAnchor = false;
    _ctrl!.applyPageAnchor(
      surah: e.surah,
      ayah: e.ayah,
      wordInAyah: e.wordInAyah,
      clearForward: clearForward,
    );
    final int page =
        MushafProvider.instance.syncPositionAndPage(
          e.surah,
          e.ayah,
          preferredPage: AppState.instance.currentMushafPage.value,
        ) ??
        AppState.instance.currentMushafPage.value;
    _log(
      'PAGE_ANCHOR',
      'Anchored on page $page -> ${e.surah}:${e.ayah} word ${e.wordInAyah}'
          '${clearForward ? " (cleared forward)" : ""}',
    );
  }

  void _armPageAnchor(PageAnchorScope scope, {int? fallbackSurah}) {
    final int? targetSurah =
        MushafProvider.instance.getDominantSurahOnPage(scope.pageNumber) ??
        fallbackSurah;
    if (targetSurah != null && _ctrl != null) {
      _ctrl!.selectCoordinate(targetSurah, null, notifyCoordinator: false);
    }
    _engine.armPageAnchor(scope);
    _log(
      'PAGE_ANCHOR',
      'Armed hands-free page anchor for page ${scope.pageNumber} '
          '(${scope.ayahs.length} ayahs)',
    );
  }

  void _startTargetTracking({
    required int surah,
    required int ayah,
    required int page,
  }) {
    _clearOnFirstPageAnchor = false;
    _engine.cancelPageAnchor();
    _ctrl!.startRecordingAt(surah, ayah);
    MushafProvider.instance.syncPositionAndPage(
      surah,
      ayah,
      preferredPage: page,
    );

    _engine.setTarget(surah: surah, ayah: ayah);
  }

  Future<PageAnchorScope?> _buildPageAnchorScope(int pageNumber) async {
    if (!QuranMetadata.isValidPage(pageNumber)) {
      return null;
    }
    if (!MushafProvider.instance.isReady) {
      await MushafProvider.instance.loadData();
    }
    final coords = <({int surah, int ayah})>[];
    final cached = MushafProvider.instance.getCachedPage(pageNumber);
    final page =
        (cached != null && !cached.isDisposed && cached.words.isNotEmpty)
        ? cached
        : await MushafProvider.instance.getPage(pageNumber);

    if (page != null && !page.isDisposed && page.words.isNotEmpty) {
      ({int surah, int ayah})? prev;
      for (final w in page.words) {
        if (w.surah <= 0 || w.ayah <= 0) continue;
        final coord = (surah: w.surah, ayah: w.ayah);
        if (coord == prev) continue;
        prev = coord;
        coords.add(coord);
      }
    } else if (MushafProvider.instance.isReady) {
      final range = MushafProvider.instance.atlas.pageRange(pageNumber);
      if (range != null) {
        int s = range.first.$1;
        int a = range.first.$2;
        while (s < range.last.$1 ||
            (s == range.last.$1 && a <= range.last.$2)) {
          coords.add((surah: s, ayah: a));
          final next = QuranMetadata.getNextAyah(s, a);
          if (next == null) break;
          s = next.$1;
          a = next.$2;
        }
      }
    }

    if (coords.isEmpty) return null;
    return PageAnchorScope.fromAyahs(pageNumber: pageNumber, coords: coords);
  }

  void _advanceToNextSurah(int nextSurah) {
    if (!mounted || _ctrl == null || !_isRecording) return;
    if (!QuranMetadata.isValidSurah(nextSurah)) return;

    _ctrl!.selectCoordinate(
      nextSurah,
      1,
      leadWord: 0,
      notifyCoordinator: false,
    );
    MushafProvider.instance.syncPositionAndPage(nextSurah, 1);
    _engine.setTarget(surah: nextSurah, ayah: 1);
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
    AppState.instance.matchingStrictnessNotifier.removeListener(
      _onMatchingStrictnessChanged,
    );
    AppState.instance.modeNotifier.removeListener(_onAppModeChanged);
    _engine.pageAnchorArmedListenable.removeListener(_onPageAnchorArmedChanged);
    _voiceSearchLoadingSub?.cancel();
    _voiceSearchResultSub?.cancel();
    _recitationSub?.cancel();
    _pageAnchorSub?.cancel();
    _engineErrorSub?.cancel();
    _voiceSearchLoadingNotifier.dispose();
    _voiceSearchResultNotifier.dispose();
    _dockNotices.dispose();
    _transcriptionSub?.cancel();
    _cues.dispose();
    _audio.dispose();
    _ctrl?.dispose();
    _engine.destroy();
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

      _ctrl = HighlightingController(initialSurah: initialSurah);
      _ctrl!.onCoordinateSelected = (surah, ayah) {
        _clearOnFirstPageAnchor = false;
        _engine.setTarget(surah: surah, ayah: ayah);
        if (ayah != null) {
          AppState.instance.saveLastPosition(surah, ayah);
        }
      };
      final Future<void> syncFuture =
          _syncEngineWithController(surah: initialSurah).catchError((
            Object e,
            StackTrace st,
          ) {
            _log('INIT', '❌ Engine sync failed: $e\n$st');
          });
      if (kDebugMode && _quranLabSample) {
        unawaited(
          syncFuture.whenComplete(() async {
            if (!mounted) return;
            await _runDebugSampleClip();
          }),
        );
      } else {
        final warmUp = _warmUpCachedEngine();
        _engineWarmUp = warmUp;
        unawaited(warmUp);
      }

      if (mounted) setState(() => _isInit = false);
    } catch (e) {
      _log('INIT', '❌ Error: $e');
      if (mounted) setState(() => _initStatus = 'Error: $e');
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

  Future<void> _warmUpCachedEngine() async {
    if (!mounted || _engine.isInitialized) return;
    _isEngineWarmUpRunning = true;
    try {
      if (await _engine.isModelCached()) {
        await _engine.initialize();
      }
    } catch (_) {
      // Best effort: the record press retries initialization if this failed.
    } finally {
      _isEngineWarmUpRunning = false;
    }
  }

  Future<void> _runDebugSampleClip() async {
    if (!kDebugMode || !mounted) return;
    try {
      debugPrint('[QURANLAB_SAMPLE] Running model.sampleClips.first...');
      final result = await _engine.runDebugSampleClipAndDiagnose();
      if (result == null) {
        debugPrint('[QURANLAB_SAMPLE] Skipped (engine returned null).');
        return;
      }
      debugPrint('[QURANLAB_SAMPLE] decoded: ${result.decodedText}');
      debugPrint('[QURANLAB_SAMPLE] diagnose: ${result.diagnosisJson}');
    } catch (e, st) {
      debugPrint('[QURANLAB_SAMPLE] failed: $e\n$st');
    }
  }

  Future<bool> _ensureEngineReady({bool syncTarget = true}) async {
    final progressTracker = ModelDownloadProgressTracker();

    if (!_engine.isInitialized) {
      if (mounted) {
        setState(() => _isEngineLoading = true);
      }
      try {
        // Join the startup warm-up instead of racing it with another client
        // creation + storage probe. On web every client creation has to load
        // the hosted Quran Lab loader, so duplicating it delays the mic.
        final warmUp = _engineWarmUp;
        if (warmUp != null) {
          try {
            await warmUp;
          } catch (_) {}
        }
        if (!_engine.isInitialized) {
          final bool cached = await _engine.isModelCached();
          if (!cached) {
            final accepted = await _confirmPrimaryModelDownload();
            if (!accepted) return false;
          }
          await _engine.initialize(
            onDownloadProgress: progressTracker.onProgress,
          );
        }
      } on TajweedError catch (e, stack) {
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
        AppState.instance.showEngineSetupErrorBanner();
        return false;
      } finally {
        AppState.instance.resetModelDownload();
        if (mounted) {
          setState(() => _isEngineLoading = false);
        }
        _isCancellingEngineDownload = false;
      }
    }

    final int? targetSurah = syncTarget
        ? ((_ctrl?.targetSurah ?? 0) > 0
              ? _ctrl!.targetSurah
              : AppState.instance.lastSurah)
        : null;
    await _syncEngineWithController(surah: targetSurah, syncTarget: syncTarget);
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
    _clearOnFirstPageAnchor = false;
    _isVoiceSearchPaused = false;
    _engine.cancelPageAnchor();
    _dockNotices.clear();
    _recordingSessionActive = false;
    unawaited(_audio.stop().catchError((_) {}));
    if (wasVoiceSearching) {
      _voiceSearchCancelRequested = true;
      _resetVoiceSearchEval();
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
      _engine.cancelPageAnchor();
      _dockNotices.clear();
      _recordingSessionActive = false;
      if (mounted) {
        setState(() => _isRecording = false);
        AppState.instance.showMicErrorBanner();
      }
    }
  }

  /// Toggles recording on/off with hardware-safe locking.
  Future<void> _toggleRecord() async {
    if (_isEngineLoading) {
      if (_isEngineWarmUpRunning || _isCancellingEngineDownload) return;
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
        _clearOnFirstPageAnchor = false;
        await _audio.stop();
        _cues.stop();
        _engine.cancelPageAnchor();
        _dockNotices.clear();
        _recordingSessionActive = false;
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

        // Ensure engine is ready without forcing a pre-anchor target.
        if (!await _ensureEngineReady(syncTarget: false)) {
          _isToggling = false;
          return;
        }

        _engine.resetBuffer();
        _dockNotices.clear();
        _recordingSessionActive = true;

        if (_ctrl != null) {
          final int currentPage = AppState.instance.currentMushafPage.value;
          final int? activeAyah = _ctrl!.activeAyah.value;
          final int activeSurah = _ctrl!.targetSurah != 0
              ? _ctrl!.targetSurah
              : AppState.instance.lastSurah;

          final int selectedSurah = QuranMetadata.isValidSurah(activeSurah)
              ? activeSurah
              : 1;
          final bool hasSelectedAyahOnPage =
              activeAyah != null &&
              MushafProvider.instance.isAyahOnPage(
                pageNumber: currentPage,
                surah: selectedSurah,
                ayah: activeAyah,
              );

          _lastAdvancedSurah = null;

          if (hasSelectedAyahOnPage) {
            _startTargetTracking(
              surah: selectedSurah,
              ayah: activeAyah,
              page: currentPage,
            );
          } else {
            var targetPage = currentPage;
            var pageScope = await _buildPageAnchorScope(targetPage);
            if (!mounted || _ctrl == null) return;
            final int latestPage = AppState.instance.currentMushafPage.value;
            if (latestPage != targetPage) {
              targetPage = latestPage;
              pageScope = await _buildPageAnchorScope(targetPage);
              if (!mounted || _ctrl == null) return;
            }
            final int? latestAyah = _ctrl!.activeAyah.value;
            final int latestSurah = _ctrl!.targetSurah != 0
                ? _ctrl!.targetSurah
                : selectedSurah;
            if (latestAyah != null &&
                MushafProvider.instance.isAyahOnPage(
                  pageNumber: targetPage,
                  surah: latestSurah,
                  ayah: latestAyah,
                )) {
              _startTargetTracking(
                surah: latestSurah,
                ayah: latestAyah,
                page: targetPage,
              );
            } else if (pageScope != null && !pageScope.isEmpty) {
              _clearOnFirstPageAnchor = true;
              _armPageAnchor(pageScope, fallbackSurah: latestSurah);
            } else {
              _engine.cancelPageAnchor();
            }
          }

          if (mounted) setState(() => _isRecording = true);
          await _startAudioRecordingStream();
          if (_isRecording) {
            _audio.muteFor(AudioCues.startLength);
            _cues.start();
          }
        }
      }
    } catch (e) {
      _log('RECORD', '❌ ERROR: $e');
      _engine.cancelPageAnchor();
      _dockNotices.clear();
      _recordingSessionActive = false;
      if (mounted) {
        setState(() {
          _isRecording = false;
        });
      }
    } finally {
      _isToggling = false;
    }
  }

  /// Serializes realtime voice-search evaluation so results can never arrive
  /// out of order or act on a cancelled/newer search session.
  Future<void> _drainVoiceSearchEval() async {
    final String? text = _pendingVoiceSearchText;
    if (text == null) return;
    _voiceSearchEvalInFlight = true;
    final int session = _voiceSearchSession;
    final bool isFinal = _pendingVoiceSearchFinal;
    _pendingVoiceSearchText = null;
    _pendingVoiceSearchFinal = false;
    try {
      final target = await _engine.processRealtimeSearch(text);
      if (!mounted ||
          session != _voiceSearchSession ||
          !_isVoiceSearching ||
          _isVoiceSearchPaused) {
        return;
      }
      if (target != null) {
        await _stopVoiceSearch(precalculatedTarget: target);
      } else if (isFinal && _pendingVoiceSearchText == null) {
        final current = _engine.currentSearchResult;
        if (current == null || current.candidates.isEmpty) {
          _log(
            'VoiceSearch',
            'Auto-stopping on VAD endpoint (no matches found)',
          );
          await _stopVoiceSearch();
        }
      }
    } catch (e) {
      _log('VOICE_SEARCH', '❌ Realtime search error: $e');
    } finally {
      _voiceSearchEvalInFlight = false;
      if (mounted &&
          _isVoiceSearching &&
          !_isVoiceSearchPaused &&
          _pendingVoiceSearchText != null) {
        unawaited(_drainVoiceSearchEval());
      }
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
    _resetVoiceSearchEval();

    try {
      if (!await _ensureMicPermission(PermissionReason.voiceSearch)) {
        return;
      }

      if (!await _ensureEngineReady(syncTarget: false)) {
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
      _voiceSearchAsrText = '';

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
    _resetVoiceSearchEval();
    _voiceSearchCancelRequested = true;
    if (_isToggling) {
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
      if (!mounted) return;
      if (target != null && _ctrl != null) {
        _ctrl!.selectCoordinate(target.surah, target.ayah);
        MushafProvider.instance.syncPositionAndPage(target.surah, target.ayah);
      } else {
        if (_ctrl != null) {
          final int currentSurah = _ctrl!.targetSurah != 0
              ? _ctrl!.targetSurah
              : AppState.instance.lastSurah;
          _engine.setTarget(surah: currentSurah, ayah: _ctrl!.activeAyah.value);
        }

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
      if (_isVoiceSearching && !_voiceSearchEvalInFlight) {
        unawaited(_drainVoiceSearchEval());
      }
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

            // ── Quiet app mark ──
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.primary.withValues(alpha: 0.10),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.menu_book_rounded, size: 34, color: c.primary),
            ),

            const SizedBox(height: 26),

            // ── Quran Ayah ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'وَلَقَدْ يَسَّرْنَا الْقُرْآنَ لِلذِّكْرِ فَهَلْ مِن مُّدَّكِرٍ',
                  style: TextStyle(
                    color: c.text.withValues(alpha: 0.82),
                    fontSize: 23,
                    height: 1.7,
                  ),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                ),
              ),
            ),

            const Spacer(flex: 2),

            // ── Loading indicator ──
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(c.primary),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _initStatus,
              style: TextStyle(color: c.textSecondary, fontSize: 12.5),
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
      isRecording: _isRecording,
      isLoadingEngine: _isEngineLoading,
      isVoiceSearching: _isVoiceSearching,
      dockNoticeListenable: _dockNotices.listenable,
      voiceSearchResultNotifier: _voiceSearchResultNotifier,
      onToggleRecord: _toggleRecord,
      onVoiceSearchToggle: _toggleVoiceSearch,
      isVoiceSearchLoading: _voiceSearchLoadingNotifier,
      onVoiceSearchHoldChanged: _onVoiceSearchHoldChanged,
      onSelectVoiceCandidate: (surah, ayah) {
        _stopVoiceSearch(precalculatedTarget: (surah: surah, ayah: ayah));
      },
    );
  }
}
