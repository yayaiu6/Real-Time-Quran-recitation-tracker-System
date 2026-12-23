/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  READER BOTTOM BAR
///
///  No shared surface: the reader page runs edge to edge, top to bottom, and
///  only the controls float above it.
///
///   [ RECORD 56 ]  [ centre zone ......................... ]
///
///  The record key never moves. While idle the centre zone shows navigation
///  (surah selector + voice search). While recording the cluster *collapses* to
///  the smallest width that fits the record key, hide verses and tajweed. A
///  [DockNotice] (waiting for a page anchor, a skipped word, a tajweed hint)
///  docks to the left of those two controls on the same line, never replacing
///  them, so both stay usable and the record key keeps its anchor.
///  No session clock or surah label is shown while recording.
///
///  Engineering contract:
///  • Height + bottom margin == [ReaderChrome.dockInset] (66dp), which is the
///    space `MushafView` reserves above the safe-area inset. Never drift.
///  • Every interactive target is at least [AppSize.touchTarget] (48dp).
///  • No animation runs while a modal covers the reader ([AppModalRouteObserver]).
///  • Waveform paint straight from the controller (`repaint:`) so
///    running animation costs zero widget rebuilds.
///  • Reduced motion stops every repeating animation.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/platform_utils.dart' show AppModalRouteObserver;
import '../notifications/dock_notice.dart';
import '../notifications/dock_notice_pill.dart';
import '../theme/app_theme.dart';
import 'common/app_controls.dart' show AppFocusRing, AppHaptics, AppPressable;

/// Edge size of the compact, non-record dock controls. The record key is the
/// only larger control in the bar.
const double _compactActionSize = ReaderChrome.dockControlSize;

/// Physical left clearance the notice row reserves so it never reaches the
/// page-number badge. The badge drops into the left edge of the dock band while
/// recording (`MushafView`), so this mirrors that view's geometry from
/// [ReaderChrome] instead of guessing a fixed number: on short wide windows the
/// page is centred and the badge can sit far inside the dock's span.
double _noticeBadgeClearance(BuildContext context) {
  final Size size = MediaQuery.sizeOf(context);
  final EdgeInsets padding = MediaQuery.paddingOf(context);
  final EdgeInsets viewPadding = MediaQuery.viewPaddingOf(context);
  final double safeTop = math.max(padding.top, viewPadding.top);
  final double safeBottom = math.max(padding.bottom, viewPadding.bottom);
  final double safeLeft = math.max(padding.left, viewPadding.left);

  final double usableHeight = math.max(
    0.0,
    size.height -
        (safeTop > 0 ? safeTop + 4.0 : 8.0) -
        (safeBottom + ReaderChrome.mushafBottomInset),
  );
  final bool isWide = size.width > ReaderChrome.mushafWideBreakpoint;
  final double pageWidth = isWide
      ? math.min(size.width, usableHeight * ReaderChrome.mushafPageWidthFactor)
      : size.width;
  final double badgeLeft = isWide && size.width > pageWidth
      ? ((size.width - pageWidth) / 2 + ReaderChrome.mushafPageLabelInset)
      : (safeLeft + ReaderChrome.mushafPageLabelInset);
  final double dockWidth = math.min(
    math.max(0.0, size.width - 2 * AppSpace.sm),
    ReaderChrome.dockMaxWidth,
  );
  final double dockLeft = (size.width - dockWidth) / 2;

  // Badge right edge plus breathing room, measured from the dock's own left
  // edge: the bar's horizontal padding sits outside this Row, so the row's
  // left edge is exactly `dockLeft + clearance`.
  final double clearance =
      badgeLeft + ReaderChrome.mushafPageBadgeMaxWidth + AppSpace.xxs - dockLeft;
  return math.max(0.0, clearance);
}

class BottomActionBar extends StatefulWidget {
  final bool isRecording;
  final bool isLoadingEngine;
  final ThemeColors c;
  final VoidCallback onMic;
  final VoidCallback onToggleBlur;
  final VoidCallback onToggleTajweed;
  final bool isVoiceSearching;
  final VoidCallback onVoiceSearchToggle;

  /// Latest dock notice, or null when the regular live controls should show.
  /// The owner decides what is worth announcing; the bar only renders it.
  final ValueListenable<DockNotice?> noticeListenable;

  /// Effective surah number, driven by the owner. Only the surah selector
  /// rebuilds when this changes — blur/mode/language states are listened to
  /// locally by the controls that display them, so nothing above the leaves
  /// rebuilds the dock as a whole.
  final ValueListenable<int> effectiveSurah;
  final VoidCallback onSurahTap;

  const BottomActionBar({
    super.key,
    required this.isRecording,
    this.isLoadingEngine = false,
    required this.c,
    required this.onMic,
    required this.onToggleBlur,
    required this.onToggleTajweed,
    required this.isVoiceSearching,
    required this.onVoiceSearchToggle,
    required this.noticeListenable,
    required this.effectiveSurah,
    required this.onSurahTap,
  });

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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    _isCurrentRoute = route?.isCurrent ?? true;
    _reduceMotion = AppMotion.reduceMotion(context);

    final newSecondary = route?.secondaryAnimation;
    if (newSecondary != _secondaryAnimation) {
      _secondaryAnimation?.removeStatusListener(_onSecondaryStatus);
      _secondaryAnimation = newSecondary;
      _secondaryAnimation?.addStatusListener(_onSecondaryStatus);
    }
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
    final bool shouldRun =
        widget.isRecording && !_isCovered && !_reduceMotion;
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

  static final Tween<Offset> _zoneSlideTween = Tween<Offset>(
    begin: const Offset(0.05, 0),
    end: Offset.zero,
  );

  /// The dock's one swap transition: fade + a 5% slide, shared by the
  /// idle/recording change and the notice slot so they can never drift.
  Widget _dockSwap(Widget child) {
    return AnimatedSwitcher(
      duration: AppMotion.resolve(context, AppMotion.base),
      switchInCurve: AppMotion.emphasized,
      switchOutCurve: AppMotion.exit,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerRight,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: _zoneSlideTween.animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final ThemeColors c = widget.c;
    final bool isAr = app.isArabic;
    final bool isNarrow = MediaQuery.sizeOf(context).width < 360;
    final bool isRecording = widget.isRecording;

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
            child: SizedBox(
              height: ReaderChrome.dockHeight,
              child: RepaintBoundary(
                child: Directionality(
                  // Record is always the right-most key, in both languages.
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
                        child: _dockSwap(
                          isRecording
                              ? Align(
                                  key: const ValueKey('mode_recording'),
                                  alignment: Alignment.centerRight,
                                  child: _buildLiveZone(isAr, c),
                                )
                              : _buildNavigateZone(isAr, isNarrow, c),
                        ),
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
            // Scoped to the selector only: a surah change while paging or
            // reciting rebuilds this label, never the whole dock.
            child: ValueListenableBuilder<int>(
              valueListenable: widget.effectiveSurah,
              builder: (context, surah, _) => _SurahSelector(
                label: isAr
                    ? QuranMetadata.getSurahNameArabic(surah)
                    : QuranMetadata.getSurahNameEnglish(surah),
                isArabic: isAr,
                isNarrow: isNarrow,
                colors: c,
                onTap: widget.onSurahTap,
              ),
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
    return ValueListenableBuilder<DockNotice?>(
      valueListenable: widget.noticeListenable,
      builder: (context, notice, _) {
        // Physical LTR row: in both languages the notice grows leftwards from
        // the live actions, and the actions stay glued to the record key. The
        // actions keep their own reading direction inside.
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: EdgeInsets.only(
              left: notice == null ? 0.0 : _noticeBadgeClearance(context),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (notice != null) ...[
                  // One notice slot: a newer message swaps in with the shared
                  // dock transition instead of stacking another pill.
                  Flexible(
                    child: _dockSwap(
                      DockNoticePill(
                        key: ValueKey(
                          'dock_notice_${notice.id}_${notice.revision}',
                        ),
                        notice: notice,
                        isArabic: isAr,
                        colors: c,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xxs),
                ],
                Directionality(
                  key: const ValueKey('live_actions'),
                  textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Blur state is scoped to this button alone.
                      ValueListenableBuilder<bool>(
                        valueListenable: AppState.instance.blurModeNotifier,
                        builder: (context, isBlur, _) => _BarAction(
                          icon: isBlur
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          tooltip: isAr ? 'إخفاء الآيات' : 'Hide verses',
                          isActive: isBlur,
                          colors: c,
                          onTap: widget.onToggleBlur,
                        ),
                      ),
                      const SizedBox(width: AppSpace.xxs),
                      // Tajweed-mode state is scoped to this button alone.
                      ValueListenableBuilder<AppMode>(
                        valueListenable: AppState.instance.modeNotifier,
                        builder: (context, mode, _) {
                          final bool isTajweed = mode == AppMode.tajweed;
                          return _BarAction(
                            icon: isTajweed
                                ? Icons.record_voice_over_rounded
                                : Icons.record_voice_over_outlined,
                            tooltip: isAr ? 'أحكام التجويد' : 'Tajweed rules',
                            hint: isAr
                                ? 'يفتح إعدادات التجويد'
                                : 'Opens tajweed settings',
                            isActive: isTajweed,
                            colors: c,
                            onTap: widget.onToggleTajweed,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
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

  static final Tween<double> _scaleTween = Tween<double>(begin: 0.82, end: 1.0);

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
      content = Stack(
        key: const ValueKey('record_waveform'),
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          SizedBox(
            width: 30,
            height: 20,
            // Own boundary: the pulse repaint (~60fps while recording) must
            // rasterize only this 30×20 layer, not the whole dock — tile
            // shadows and borders stay cached in theirs.
            child: RepaintBoundary(
              child: CustomPaint(painter: _WaveformPainter(pulse)),
            ),
          ),
          // Small live-recording dot in the corner so the active state reads
          // immediately without flooding the button in harsh red.
          Positioned(
            top: -8,
            right: -8,
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: colors.error,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      );
    } else {
      content = Icon(
        Icons.mic_rounded,
        key: const ValueKey('record_idle'),
        color: colors.onPrimary,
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
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // Keep a LinearGradient in both states so AnimatedContainer lerps
            // smoothly without mid-transition color/gradient snapping.
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isRecording
                  ? [colors.text, colors.text]
                  : [colors.gold, colors.primary],
            ),
            border: Border.all(
              color: isRecording
                  ? Colors.transparent
                  : Colors.white.withValues(alpha: 0.22),
              width: 1,
            ),
            borderRadius: BorderRadius.circular(
              isRecording
                  ? ReaderChrome.dockControlRadius
                  : ReaderChrome.recordIdleRadius,
            ),
            boxShadow: [
              BoxShadow(
                color: (isRecording ? colors.text : colors.gold).withValues(
                  alpha: isRecording ? 0.18 : 0.24,
                ),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          // Mic → waveform → progress ring crossfade so the key never
          // flickers between states mid-tap.
          child: AnimatedSwitcher(
            duration: AppMotion.resolve(context, AppMotion.base),
            switchInCurve: AppMotion.emphasized,
            switchOutCurve: AppMotion.exit,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: _scaleTween.animate(animation),
                child: child,
              ),
            ),
            child: content,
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

        return SizedBox.square(
          dimension: 42,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CircularProgressIndicator(
                  value: value,
                  strokeWidth: 3.2,
                  strokeCap: StrokeCap.round,
                  color: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.24),
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${dl.percent}%',
                      style: AppType.micro.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Secondary tonal action with a compact square target.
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
                dimension: _compactActionSize,
                child: Icon(
                  widget.icon,
                  size: AppSize.iconRow,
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
            child: InkWell(
              focusNode: _focus,
              customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              onTap: () {
                AppHaptics.select();
                widget.onTap();
              },
              child: SizedBox(
                height: _compactActionSize,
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
                        child: AnimatedSwitcher(
                          duration: AppMotion.resolve(
                            context,
                            AppMotion.instant,
                          ),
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
  static const Radius _barRadius = Radius.circular(2);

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
          _barRadius,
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
  Size? _cachedSize;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    _paint
      ..color = color
      ..strokeWidth = w * 0.095;

    if (_cachedSize != size) {
      _cachedSize = size;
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
    }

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
