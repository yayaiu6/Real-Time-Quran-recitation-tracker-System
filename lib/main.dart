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

import 'engine/outside_context.dart';
import 'engine/recitation_engine.dart';
import 'core/app_state.dart';
import 'core/highlighting_controller.dart';
import 'ui/tracking_screen.dart';
import 'ui/notifications/dock_notice.dart';
import 'mushaf/mushaf_view.dart';
import 'core/app_audio_processor.dart';
import 'core/audio_cues.dart';
import 'core/feedback_policy.dart';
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
          primaryContainer: AppBrand.selection,
          onPrimaryContainer: c.text,
          secondary: c.secondary,
          surfaceTint: c.primary,
          onSecondary: Colors.white,
          secondaryContainer: AppBrand.selection,
          onSecondaryContainer: c.text,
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
          color: c.primary,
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
        hoverColor: c.primary.withValues(alpha: AppStateLayer.hover),
        focusColor: c.primary.withValues(alpha: AppStateLayer.focus),
        splashColor: c.primary.withValues(alpha: AppStateLayer.pressed),
        highlightColor: c.primary.withValues(alpha: AppStateLayer.pressed),
        splashFactory: InkRipple.splashFactory,
        fontFamily: 'cairo',
      ),
      builder: (context, child) => ValueListenableBuilder<AppLanguage>(
        valueListenable: AppState.instance.languageNotifier,
        child: child,
        builder: (context, language, child) => Directionality(
          textDirection: language == AppLanguage.ar
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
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

class _OrchestratorState extends State<_Orchestrator>
    with WidgetsBindingObserver {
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

  /// A different word was heard at the expected position (mismatch).
  static const DockNotice _wrongWordNotice = DockNotice(
    id: 'word_mismatch',
    messageAr: 'كلمة خاطئة',
    messageEn: 'Wrong word',
    icon: Icons.error_rounded,
    tone: DockNoticeTone.error,
  );

  /// Confidently recognized Quranic recitation far from the expected context.
  static const DockNotice _outsideContextNotice = DockNotice(
    id: 'outside_context',
    messageAr: 'أخطأت في التلاوة',
    messageEn: 'Incorrect recitation',
    icon: Icons.error_rounded,
    tone: DockNoticeTone.error,
  );

  /// Explain both ways to open mistake details.
  static const DockNotice _tajweedWarningNotice = DockNotice(
    id: 'tajweed_warning',
    messageAr: 'للتفاصيل، اضغط على زر الأخطاء أو الكلمة المميزة.',
    messageEn: 'For details, tap Mistakes or the highlighted word.',
    icon: Icons.touch_app_rounded,
    tone: DockNoticeTone.warning,
    visibleFor: Duration(milliseconds: 3200),
  );

  final AppAudioProcessor _audio = AppAudioProcessor();
  final AudioCues _cues = AudioCues();

  /// Centralized audible-feedback gate: visual verdicts always render, but
  /// mistake sounds are coalesced (min spacing, no revision/burst repeats).
  final FeedbackPolicy _feedbackPolicy = FeedbackPolicy();
  bool _feedbackSoundApproved = false;
  bool _useVisiblePageOnStart = false;
  final ValueNotifier<bool> _waitingForTracking = ValueNotifier(false);
  final ValueNotifier<String> _searchTranscript = ValueNotifier('');
  bool _isStartingMicrophone = false;
  final QuranRepository _repo = QuranRepository();
  late final RecitationEngine _engine;
  final ValueNotifier<bool> _voiceSearchLoadingNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _voiceSearchActive = ValueNotifier(false);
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
  WordPlacementEvent? _pendingSurahBoundary;
  bool _clearOnFirstPageAnchor = false;

  bool _isInit = true;
  bool _isRecording = false;
  bool _browserHidden = false;
  bool _browserCaptureSuspended = false;
  Future<void> _browserCaptureChange = Future.value();

  /// True from the record press until stop or a capture failure. The waiting
  /// prompt is scoped to this window so it can never leak into idle reading.
  bool _recordingSessionActive = false;
  String _initStatus = 'Starting…';
  // The install invitation must also yield before permission or model setup
  // can push a route, so it observes the existing synchronous interaction lock.
  final _readerInteractionBusy = ValueNotifier(false);
  bool get _isToggling => _readerInteractionBusy.value;
  set _isToggling(bool value) {
    if (mounted) _readerInteractionBusy.value = value;
  }

  bool _isEngineLoading =
      false; // Tracks if ASR is downloading/opening when user presses record
  Future<void>? _engineWarmUp;
  bool _isEngineWarmUpRunning = false;
  bool _isCancellingEngineDownload = false;
  bool get _isVoiceSearching => _voiceSearchActive.value;
  set _isVoiceSearching(bool active) => _voiceSearchActive.value = active;
  bool _voiceSearchCancelRequested = false;
  String _voiceSearchAsrText = '';
  bool _voiceSearchEvalInFlight = false;
  String? _pendingVoiceSearchText;
  bool _pendingVoiceSearchFinal = false;
  int _voiceSearchSession = 0;

  /// Outside-context mismatch check state: one guarded Quran-wide search at a
  /// time, at most once per cooldown, discarded when the session changes.
  String _latestTrackingTranscript = '';
  bool _outsideContextCheckInFlight = false;
  DateTime? _lastOutsideContextCheckAt;
  int _outsideContextSession = 0;
  static const Duration _outsideContextCooldown = Duration(seconds: 10);

  /// Automatic outside-context checking is currently disabled in the live
  /// tracking path (wrong-word detection has priority). The guarded check
  /// implementation below is preserved for possible re-enablement.
  static const bool _outsideContextAutoCheckEnabled = false;

  /// Stall tracking: last confirmed word placement and the transcript
  /// snapshot at that moment, so continued recognition without progression
  /// can trigger the same guarded outside-context check as a mismatch.
  DateTime? _lastPlacementAt;
  String _transcriptAtLastPlacement = '';
  Timer? _stallCheckTimer;
  StreamSubscription? _transcriptionSub;

  void _resetVoiceSearchEval() {
    _voiceSearchSession++;
    _pendingVoiceSearchText = null;
    _pendingVoiceSearchFinal = false;
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb) WidgetsBinding.instance.addObserver(this);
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
      if (_isVoiceSearching && !_voiceSearchCancelRequested) {
        _voiceSearchResultNotifier.value = res;
      }
    });
    _recitationSub = _engine.onRecitationEvent.listen(_onRecitationEvent);
    _pageAnchorSub = _engine.onPageAnchored.listen(_onPageAnchored);
    _engine.pageAnchorArmedListenable.addListener(_onPageAnchorArmedChanged);
    _engine.pageAnchorPreview.addListener(_onSearchPreviewChanged);
    AppState.instance.tajweedConfigNotifier.addListener(
      _onTajweedConfigChanged,
    );
    AppState.instance.matchingStrictnessNotifier.addListener(
      _onMatchingStrictnessChanged,
    );
    AppState.instance.modeNotifier.addListener(_onAppModeChanged);

    // Global subscription for Voice Search text and Endpoint auto-stopping
    _transcriptionSub = _engine.onTranscript.listen((res) {
      // Latest recognition text during live tracking feeds the guarded
      // outside-context check on mismatch verdicts; it never moves tracking.
      if (_recordingSessionActive && !_isVoiceSearching) {
        _latestTrackingTranscript = res.text;
      }
      if (!mounted || !_isVoiceSearching || _voiceSearchCancelRequested) return;
      _voiceSearchAsrText = res.text;
      _pendingVoiceSearchText = res.text;
      _pendingVoiceSearchFinal = _pendingVoiceSearchFinal || res.isFinal;
      if (!_isToggling && !_voiceSearchEvalInFlight) {
        unawaited(_drainVoiceSearchEval());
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!kIsWeb) return;
    if (state != AppLifecycleState.hidden &&
        state != AppLifecycleState.resumed) {
      return;
    }
    _browserHidden = state == AppLifecycleState.hidden;
    if (_browserHidden) {
      if (_isVoiceSearching) unawaited(_cancelVoiceSearch());
      if (!_isRecording || _browserCaptureSuspended) return;
      _browserCaptureSuspended = true;
      _engine.cancelPageAnchor();
      _engine.resetBuffer();
      _stopStallChecks();
      _browserCaptureChange = _audio.stop().catchError((Object error) {
        _log('AUDIO', 'Could not suspend capture: $error');
      });
      return;
    }
    unawaited(_resumeBrowserCapture());
  }

  Future<void> _resumeBrowserCapture() async {
    await _browserCaptureChange;
    if (!mounted ||
        !_isRecording ||
        !_browserCaptureSuspended ||
        _browserHidden)
      return;
    _engine.armPageAnchor(const PageAnchorScope.quranWide());
    _browserCaptureSuspended = false;
    _startStallChecks();
    await _startAudioRecordingStream();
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
    _lastPlacementAt = DateTime.now();
    _transcriptAtLastPlacement = _latestTrackingTranscript;
    _resetLookaheadEscalation();

    final (int curSurah, int? curAyah) = _ctrl!.recitationCoordinate;
    if (curAyah != null && (curSurah != prevSurah || curAyah != prevAyah)) {
      AppState.instance.saveLastPosition(curSurah, curAyah);
    }

    if (ayahCompleted &&
        _isRecording &&
        isLastInSurah &&
        surah < QuranMetadata.maxSurah &&
        _lastAdvancedSurah != surah) {
      _pendingSurahBoundary = e;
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
      generation: e.generation,
      revision: e.revision,
      isMismatch: e.skipReason == SkipReason.mismatch,
      heardPhonemes: e.cleanAsr,
      expectedPhonemes: e.expectedPhonemes,
    );

    // The dock reflects the strongest signal of this word. The controller
    // throttles bursts to one calm notice every two seconds. Events outside a
    // live take (flush/replay after stop) are dropped.
    final DockNotice? notice = switch (e.verdict) {
      WordEvaluationVerdict.skipped =>
        e.skipReason == SkipReason.mismatch
            ? _wrongWordNotice
            : _wordSkippedNotice,
      WordEvaluationVerdict.tajweedWarning => _tajweedWarningNotice,
      WordEvaluationVerdict.correct => null,
    };
    final String wordId = '${key.surah}:${key.ayah}:${key.word}';
    if (e.verdict == WordEvaluationVerdict.correct) {
      _feedbackPolicy.noteCorrection(wordId);
    } else if (_recordingSessionActive &&
        _feedbackPolicy.shouldPlay(
          now: DateTime.now(),
          wordId: wordId,
          isRevision: e.revision > 1,
        )) {
      _feedbackSoundApproved = true;
    }
    if (notice != null && _recordingSessionActive) {
      _dockNotices.showTransient(notice);
    }
    if (e.verdict == WordEvaluationVerdict.skipped &&
        e.skipReason == SkipReason.mismatch) {
      unawaited(_checkOutsideContext(key.surah, key.ayah));
    }
    final boundary = _pendingSurahBoundary;
    if (_isRecording &&
        _recordingSessionActive &&
        boundary != null &&
        boundary.trackId == e.trackId &&
        boundary.targetEpoch == e.targetEpoch &&
        boundary.wordIndex == e.wordIndex &&
        boundary.generation == e.generation) {
      _pendingSurahBoundary = null;
      _lastAdvancedSurah = key.surah;
      _advanceToNextSurah(key.surah + 1, boundary);
    }
  }

  /// Guarded outside-context check: only on a mismatch verdict during live
  /// tracking, at most once per cooldown, and only on a unique confident
  /// Quran-wide match far from the expected ayah. Feedback only — the
  /// tracker position is never relocated by this check.
  Future<void> _checkOutsideContext(
    int expectedSurah,
    int expectedAyah, {
    bool segmentOnly = false,
  }) async {
    if (!_outsideContextAutoCheckEnabled) return;
    if (!_recordingSessionActive || _isVoiceSearching) return;
    if (_engine.pageAnchorArmedListenable.value) return;
    final now = DateTime.now();
    final last = _lastOutsideContextCheckAt;
    if (_outsideContextCheckInFlight ||
        (last != null && now.difference(last) < _outsideContextCooldown)) {
      return;
    }
    // Stall-triggered checks use only recognition produced after the last
    // confirmed placement, never stale text from earlier correct recitation.
    final text = segmentOnly
        ? StallDetector.segmentSince(
            _transcriptAtLastPlacement,
            _latestTrackingTranscript,
          )
        : _latestTrackingTranscript;
    if (text.length < 18) return;
    _outsideContextCheckInFlight = true;
    _lastOutsideContextCheckAt = now;
    final session = _outsideContextSession;
    try {
      final outside = await _engine.isOutsideContextPassage(
        text.length > 100 ? text.substring(text.length - 100) : text,
        expectedSurah: expectedSurah,
        expectedAyah: expectedAyah,
      );
      if (!outside ||
          !mounted ||
          !_recordingSessionActive ||
          session != _outsideContextSession) {
        return;
      }
      _dockNotices.showTransient(_outsideContextNotice);
    } catch (_) {
      // Insufficient or failed evidence abstains silently.
    } finally {
      _outsideContextCheckInFlight = false;
    }
  }

  /// Forward search width while fresh recognition continues without placement.
  int _escalatedLookahead = 3;

  void _applyLookahead(int lookahead) {
    if (lookahead == _escalatedLookahead) return;
    _escalatedLookahead = lookahead;
    _waitingForTracking.value = lookahead > 3;
    final base = AppState.instance.trackerConfig;
    final p = base.policy;
    _engine.updateConfig(
      base.copyWith(
        policy: MatchingPolicy(
          maxConsonantEdits: p.maxConsonantEdits,
          maxVowelEdits: p.maxVowelEdits,
          maxLookaheadWords: lookahead,
          maxLookbackWords: p.maxLookbackWords,
          lookbackTargetVerdicts: p.lookbackTargetVerdicts,
          vowelEditCost: p.vowelEditCost,
          vowelSubCost: p.vowelSubCost,
          longToShortCost: p.longToShortCost,
          consonantEditCost: p.consonantEditCost,
          maxTotalCost: p.maxTotalCost,
        ),
      ),
    );
  }

  void _resetLookaheadEscalation() => _applyLookahead(3);

  void _startStallChecks() {
    _stallCheckTimer?.cancel();
    _stallCheckTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_checkStalledTracking());
    });
  }

  void _stopStallChecks() {
    _stallCheckTimer?.cancel();
    _stallCheckTimer = null;
    _resetLookaheadEscalation();
  }

  /// Continued recognition with no word placement escalates the package's
  /// forward lookahead (3 → 6 → 9 words) so correctly recited following
  /// words can anchor past incorrect ones. Silence/pauses produce no fresh
  /// recognition, so they never escalate. Any placement resets to base.
  /// The (currently disabled) outside-context check then also runs.
  Future<void> _checkStalledTracking() async {
    if (!_recordingSessionActive || _isVoiceSearching || _ctrl == null) return;
    if (_engine.pageAnchorArmedListenable.value) return;
    final segment = StallDetector.segmentSince(
      _transcriptAtLastPlacement,
      _latestTrackingTranscript,
    );
    if (segment.length >= 36) {
      _applyLookahead(9);
    } else if (segment.length >= 18) {
      _applyLookahead(6);
    } else {
      return;
    }
    if (!StallDetector.shouldCheck(
      now: DateTime.now(),
      lastProgressAt: _lastPlacementAt,
      newCharsSinceProgress: segment.length,
      recording: _recordingSessionActive,
    )) {
      return;
    }
    final (surah, ayah) = _ctrl!.recitationCoordinate;
    if (ayah == null) return;
    await _checkOutsideContext(surah, ayah, segmentOnly: true);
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
    // Sound only when the centralized policy approved this notice's event;
    // visual presentation above is unaffected either way.
    if (!_feedbackSoundApproved) return;
    _feedbackSoundApproved = false;
    _audio.muteFor(AudioCues.mistakeLength);
    _cues.mistake();
  }

  void _onPageAnchorArmedChanged() {
    _searchTranscript.value = '';
    if (!_engine.pageAnchorArmedListenable.value) {
      _dockNotices.clearPersistent();
      return;
    }
    // The waiting prompt belongs to a recording take: never before the user
    // presses record, never after stop.
    if (!_recordingSessionActive) return;
    _dockNotices.showPersistent(_pageAnchorWaitingNotice);
  }

  void _onSearchPreviewChanged() {
    final match = _engine.pageAnchorPreview.value;
    if (match == null) {
      _searchTranscript.value = '';
    } else if (_recordingSessionActive) {
      unawaited(_showSearchPreview(match));
    }
  }

  Future<void> _showSearchPreview(AyahSearchMatch match) async {
    final provider = MushafProvider.instance;
    final words = <String>[];
    try {
      // Project the recognizer's matched span, never an entire guessed ayah.
      for (var ayah = match.endAyah; ayah >= match.startAyah; ayah--) {
        final number = provider.getPageForAyah(match.surah, ayah);
        if (number == null) return;
        final page = await provider.getPage(number);
        if (!mounted ||
            !_recordingSessionActive ||
            !identical(_engine.pageAnchorPreview.value, match))
          return;
        if (page == null || page.isDisposed) return;
        final matched =
            page.words
                .where(
                  (word) =>
                      word.surah == match.surah &&
                      word.ayah == ayah &&
                      word.word > 0 &&
                      (ayah != match.startAyah ||
                          word.word - 1 >= match.startWordIdx) &&
                      (ayah != match.endAyah ||
                          word.word - 1 <= match.endWordIdx),
                )
                .toList()
              ..sort((a, b) => b.word.compareTo(a.word));
        words.addAll(matched.take(7 - words.length).map((word) => word.text));
        if (words.length == 7) break;
      }
      _searchTranscript.value = words.reversed.join(' ');
    } catch (_) {
      // A missing display page must not affect recognition or anchoring.
    }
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

  void _advanceToNextSurah(int nextSurah, WordPlacementEvent boundary) {
    if (!mounted || _ctrl == null || !_isRecording) return;
    if (!QuranMetadata.isValidSurah(nextSurah)) return;

    _ctrl!.selectCoordinate(
      nextSurah,
      1,
      leadWord: 0,
      notifyCoordinator: false,
    );
    MushafProvider.instance.syncPositionAndPage(nextSurah, 1);
    _engine.advanceSurah(nextSurah, boundary);
  }

  static bool _isCorruptModelError(TajweedError err) =>
      err.code == TajweedErrorCode.checksumMismatch ||
      err.code == TajweedErrorCode.modelInvalid ||
      err.code == TajweedErrorCode.signatureInvalid ||
      err.code == TajweedErrorCode.modelIncompatible;

  @override
  void dispose() {
    if (kIsWeb) WidgetsBinding.instance.removeObserver(this);
    AppState.instance.tajweedConfigNotifier.removeListener(
      _onTajweedConfigChanged,
    );
    AppState.instance.matchingStrictnessNotifier.removeListener(
      _onMatchingStrictnessChanged,
    );
    AppState.instance.modeNotifier.removeListener(_onAppModeChanged);
    _engine.pageAnchorArmedListenable.removeListener(_onPageAnchorArmedChanged);
    _engine.pageAnchorPreview.removeListener(_onSearchPreviewChanged);
    _stopStallChecks();
    _voiceSearchLoadingSub?.cancel();
    _voiceSearchResultSub?.cancel();
    _recitationSub?.cancel();
    _pageAnchorSub?.cancel();
    _engineErrorSub?.cancel();
    _voiceSearchLoadingNotifier.dispose();
    _readerInteractionBusy.dispose();
    _voiceSearchActive.dispose();
    _voiceSearchResultNotifier.dispose();
    _waitingForTracking.dispose();
    _searchTranscript.dispose();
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
      if (mounted) setState(() => _isInit = false);

      if (kIsWeb && !(kDebugMode && _quranLabSample)) {
        // Prefer the visible page over the scorer corpus and SDK loader.
        final page = await MushafProvider.instance.getPage(
          AppState.instance.currentMushafPage.value,
        );
        if (page == null) return;
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || _isToggling || _isRecording || _isVoiceSearching)
          return;
      }
      final Future<void> syncFuture = _syncEngineWithController().catchError((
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
    } catch (e) {
      _log('INIT', '❌ Error: $e');
      if (mounted) setState(() => _initStatus = 'Error: $e');
    }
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

  Future<bool> _ensureEngineReady({
    bool syncTarget = true,
    bool Function()? isCancelled,
  }) async {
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
          if (isCancelled?.call() ?? false) return false;
          if (!cached) {
            if (!mounted) return false;
            setState(() => _isEngineLoading = false);
            final ready = await DialogService.showModelDownload(
              context,
              initialize: (onProgress) async {
                if (!mounted || (isCancelled?.call() ?? false)) {
                  throw const TajweedError(
                    TajweedErrorCode.cancelled,
                    'Model initialization was cancelled.',
                  );
                }
                try {
                  await _engine.initialize(onDownloadProgress: onProgress);
                } on TajweedError catch (e, stack) {
                  if (_isCorruptModelError(e)) {
                    await _engine.removeCachedModels();
                  }
                  _log('SDK', 'Model initialization failed: $e\n$stack');
                  rethrow;
                } catch (e, stack) {
                  _log('SDK', 'Model initialization failed: $e\n$stack');
                  rethrow;
                }
              },
            );
            if (!ready) return false;
          } else {
            await _engine.initialize(
              onDownloadProgress: progressTracker.onProgress,
            );
          }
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

    if (isCancelled?.call() ?? false) return false;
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
    _engine.cancelPageAnchor();
    _dockNotices.clear();
    _recordingSessionActive = false;
    _outsideContextSession++;
    _stopStallChecks();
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
          if (!_isRecording || _browserCaptureSuspended) return;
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
        _browserCaptureSuspended = false;
        _lastAdvancedSurah = null;
        _pendingSurahBoundary = null;
        _clearOnFirstPageAnchor = false;
        await _audio.stop();
        _cues.stop();
        _engine.cancelPageAnchor();
        _dockNotices.clear();
        _recordingSessionActive = false;
        _outsideContextSession++;
        _latestTrackingTranscript = '';
        _stopStallChecks();
        _engine.flushThenReset();
        if (mounted) {
          setState(() {
            _isRecording = false;
          });
        }
      } else {
        final pagePractice = _useVisiblePageOnStart;
        _useVisiblePageOnStart = false;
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
        _outsideContextSession++;
        _latestTrackingTranscript = '';
        _lastOutsideContextCheckAt = null;
        _feedbackPolicy.reset();
        _ctrl?.resetMistakeHistory();
        _feedbackSoundApproved = false;
        _lastPlacementAt = DateTime.now();
        _transcriptAtLastPlacement = '';
        _startStallChecks();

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

          if (!pagePractice) {
            _clearOnFirstPageAnchor = true;
            _engine.armPageAnchor(const PageAnchorScope.quranWide());
          } else if (hasSelectedAyahOnPage) {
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

          if (mounted) {
            setState(() {
              _isStartingMicrophone = true;
              _isRecording = true;
            });
          }
          await _startAudioRecordingStream();
          if (mounted) {
            setState(() {
              _isStartingMicrophone = false;
              _isRecording = _recordingSessionActive;
            });
          }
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
      if (!mounted || session != _voiceSearchSession || !_isVoiceSearching) {
        return;
      }
      if (target != null) {
        await _stopVoiceSearch(useCurrentResult: true);
      } else if (isFinal && _pendingVoiceSearchText == null) {
        await _stopVoiceSearch();
      }
    } catch (e) {
      _log('VOICE_SEARCH', '❌ Realtime search error: $e');
    } finally {
      _voiceSearchEvalInFlight = false;
      if (mounted &&
          _isVoiceSearching &&
          !_voiceSearchCancelRequested &&
          _pendingVoiceSearchText != null) {
        unawaited(_drainVoiceSearchEval());
      }
    }
  }

  Future<bool> _startVoiceSearch() async {
    if (!mounted || _isRecording || _isVoiceSearching || _isToggling) {
      return false;
    }
    _isToggling = true;
    _voiceSearchCancelRequested = false;
    _resetVoiceSearchEval();
    _voiceSearchResultNotifier.value = null;
    _voiceSearchAsrText = '';
    bool cancelled() =>
        !mounted || _voiceSearchCancelRequested || _browserHidden;

    try {
      if (!await _ensureMicPermission(PermissionReason.voiceSearch) ||
          cancelled()) {
        return false;
      }

      if (!await _ensureEngineReady(
            syncTarget: false,
            isCancelled: cancelled,
          ) ||
          cancelled()) {
        return false;
      }

      // Suspend highlighting tracking while voice search uses the engine buffer.
      _engine.finalize();

      setState(() => _isVoiceSearching = true);

      await _engine.startSearch();
      if (_voiceSearchCancelRequested || !mounted) {
        _engine.clearSearch();
        if (mounted && _isVoiceSearching) {
          setState(() => _isVoiceSearching = false);
        }
        return false;
      }

      _engine.resetBuffer();
      try {
        await _audio.start(
          onChunk: (chunk, isFinal) {
            if (!_voiceSearchCancelRequested && _isVoiceSearching) {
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
        return false;
      }

      if (_voiceSearchCancelRequested || !mounted) {
        await _audio.stop().catchError((_) {});
        _engine.clearSearch();
        if (mounted && _isVoiceSearching) {
          setState(() => _isVoiceSearching = false);
        }
        return false;
      }
      return true;
    } catch (e) {
      _log('VOICE_SEARCH', '❌ START ERROR: $e');
      _engine.clearSearch();
      if (mounted) setState(() => _isVoiceSearching = false);
      return false;
    } finally {
      _isToggling = false;
      if (mounted &&
          _isVoiceSearching &&
          !_voiceSearchCancelRequested &&
          !_voiceSearchEvalInFlight &&
          _pendingVoiceSearchText != null) {
        unawaited(_drainVoiceSearchEval());
      }
    }
  }

  Future<void> _cancelVoiceSearch() async {
    _voiceSearchCancelRequested = true;
    _resetVoiceSearchEval();
    await _stopVoiceSearch(discard: true);
  }

  Future<void> _stopVoiceSearch({
    bool discard = false,
    bool useCurrentResult = false,
  }) async {
    if (!_isVoiceSearching) return;
    if (_isToggling) {
      return;
    }
    _resetVoiceSearchEval();
    final session = _voiceSearchSession;
    _voiceSearchCancelRequested = true;
    _isToggling = true;

    try {
      await _audio.stop();
      _engine.resetBuffer();
      if (!discard && mounted && session == _voiceSearchSession) {
        if (!useCurrentResult) {
          await _engine.stopSearch(_voiceSearchAsrText);
        }
        if (mounted && session == _voiceSearchSession) {
          _voiceSearchResultNotifier.value = _engine.currentSearchResult;
        }
      }
    } catch (e) {
      _log('VOICE_SEARCH', '❌ STOP ERROR: $e');
    } finally {
      if (mounted) {
        _engine.clearSearch();
        setState(() => _isVoiceSearching = false);
      }
      _isToggling = false;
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
            Image.asset(
              'assets/icon/app_icon.png',
              width: 76,
              height: 76,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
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
      readerInteractionBusy: _readerInteractionBusy,
      repository: _repo,
      controller: _ctrl!,
      isRecording: _isRecording && !_isStartingMicrophone,
      isLoadingEngine: _isEngineLoading,
      isStartingMicrophone: _isStartingMicrophone,
      searchTranscript: _searchTranscript,
      isVoiceSearching: _isVoiceSearching,
      dockNoticeListenable: _dockNotices.listenable,
      onToggleRecord: _toggleRecord,
      waitingForTracking: _waitingForTracking,
      onStartPagePractice: () {
        if (_isRecording || _isToggling || _isVoiceSearching) return;
        _useVisiblePageOnStart = true;
        unawaited(_toggleRecord());
      },
      voiceSearch: (
        active: _voiceSearchActive,
        preparing: _voiceSearchLoadingNotifier,
        results: _voiceSearchResultNotifier,
        start: _startVoiceSearch,
        finish: _stopVoiceSearch,
        cancel: _cancelVoiceSearch,
      ),
    );
  }
}
