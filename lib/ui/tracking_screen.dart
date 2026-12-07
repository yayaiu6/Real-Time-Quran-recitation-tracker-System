import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/highlighting_controller.dart';
import '../core/platform_utils.dart';
import 'widgets/dialogs/dialog_service.dart';
import '../core/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/mic_bar.dart';
import 'widgets/reader_banner.dart';
import '../mushaf/mushaf_view.dart';

/// Main interactive screen for real-time recitation tracking and reading.
/// Renders the high-performance vector Mushaf.
class TrackingScreen extends StatefulWidget {
  final HighlightingController controller;
  final bool isRecording;
  final bool isVoiceSearching;
  final String voiceSearchText;
  final ValueListenable<String>? voiceSearchTextNotifier;
  final VoidCallback onToggleRecord;
  final VoidCallback onVoiceSearchToggle;
  final bool isLoadingEngine;
  final ValueListenable<bool>? isVoiceSearchLoading;
  final ValueListenable<VoiceSearchResult?>? voiceSearchResultNotifier;
  final void Function(int surah, int ayah)? onSelectVoiceCandidate;
  final ValueChanged<bool>? onVoiceSearchHoldChanged;

  const TrackingScreen({
    super.key,
    required this.controller,
    required this.isRecording,
    required this.isVoiceSearching,
    this.voiceSearchText = '',
    this.voiceSearchTextNotifier,
    this.voiceSearchResultNotifier,
    this.onSelectVoiceCandidate,
    this.onVoiceSearchHoldChanged,
    required this.onToggleRecord,
    required this.onVoiceSearchToggle,
    this.isLoadingEngine = false,
    this.isVoiceSearchLoading,
  });

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final ValueNotifier<String> _voiceSearchNotifier = ValueNotifier('');
  late final ValueNotifier<int> _surahNotifier;

  AppBannerInfo? _lastBanner;
  int? _lastAyah;
  int? _lastSurah;
  late final Listenable _screenThemeLanguageListenable;
  late final Listenable _bottomBarListenable;

  @override
  void initState() {
    super.initState();
    final app = AppState.instance;
    _surahNotifier = ValueNotifier<int>(_effectiveSurah);
    _screenThemeLanguageListenable = app.languageNotifier;
    _bottomBarListenable = Listenable.merge([
      app.languageNotifier,
      app.blurModeNotifier,
      app.modeNotifier,
      _surahNotifier,
    ]);
    if (!PlatformCapabilities.isWeb) {
      WidgetsBinding.instance.addObserver(this);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    widget.controller.addListener(_onControllerUpdate);
    widget.controller.activeAyah.addListener(_onActiveAyahChanged);
    AppState.instance.currentMushafPage.addListener(_onMushafPageChanged);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (PlatformCapabilities.isWeb) return;

    final bool isDesktop = PlatformCapabilities.isDesktop;

    if (state == AppLifecycleState.detached) {
      AppState.instance.saveMushafPage(
        AppState.instance.currentMushafPage.value,
      );
      if (widget.isRecording) widget.onToggleRecord();
      if (widget.isVoiceSearching) widget.onVoiceSearchToggle();
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      AppState.instance.saveMushafPage(
        AppState.instance.currentMushafPage.value,
      );
    }

    if (!isDesktop) {
      if (state == AppLifecycleState.resumed) {
        // Re-assert immersive sticky fullscreen mode whenever app regains focus or is resumed
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.inactive ||
          state == AppLifecycleState.hidden) {
        // Microphone recording and voice search are suspended.
        if (widget.isRecording) {
          widget.onToggleRecord();
        }
        if (widget.isVoiceSearching) {
          widget.onVoiceSearchToggle();
        }
      }
    }
  }

  @override
  void dispose() {
    if (!PlatformCapabilities.isWeb) {
      WidgetsBinding.instance.removeObserver(this);
    }
    widget.controller.removeListener(_onControllerUpdate);
    widget.controller.activeAyah.removeListener(_onActiveAyahChanged);
    AppState.instance.currentMushafPage.removeListener(_onMushafPageChanged);
    _voiceSearchNotifier.dispose();
    _surahNotifier.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TrackingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _surahNotifier.value = widget.controller.targetSurah;
    }
    if (widget.isRecording && !oldWidget.isRecording) {
      AppState.instance.dismissBanner();
      _lastAyah = widget.controller.activeAyah.value;
    }

    if (widget.isVoiceSearching && !oldWidget.isVoiceSearching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          DialogService.showVoiceSearch(
            context,
            onStop: widget.onVoiceSearchToggle,
            isLoading: widget.isVoiceSearchLoading,
            asrTextNotifier:
                widget.voiceSearchTextNotifier ?? _voiceSearchNotifier,
            searchResultNotifier: widget.voiceSearchResultNotifier,
            onSelectCandidate: widget.onSelectVoiceCandidate,
            onHoldChanged: widget.onVoiceSearchHoldChanged,
          );
        }
      });
    } else if (!widget.isVoiceSearching && oldWidget.isVoiceSearching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      });
    }
  }

  void _onControllerUpdate() {
    final newSurah = widget.controller.targetSurah;
    if (newSurah == _lastSurah) return;
    // Plain field writes only: build() reads neither field (the surah shown
    // in the bar comes from _surahNotifier), so the old setState here
    // rebuilt the entire screen — mushaf included — for nothing.
    _lastSurah = newSurah;
    _lastAyah = null;
    _surahNotifier.value = newSurah;
  }

  void _onActiveAyahChanged() {
    final active = widget.controller.activeAyah.value;
    if (active != null && active != _lastAyah) {
      _lastAyah = active;
      AppState.instance.saveLastPosition(widget.controller.targetSurah, active);
    }
  }

  void _onMushafPageChanged() {
    final newSurah = _effectiveSurah;
    if (_surahNotifier.value != newSurah) {
      _surahNotifier.value = newSurah;
    }
  }

  int get _effectiveSurah {
    final page = AppState.instance.currentMushafPage.value;
    final activeAyah = widget.controller.activeAyah.value;
    final activeSurah = widget.controller.targetSurah;
    if (activeAyah != null &&
        MushafProvider.instance.isAyahOnPage(
          pageNumber: page,
          surah: activeSurah,
          ayah: activeAyah,
        )) {
      return activeSurah;
    }
    final dominant = MushafProvider.instance.getDominantSurahOnPage(page);
    if (dominant != null) return dominant;
    return widget.controller.targetSurah;
  }

  void _showSurahPicker() {
    DialogService.showSurahPicker(
      context,
      current: _effectiveSurah,
      isRecording: widget.isRecording,
      onToggleRecord: widget.onToggleRecord,
      onPick: (n, {ayah}) async {
        if (widget.isRecording) {
          widget.onToggleRecord();
        }
        if (Navigator.of(context).canPop()) {
          Navigator.pop(context);
        }
        if (!mounted) return;

        widget.controller.selectCoordinate(n, ayah);
        MushafProvider.instance.syncPositionAndPage(n, ayah);

        // Direct assignment: build() does not read _lastAyah, it only guards
        // duplicate position saves in _onActiveAyahChanged.
        _lastAyah = ayah;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final app = AppState.instance;

    return ListenableBuilder(
      listenable: _screenThemeLanguageListenable,
      // The mushaf subtree rides in the child slot: language/theme
      // notifications reuse this exact widget instance and therefore never
      // rebuild the page — only the chrome around it.
      child: _buildVerseContent(),
      builder: (context, child) {
        final c = app.colors;

        return Directionality(
          textDirection: app.isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: c.bg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                // Calm reading ground behind the mushaf page.
                const Positioned.fill(child: AppBackdrop()),

                // Cached child from ListenableBuilder above (see there).
                child!,

                // Bottom action bar: record key, navigation and quiet tools.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedBuilder(
                    animation: _bottomBarListenable,
                    builder: (context, _) {
                      final effectiveSurah = _effectiveSurah;
                      final surahName = _getSurahName(
                        effectiveSurah,
                        app.isArabic,
                      );

                      return BottomActionBar(
                        key: const ValueKey('unified_dock_bar'),
                        isRecording: widget.isRecording,
                        isLoadingEngine: widget.isLoadingEngine,
                        c: c,
                        isVoiceSearching: widget.isVoiceSearching,
                        onVoiceSearchToggle: widget.onVoiceSearchToggle,
                        onMic: () {
                          app.dismissBanner();
                          if (widget.isVoiceSearching) {
                            widget.onVoiceSearchToggle();
                          } else {
                            widget.onToggleRecord();
                          }
                        },
                        isBlur: app.isBlurMode,
                        onToggleBlur: () {
                          app.toggleBlurMode();
                          if (app.isBlurMode) {
                            app.showBlurBanner(true);
                          } else {
                            app.dismissBanner();
                          }
                        },
                        isTajweed: app.currentMode == AppMode.tajweed,
                        onToggleTajweed: () {
                          DialogService.showTajweedSettings(context);
                        },
                        surahName: surahName,
                        onSurahTap: _showSurahPicker,
                      );
                    },
                  ),
                ),

                // Floating notice banner. Scoped listener: only the banner
                // rebuilds when a notice appears or expires.
                ValueListenableBuilder<AppBannerInfo?>(
                  valueListenable: app.bannerNotifier,
                  builder: (context, activeBanner, _) {
                    if (activeBanner != null) _lastBanner = activeBanner;
                    return ReaderBanner(
                      activeBanner: activeBanner,
                      lastBanner: _lastBanner,
                      bottomSafeInset: bottom,
                      onDismiss: app.dismissBanner,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _getSurahName(int surahNum, bool isArabic) {
    if (isArabic) {
      return QuranMetadata.getSurahNameArabic(surahNum);
    }
    return QuranMetadata.getSurahNameEnglish(surahNum);
  }

  Widget _buildVerseContent() {
    return MushafView(
      key: const ValueKey('mushaf_view_main'),
      controller: widget.controller,
      isRecording: widget.isRecording,
      showBottomPageNumber: true,
    );
  }
}
