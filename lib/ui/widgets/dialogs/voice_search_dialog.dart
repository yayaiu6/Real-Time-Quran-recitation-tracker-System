import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:quran_tarteel/quran_tarteel.dart'
    show AyahSearchMatch, VoiceSearchResult;
import 'package:qvp_flutter/qvp_flutter.dart'
    show
        QvpPage,
        QvpPassage,
        QvpPassageAlign,
        QvpPassageDraw,
        QvpPassageLayout,
        QvpPassageRow,
        QvpPassageSpec,
        paintPassage;
import '../../../core/app_state.dart';
import '../../../mushaf/mushaf_provider.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

/// Production-ready Voice Search modal dialog for reciting any Ayah across the Quran.
///
/// Features:
/// - Clear Arabic instruction directing the user to recite aloud.
/// - Pulsing microphone and animated rhythmic soundwave visualizer.
/// - Balanced dynamic grace countdown (3s-7s based on candidate count).
/// - One-tap Hold / Resume toggle to freeze countdown and browse at leisure.
/// - Instant 0ms navigation on unique match or direct candidate card tap.
/// - Zero raw phonemes or ASR tokens rendered in the UI.
class VoiceSearchDialog extends StatefulWidget {
  final VoidCallback onStop;
  final ValueListenable<bool>? isLoading;
  final ValueListenable<VoiceSearchResult?>? searchResultNotifier;
  final void Function(int surah, int ayah)? onSelectCandidate;
  final ValueChanged<bool>? onHoldChanged;

  const VoiceSearchDialog({
    super.key,
    required this.onStop,
    this.isLoading,
    this.searchResultNotifier,
    this.onSelectCandidate,
    this.onHoldChanged,
  });

  /// Displays the VoiceSearchDialog modal.
  static void show(
    BuildContext context, {
    required VoidCallback onStop,
    ValueListenable<bool>? isLoading,
    ValueListenable<VoiceSearchResult?>? searchResultNotifier,
    void Function(int surah, int ayah)? onSelectCandidate,
    ValueChanged<bool>? onHoldChanged,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: DialogTokens.barrierColor,
      builder: (_) => VoiceSearchDialog(
        onStop: onStop,
        isLoading: isLoading,
        searchResultNotifier: searchResultNotifier,
        onSelectCandidate: onSelectCandidate,
        onHoldChanged: onHoldChanged,
      ),
    );
  }

  @override
  State<VoiceSearchDialog> createState() => _VoiceSearchDialogState();
}

class _VoiceSearchDialogState extends State<VoiceSearchDialog>
    with TickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final AnimationController _countdownCtrl;

  VoiceSearchResult? _currentResult;
  bool _hasSelected = false;
  bool _isCountdownPaused = false;
  int _activeGraceSeconds = 4;

  /// Balanced grace countdown duration based on the number of candidate Ayahs:
  /// - 1 Ayah: 3s
  /// - 2 Ayahs: 4s
  /// - 3 Ayahs: 5s
  /// - 4 Ayahs: 6s
  /// - 5+ Ayahs: 7s
  int _calculateGraceSeconds(int count) {
    if (count <= 1) return 3;
    if (count == 2) return 4;
    if (count == 3) return 5;
    if (count == 4) return 6;
    return 7;
  }

  @override
  void initState() {
    super.initState();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _activeGraceSeconds = _calculateGraceSeconds(
      widget.searchResultNotifier?.value?.candidates.length ?? 2,
    );

    _countdownCtrl =
        AnimationController(
          vsync: this,
          duration: Duration(seconds: _activeGraceSeconds),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            _autoNavigateToTopMatch();
          }
        });

    _currentResult = widget.searchResultNotifier?.value;
    widget.searchResultNotifier?.addListener(_onSearchResultChanged);
    widget.isLoading?.addListener(_syncPulse);

    if (_currentResult != null && _currentResult!.candidates.isNotEmpty) {
      if (_currentResult!.isUnique && _currentResult!.topMatch != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_hasSelected) {
            _selectCandidate(
              _currentResult!.topMatch!.surah,
              _currentResult!.topMatch!.ayah,
            );
          }
        });
      } else {
        _startCountdown();
      }
    }
  }

  bool _reduceMotion = false;

  /// Runs the ambient pulse only when it is visible and active.
  void _syncPulse() {
    final bool isLoading = widget.isLoading?.value ?? false;
    final bool shouldRun = !_reduceMotion && !_isCountdownPaused && !isLoading;
    if (shouldRun) {
      if (!_pulseCtrl.isAnimating) _pulseCtrl.repeat(reverse: true);
    } else if (_pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = AppMotion.reduceMotion(context);
    _syncPulse();
  }

  @override
  void dispose() {
    widget.isLoading?.removeListener(_syncPulse);
    widget.searchResultNotifier?.removeListener(_onSearchResultChanged);
    _pulseCtrl.dispose();
    _countdownCtrl.dispose();
    super.dispose();
  }

  /// Partial ASR results arrive many times per second, often with identical
  /// candidates. Rebuilding the whole dialog for each one burns frames for
  /// zero visual change, so unchanged results are dropped here.
  bool _sameResult(VoiceSearchResult? a, VoiceSearchResult? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    if (a.isUnique != b.isUnique ||
        a.candidates.length != b.candidates.length) {
      return false;
    }
    for (var i = 0; i < a.candidates.length; i++) {
      final x = a.candidates[i];
      final y = b.candidates[i];
      if (x.surah != y.surah ||
          x.ayah != y.ayah ||
          x.startAyah != y.startAyah ||
          x.endAyah != y.endAyah ||
          x.startWordIdx != y.startWordIdx ||
          x.endWordIdx != y.endWordIdx) {
        return false;
      }
    }
    return true;
  }

  void _onSearchResultChanged() {
    if (!mounted || _hasSelected || _isCountdownPaused) return;
    final res = widget.searchResultNotifier?.value;
    if (_sameResult(res, _currentResult)) return;
    setState(() => _currentResult = res);

    if (res != null && res.candidates.isNotEmpty) {
      // Unique match navigates instantly unless user explicitly paused
      if (res.isUnique && res.topMatch != null && !_isCountdownPaused) {
        _selectCandidate(res.topMatch!.surah, res.topMatch!.ayah);
        return;
      }
      if (!_isCountdownPaused) {
        _startCountdown();
      }
    } else {
      _countdownCtrl.stop();
      _countdownCtrl.reset();
      _isCountdownPaused = false;
    }
  }

  void _startCountdown() {
    if (_isCountdownPaused) return;

    final int count = _currentResult?.candidates.length ?? 1;
    final int targetSeconds = _calculateGraceSeconds(count);

    if (_countdownCtrl.isAnimating) {
      if (targetSeconds > _activeGraceSeconds) {
        _activeGraceSeconds = targetSeconds;
        _countdownCtrl.duration = Duration(seconds: targetSeconds);
      }
      return;
    }

    _activeGraceSeconds = targetSeconds;
    _countdownCtrl.duration = Duration(seconds: targetSeconds);
    _countdownCtrl.forward(from: 0.0);
  }

  void _togglePauseCountdown() {
    if (!mounted || _hasSelected) return;
    bool jumpNow = false;
    setState(() {
      _isCountdownPaused = !_isCountdownPaused;
      if (_isCountdownPaused) {
        _countdownCtrl.stop();
      } else if (_countdownCtrl.value < 1.0) {
        _countdownCtrl.forward();
      } else {
        jumpNow = true;
      }
    });
    _syncPulse();
    if (!_isCountdownPaused) _onSearchResultChanged();
    if (jumpNow) _autoNavigateToTopMatch();
    widget.onHoldChanged?.call(_isCountdownPaused);
  }

  void _autoNavigateToTopMatch() {
    if (!mounted || _hasSelected || _isCountdownPaused) return;
    final top =
        _currentResult?.topMatch ?? _currentResult?.candidates.firstOrNull;
    if (top != null) {
      _selectCandidate(top.surah, top.ayah);
    }
  }

  void _selectCandidate(int surah, int ayah) {
    if (_hasSelected) return;
    _hasSelected = true;
    _countdownCtrl.stop();
    if (Navigator.of(context, rootNavigator: true).canPop()) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    widget.onSelectCandidate?.call(surah, ayah);
  }

  void _cancelSearch() {
    if (_hasSelected) return;
    _hasSelected = true;
    _countdownCtrl.stop();
    if (Navigator.of(context, rootNavigator: true).canPop()) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    widget.onStop();
  }

  @override
  Widget build(BuildContext context) {
    // Escape cancels on web and desktop, like every other modal surface. This
    // dialog is the only one that is not barrier-dismissible, so it has to
    // handle the key itself.
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _cancelSearch,
      },
      child: Focus(
        autofocus: true,
        child: AppFloatingModal(
          maxWidth: 480,
          maxHeightFactor: 0.82,
          showCloseButton: false,
          builder: (context, c, isAr) => Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: widget.isLoading != null
                ? ValueListenableBuilder<bool>(
                    valueListenable: widget.isLoading!,
                    builder: (_, loading, __) => loading
                        ? _buildLoadingState(c, isAr)
                        : _buildContent(c, isAr),
                  )
                : _buildContent(c, isAr),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState(ThemeColors c, bool isAr) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.primary.withValues(alpha: AppStateLayer.container),
            ),
            alignment: Alignment.center,
            child: SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                valueColor: AlwaysStoppedAnimation<Color>(c.primary),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isAr ? 'جارٍ تجهيز البحث الصوتي…' : 'Preparing voice search index…',
            textAlign: TextAlign.center,
            style: AppType.subtitle.copyWith(
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: c.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(ThemeColors c, bool isAr) {
    final bool hasCandidates =
        _currentResult != null && _currentResult!.candidates.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Hero Section (Listening or Candidates) ──
        if (!hasCandidates) ...[
          _buildHeroListening(c, isAr),
          const SizedBox(height: 8),
        ] else ...[
          _buildCompactHeader(c, isAr),
          const SizedBox(height: AppSpace.xs),
          _buildCountdownGraceBanner(c, isAr),
          const SizedBox(height: AppSpace.xs),
          _buildCandidatesList(c, isAr),
          const SizedBox(height: AppSpace.xs),
        ],
      ],
    );
  }

  Widget _buildHeroListening(ThemeColors c, bool isAr) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Primary prompt at top
        Text(
          isAr
              ? 'اتلُ أي آية من القرآن العظيم'
              : 'Recite any verse from The Great Quran',
          textAlign: TextAlign.center,
          style: (isAr ? AppType.script : AppType.scriptLatin).copyWith(
            color: c.text,
            height: 1.35,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 20),

        // Pulsing Microphone with rigid 104x104 bounding box (Transform.scale avoids markNeedsLayout)
        RepaintBoundary(
          child: SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PulseHaloPainter(_pulseCtrl, c.primary),
                  ),
                ),
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.primary,
                    boxShadow: AppDesign.lift(blur: 20, y: 8, alpha: 0.22),
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: Colors.white,
                    size: AppSize.iconXl,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Animated soundwave bars with rigid fixed height (prevents dialog waving)
        _buildWaveBars(count: 7, baseHeight: 8, maxHeight: 26, c: c),
        const SizedBox(height: 16),

        // Status badge
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.xs,
          ),
          decoration: BoxDecoration(
            color: c.primary.withValues(alpha: AppStateLayer.container),
            borderRadius: BorderRadius.circular(AppDesign.rPill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: c.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isAr ? 'في انتظار تلاوتك…' : 'Listening to recitation…',
                style: AppType.caption.copyWith(
                  color: c.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Stop button shown only while no candidate verses have been added yet
        Semantics(
          button: true,
          label: isAr ? 'إيقاف البحث الصوتي' : 'Stop voice search',
          child: Material(
            color: c.error.withValues(alpha: 0.08),
            shape: StadiumBorder(
              side: BorderSide(color: c.error.withValues(alpha: 0.24)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _cancelSearch,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSize.touchTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.lg,
                    vertical: AppSpace.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.stop_rounded,
                        size: AppSize.iconSm,
                        color: c.error,
                      ),
                      const SizedBox(width: AppSpace.xxs),
                      Text(
                        isAr ? 'إيقاف' : 'Stop',
                        style: AppType.buttonFor(isAr).copyWith(color: c.error),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactHeader(ThemeColors c, bool isAr) {
    return Row(
      children: [
        Expanded(
          child: Text(
            isAr ? 'الآيات المتطابقة' : 'Matching Ayahs',
            style: AppType.body.copyWith(
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
        ),
        _buildWaveBars(count: 4, baseHeight: 5, maxHeight: 13, c: c),
      ],
    );
  }

  /// Reusable soundwave equalizer visualizer in a fixed rigid box with RepaintBoundary.
  Widget _buildWaveBars({
    required int count,
    required double baseHeight,
    required double maxHeight,
    required ThemeColors c,
  }) {
    final double width = count * 7.0;
    return RepaintBoundary(
      child: SizedBox(
        width: width,
        height: maxHeight,
        child: CustomPaint(
          painter: _VoiceWaveBarsPainter(
            count: count,
            baseHeight: baseHeight,
            maxHeight: maxHeight,
            animation: _pulseCtrl,
            color: c.primary.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }

  Widget _buildCountdownGraceBanner(ThemeColors c, bool isAr) {
    final Color actionColor = _isCountdownPaused ? c.green : c.red;

    return Container(
      decoration: BoxDecoration(
        color: c.surfaceHigh.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppDesign.rLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            child: Row(
              children: [
                AppIconBadge(
                  icon: _isCountdownPaused
                      ? Icons.pause_rounded
                      : Icons.timer_outlined,
                  size: AppSize.iconLg,
                  radius: 8,
                  tint: _isCountdownPaused ? c.muted : c.primary,
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: _CountdownLabel(
                    controller: _countdownCtrl,
                    graceSeconds: _activeGraceSeconds,
                    paused: _isCountdownPaused,
                    isArabic: isAr,
                    colors: c,
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  toggled: _isCountdownPaused,
                  label: _isCountdownPaused
                      ? (isAr ? 'استئناف العد التنازلي' : 'Resume countdown')
                      : (isAr ? 'إيقاف العد التنازلي' : 'Hold countdown'),
                  child: SizedBox(
                    height: AppSize.touchTarget,
                    child: Material(
                      color: actionColor.withValues(
                        alpha: AppStateLayer.selected,
                      ),
                      borderRadius: BorderRadius.circular(AppDesign.rPill),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _togglePauseCountdown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.md,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _isCountdownPaused
                                    ? Icons.play_arrow_rounded
                                    : Icons.pause_rounded,
                                size: AppSize.iconSm,
                                color: actionColor,
                              ),
                              const SizedBox(width: AppSpace.xxs),
                              Text(
                                _isCountdownPaused
                                    ? (isAr ? 'استئناف' : 'Resume')
                                    : (isAr ? 'إيقاف' : 'Hold'),
                                style: AppType.caption.copyWith(
                                  color: actionColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 9),
            child: RepaintBoundary(
              child: SizedBox(
                height: 4,
                child: CustomPaint(
                  painter: _CountdownTrackPainter(
                    _countdownCtrl,
                    colors: c,
                    isRtl: isAr,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidatesList(ThemeColors c, bool isAr) {
    final candidates = _currentResult!.candidates;

    return Flexible(
      child: ListView.separated(
        physics: const BouncingScrollPhysics(),
        shrinkWrap: true,
        itemCount: candidates.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final match = candidates[index];
          return _buildCandidateCard(
            context,
            match: match,
            isTop: index == 0,
            c: c,
            isAr: isAr,
          );
        },
      ),
    );
  }

  Widget _buildCandidateCard(
    BuildContext context, {
    required AyahSearchMatch match,
    required bool isTop,
    required ThemeColors c,
    required bool isAr,
  }) {
    final rawTitle = isAr
        ? QuranMetadata.getSurahNameArabic(match.surah)
        : QuranMetadata.getSurahNameEnglish(match.surah);
    final surahTitle = rawTitle.isNotEmpty ? rawTitle : '${match.surah}';

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _selectCandidate(match.surah, match.ayah),
        borderRadius: BorderRadius.circular(AppDesign.rLg),
        hoverColor: c.primary.withValues(alpha: AppStateLayer.hover),
        splashColor: c.primary.withValues(alpha: AppStateLayer.pressed),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
          decoration: BoxDecoration(
            color: isTop
                ? c.primary.withValues(alpha: AppStateLayer.container)
                : c.surfaceHigh.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(AppDesign.rLg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.xs,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.primary.withValues(
                          alpha: AppStateLayer.container,
                        ),
                        borderRadius: BorderRadius.circular(AppDesign.rPill),
                      ),
                      child: Text(
                        isAr ? 'آية ${match.ayah}' : 'Ayah ${match.ayah}',
                        style: AppType.micro.copyWith(
                          height: 1.0,
                          fontWeight: FontWeight.w700,
                          color: c.primary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      surahTitle,
                      textDirection: TextDirection.rtl,
                      overflow: TextOverflow.ellipsis,
                      style: (isAr ? AppType.body : AppType.bodySmall).copyWith(
                        fontWeight: FontWeight.w800,
                        color: c.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              VoiceSearchVersePreview(
                key: ValueKey(
                  '${match.surah}:${match.startAyah}:${match.endAyah}:${match.startWordIdx}:${match.endWordIdx}',
                ),
                match: match,
                colors: c,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Renders the matched ayah snippet using QVP's official Mushaf vector glyphs
/// ([QvpPassage]) sliced to at most 2 rows around the matched words, baked
/// into a cached [ui.Picture] so [MushafProvider] page evictions and dialog
/// animations add zero overhead.
class VoiceSearchVersePreview extends StatefulWidget {
  final AyahSearchMatch match;
  final ThemeColors colors;

  const VoiceSearchVersePreview({
    super.key,
    required this.match,
    required this.colors,
  });

  @override
  State<VoiceSearchVersePreview> createState() => _CandidateVerseTextState();
}

typedef _BakeKey = (int, int, int, int, int, int, int, int);
typedef _BakedPassage = ({
  ui.Picture picture,
  double width,
  double height,
  _BakeKey key,
});

class _CandidateVerseTextState extends State<VoiceSearchVersePreview> {
  static const double _lineHeightPx = 30.0;
  static const double _padY = 2.0;

  _BakedPassage? _baked;
  int _loadGen = 0;
  _BakeKey? _loadingKey;
  _BakeKey? _pendingKey;
  _BakeKey? _failedKey;

  void _resetBakeState() {
    _failedKey = null;
    _pendingKey = null;
    _baked?.picture.dispose();
    _baked = null;
    _loadingKey = null;
    _loadGen++;
  }

  @override
  void dispose() {
    _resetBakeState();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant VoiceSearchVersePreview old) {
    super.didUpdateWidget(old);
    final a = old.match;
    final b = widget.match;
    if (a.surah != b.surah ||
        a.startAyah != b.startAyah ||
        a.endAyah != b.endAyah ||
        a.startWordIdx != b.startWordIdx ||
        a.endWordIdx != b.endWordIdx ||
        old.colors.text != widget.colors.text ||
        old.colors.green != widget.colors.green) {
      _resetBakeState();
    }
  }

  static _BakeKey _bakeKey(
    AyahSearchMatch m,
    double maxWidth,
    Color base,
    Color green,
  ) => (
    m.surah,
    m.startAyah,
    m.endAyah,
    m.startWordIdx,
    m.endWordIdx,
    maxWidth.round(),
    base.toARGB32(),
    green.toARGB32(),
  );

  static List<int> _pageNumbersFor(AyahSearchMatch m) {
    final mushaf = MushafProvider.instance;
    final int? startPage = mushaf.getPageForAyah(m.surah, m.startAyah);
    if (startPage == null) return const [];
    final int endPage = mushaf.getPageForAyah(m.surah, m.endAyah) ?? startPage;
    return [for (int p = startPage; p <= endPage && p <= 604; p++) p];
  }

  static bool _needsNextPage(QvpPage page, AyahSearchMatch m) {
    if (page.words.isEmpty) return false;
    final last = page.words.last;
    if (last.surah != m.surah || last.ayah > m.endAyah) return false;
    final int? nextAyahPage = MushafProvider.instance.getPageForAyah(
      m.surah,
      m.endAyah + 1,
    );
    return nextAyahPage == null || nextAyahPage > page.page;
  }

  void _scheduleLoad(_BakeKey key, double maxWidth) {
    if (_loadingKey == key || _pendingKey == key) return;
    _pendingKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingKey != key) return;
      _pendingKey = null;
      final c = widget.colors;
      unawaited(
        _loadAndBake(
          widget.match,
          maxWidth,
          c.text.withValues(alpha: 0.85),
          c.green,
          key,
        ),
      );
    });
  }

  void _showPreviewFailure(int gen, _BakeKey key) {
    if (!mounted || gen != _loadGen) return;
    setState(() {
      _loadingKey = null;
      _failedKey = key;
    });
  }

  Future<void> _loadAndBake(
    AyahSearchMatch m,
    double maxWidth,
    Color baseInk,
    Color greenInk,
    _BakeKey key,
  ) async {
    if (_loadingKey == key) return;
    _loadingKey = key;
    final int gen = ++_loadGen;
    try {
      final mushaf = MushafProvider.instance;
      if (!mushaf.isReady) await mushaf.loadData();
      if (!mounted || gen != _loadGen) return;

      final initial = _pageNumbersFor(m);
      if (initial.isEmpty) {
        _showPreviewFailure(gen, key);
        return;
      }

      final pages = <QvpPage>[];
      var failed = false;
      for (int p = initial.first; p <= 604; p++) {
        final cached = mushaf.getCachedPage(p);
        final page = (cached != null && !cached.isDisposed)
            ? cached
            : await mushaf.getPage(p);
        if (!mounted || gen != _loadGen) return;
        if (page == null || page.isDisposed) {
          failed = true;
          break;
        }
        pages.add(page);
        if (p >= initial.last && !_needsNextPage(page, m)) break;
      }
      if (failed) {
        _showPreviewFailure(gen, key);
        return;
      }
      final baked = pages.isEmpty
          ? null
          : _bakePassage(pages, m, maxWidth, baseInk, greenInk);
      if (!mounted || gen != _loadGen) {
        baked?.picture.dispose();
        return;
      }
      if (baked == null) {
        _showPreviewFailure(gen, key);
        return;
      }
      setState(() {
        _baked?.picture.dispose();
        _baked = baked;
        _loadingKey = null;
      });
    } catch (e) {
      debugPrint('Voice search passage bake failed: $e');
      _showPreviewFailure(gen, key);
    }
  }

  static bool _isMatchedWord(
    int surah,
    int ayah,
    int word1,
    AyahSearchMatch m,
  ) {
    final int idx0 = word1 - 1;
    if (surah != m.surah ||
        idx0 < 0 ||
        ayah < m.startAyah ||
        ayah > m.endAyah) {
      return false;
    }
    if (m.startAyah == m.endAyah) {
      return idx0 >= m.startWordIdx && idx0 <= m.endWordIdx;
    }
    if (ayah == m.startAyah) return idx0 >= m.startWordIdx;
    if (ayah == m.endAyah) return idx0 <= m.endWordIdx;
    return true;
  }

  static _BakedPassage? _bakePassage(
    List<QvpPage> pages,
    AyahSearchMatch m,
    double maxWidth,
    Color baseInk,
    Color greenInk,
  ) {
    if (m.surah < 1 || m.startAyah < 1 || m.endAyah < m.startAyah) return null;

    final QvpPassage passage;
    try {
      passage = QvpPassage.load(pages, m.surah, m.startAyah, to: m.endAyah);
    } catch (_) {
      return null;
    }

    try {
      final double scale = passage.lineSpacing > 0
          ? (_lineHeightPx / passage.lineSpacing)
          : 1.0;
      final QvpPassageLayout? layout = passage.layout(
        QvpPassageSpec(
          width: maxWidth,
          scale: scale,
          padding: 2,
          align: QvpPassageAlign.right,
          maxRows: 0,
        ),
      );
      if (layout == null || layout.rows.isEmpty) return null;

      int firstMatchedRow = 0;
      final wordRow = <(int, int, int, int), int>{};
      bool foundMatch = false;
      for (final pw in layout.words) {
        wordRow[(pw.page, pw.surah, pw.ayah, pw.word)] = pw.row;
        if (!foundMatch && _isMatchedWord(pw.surah, pw.ayah, pw.word, m)) {
          firstMatchedRow = pw.row;
          foundMatch = true;
        }
      }

      final int totalRows = layout.rows.length;
      final int startRow = totalRows <= 2
          ? 0
          : firstMatchedRow.clamp(0, totalRows - 2);
      final int endRow = math.min(startRow + 1, totalRows - 1);
      final QvpPassageRow topRow = layout.rows[startRow];
      final QvpPassageRow botRow = layout.rows[endRow];

      final double yOffset = topRow.y0 - _padY;
      final double sliceHeight = math.max(
        1.0,
        (botRow.y1 - topRow.y0) + _padY * 2,
      );

      final pageMap = <int, QvpPage>{};
      final matchedPathsByPage = <int, Set<int>>{};
      final pathRowByPage = <int, Map<int, int>>{};
      for (final page in pages) {
        if (page.isDisposed) continue;
        pageMap[page.page] = page;
        final matched = <int>{};
        final pathRow = <int, int>{};
        for (final w in page.words) {
          if (w.surah != m.surah ||
              w.ayah < m.startAyah ||
              w.ayah > m.endAyah) {
            continue;
          }
          final int? r = wordRow[(page.page, w.surah, w.ayah, w.word)];
          final bool hit = _isMatchedWord(w.surah, w.ayah, w.word, m);
          if (r == null && !hit) continue;
          for (int p = w.firstPath; p < w.firstPath + w.nPaths; p++) {
            if (hit) matched.add(p);
            if (r != null) pathRow[p] = r;
          }
        }
        matchedPathsByPage[page.page] = matched;
        pathRowByPage[page.page] = pathRow;
      }

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, layout.width, sliceHeight),
      );
      canvas.translate(0, -yOffset);

      final normalDraws = <QvpPassageDraw>[];
      final matchedDraws = <QvpPassageDraw>[];
      final places = layout.placements;
      final double s = layout.scale;

      for (final d in layout.draws) {
        final page = pageMap[d.page];
        if (page == null || page.isDisposed) continue;
        if (totalRows > 2) {
          final int? wr = pathRowByPage[d.page]?[d.path];
          if (wr != null) {
            if (wr < startRow || wr > endRow) continue;
          } else {
            final q = d.placement < places.length ? places[d.placement] : null;
            final double cy = q == null
                ? 0
                : s * (q.ky * page.path(d.path).getBounds().center.dy + q.dy);
            if (cy < topRow.y0 - 1.0 || cy > botRow.y1 + 1.0) continue;
          }
        }
        if (matchedPathsByPage[d.page]?.contains(d.path) ?? false) {
          matchedDraws.add(d);
        } else {
          normalDraws.add(d);
        }
      }

      if (normalDraws.isNotEmpty) {
        paintPassage(canvas, layout, pageMap, baseInk, draws: normalDraws);
      }
      if (matchedDraws.isNotEmpty) {
        paintPassage(canvas, layout, pageMap, greenInk, draws: matchedDraws);
      }

      return (
        picture: recorder.endRecording(),
        width: layout.width,
        height: sliceHeight,
        key: _bakeKey(m, maxWidth, baseInk, greenInk),
      );
    } finally {
      passage.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = widget.colors;
    final Color baseInk = c.text.withValues(alpha: 0.85);
    final Color greenInk = c.green;

    return LayoutBuilder(
      builder: (context, constraints) {
        final double maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 280.0;
        final key = _bakeKey(widget.match, maxWidth, baseInk, greenInk);
        final baked = _baked;
        final failed = _failedKey == key;
        if (baked?.key != key && !failed) _scheduleLoad(key, maxWidth);

        if (baked == null || baked.key != key) {
          final arabic = AppState.instance.isArabic;
          return SizedBox(
            height: _lineHeightPx * 1.8,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                failed
                    ? (arabic
                          ? 'معاينة الآية غير متاحة'
                          : 'Verse preview unavailable')
                    : (arabic
                          ? 'جارٍ تحميل معاينة الآية…'
                          : 'Loading verse preview…'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          );
        }

        return SizedBox(
          width: double.infinity,
          child: Align(
            alignment: Alignment.centerRight,
            child: CustomPaint(
              size: ui.Size(baked.width, baked.height),
              painter: _QvpPassagePicturePainter(baked.picture),
            ),
          ),
        );
      },
    );
  }
}

class _QvpPassagePicturePainter extends CustomPainter {
  final ui.Picture picture;

  const _QvpPassagePicturePainter(this.picture);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(picture);
  }

  @override
  bool shouldRepaint(_QvpPassagePicturePainter oldDelegate) =>
      oldDelegate.picture != picture;
}

class _VoiceWaveBarsPainter extends CustomPainter {
  final int count;
  final double baseHeight;
  final double maxHeight;
  final Animation<double> animation;
  final Color color;

  _VoiceWaveBarsPainter({
    required this.count,
    required this.baseHeight,
    required this.maxHeight,
    required this.animation,
    required this.color,
  }) : super(repaint: animation);

  static final Paint _paint = Paint()..style = PaintingStyle.fill;
  static const Radius _barRadius = Radius.circular(2);

  @override
  void paint(Canvas canvas, Size size) {
    _paint.color = color;

    const double barWidth = 3.0;
    const double margin = 2.0;
    final double step = barWidth + (margin * 2);
    final double totalWidth = count * step;
    double startX = (size.width - totalWidth) / 2 + margin;
    final double centerY = size.height / 2;

    for (int i = 0; i < count; i++) {
      final double h =
          (baseHeight +
                  (maxHeight - baseHeight) *
                      math.sin((animation.value * math.pi) + (i * 0.7)).abs())
              .clamp(baseHeight, maxHeight);

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(startX, centerY - (h / 2), barWidth, h),
        _barRadius,
      );
      canvas.drawRRect(rect, _paint);
      startX += step;
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWaveBarsPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.count != count;
  }
}

/// Countdown caption that rebuilds only when the whole second changes.
class _CountdownLabel extends StatefulWidget {
  final AnimationController controller;
  final int graceSeconds;
  final bool paused;
  final bool isArabic;
  final ThemeColors colors;

  const _CountdownLabel({
    required this.controller,
    required this.graceSeconds,
    required this.paused,
    required this.isArabic,
    required this.colors,
  });

  @override
  State<_CountdownLabel> createState() => _CountdownLabelState();
}

class _CountdownLabelState extends State<_CountdownLabel> {
  int _seconds = 1;

  @override
  void initState() {
    super.initState();
    _seconds = _remaining;
    widget.controller.addListener(_onTick);
  }

  @override
  void didUpdateWidget(covariant _CountdownLabel old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onTick);
      widget.controller.addListener(_onTick);
    }
    _seconds = _remaining;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTick);
    super.dispose();
  }

  int get _remaining => ((1.0 - widget.controller.value) * widget.graceSeconds)
      .ceil()
      .clamp(1, widget.graceSeconds);

  /// Fires every frame; only the whole-second change triggers a rebuild.
  void _onTick() {
    final int next = _remaining;
    if (next != _seconds && mounted) setState(() => _seconds = next);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = widget.colors;
    if (widget.paused) {
      return Text(
        widget.isArabic ? 'موقوف' : 'Paused',
        style: AppType.micro.copyWith(color: c.text.withValues(alpha: 0.85)),
      );
    }
    return Text(
      widget.isArabic ? 'الانتقال: ${_seconds}ث' : 'Jump: ${_seconds}s',
      // Counts down every second: tabular figures keep the label still.
      style: AppType.micro.copyWith(
        color: c.primary,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Countdown track drawn straight from the controller, direction-aware.
class _CountdownTrackPainter extends CustomPainter {
  final Animation<double> animation;
  final ThemeColors colors;
  final bool isRtl;

  _CountdownTrackPainter(
    this.animation, {
    required this.colors,
    required this.isRtl,
  }) : super(repaint: animation);

  static final Paint _paint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final Radius radius = Radius.circular(size.height / 2);
    _paint.color = colors.surfaceVariant;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, radius),
      _paint,
    );

    final double fraction = (1.0 - animation.value).clamp(0.0, 1.0);
    if (fraction <= 0) return;

    final double width = size.width * fraction;
    _paint.color = colors.primary;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(isRtl ? size.width - width : 0, 0, width, size.height),
        radius,
      ),
      _paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CountdownTrackPainter old) =>
      old.colors != colors || old.isRtl != isRtl;
}

/// Two breathing halos behind the microphone, painted straight from the
/// controller so the pulse costs zero widget rebuilds.
class _PulseHaloPainter extends CustomPainter {
  final Animation<double> animation;
  final Color color;

  _PulseHaloPainter(this.animation, this.color) : super(repaint: animation);

  static final Paint _paint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = animation.value;
    final Offset center = size.center(Offset.zero);

    void halo(double diameter, double growth, double alpha) {
      _paint.color = color.withValues(alpha: alpha * (1.0 - t));
      canvas.drawCircle(center, (diameter * (1.0 + t * growth)) / 2, _paint);
    }

    halo(88, 0.16, 0.08);
    halo(74, 0.08, 0.14);
  }

  @override
  bool shouldRepaint(covariant _PulseHaloPainter old) => old.color != color;
}
