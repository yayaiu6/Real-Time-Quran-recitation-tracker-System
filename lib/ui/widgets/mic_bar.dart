/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  READER BOTTOM BAR
///
///  No shared surface: the reader page runs edge to edge, top to bottom, and
///  only the controls float above it.
///
///   ( clock )        [ RECORD 56 ]  [ centre zone ............ ]
///
///  The record key never moves. While idle the centre zone shows navigation
///  (surah selector + voice search). While recording the cluster *collapses* to
///  the smallest width that fits the record key, hide verses and tajweed, and
///  the live session clock sits outside it on the left, right-aligned against
///  its edge. The elapsed clock is the only session metric shown.
///
///  Engineering contract:
///  • Height + bottom margin == [ReaderChrome.dockInset] (66dp), which is the
///    space `MushafView` reserves above the safe-area inset. Never drift.
///  • Every interactive target is at least [AppSize.touchTarget] (48dp).
///  • No animation runs while a modal covers the reader ([AppModalRouteObserver]).
///  • Waveform/sonar paint straight from the controller (`repaint:`) so
///    running animation costs zero widget rebuilds.
///  • Reduced motion stops every repeating animation.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/platform_utils.dart' show AppModalRouteObserver;
import '../theme/app_theme.dart';
import 'common/app_controls.dart' show AppFocusRing, AppHaptics, AppPressable;

enum MicBarMode { recording, normal }

class BottomActionBar extends StatefulWidget {
  final bool isRecording;
  final bool isLoadingEngine;
  final ThemeColors c;
  final VoidCallback onMic;
  final bool isBlur;
  final VoidCallback onToggleBlur;
  final bool isTajweed;
  final VoidCallback onToggleTajweed;
  final bool isVoiceSearching;
  final VoidCallback onVoiceSearchToggle;
  final String surahName;
  final VoidCallback onSurahTap;

  const BottomActionBar({
    super.key,
    required this.isRecording,
    this.isLoadingEngine = false,
    required this.c,
    required this.onMic,
    required this.isBlur,
    required this.onToggleBlur,
    required this.isTajweed,
    required this.onToggleTajweed,
    required this.isVoiceSearching,
    required this.onVoiceSearchToggle,
    required this.surahName,
    required this.onSurahTap,
  });

  MicBarMode get mode => isRecording ? MicBarMode.recording : MicBarMode.normal;

  @override
  State<BottomActionBar> createState() => _BottomActionBarState();
}

class _BottomActionBarState extends State<BottomActionBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  bool _isCurrentRoute = true;
  bool _reduceMotion = false;
  Animation<double>? _secondaryAnimation;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    AppModalRouteObserver.instance.activeModalsNotifier.addListener(
      _onModalStateChanged,
    );
    if (widget.isRecording) _syncAnimationState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    _isCurrentRoute = route?.isCurrent ?? true;

    final newSecondary = route?.secondaryAnimation;
    if (newSecondary != _secondaryAnimation) {
      _secondaryAnimation?.removeStatusListener(_onSecondaryStatus);
      _secondaryAnimation = newSecondary;
      _secondaryAnimation?.addStatusListener(_onSecondaryStatus);
    }
    _reduceMotion = AppMotion.reduceMotion(context);
    _syncAnimationState();
  }

  @override
  void didUpdateWidget(covariant BottomActionBar old) {
    super.didUpdateWidget(old);
    if (widget.isRecording != old.isRecording) _syncAnimationState();
  }

  bool get _isCovered =>
      !_isCurrentRoute ||
      AppModalRouteObserver.instance.isModalOpen ||
      (_secondaryAnimation != null && !_secondaryAnimation!.isDismissed);

  void _onModalStateChanged() {
    if (!mounted) return;
    _syncAnimationState();
  }

  void _onSecondaryStatus(AnimationStatus status) {
    if (!mounted) return;
    _syncAnimationState();
  }

  void _syncAnimationState() {
    final bool shouldRun = widget.isRecording && !_isCovered && !_reduceMotion;
    if (shouldRun) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else if (_pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    AppModalRouteObserver.instance.activeModalsNotifier.removeListener(
      _onModalStateChanged,
    );
    _secondaryAnimation?.removeStatusListener(_onSecondaryStatus);
    _secondaryAnimation = null;
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final ThemeColors c = widget.c;
    final bool isAr = app.isArabic;
    final bool isNarrow = MediaQuery.sizeOf(context).width < 360;
    final bool isRecording = widget.isRecording;

    final Duration swapDuration = AppMotion.resolve(context, AppMotion.base);

    // Smallest dock that still fits the record key + hide verses + tajweed.
    final double collapsedWidth =
        (ReaderChrome.dockPadding * 2) +
        ReaderChrome.recordSize +
        AppSpace.xs +
        (ReaderChrome.actionSize * 2) +
        AppSpace.xxs;

    return SafeArea(
      top: false,
      child: Padding(
        // 56 (dock) + 10 (margin) == ReaderChrome.dockInset == the space the
        // Mushaf reserves. Do not change one without the other.
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpace.sm,
          0,
          AppSpace.sm,
          ReaderChrome.dockBottomMargin,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: ReaderChrome.dockMaxWidth,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final double fullWidth = constraints.maxWidth;
                final double barWidth = isRecording
                    ? math.min(collapsedWidth, fullWidth)
                    : fullWidth;

                return Directionality(
                  // Fixed LTR so the live clock always sits to the *left* of
                  // the dock, outside it, and right-aligned against its edge.
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      Expanded(
                        child: isRecording
                            ? Align(
                                alignment: Alignment.centerRight,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: AppSpace.sm,
                                  ),
                                  child: _SessionClock(
                                    colors: c,
                                    isArabic: isAr,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      RepaintBoundary(
                        child: AnimatedContainer(
                          duration: swapDuration,
                          curve: AppMotion.emphasized,
                          width: barWidth,
                          height: ReaderChrome.dockHeight,
                          // No dock surface: the page runs edge to edge and only
                          // the controls themselves float above it.
                          child: Directionality(
                            // Record is always the right-most key, in both
                            // languages.
                            textDirection: TextDirection.rtl,
                            child: Row(
                              children: [
                                _RecordButton(
                                  isRecording: isRecording,
                                  isLoading: widget.isLoadingEngine,
                                  isArabic: isAr,
                                  colors: c,
                                  pulse: _pulse,
                                  onTap: widget.onMic,
                                ),
                                const SizedBox(width: AppSpace.xs),
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: swapDuration,
                                    switchInCurve: AppMotion.emphasized,
                                    switchOutCurve: AppMotion.exit,
                                    transitionBuilder: (child, animation) {
                                      final curved = CurvedAnimation(
                                        parent: animation,
                                        curve: AppMotion.emphasized,
                                        reverseCurve: AppMotion.exit,
                                      );
                                      return FadeTransition(
                                        opacity: curved,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0.05, 0),
                                            end: Offset.zero,
                                          ).animate(curved),
                                          child: child,
                                        ),
                                      );
                                    },
                                    child: isRecording
                                        ? _buildLiveZone(isAr, c)
                                        : _buildNavigateZone(isAr, isNarrow, c),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ── Idle: navigate ──────────────────────────────────────────────────────
  Widget _buildNavigateZone(bool isAr, bool isNarrow, ThemeColors c) {
    return Directionality(
      // The dock itself is forced RTL so the record key is always right-most.
      // The zone inside follows the app language, so English text and icons are
      // not mirrored.
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      key: const ValueKey('mode_normal'),
      child: Row(
        children: [
          Expanded(
            child: _SurahSelector(
              label: widget.surahName,
              isArabic: isAr,
              isNarrow: isNarrow,
              colors: c,
              onTap: widget.onSurahTap,
            ),
          ),
          const SizedBox(width: AppSpace.xxs),
          _BarAction(
            icon: Icons.graphic_eq_rounded,
            tooltip: isAr ? 'بحث صوتي في القرآن' : 'Voice search',
            isActive: widget.isVoiceSearching,
            colors: c,
            onTap: widget.onVoiceSearchToggle,
          ),
        ],
      ),
    );
  }

  // ── Recording: live session ─────────────────────────────────────────────
  Widget _buildLiveZone(bool isAr, ThemeColors c) {
    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      key: const ValueKey('mode_recording'),
      child: Row(
        children: [
          _BarAction(
            icon: widget.isBlur
                ? Icons.visibility_off_rounded
                : Icons.visibility_rounded,
            tooltip: isAr ? 'إخفاء الآيات' : 'Hide verses',
            isActive: widget.isBlur,
            colors: c,
            onTap: widget.onToggleBlur,
          ),
          const SizedBox(width: AppSpace.xxs),
          _BarAction(
            icon: widget.isTajweed
                ? Icons.record_voice_over_rounded
                : Icons.record_voice_over_outlined,
            tooltip: isAr ? 'أحكام التجويد' : 'Tajweed rules',
            hint: isAr ? 'يفتح إعدادات التجويد' : 'Opens tajweed settings',
            isActive: widget.isTajweed,
            colors: c,
            onTap: widget.onToggleTajweed,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Record key — the anchor of the bar. Never changes size or position.
// ─────────────────────────────────────────────────────────────────────────────
class _RecordButton extends StatelessWidget {
  final bool isRecording;
  final bool isLoading;
  final bool isArabic;
  final ThemeColors colors;
  final Animation<double> pulse;
  final VoidCallback onTap;

  const _RecordButton({
    required this.isRecording,
    required this.isLoading,
    required this.isArabic,
    required this.colors,
    required this.pulse,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Duration swap = AppMotion.resolve(context, AppMotion.base);
    final String label = isRecording
        ? (isArabic ? 'إيقاف التسجيل' : 'Stop recording')
        : (isArabic ? 'بدء التسجيل' : 'Start recording');

    final Widget content;
    if (isLoading) {
      content = _DownloadRing(
        key: const ValueKey('record_loading'),
        colors: colors,
      );
    } else if (isRecording) {
      content = SizedBox(
        key: const ValueKey('record_waveform'),
        width: 30,
        height: 20,
        child: CustomPaint(painter: _WaveformPainter(pulse)),
      );
    } else {
      content = const Icon(
        Icons.mic_rounded,
        key: ValueKey('record_idle'),
        color: Colors.white,
        size: AppSize.iconLg,
      );
    }

    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 420),
      child: AppPressable(
        semanticLabel: label,
        toggled: isRecording,
        pressedScale: 0.93,
        onTap: () {
          AppHaptics.confirm();
          onTap();
        },
        child: AnimatedContainer(
          duration: swap,
          curve: AppMotion.ease,
          width: ReaderChrome.recordSize,
          height: ReaderChrome.recordSize,
          decoration: BoxDecoration(
            color: isRecording ? colors.error : colors.primary,
            // Concentric with the dock: 20 (xl) - 6 (padding) = 14.
            borderRadius: BorderRadius.circular(ReaderChrome.dockControlRadius),
            boxShadow: [
              BoxShadow(
                color: (isRecording ? colors.error : colors.primary).withValues(
                  alpha: isRecording ? 0.30 : 0.20,
                ),
                blurRadius: isRecording ? 18 : 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (isRecording)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SonarPainter(pulse, Colors.white),
                  ),
                ),
              // Mic → waveform → progress ring crossfade so the key never
              // flickers between states mid-tap.
              AnimatedSwitcher(
                duration: AppMotion.resolve(context, AppMotion.slow),
                switchInCurve: AppMotion.emphasized,
                switchOutCurve: AppMotion.exit,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.82, end: 1.0).animate(
                      CurvedAnimation(
                        parent: animation,
                        curve: AppMotion.spring,
                      ),
                    ),
                    child: child,
                  ),
                ),
                child: content,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Model download / engine warm-up progress, kept inside the record key.
/// Scoped to [AppState.modelDownloadNotifier] so progress never rebuilds the bar.
class _DownloadRing extends StatelessWidget {
  final ThemeColors colors;

  const _DownloadRing({super.key, required this.colors});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ModelDownloadProgress>(
      valueListenable: AppState.instance.modelDownloadNotifier,
      builder: (context, dl, _) {
        final bool hasProgress = dl.isDownloading && dl.loadedBytes > 0;
        final double? value = hasProgress ? dl.progress : null;

        return Padding(
          padding: const EdgeInsets.all(3),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CircularProgressIndicator(
                  value: value,
                  strokeWidth: 2.6,
                  strokeCap: StrokeCap.round,
                  color: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.22),
                ),
              ),
              if (value != null)
                Text(
                  '${dl.percent}',
                  style: AppType.micro.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Secondary tonal action with a 48dp target.
///
/// Keyboard focus shows an inset ring: Flutter's default focus overlay is a
/// faint tint, not a visible indicator.
class _BarAction extends StatefulWidget {
  final IconData icon;
  final String tooltip;

  /// Set when the action opens a panel instead of toggling a value. It then
  /// stops reporting itself as a toggle to assistive technology.
  final String? hint;
  final bool isActive;
  final ThemeColors colors;
  final VoidCallback onTap;

  const _BarAction({
    required this.icon,
    required this.tooltip,
    this.hint,
    required this.isActive,
    required this.colors,
    required this.onTap,
  });

  @override
  State<_BarAction> createState() => _BarActionState();
}

class _BarActionState extends State<_BarAction> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = widget.colors.primary;

    return Tooltip(
      message: widget.tooltip,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 420),
      child: Semantics(
        button: true,
        // Opening a settings panel is not a toggle, even when the icon shows
        // the state it represents.
        toggled: widget.hint == null ? widget.isActive : null,
        label: widget.tooltip,
        hint: widget.hint,
        child: AppFocusRing(
          focusNode: _focus,
          radius: AppRadius.sm,
          child: Material(
            // Each tool is its own floating tile: a soft tonal fill, a hairline
            // edge for definition, and a whisper of lift. Soft-square, matching
            // the original dock controls rather than a circle.
            color: widget.isActive
                ? accent.withValues(alpha: 0.16)
                : widget.colors.surfaceHigh.withValues(alpha: 0.82),
            elevation: 2,
            shadowColor: Colors.black.withValues(alpha: 0.16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              side: BorderSide(
                color: widget.isActive
                    ? accent.withValues(alpha: 0.34)
                    : widget.colors.textSecondary.withValues(alpha: 0.10),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              focusNode: _focus,
              customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              onTap: () {
                AppHaptics.select();
                widget.onTap();
              },
              child: SizedBox.square(
                dimension: AppSize.touchTarget,
                child: Icon(
                  widget.icon,
                  size: AppSize.icon,
                  color: widget.isActive ? accent : widget.colors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Surah jump target. Fills the available width so the bar never shifts.
class _SurahSelector extends StatefulWidget {
  final String label;
  final bool isArabic;
  final bool isNarrow;
  final ThemeColors colors;
  final VoidCallback onTap;

  const _SurahSelector({
    required this.label,
    required this.isArabic,
    required this.isNarrow,
    required this.colors,
    required this.onTap,
  });

  @override
  State<_SurahSelector> createState() => _SurahSelectorState();
}

class _SurahSelectorState extends State<_SurahSelector> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isArabic = widget.isArabic;
    final bool isNarrow = widget.isNarrow;
    final ThemeColors colors = widget.colors;
    final String semantic = isArabic ? 'اختر السورة' : 'Choose surah';

    return Tooltip(
      message: semantic,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 420),
      child: Semantics(
        button: true,
        label: widget.label,
        hint: semantic,
        child: AppFocusRing(
          focusNode: _focus,
          radius: AppRadius.pill,
          child: Material(
            // A floating navigation field: compact height and the soft-square
            // shape from the original dock, not a full pill.
            color: colors.surfaceHigh.withValues(alpha: 0.82),
            elevation: 2,
            shadowColor: Colors.black.withValues(alpha: 0.16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              side: BorderSide(
                color: colors.textSecondary.withValues(alpha: 0.10),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              focusNode: _focus,
              onTap: () {
                AppHaptics.select();
                widget.onTap();
              },
              child: SizedBox(
                height: AppSize.touchTarget,
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: isNarrow ? AppSpace.sm : AppSpace.md,
                  ),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: _MushafMark(
                          size: AppSize.iconRow,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpace.xs),
                      Expanded(
                        // Crossfades when the surah advances or the reader
                        // jumps, instead of the text snapping mid-session.
                        child: AnimatedSwitcher(
                          duration: AppMotion.resolve(context, AppMotion.fast),
                          switchInCurve: AppMotion.emphasized,
                          switchOutCurve: AppMotion.exit,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: AlignmentDirectional.centerStart,
                            fit: StackFit.passthrough,
                            children: [
                              ...previous,
                              if (current != null) current,
                            ],
                          ),
                          transitionBuilder: (child, animation) {
                            final curved = CurvedAnimation(
                              parent: animation,
                              curve: AppMotion.emphasized,
                              reverseCurve: AppMotion.exit,
                            );
                            return FadeTransition(
                              opacity: curved,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.30),
                                  end: Offset.zero,
                                ).animate(curved),
                                child: child,
                              ),
                            );
                          },
                          child: Text(
                            widget.label,
                            key: ValueKey<String>(widget.label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.start,
                            style: AppType.dockTitle.copyWith(
                              color: colors.text,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpace.xxs),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: colors.textSecondary,
                        size: AppSize.icon,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Elapsed time of the current recitation session.
///
/// Mounted only while recording, outside the collapsed dock, so it starts at
/// zero exactly when recording starts and disappears when the session ends. A
/// [Stopwatch] keeps wall-clock accuracy even when a frame is dropped.
class _SessionClock extends StatefulWidget {
  final ThemeColors colors;
  final bool isArabic;

  const _SessionClock({required this.colors, required this.isArabic});

  @override
  State<_SessionClock> createState() => _SessionClockState();
}

class _SessionClockState extends State<_SessionClock> {
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _stopwatch.start();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final Duration next = _stopwatch.elapsed;
      if (next.inSeconds != _elapsed.inSeconds) {
        setState(() => _elapsed = next);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _stopwatch.stop();
    super.dispose();
  }

  String _format(Duration d) {
    final int hours = d.inHours;
    final String minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
    final String seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // Not a live region: the clock changes every second and would flood a
      // screen reader.
      label: widget.isArabic ? 'مدة التسجيل' : 'Recording time',
      excludeSemantics: true,
      child: Text(
        // Arabic-Indic digits in Arabic UI, so the clock matches the surah
        // index. Two digit sets on one screen is the classic CLDR bug.
        AppDigits.localize(_format(_elapsed), isArabic: widget.isArabic),
        maxLines: 1,
        // Tabular so digits never shiver, and primary ink because the clock
        // now sits on the page rather than inside the dock surface.
        style: AppType.dockTitle.copyWith(
          color: widget.colors.text,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Painters — driven by the controller's repaint listenable, never by setState.
// ─────────────────────────────────────────────────────────────────────────────

/// Four-bar voice meter.
class _WaveformPainter extends CustomPainter {
  final Animation<double> animation;

  _WaveformPainter(this.animation) : super(repaint: animation);

  static final Paint _paint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = animation.value * 2.0 * math.pi;
    const double barW = 2.6;
    const double gap = 2.6;
    double x = (size.width - (4 * barW + 3 * gap)) / 2.0;
    final double cy = size.height / 2.0;

    void drawBar(double h) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, cy - h / 2.0, barW, h),
          const Radius.circular(2),
        ),
        _paint,
      );
      x += barW + gap;
    }

    drawBar(6.0 + 3.0 * math.sin(t).abs());
    drawBar(10.0 + 4.5 * math.sin(t + 1.4).abs());
    drawBar(9.5 + 4.0 * math.sin(t + 2.8).abs());
    drawBar(6.5 + 3.0 * math.sin(t + 4.2).abs());
  }

  // Repainting is driven entirely by `repaint:`.
  @override
  bool shouldRepaint(covariant _WaveformPainter old) => false;
}

/// Two staggered rings expanding out of the record key while it is live.
class _SonarPainter extends CustomPainter {
  final Animation<double> animation;
  final Color color;

  _SonarPainter(this.animation, this.color) : super(repaint: animation);

  static final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double maxRadius = size.shortestSide / 2.0;

    for (int i = 0; i < 2; i++) {
      final double t = (animation.value + i * 0.5) % 1.0;
      _paint
        ..color = color.withValues(alpha: 0.26 * (1.0 - t))
        ..strokeWidth = 1.6;
      canvas.drawCircle(center, maxRadius * (0.58 + 0.42 * t), _paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SonarPainter old) => old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// Open-Mushaf mark for the surah selector.
// ─────────────────────────────────────────────────────────────────────────────
class _MushafMark extends StatelessWidget {
  final double size;
  final Color color;

  const _MushafMark({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MushafMarkPainter(color)),
    );
  }
}

class _MushafMarkPainter extends CustomPainter {
  final Color color;

  _MushafMarkPainter(this.color);

  final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  final Path _path = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    _paint
      ..color = color
      ..strokeWidth = w * 0.095;

    _path.reset();
    _path
      ..moveTo(w * 0.50, h * 0.25)
      ..quadraticBezierTo(w * 0.31, h * 0.17, w * 0.12, h * 0.23)
      ..lineTo(w * 0.12, h * 0.75)
      ..quadraticBezierTo(w * 0.31, h * 0.69, w * 0.50, h * 0.79)
      ..moveTo(w * 0.50, h * 0.25)
      ..quadraticBezierTo(w * 0.69, h * 0.17, w * 0.88, h * 0.23)
      ..lineTo(w * 0.88, h * 0.75)
      ..quadraticBezierTo(w * 0.69, h * 0.69, w * 0.50, h * 0.79);

    canvas.drawPath(_path, _paint);
    canvas.drawLine(
      Offset(w * 0.50, h * 0.25),
      Offset(w * 0.50, h * 0.80),
      _paint,
    );
  }

  @override
  bool shouldRepaint(covariant _MushafMarkPainter old) => old.color != color;
}
