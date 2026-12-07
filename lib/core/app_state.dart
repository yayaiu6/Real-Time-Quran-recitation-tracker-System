// Global application state singleton.
//
// Manages all user-configurable settings (language, theme, font size,
// blur mode, auto-scroll) and exposes the active [ThemeColors]
// palette. All UI widgets listen to this via [ChangeNotifier].
//
// Settings are persisted asynchronously via [SharedPreferences].

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show
        RecitationSpeed,
        TajweedConfig,
        TajweedError,
        TajweedErrorCause,
        TajweedErrorCode,
        TrackerConfig;
import 'package:shared_preferences/shared_preferences.dart';

// Supported UI languages.
enum AppLanguage { ar, en }

// Application Mode: Word Checker vs Tajweed
enum AppMode { wordChecker, tajweed }

/// Real-time SDK model download and preparation progress tracker.
class ModelDownloadProgress {
  final bool isDownloading;
  final double? progress;
  final int loadedBytes;
  final int totalBytes;

  const ModelDownloadProgress({
    this.isDownloading = false,
    this.progress,
    this.loadedBytes = 0,
    this.totalBytes = 0,
  });

  double get loadedMB => loadedBytes / (1024 * 1024);
  double get totalMB => totalBytes / (1024 * 1024);
  int get percent =>
      progress != null ? (progress! * 100).clamp(0, 100).toInt() : 0;
}

/// Filters raw SDK `onProgress(done, total)` callbacks so cached `prefetch`
/// completions (`done >= total` without an active transfer) and post-download
/// model initialization never surface a false `100%` downloading state.
class ModelDownloadProgressTracker {
  final void Function(ModelDownloadProgress progress) _emit;
  bool _hasActiveTransfer = false;

  ModelDownloadProgressTracker({
    void Function(ModelDownloadProgress progress)? onUpdate,
  }) : _emit =
           onUpdate ??
           ((progress) =>
               AppState.instance.modelDownloadNotifier.value = progress);

  void onProgress(int done, int total) {
    if (total > 0 && done >= total) {
      if (_hasActiveTransfer) {
        _hasActiveTransfer = false;
        _emit(const ModelDownloadProgress());
      }
      return;
    }
    if (done <= 0) return;
    _hasActiveTransfer = true;
    _emit(
      ModelDownloadProgress(
        isDownloading: true,
        progress: total > 0 ? (done / total).clamp(0.0, 1.0) : null,
        loadedBytes: done,
        totalBytes: total,
      ),
    );
  }
}

/// Data payload for modern floating slide-up banners across the app.
class AppBannerInfo {
  final String id;
  final String messageAr;
  final String messageEn;
  final IconData icon;
  final Color Function(ThemeColors c)? customColor;
  final bool isWarning;
  final Duration? customDuration;

  const AppBannerInfo({
    required this.id,
    required this.messageAr,
    required this.messageEn,
    required this.icon,
    this.customColor,
    this.isWarning = false,
    this.customDuration,
  });
}

class AppState extends ChangeNotifier {
  AppState._() {
    // Initialize default language from the device's OS setting.
    _lang = AppLanguage.ar;
    languageNotifier = ValueNotifier<AppLanguage>(_lang);
  }

  /// Singleton instance — accessed everywhere as `AppState.instance`.
  static final AppState instance = AppState._();

  /// Dedicated ValueNotifiers for fine-grained reactivity without rebuilding the entire app tree.
  late final ValueNotifier<AppLanguage> languageNotifier;
  final ValueNotifier<AppMode> modeNotifier = ValueNotifier<AppMode>(
    AppMode.tajweed,
  );
  final ValueNotifier<AppBannerInfo?> bannerNotifier =
      ValueNotifier<AppBannerInfo?>(null);

  /// Quran Lab SDK model download/load progress notifier.
  final ValueNotifier<ModelDownloadProgress> modelDownloadNotifier =
      ValueNotifier<ModelDownloadProgress>(const ModelDownloadProgress());

  void showSdkErrorBanner(TajweedError error) {
    final String arMsg;
    final String enMsg;
    final IconData icon;

    switch (error.code) {
      case TajweedErrorCode.needsConnection:
      case TajweedErrorCode.networkNotPermitted:
        icon = Icons.wifi_off_rounded;
        if (error.cause?.needs == TajweedErrorCause.needsLease) {
          arMsg = 'يرجى الاتصال بالإنترنت لإتمام تشغيل التعرف الصوتي';
          enMsg = 'Connect briefly to the internet to verify voice recognition';
        } else {
          arMsg = 'يرجى الاتصال بالإنترنت لتنزيل نموذج التلاوة لأول مرة';
          enMsg = 'Connect to the internet to download the Quran speech model';
        }
        break;
      case TajweedErrorCode.downloadFailed:
      case TajweedErrorCode.modelUnavailable:
      case TajweedErrorCode.checksumMismatch:
      case TajweedErrorCode.modelInvalid:
      case TajweedErrorCode.signatureInvalid:
      case TajweedErrorCode.modelMissing:
      case TajweedErrorCode.modelIncompatible:
        icon = Icons.cloud_off_rounded;
        arMsg = 'تعذر تنزيل نموذج التلاوة • تحقق من الشبكة وحاول ثانية';
        enMsg = 'Could not download speech model • Check connection and retry';
        break;
      case TajweedErrorCode.microphoneDenied:
      case TajweedErrorCode.microphoneUnavailable:
      case TajweedErrorCode.interrupted:
      case TajweedErrorCode.sharingUnavailable:
        icon = Icons.mic_off_rounded;
        arMsg =
            'تعذر الوصول إلى الميكروفون • تحقق من الأذونات أو التطبيقات الأخرى';
        enMsg = 'Microphone unavailable • Check permission or other audio apps';
        break;
      case TajweedErrorCode.storageFull:
      case TajweedErrorCode.storageFailed:
        icon = Icons.storage_rounded;
        arMsg = 'المساحة التخزينية غير كافية لتثبيت نموذج التلاوة';
        enMsg = 'Not enough device storage for the speech model';
        break;
      case TajweedErrorCode.invalidKey:
      case TajweedErrorCode.serverRejected:
        icon = Icons.vpn_key_off_rounded;
        arMsg = 'تعذر تشغيل التعرف الصوتي على هذا الجهاز';
        enMsg = 'Voice recognition could not be verified on this device';
        break;
      case TajweedErrorCode.sdkTooOld:
        icon = Icons.system_update_rounded;
        arMsg = 'يرجى تحديث التطبيق لاستخدام نموذج التلاوة';
        enMsg = 'Please update the app to run the speech model';
        break;
      case TajweedErrorCode.runtimeUnsupported:
        icon = Icons.devices_other_rounded;
        arMsg = 'ميزة التعرف الصوتي غير مدعومة في هذا المتصفح أو الجهاز';
        enMsg = 'Voice recognition is not supported on this device or browser';
        break;
      default:
        icon = Icons.error_outline_rounded;
        arMsg = 'تعذر تشغيل محرك التلاوة • يرجى المحاولة مرة أخرى';
        enMsg = 'Could not start speech engine • Please try again';
        break;
    }

    showBanner(
      AppBannerInfo(
        id: 'sdk_error_${error.code}',
        messageAr: arMsg,
        messageEn: enMsg,
        icon: icon,
        isWarning: true,
        customDuration: const Duration(milliseconds: 4200),
      ),
    );
  }

  void showEngineSetupErrorBanner() {
    showBanner(
      const AppBannerInfo(
        id: 'engine_setup_error',
        messageAr: 'تعذر تهيئة محرك التلاوة • يرجى المحاولة مرة أخرى',
        messageEn: 'Could not initialize speech engine • Please retry',
        icon: Icons.error_outline_rounded,
        isWarning: true,
        customDuration: Duration(milliseconds: 3600),
      ),
    );
  }

  void showMicErrorBanner() {
    showBanner(
      const AppBannerInfo(
        id: 'mic_capture_error',
        messageAr:
            'تعذر تشغيل الميكروفون • تحقق من الأذونات أو التطبيقات الأخرى',
        messageEn:
            'Microphone failed to start • Check permissions or other audio apps',
        icon: Icons.mic_off_rounded,
        isWarning: true,
        customDuration: Duration(milliseconds: 3600),
      ),
    );
  }

  void resetModelDownload() {
    modelDownloadNotifier.value = const ModelDownloadProgress();
  }

  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  // ── Language ───────────────────────────────────────────────────────────────

  late AppLanguage _lang;
  AppLanguage get lang => _lang;
  bool get isArabic => _lang == AppLanguage.ar;

  // ── Mode ───────────────────────────────────────────────────────────────────

  AppMode currentMode = AppMode.tajweed;
  int tajweedClickCount = 0;
  bool get hasClickedTajweedWord => tajweedClickCount >= 10;
  final ValueNotifier<bool> hasClickedTajweedNotifier = ValueNotifier(false);

  void setMode(AppMode mode) async {
    if (currentMode != mode) {
      currentMode = mode;
      modeNotifier.value = mode;
      notifyListeners();
      try {
        final prefs = await _getPrefs();
        await prefs.setString('app_mode', mode.name);
      } catch (_) {}
    }
  }

  Future<void> markTajweedWordClicked() async {
    if (tajweedClickCount < 10) {
      tajweedClickCount++;
      if (tajweedClickCount >= 10) {
        hasClickedTajweedNotifier.value = true;
      }
      notifyListeners();
      final prefs = await _getPrefs();
      await prefs.setInt('tajweed_click_count', tajweedClickCount);
    }
  }

  // ── Blur Mode ──────────────────────────────────────────────────────────────

  bool isBlurMode = false;

  /// Dedicated notifier for blur mode changes (allows scoped listening without global ChangeNotifier).
  final ValueNotifier<bool> blurModeNotifier = ValueNotifier<bool>(false);

  /// Whether blur (memorization concealing) should actively conceal unrecited words.
  /// Strictly active inside an active recitation session (local recording).
  bool isBlurEffective({bool isRecording = false}) {
    return isBlurMode && isRecording;
  }

  void toggleBlurMode() async {
    isBlurMode = !isBlurMode;
    blurModeNotifier.value = isBlurMode;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setBool('blurMode', isBlurMode);
  }

  // ── Tajweed Static Color Mode ──────────────────────────────────────────────
  bool isTajweedColoring = false;
  final ValueNotifier<bool> tajweedColoringNotifier = ValueNotifier<bool>(
    false,
  );

  void setTajweedColoring(bool val) async {
    if (isTajweedColoring == val) return;
    isTajweedColoring = val;
    tajweedColoringNotifier.value = val;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setBool('tajweedColoring', val);
  }

  // ── Mushaf Layout ──────────────────────────────────────────────────────────
  final ValueNotifier<int> currentMushafPage = ValueNotifier<int>(1);

  Future<void> saveMushafPage(int page) async {
    if (!QuranMetadata.isValidPage(page)) return;
    currentMushafPage.value = page;
    try {
      final prefs = await _getPrefs();
      await prefs.setInt('last_mushaf_page', page);
    } catch (_) {}
  }

  // ── Last Recitation Position ──────────────────────────────────────────────

  int lastSurah = 1;
  int lastAyah = 1;
  Timer? _savePositionDebounce;

  Future<void> saveLastPosition(int surah, int ayah) async {
    if (!QuranMetadata.isValidAyah(surah, ayah)) return;
    if (lastSurah == surah && lastAyah == ayah) return;
    lastSurah = surah;
    lastAyah = ayah;
    _savePositionDebounce?.cancel();
    _savePositionDebounce = Timer(const Duration(milliseconds: 500), () async {
      try {
        final prefs = await _getPrefs();
        await prefs.setInt('last_surah', surah);
        await prefs.setInt('last_ayah', ayah);
      } catch (_) {}
    });
  }

  // ── Tajweed Configuration (App Default: Tashkeel Only, Custom Rules) ────────
  static const TajweedConfig defaultTajweedConfig = TajweedConfig(
    checkMadd: false,
    checkTashkeel: true,
    checkGhunnah: false,
    checkShaddah: false,
    checkQalqalah: false,
    checkLetterSwap: false,
    checkPlainLetters: false,
  );

  TajweedConfig _tajweedConfig = defaultTajweedConfig;
  TajweedConfig get tajweedConfig => _tajweedConfig;
  final ValueNotifier<TajweedConfig> tajweedConfigNotifier =
      ValueNotifier<TajweedConfig>(defaultTajweedConfig);

  void setTajweedConfig(TajweedConfig config) async {
    if (_tajweedConfig == config) return;
    _tajweedConfig = config;
    tajweedConfigNotifier.value = config;
    notifyListeners();

    try {
      final prefs = await _getPrefs();
      await prefs.setBool('tajweed_has_custom_config', true);
      await prefs.setBool('tajweed_check_madd', config.checkMadd);
      await prefs.setBool('tajweed_check_tashkeel', config.checkTashkeel);
      await prefs.setBool('tajweed_check_ghunnah', config.checkGhunnah);
      await prefs.setBool('tajweed_check_shaddah', config.checkShaddah);
      await prefs.setBool('tajweed_check_qalqalah', config.checkQalqalah);
      await prefs.setBool('tajweed_check_letter_swap', config.checkLetterSwap);
      await prefs.setBool(
        'tajweed_check_plain_letters',
        config.checkPlainLetters,
      );
    } catch (_) {}
  }

  // ── Tracker Configuration ──────────────────────────────────────────────────
  // Easy matching is the default for both Tajweed and Dictation modes
  // (normal strictness is reserved for professional slow reciting).
  TrackerConfig get trackerConfig => TrackerConfig.easy(
    speed: currentMode == AppMode.tajweed
        ? RecitationSpeed.normal
        : RecitationSpeed.fast,
    enableAutoReanchor: true,
    tajweed: _tajweedConfig,
    enableDebugLogs: kDebugMode,
  );

  /// Currently active modern banner (replaces old SnackBars and unifies feedback).
  AppBannerInfo? currentBanner;
  Timer? _bannerTimer;

  bool get isBannerVisible => currentBanner != null;

  /// Set of banner IDs already seen by the user to provide adaptive display durations.
  final Set<String> _seenBannerIds = <String>{};

  /// Computes adaptive duration: readable on first impression, fast and non-intrusive on subsequent views.
  Duration _getDynamicBannerDuration(AppBannerInfo banner) {
    if (banner.customDuration != null) return banner.customDuration!;

    final bool isFirstTime = !_seenBannerIds.contains(banner.id);
    if (isFirstTime) {
      _seenBannerIds.add(banner.id);
      unawaited(_saveSeenBanners());
      // First appearance: comfortably readable
      if (banner.id == 'ayah_not_found') {
        return const Duration(milliseconds: 2400);
      }
      return const Duration(milliseconds: 3200);
    } else {
      // Subsequent appearances: fast, snappy confirmation
      if (banner.id == 'ayah_not_found') {
        return const Duration(milliseconds: 1700);
      }
      return const Duration(milliseconds: 1800);
    }
  }

  Future<void> _saveSeenBanners() async {
    try {
      final prefs = await _getPrefs();
      await prefs.setStringList('seen_banner_ids', _seenBannerIds.toList());
    } catch (_) {}
  }

  /// Displays the modern slide-up floating banner.
  void showBanner(AppBannerInfo banner) {
    currentBanner = banner;
    bannerNotifier.value = banner;
    _bannerTimer?.cancel();
    notifyListeners();

    final Duration effectiveDuration = _getDynamicBannerDuration(banner);
    _bannerTimer = Timer(effectiveDuration, () {
      if (currentBanner?.id == banner.id) {
        currentBanner = null;
        bannerNotifier.value = null;
        notifyListeners();
      }
    });
  }

  /// Dismisses any currently visible modern banner.
  void dismissBanner() {
    _bannerTimer?.cancel();
    if (currentBanner != null) {
      currentBanner = null;
      bannerNotifier.value = null;
      notifyListeners();
    }
  }

  /// Dispatches the modern Tajweed mode enabled banner.
  void showTajweedBanner() {
    showBanner(
      const AppBannerInfo(
        id: 'tajweed',
        messageAr: 'تم تفعيل التجويد • اضغط على الكلمات الصفراء لمعرفة الخطأ',
        messageEn: 'Tajweed Enabled • Tap yellow words for error details',
        icon: Icons.record_voice_over_rounded,
        isWarning: false,
      ),
    );
  }

  /// Dismisses the Tajweed banner.
  void dismissTajweedBanner() {
    if (currentBanner?.id == 'tajweed') {
      dismissBanner();
    }
  }

  /// Dispatches the modern Ayah Not Found banner (replacing old SnackBar).
  void showAyahNotFoundBanner() {
    showBanner(
      const AppBannerInfo(
        id: 'ayah_not_found',
        messageAr: 'لم يتم العثور على أي آية • حاول مرة أخرى',
        messageEn: 'No Ayah found • Please try again',
        icon: Icons.search_off_rounded,
        isWarning: true,
      ),
    );
  }

  /// Dispatches the modern Memorization (Blur) banner.
  void showBlurBanner(bool isEnabled) {
    if (isEnabled) {
      showBanner(
        const AppBannerInfo(
          id: 'blur_mode',
          messageAr: 'تم تفعيل وضع الحفظ • إخفاء الكلمات لاختبار التسميع',
          messageEn:
              'Memorization Mode Enabled • Words hidden for recitation test',
          icon: Icons.visibility_off_rounded,
          isWarning: false,
        ),
      );
    }
  }

  // ── Colors ─────────────────────────────────────────────────────────────────

  /// Returns the active color palette based on the current theme.
  ThemeColors get colors => _whiteColors;

  // ──────────────────────────────────────────────────────────────────────────
  // LIGHT THEME — Warm cloud, white cards, one gold accent.
  // A near-white foundation keeps the reader calm and glare-free while gold
  // stays reserved for actions, active states and the mushaf itself.
  // ──────────────────────────────────────────────────────────────────────────
  static const ThemeColors _whiteColors = ThemeColors(
    bg: Color(0xFFFFFFFF), // Pure white: page and chrome are one surface
    surface: Color(0xFFFFFFFF), // White card
    surfaceHigh: Color(0xFFF7F6F3), // Tonal fill (near-white, no cream cast)
    surfaceVariant: Color(0xFFE8E5DC), // Deeper tonal fill
    glassSurface: Color(0xF7FFFFFF), // Frosted white overlay
    border: Color(0xFFE4E0D6), // Quiet hairline
    cardBorder: Color(0xFFEDEAE2),
    primary: Color(0xFF82620F), // Deep gold (5.9:1 on white)
    onPrimary: Color(0xFFFFFFFF), // White ink
    secondary: Color(0xFFA6821D), // Burnished brass
    gold: Color(0xFFB08A1F), // Brass accent
    green: Color(0xFF2A6A45), // Semantic "correct" (calm forest, not neon)
    red: Color(0xFFAE3A2E), // Terracotta crimson
    muted: Color(0xFF7D7769), // Warm muted ink
    currentWord: Color(0xFF8F6C12), // Active word
    wordHighlight: Color(0xFF9C7818), // Active word highlight
    text: Color(0xFF1D1B16), // Near-black ink
    textSecondary: Color(0xFF5C574C), // Warm slate
    tashkeel: Color(0xFF8F897B), // Muted diacritics
    tajweed: const TajweedPalette(
      madd: Color(0xFFD14361),
      iqlab: Color(0xFFC97A12),
      waqf: Color(0xFF2C8A57),
      tanwin: Color(0xFF8B4FBF),
      harakah: Color(0xFF2F6FC4),
      dabt: Color(0xFFA6821D),
    ),
    ayahOutline: Color(0x38B08A1F), // Gold outline
    ambientGlow: Color(0x1FB08A1F), // Ambient gold glow
    success: Color(0xFF2C7046),
    warning: Color(0xFF8A5E0E),
    error: Color(0xFFAE3A2E),
    info: Color(0xFF2B64B4),
    cyan: Color(0xFF146A76),
    indigo: Color(0xFF3F3E9E),
    emerald: Color(0xFF2A6A45),
  );

  Future<void> load() async {
    try {
      final prefs = await _getPrefs();

      isBlurMode = prefs.getBool('blurMode') ?? false;
      blurModeNotifier.value = isBlurMode;
      isTajweedColoring = prefs.getBool('tajweedColoring') ?? false;
      tajweedColoringNotifier.value = isTajweedColoring;

      tajweedClickCount = prefs.getInt('tajweed_click_count') ?? 0;
      // Migrate old boolean value if present
      if (tajweedClickCount == 0 &&
          (prefs.getBool('has_clicked_tajweed_word') ?? false)) {
        tajweedClickCount = 10;
      }
      hasClickedTajweedNotifier.value = (tajweedClickCount >= 10);

      final seenBanners = prefs.getStringList('seen_banner_ids');
      if (seenBanners != null) {
        _seenBannerIds.addAll(seenBanners);
      }

      lastSurah = QuranMetadata.clampSurah(prefs.getInt('last_surah') ?? 1);
      lastAyah = (prefs.getInt('last_ayah') ?? 1).clamp(1, 286);
      final savedPage = prefs.getInt('last_mushaf_page');
      if (savedPage != null && QuranMetadata.isValidPage(savedPage)) {
        currentMushafPage.value = savedPage;
      }

      if (prefs.getBool('tajweed_has_custom_config') == true) {
        _tajweedConfig = TajweedConfig(
          checkMadd: prefs.getBool('tajweed_check_madd') ?? false,
          checkTashkeel: prefs.getBool('tajweed_check_tashkeel') ?? true,
          checkGhunnah: prefs.getBool('tajweed_check_ghunnah') ?? false,
          checkShaddah: prefs.getBool('tajweed_check_shaddah') ?? false,
          checkQalqalah: prefs.getBool('tajweed_check_qalqalah') ?? false,
          checkLetterSwap: prefs.getBool('tajweed_check_letter_swap') ?? false,
          checkPlainLetters:
              prefs.getBool('tajweed_check_plain_letters') ?? false,
        );
      } else {
        _tajweedConfig = defaultTajweedConfig;
      }
      tajweedConfigNotifier.value = _tajweedConfig;

      final savedMode = prefs.getString('app_mode');
      if (savedMode != null) {
        currentMode = AppMode.values.firstWhere(
          (m) => m.name == savedMode,
          orElse: () => AppMode.tajweed,
        );
      } else {
        currentMode = AppMode.tajweed;
      }

      languageNotifier.value = _lang;
      modeNotifier.value = currentMode;

      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AppState] Error loading settings: $e');
      }
    }
  }
}

/// Curated authentic Tajweed color palette for static vector marks.
class TajweedPalette {
  final Color madd;
  final Color iqlab;
  final Color waqf;
  final Color tanwin;
  final Color harakah;
  final Color dabt;

  const TajweedPalette({
    required this.madd,
    required this.iqlab,
    required this.waqf,
    required this.tanwin,
    required this.harakah,
    required this.dabt,
  });
}

/// 2026 Design Token Palette used across the application.
///
/// Light theme palette: warm ivory surfaces with brass/gold accents.
class ThemeColors {
  final Color bg;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceVariant;
  final Color glassSurface;
  final Color border;
  final Color cardBorder;
  final Color primary;
  final Color onPrimary;
  final Color secondary;
  final Color gold;
  final Color green;
  final Color red;
  final Color muted;
  final Color currentWord;
  final Color wordHighlight;
  final Color text;
  final Color textSecondary;
  final Color tashkeel;
  final TajweedPalette tajweed;
  final Color ayahOutline;
  final Color ambientGlow;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;
  final Color cyan;
  final Color indigo;
  final Color emerald;

  const ThemeColors({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceVariant,
    required this.glassSurface,
    required this.border,
    required this.cardBorder,
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.gold,
    required this.green,
    required this.red,
    required this.muted,
    required this.currentWord,
    required this.wordHighlight,
    required this.text,
    required this.textSecondary,
    required this.tashkeel,
    required this.tajweed,
    required this.ayahOutline,
    required this.ambientGlow,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.cyan,
    required this.indigo,
    required this.emerald,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Quran Highlight Palette & Styling
// ─────────────────────────────────────────────────────────────────────────────

/// Unified Quran Highlight Palette.
/// Centralizes all recitation highlight and cursor shades, borders, and opacities
/// for the Mushaf vector canvas.
class QuranHighlightPalette {
  final Color greenBand;
  final Color yellowBand;
  final Color redBand;
  final Color leadWordBand;
  final Color activeAyahBorder;
  final Color activeAyahBand;

  const QuranHighlightPalette({
    required this.greenBand,
    required this.yellowBand,
    required this.redBand,
    required this.leadWordBand,
    required this.activeAyahBorder,
    required this.activeAyahBand,
  });

  /// Derives consistent, serene highlight shades from the active app theme.
  factory QuranHighlightPalette.fromTheme({required ThemeColors colors}) {
    final sig = Object.hash(
      colors.green,
      colors.warning,
      colors.red,
      colors.cyan,
      colors.gold,
    );
    if (_memoSig == sig) return _memoPalette!;
    final palette = QuranHighlightPalette(
      greenBand: colors.green.withValues(alpha: 0.12),
      yellowBand: colors.warning.withValues(alpha: 0.18),
      redBand: colors.red.withValues(alpha: 0.12),
      leadWordBand: colors.gold.withValues(alpha: 0.24),
      activeAyahBorder: colors.gold.withValues(alpha: 0.40),
      activeAyahBand: colors.gold.withValues(alpha: 0.08),
    );
    _memoSig = sig;
    return _memoPalette = palette;
  }

  static int? _memoSig;
  static QuranHighlightPalette? _memoPalette;

  /// Resolves the band color for a numeric word highlight state:
  /// 1: Green, 2: Yellow, 3: Red, isLead: Active anticipatory cursor.
  Color bandForState(int state, {bool isLead = false}) {
    if (isLead) return leadWordBand;
    if (state == 1) return greenBand;
    if (state == 2) return yellowBand;
    if (state == 3) return redBand;
    return Colors.transparent;
  }

  /// Resolves the foreground ink color for an evaluated word highlight status
  /// (1: green, 2: warning/yellow, 3: red). Returns null for unevaluated words.
  static Color? inkForStatus(int? status, ThemeColors colors) => status == 1
      ? colors.green
      : (status == 2 ? colors.warning : (status == 3 ? colors.red : null));
}

// ─────────────────────────────────────────────────────────────────────────────
// Quran Domain Metadata & Arithmetic
// ─────────────────────────────────────────────────────────────────────────────

/// Canonical Quran Metadata & Navigation arithmetic.
abstract final class QuranMetadata {
  static const int minSurah = 1;
  static const int maxSurah = 114;
  static const int minPage = 1;
  static const int maxPage = 604;

  static bool isValidSurah(int surah) => surah >= minSurah && surah <= maxSurah;
  static bool isValidPage(int page) => page >= minPage && page <= maxPage;
  static int clampSurah(int surah) => surah.clamp(minSurah, maxSurah);
  static int clampPage(int page) => page.clamp(minPage, maxPage);

  static String formatPageKey(int page) =>
      '${page.toString().padLeft(3, '0')}.qvp';

  static const List<int> surahAyahCounts = [
    7,
    286,
    200,
    176,
    120,
    165,
    206,
    75,
    129,
    109,
    123,
    111,
    43,
    52,
    99,
    128,
    111,
    110,
    98,
    135,
    112,
    78,
    118,
    64,
    77,
    227,
    93,
    88,
    69,
    60,
    34,
    30,
    73,
    54,
    45,
    83,
    182,
    88,
    75,
    85,
    54,
    53,
    89,
    59,
    37,
    35,
    38,
    29,
    18,
    45,
    60,
    49,
    62,
    55,
    78,
    96,
    29,
    22,
    24,
    13,
    14,
    11,
    11,
    18,
    12,
    12,
    30,
    52,
    52,
    44,
    28,
    28,
    20,
    56,
    40,
    31,
    50,
    40,
    46,
    42,
    29,
    19,
    36,
    25,
    22,
    17,
    19,
    26,
    30,
    20,
    15,
    21,
    11,
    8,
    8,
    19,
    5,
    8,
    8,
    11,
    11,
    8,
    3,
    9,
    5,
    4,
    7,
    3,
    6,
    3,
    5,
    4,
    5,
    6,
  ];

  static int getAyahCount(int surah) {
    if (surah >= 1 && surah <= 114) return surahAyahCounts[surah - 1];
    return 0;
  }

  static bool isValidAyah(int surah, int ayah) {
    if (!isValidSurah(surah)) return false;
    return ayah >= 1 && ayah <= surahAyahCounts[surah - 1];
  }

  static bool isLastAyahInSurah(int surah, int ayah) {
    if (!isValidSurah(surah)) return false;
    return ayah == surahAyahCounts[surah - 1];
  }

  static (int surah, int ayah)? getNextAyah(int surah, int ayah) {
    if (!isValidSurah(surah)) return null;
    final max = surahAyahCounts[surah - 1];
    if (ayah < max) return (surah, ayah + 1);
    if (surah < 114) return (surah + 1, 1);
    return null;
  }

  static (int surah, int ayah)? getPreviousAyah(int surah, int ayah) {
    if (!isValidSurah(surah)) return null;
    if (ayah > 1) return (surah, ayah - 1);
    if (surah > 1) {
      final prevSurah = surah - 1;
      return (prevSurah, surahAyahCounts[prevSurah - 1]);
    }
    return null;
  }

  static const List<String> surahNamesAr = [
    'الفاتحة',
    'البقرة',
    'آل عمران',
    'النساء',
    'المائدة',
    'الأنعام',
    'الأعراف',
    'الأنفال',
    'التوبة',
    'يونس',
    'هود',
    'يوسف',
    'الرعد',
    'إبراهيم',
    'الحجر',
    'النحل',
    'الإسراء',
    'الكهف',
    'مريم',
    'طه',
    'الأنبياء',
    'الحج',
    'المؤمنون',
    'النور',
    'الفرقان',
    'الشعراء',
    'النمل',
    'القصص',
    'العنكبوت',
    'الروم',
    'لقمان',
    'السجدة',
    'الأحزاب',
    'سبأ',
    'فاطر',
    'يس',
    'الصافات',
    'ص',
    'الزمر',
    'غافر',
    'فصلت',
    'الشورى',
    'الزخرف',
    'الدخان',
    'الجاثية',
    'الأحقاف',
    'محمد',
    'الفتح',
    'الحجرات',
    'ق',
    'الذاريات',
    'الطور',
    'النجم',
    'القمر',
    'الرحمن',
    'الواقعة',
    'الحديد',
    'المجادلة',
    'الحشر',
    'الممتحنة',
    'الصف',
    'الجمعة',
    'المنافقون',
    'التغابن',
    'الطلاق',
    'التحريم',
    'الملك',
    'القلم',
    'الحاقة',
    'المعارج',
    'نوح',
    'الجن',
    'المزمل',
    'المدثر',
    'القيامة',
    'الإنسان',
    'المرسلات',
    'النبأ',
    'النازعات',
    'عبس',
    'التكوير',
    'الانفطار',
    'المطففين',
    'الانشقاق',
    'البروج',
    'الطارق',
    'الأعلى',
    'الغاشية',
    'الفجر',
    'البلد',
    'الشمس',
    'الليل',
    'الضحى',
    'الشرح',
    'التين',
    'العلق',
    'القدر',
    'البينة',
    'الزلزلة',
    'العاديات',
    'القارعة',
    'التكاثر',
    'العصر',
    'الهمزة',
    'الفيل',
    'قريش',
    'الماعون',
    'الكوثر',
    'الكافرون',
    'النصر',
    'المسد',
    'الإخلاص',
    'الفلق',
    'الناس',
  ];

  static const List<String> surahNamesEn = [
    'Al-Fatihah',
    'Al-Baqarah',
    'Ali \'Imran',
    'An-Nisa',
    'Al-Ma\'idah',
    'Al-An\'am',
    'Al-A\'raf',
    'Al-Anfal',
    'At-Tawbah',
    'Yunus',
    'Hud',
    'Yusuf',
    'Ar-Ra\'d',
    'Ibrahim',
    'Al-Hijr',
    'An-Nahl',
    'Al-Isra',
    'Al-Kahf',
    'Maryam',
    'Ta-Ha',
    'Al-Anbiya',
    'Al-Hajj',
    'Al-Mu\'minun',
    'An-Nur',
    'Al-Furqan',
    'Ash-Shu\'ara',
    'An-Naml',
    'Al-Qasas',
    'Al-\'Ankabut',
    'Ar-Rum',
    'Luqman',
    'As-Sajdah',
    'Al-Ahzab',
    'Saba',
    'Fatir',
    'Ya-Sin',
    'As-Saffat',
    'Sad',
    'Az-Zumar',
    'Ghafir',
    'Fussilat',
    'Ash-Shura',
    'Az-Zukhruf',
    'Ad-Dukhan',
    'Al-Jathiyah',
    'Al-Ahqaf',
    'Muhammad',
    'Al-Fath',
    'Al-Hujurat',
    'Qaf',
    'Adh-Dhariyat',
    'At-Tur',
    'An-Najm',
    'Al-Qamar',
    'Ar-Rahman',
    'Al-Waqi\'ah',
    'Al-Hadid',
    'Al-Mujadila',
    'Al-Hashr',
    'Al-Mumtahanah',
    'As-Saff',
    'Al-Jumu\'ah',
    'Al-Munafiqun',
    'At-Taghabun',
    'At-Talaq',
    'At-Tahrim',
    'Al-Mulk',
    'Al-Qalam',
    'Al-Haqqah',
    'Al-Ma\'arij',
    'Nuh',
    'Al-Jinn',
    'Al-Muzzammil',
    'Al-Muddaththir',
    'Al-Qiyamah',
    'Al-Insan',
    'Al-Mursalat',
    'An-Naba',
    'An-Nazi\'at',
    '\'Abasa',
    'At-Takwir',
    'Al-Infitar',
    'Al-Mutaffifin',
    'Al-Inshiqaq',
    'Al-Buruj',
    'At-Tariq',
    'Al-A\'la',
    'Al-Ghashiyah',
    'Al-Fajr',
    'Al-Balad',
    'Ash-Shams',
    'Al-Layl',
    'Ad-Duha',
    'Ash-Sharh',
    'At-Tin',
    'Al-\'Alaq',
    'Al-Qadr',
    'Al-Bayyinah',
    'Az-Zalzalah',
    'Al-\'Adiyat',
    'Al-Qari\'ah',
    'At-Takathur',
    'Al-\'Asr',
    'Al-Humazah',
    'Al-Fil',
    'Quraysh',
    'Al-Ma\'un',
    'Al-Kawthar',
    'Al-Kafirun',
    'An-Nasr',
    'Al-Masad',
    'Al-Ikhlas',
    'Al-Falaq',
    'An-Nas',
  ];

  static String getSurahNameArabic(int surah) =>
      (surah >= 1 && surah <= 114) ? surahNamesAr[surah - 1] : '';

  static String getSurahNameEnglish(int surah) =>
      (surah >= 1 && surah <= 114) ? surahNamesEn[surah - 1] : '';
}

/// Dedicated high-performance typography formatter for Eastern Arabic numbers and Quran text.
abstract final class QuranTypography {
  static const String uiFontFamily = 'cairo';
  static const List<String> _easternDigits = [
    '٠',
    '١',
    '٢',
    '٣',
    '٤',
    '٥',
    '٦',
    '٧',
    '٨',
    '٩',
  ];

  static final List<String> _arabicDigitsCache = List<String>.generate(
    650,
    (i) => i
        .toString()
        .split('')
        .map((e) => _easternDigits[int.parse(e)])
        .join(''),
  );

  static String toArabicDigits(Object value) {
    if (value is int && value >= 0 && value < _arabicDigitsCache.length) {
      return _arabicDigitsCache[value];
    }
    final s = value.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final code = s.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        buffer.write(_easternDigits[code - 48]);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  static String toWesternDigits(String input) {
    String result = input;
    for (int i = 0; i < 10; i++) {
      result = result.replaceAll(_easternDigits[i], '$i');
    }
    return result;
  }

  static String formatDigits(String input, {required bool isArabic}) {
    if (input.isEmpty) return input;
    final normalized = toWesternDigits(input);
    return isArabic ? toArabicDigits(normalized) : normalized;
  }
}
