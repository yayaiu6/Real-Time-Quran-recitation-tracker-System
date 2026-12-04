import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/highlighting_controller.dart';
import '../core/platform_utils.dart';
import 'widgets/dialogs/dialog_service.dart';
import '../core/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/mic_bar.dart';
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
      if (widget.isRecording) widget.onToggleRecord();
      if (widget.isVoiceSearching) widget.onVoiceSearchToggle();
      return;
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
      final int targetAyah = widget.controller.activeAyah.value ?? 1;
      _lastAyah = targetAyah;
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
    if (widget.controller.targetSurah != _lastSurah) {
      final newSurah = widget.controller.targetSurah;
      _surahNotifier.value = newSurah;
      void applyUpdate() {
        if (!mounted) return;
        setState(() {
          _lastSurah = newSurah;
          _lastAyah = null;
        });
      }

      if (SchedulerBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) => applyUpdate());
      } else {
        applyUpdate();
      }
    }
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

        final targetAyah = ayah ?? 1;
        widget.controller.setCoordinate(
          n,
          targetAyah,
          preserveOtherSurahStates: true,
          clearTargetSurah: false,
        );
        MushafProvider.instance.syncPositionAndPage(n, targetAyah);

        setState(() {
          _lastAyah = null;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final app = AppState.instance;

    return ListenableBuilder(
      listenable: _screenThemeLanguageListenable,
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

                _buildVerseContent(),

                // Bottom action bar: record key, surah selector and quiet tools.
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

                // Modern Floating Slide-Up Banner (Scoped listener prevents full screen rebuilds)
                ValueListenableBuilder<AppBannerInfo?>(
                  valueListenable: app.bannerNotifier,
                  builder: (context, activeBanner, _) =>
                      _buildModernBottomBanner(c, app, bottom, activeBanner),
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

  // ──────────────────────────────────────────────────────────────────────────
  // Modern Floating Slide-Up Banner (Slides UP from bottom toolbar for all notices)
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildModernBottomBanner(
    ThemeColors c,
    AppState app,
    double bottom,
    AppBannerInfo? activeBanner,
  ) {
    final bool isAr = app.isArabic;
    final bool isVisible = activeBanner != null;

    if (activeBanner != null) {
      _lastBanner = activeBanner;
    }
    final banner = activeBanner ?? _lastBanner;
    if (banner == null) {
      return const SizedBox.shrink();
    }

    final Color accentColor;
    if (banner.customColor != null) {
      accentColor = banner.customColor!(c);
    } else if (banner.isWarning) {
      accentColor = c.warning;
    } else {
      accentColor = c.primary;
    }

    final String message = isAr ? banner.messageAr : banner.messageEn;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      bottom: isVisible ? (bottom + 78) : (bottom + 16),
      left: 16,
      right: 16,
      child: IgnorePointer(
        ignoring: !isVisible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 240),
          opacity: isVisible ? 1.0 : 0.0,
          child: RepaintBoundary(
            child: Center(
              child: GestureDetector(
                onTap: () {
                  app.dismissBanner();
                },
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 470),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(AppDesign.rLg),
                    boxShadow: AppDesign.lift(blur: 24, y: 8, alpha: 0.14),
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      12,
                      10,
                      10,
                      10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: accentColor.withValues(alpha: 0.10),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            banner.icon,
                            color: accentColor,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            message,
                            style: TextStyle(
                              color: c.text,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                              fontSize: 13,
                            ),
                            textAlign: isAr ? TextAlign.right : TextAlign.left,
                            textDirection: isAr
                                ? TextDirection.rtl
                                : TextDirection.ltr,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: c.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
