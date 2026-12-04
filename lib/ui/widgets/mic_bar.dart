import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/platform_utils.dart';
import '../../core/app_state.dart';
import '../theme/app_theme.dart';

enum MicBarMode { recording, normal }

/// Clean Material 3 bottom action bar.
///
/// A single white surface with a soft shadow: filled record key on the right,
/// quiet icon actions, and a tonal surah selector. No borders, frames or
/// decorative metal plates.
class BottomActionBar extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final bool isAr = app.isArabic;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: RepaintBoundary(
              child: Container(
                height: 68,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppDesign.rXl),
                  boxShadow: AppDesign.lift(blur: 24, y: 8, alpha: 0.12),
                ),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    children: [
                      _buildMicButton(),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: switch (mode) {
                            MicBarMode.recording => Row(
                              key: const ValueKey('mode_recording'),
                              children: [
                                _buildActionButton(
                                  icon: isBlur
                                      ? Icons.visibility_off_rounded
                                      : Icons.visibility_rounded,
                                  tooltip: isAr
                                      ? 'إخفاء الآيات'
                                      : 'Hide Verses',
                                  isActive: isBlur,
                                  onTap: onToggleBlur,
                                ),
                                const SizedBox(width: 4),
                                _buildActionButton(
                                  icon: isTajweed
                                      ? Icons.record_voice_over_rounded
                                      : Icons.record_voice_over_outlined,
                                  tooltip: isAr
                                      ? 'أحكام التجويد'
                                      : 'Tajweed Rules',
                                  isActive: isTajweed,
                                  onTap: onToggleTajweed,
                                ),
                                const Spacer(),
                              ],
                            ),
                            MicBarMode.normal => Row(
                              key: const ValueKey('mode_normal'),
                              children: [
                                Expanded(
                                  child: _buildSurahSelector(
                                    isAr: isAr,
                                    isNarrow:
                                        MediaQuery.sizeOf(context).width < 360,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                _buildActionButton(
                                  icon: Icons.graphic_eq_rounded,
                                  tooltip: isAr
                                      ? 'بحث صوتي في القرآن'
                                      : 'Voice Search',
                                  isActive: isVoiceSearching,
                                  onTap: onVoiceSearchToggle,
                                ),
                              ],
                            ),
                          },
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

  Widget _buildMicButton() {
    final bool isRecordingNow = isRecording;
    final Color background = isRecordingNow ? c.error : c.primary;

    return _TapScale(
      onTap: onMic,
      child: AnimatedContainer(
        duration: AppDesign.base,
        curve: AppDesign.ease,
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isRecordingNow
              ? [
                  BoxShadow(
                    color: c.error.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: isLoadingEngine
              ? ValueListenableBuilder<ModelDownloadProgress>(
                  valueListenable: AppState.instance.modelDownloadNotifier,
                  builder: (context, dl, _) {
                    final bool hasProgress =
                        dl.isDownloading && dl.loadedBytes > 0;
                    final double? progressVal = hasProgress
                        ? dl.progress
                        : null;
                    final String pctText = '${dl.percent}%';
                    final String mbText = dl.totalBytes > 0
                        ? '${dl.loadedMB.toInt()}/${dl.totalMB.toInt()} MB'
                        : '${dl.loadedMB.toInt()} MB';

                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    value: progressVal,
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.24,
                                    ),
                                  ),
                                ),
                                if (hasProgress && dl.progress != null)
                                  Text(
                                    pctText,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 7.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                              ],
                            ),
                            if (hasProgress) ...[
                              const SizedBox(height: 2),
                              Text(
                                mbText,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                )
              : isRecordingNow
              ? const _AudioWaveform()
              : const Icon(Icons.mic_rounded, color: Colors.white, size: 26),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String tooltip,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: Material(
        color: isActive
            ? c.primary.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppDesign.rMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              size: 21,
              color: isActive ? c.primary : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSurahSelector({required bool isAr, required bool isNarrow}) {
    return Material(
      color: c.surfaceHigh.withValues(alpha: 0.62),
      borderRadius: BorderRadius.circular(AppDesign.rMd),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSurahTap,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isNarrow ? 10 : 13),
            child: Row(
              children: [
                _EmptyMushafIcon(size: isNarrow ? 17 : 18, color: c.primary),
                SizedBox(width: isNarrow ? 7 : 9),
                Expanded(
                  child: Text(
                    surahName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontFamily: 'cairo',
                      color: c.text,
                      fontSize: isNarrow ? 12.5 : (isAr ? 13.5 : 13),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: c.textSecondary,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Smooth 4-bar recording waveform.
// ─────────────────────────────────────────────────────────────────────────────
class _AudioWaveform extends StatefulWidget {
  const _AudioWaveform();

  @override
  State<_AudioWaveform> createState() => _AudioWaveformState();
}

class _AudioWaveformState extends State<_AudioWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _isCurrentRoute = true;
  Animation<double>? _secondaryAnimation;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (!AppModalRouteObserver.instance.isModalOpen) {
      _ctrl.repeat();
    }
    AppModalRouteObserver.instance.activeModalsNotifier.addListener(
      _onModalStateChanged,
    );
  }

  void _onModalStateChanged() {
    if (!mounted) return;
    _syncAnimationState();
  }

  void _syncAnimationState() {
    final bool isModalOpen = AppModalRouteObserver.instance.isModalOpen;
    final bool isCovered =
        !_isCurrentRoute ||
        isModalOpen ||
        (_secondaryAnimation != null && !_secondaryAnimation!.isDismissed);

    if (isCovered) {
      if (_ctrl.isAnimating) _ctrl.stop();
    } else {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    }
  }

  void _onSecondaryStatus(AnimationStatus status) {
    if (!mounted) return;
    _syncAnimationState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    final isCurrent = route?.isCurrent ?? true;
    _isCurrentRoute = isCurrent;

    final newSecondary = route?.secondaryAnimation;
    if (newSecondary != _secondaryAnimation) {
      _secondaryAnimation?.removeStatusListener(_onSecondaryStatus);
      _secondaryAnimation = newSecondary;
      _secondaryAnimation?.addStatusListener(_onSecondaryStatus);
    }

    _syncAnimationState();
  }

  @override
  void dispose() {
    AppModalRouteObserver.instance.activeModalsNotifier.removeListener(
      _onModalStateChanged,
    );
    _secondaryAnimation?.removeStatusListener(_onSecondaryStatus);
    _secondaryAnimation = null;
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: 22,
        height: 18,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) =>
              CustomPaint(painter: _WaveformPainter(_ctrl.value)),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final double progress;
  _WaveformPainter(this.progress);

  static final Paint _paint = Paint()..color = Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = progress * 2.0 * math.pi;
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

    drawBar(6.0 + 3.0 * math.sin(t));
    drawBar(10.0 + 4.5 * math.sin(t + 1.4));
    drawBar(9.5 + 4.0 * math.sin(t + 2.8));
    drawBar(6.5 + 3.0 * math.sin(t + 4.2));
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.progress != progress;
}

// ─────────────────────────────────────────────────────────────────────────────
// Open Mushaf icon
// ─────────────────────────────────────────────────────────────────────────────
class _EmptyMushafIcon extends StatelessWidget {
  final double size;
  final Color color;

  const _EmptyMushafIcon({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _EmptyMushafPainter(color)),
    );
  }
}

class _EmptyMushafPainter extends CustomPainter {
  final Color color;
  _EmptyMushafPainter(this.color);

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
  bool shouldRepaint(covariant _EmptyMushafPainter old) => old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// Forgiving press feedback for the record key.
// ─────────────────────────────────────────────────────────────────────────────
class _TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const _TapScale({required this.child, required this.onTap});

  @override
  State<_TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<_TapScale> {
  final ValueNotifier<bool> _down = ValueNotifier<bool>(false);
  Offset? _downPos;

  @override
  void dispose() {
    _down.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        _downPos = event.position;
        _down.value = true;
      },
      onPointerUp: (event) {
        final bool wasDown = _down.value;
        _down.value = false;
        if (wasDown && _downPos != null) {
          if ((event.position - _downPos!).distance <= 36.0) {
            widget.onTap();
          }
        }
        _downPos = null;
      },
      onPointerCancel: (_) {
        _down.value = false;
        _downPos = null;
      },
      child: ValueListenableBuilder<bool>(
        valueListenable: _down,
        builder: (context, isDown, child) {
          return AnimatedScale(
            scale: isDown ? 0.95 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}
