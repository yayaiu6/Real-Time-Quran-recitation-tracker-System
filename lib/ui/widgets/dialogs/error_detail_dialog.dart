import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import '../../../mushaf/mushaf_provider.dart';
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

/// Tajweed & pronunciation breakdown dialog.
///
/// Layout & visual contract:
/// - Clean, box-free word header with subtle divider.
/// - Single card stays compact (sized naturally to its content).
/// - Paired cards sit in an [IntrinsicHeight] row so both cards share the
///   exact same height and aligned internal sections with zero text overflows.
/// - Card titles show only the Tajweed rule / error name.
/// - Soft, eye-comfortable surfaces that keep focus on the letter and error.
class ErrorDetailDialog extends StatelessWidget {
  final String word;
  final List<ReciterError> errors;
  final int? surah;
  final int? ayah;
  final int? wordIndex;

  const ErrorDetailDialog({
    super.key,
    required this.word,
    required this.errors,
    this.surah,
    this.ayah,
    this.wordIndex,
  });

  static const double _focusHeight = 60;
  static const double _detailHeight = 56;
  static const double _rowGap = 10;

  /// Static helper to display the modal dialog cleanly.
  static void show(
    BuildContext context, {
    required String word,
    required List<ReciterError> errors,
    int? surah,
    int? ayah,
    int? wordIndex,
  }) {
    if (errors.isEmpty) return;
    showDialog(
      context: context,
      barrierColor: DialogTokens.barrierColor,
      barrierDismissible: true,
      builder: (_) => ErrorDetailDialog(
        word: word,
        errors: errors,
        surah: surah,
        ayah: ayah,
        wordIndex: wordIndex,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.05,
      child: AppFloatingModal(
        maxHeightFactor: 0.80,
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          0,
          AppSpace.lg,
          AppSpace.lg,
        ),
        headerBuilder: (context, c, isAr) => Padding(
          padding: const EdgeInsetsDirectional.only(
            start: 28,
            top: 2,
            bottom: 2,
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: _buildWordDisplay(c),
              ),
            ),
          ),
        ),
        builder: (context, c, isAr) => SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(top: AppSpace.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Divider(
                height: 1,
                thickness: 1,
                color: c.border.withValues(alpha: 0.3),
              ),
              const SizedBox(height: AppSpace.md),
              ..._buildRows(c, isAr),
            ],
          ),
        ),
      ),
    );
  }

  /// Renders the target word using the authentic QVP Medina Mushaf vector glyphs
  /// when available, falling back gracefully to Cairo typography.
  Widget _buildWordDisplay(ThemeColors c) {
    if (surah != null && ayah != null && wordIndex != null) {
      final pageNum = MushafProvider.instance.getPageForAyah(surah!, ayah!);
      if (pageNum != null) {
        final page = MushafProvider.instance.getCachedPage(pageNum);
        if (page != null && !page.isDisposed) {
          for (final w in page.words) {
            if (w.surah == surah &&
                w.ayah == ayah &&
                (w.word - 1) == wordIndex) {
              return QvpWordWidget(
                page: page,
                word: w,
                color: c.text,
                height: 44,
              );
            }
          }
        }
      }
    }

    return Text(
      word,
      textDirection: TextDirection.rtl,
      overflow: TextOverflow.ellipsis,
      style: AppType.display.copyWith(
        color: c.text,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Rows: 1 card compact full width; 2 side by side inside IntrinsicHeight so
  // both cards always match height and align their internal sections.
  // ──────────────────────────────────────────────────────────────────────────
  List<Widget> _buildRows(ThemeColors c, bool isAr) {
    final List<Widget> rows = [];
    for (var i = 0; i < errors.length; i += 2) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: _rowGap));
      if (i + 1 < errors.length) {
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _buildCard(errors[i], c, isAr, compact: true)),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildCard(errors[i + 1], c, isAr, compact: true),
                ),
              ],
            ),
          ),
        );
      } else {
        rows.add(_buildCard(errors[i], c, isAr, compact: false));
      }
    }
    return rows;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // One error card — four fixed slots, nothing can grow or overflow.
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildCard(
    ReciterError e,
    ThemeColors c,
    bool isAr, {
    required bool compact,
  }) {
    final String expected = e.expectedPh.isEmpty
        ? '—'
        : _cleanPhonetic(e.expectedPh, isAr);
    final String predicted = e.predictedPh.isEmpty
        ? '—'
        : _cleanPhonetic(e.predictedPh, isAr);
    final bool isDurationErr =
        e.expectedDuration != null && e.actualDuration != null;

    final String title;
    final Color accent;
    String advice = '';

    if (e.errorType == ErrorCategory.tajweed) {
      final rule = e.expectedRule;
      // Title is only the rule name — nothing else.
      title = rule == null
          ? (isAr ? 'حكم تجويد' : 'Tajweed rule')
          : switch (rule.ruleType) {
              TajweedRuleType.maddNormal =>
                isAr ? 'المد الطبيعي' : 'Normal madd',
              TajweedRuleType.maddMonfasel =>
                isAr ? 'المد المنفصل' : 'Monfasel madd',
              TajweedRuleType.maddMottasel =>
                isAr ? 'المد المتصل' : 'Mottasel madd',
              TajweedRuleType.maddMottaselPause =>
                isAr ? 'المد المتصل وقفاً' : 'Mottasel at pause',
              TajweedRuleType.maddAared =>
                isAr ? 'مد عارض للسكون' : 'Aared madd',
              TajweedRuleType.maddLazem => isAr ? 'المد اللازم' : 'Lazem madd',
              TajweedRuleType.maddLeen => isAr ? 'مد اللين' : 'Leen madd',
              TajweedRuleType.ghunnah => isAr ? 'الغنة' : 'Ghunnah',
              TajweedRuleType.shaddah => isAr ? 'الشدة' : 'Shaddah',
              TajweedRuleType.qalqalah => isAr ? 'القلقلة' : 'Qalqalah',
              TajweedRuleType.plainLetter =>
                isAr ? 'تمطيط زائد' : 'Overheld letter',
              TajweedRuleType.other => isAr ? 'حكم تجويد' : 'Tajweed rule',
            };
      accent = c.primary;

      if (rule?.ruleType == TajweedRuleType.shaddah) {
        advice = isAr ? 'اضغط الحرف المشدد' : 'Hold doubled letter';
      } else if (rule?.ruleType == TajweedRuleType.ghunnah) {
        final int ghClass = rule is MushaddadGhunnahRule
            ? rule.ghunnaExpected
            : 2;
        advice = switch (ghClass) {
          3 => isAr ? 'غنّ حركتين مع الإخفاء' : '2-beat ghunnah + hide',
          4 => isAr ? 'أدغم بغنة حركتين' : 'Merge + 2-beat ghunnah',
          _ => isAr ? 'غنّ حركتين كاملتين' : 'Full 2-beat ghunnah',
        };
      } else if (rule?.ruleType == TajweedRuleType.qalqalah) {
        advice = isAr ? 'اقلقِل الحرف الساكن' : 'Echo stopped letter';
      } else if (rule?.ruleType == TajweedRuleType.plainLetter) {
        advice = isAr ? 'لا تمدّ هذا الحرف' : "Don't stretch letter";
      } else if (e.durationStatus == TajweedDurationStatus.underheld) {
        final beats = rule?.goldenLen ?? 2;
        advice = isAr ? 'أطِل المد $beats حركات' : 'Hold for $beats beats';
      } else {
        advice = isAr ? 'خفّف المد' : 'Shorten the madd';
      }
    } else if (e.errorType == ErrorCategory.tashkeel) {
      title = isAr ? 'التشكيل' : 'Tashkeel';
      accent = c.info;
      advice = isAr ? 'اضبط حركة الحرف' : 'Check vowel mark';
    } else {
      title = switch (e.speechErrorType) {
        SpeechErrorType.insert => isAr ? 'حرف زائد' : 'Extra letter',
        SpeechErrorType.delete => isAr ? 'حرف ساقط' : 'Missing letter',
        SpeechErrorType.replace => isAr ? 'خطأ نطق' : 'Pronunciation',
      };
      accent = c.red;
      advice = isAr ? 'انطق الحرف من مخرجه' : 'Articulate from makhraj';
    }

    final bool hasDetail;
    final Widget detail;
    if (isDurationErr) {
      hasDetail = true;
      detail = _buildDurationMeter(
        e.expectedDuration!,
        e.actualDuration!,
        c,
        isAr,
        durationStatus: e.durationStatus,
      );
    } else if (expected != '—' &&
        (e.errorType != ErrorCategory.tajweed ||
            (predicted != '—' && predicted != expected))) {
      hasDetail = true;
      detail = _buildComparison(expected, predicted, c, isAr, compact: compact);
    } else {
      hasDetail = false;
      detail = const SizedBox.shrink();
    }

    return Container(
      decoration: BoxDecoration(
        color: c.surfaceHigh.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: c.border.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 3,
            color: accent.withValues(alpha: 0.85),
          ),
          if (compact)
            Expanded(
              child: _buildCardBody(
                c: c,
                isAr: isAr,
                compact: compact,
                accent: accent,
                title: title,
                expected: expected,
                advice: advice,
                hasDetail: hasDetail,
                detail: detail,
              ),
            )
          else
            _buildCardBody(
              c: c,
              isAr: isAr,
              compact: compact,
              accent: accent,
              title: title,
              expected: expected,
              advice: advice,
              hasDetail: hasDetail,
              detail: detail,
            ),
        ],
      ),
    );
  }

  Widget _buildCardBody({
    required ThemeColors c,
    required bool isAr,
    required bool compact,
    required Color accent,
    required String title,
    required String expected,
    required String advice,
    required bool hasDetail,
    required Widget detail,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 11 : 14,
        10,
        compact ? 11 : 14,
        11,
      ),
      child: Column(
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── 1. Rule / error name only (never truncates with ...) ──
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      title,
                      maxLines: 1,
                      textScaler: TextScaler.noScaling,
                      style: AppType.bodySmall.copyWith(
                        fontSize: 13,
                        height: 1.25,
                        color: c.text,
                        fontWeight: FontWeight.w700,
                        // Tracking is Latin-only: Arabic loses its joins.
                        letterSpacing: isAr ? 0.0 : -0.1,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── 2. Target letter focus ──
          SizedBox(
            height: _focusHeight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: accent.withValues(alpha: 0.14)),
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  expected,
                  maxLines: 1,
                  textDirection: TextDirection.rtl,
                  style: AppType.metric.copyWith(
                    fontSize: compact ? 30 : 34,
                    color: expected == '—' ? c.muted : c.text,
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                  textScaler: TextScaler.noScaling,
                ),
              ),
            ),
          ),

          // ── 3. Duration meter or yours → correct ──
          if (hasDetail || compact) ...[
            const SizedBox(height: 10),
            SizedBox(height: _detailHeight, child: detail),
          ],

          if (advice.isNotEmpty) ...[
            if (compact) const Spacer() else const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 13,
                  color: accent,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    advice,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.micro.copyWith(
                      fontSize: 11.5,
                      color: c.textSecondary,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Duration meter — numbers + status pill, slim bar. Fixed 50dp slot.
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildDurationMeter(
    double expected,
    double actual,
    ThemeColors c,
    bool isAr, {
    TajweedDurationStatus? durationStatus,
  }) {
    final double ratio = expected > 0
        ? (actual / expected).clamp(0.0, 1.0)
        : 0.0;
    final bool isUnderheld =
        durationStatus == TajweedDurationStatus.underheld ||
        (durationStatus == null && actual < expected);
    final bool isOverheld =
        durationStatus == TajweedDurationStatus.overheld ||
        (durationStatus == null && actual > expected);
    final String statusLabel = isUnderheld
        ? (isAr ? 'نقص' : 'Short')
        : isOverheld
        ? (isAr ? 'زيادة' : 'Long')
        : (isAr ? 'صحيح' : 'Valid');
    final Color statusColor = isUnderheld
        ? c.red
        : isOverheld
        ? c.warning
        : c.primary;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, size: 12, color: c.muted),
                    const SizedBox(width: 4),
                    Text(
                      '${actual.toStringAsFixed(2)}s',
                      style: AppType.bodySmall.copyWith(
                        fontSize: 12,
                        height: 1.15,
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      ' / ${expected.toStringAsFixed(2)}s',
                      style: AppType.bodySmall.copyWith(
                        fontSize: 11.5,
                        height: 1.15,
                        color: c.muted,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: AppStateLayer.selected),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                statusLabel,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: AppType.micro.copyWith(
                  fontSize: 10,
                  height: 1.0,
                  color: statusColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 6,
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: c.border.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              FractionallySizedBox(
                widthFactor: ratio.clamp(0.06, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Yours → correct comparison. Arrow points towards the correct letter.
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildComparison(
    String expected,
    String predicted,
    ThemeColors c,
    bool isAr, {
    required bool compact,
  }) {
    Widget cell(String label, String value, Color color) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: AppStateLayer.container),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: color.withValues(alpha: 0.18)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: TextScaler.noScaling,
              style: AppType.micro.copyWith(
                fontSize: 9.5,
                height: 1.05,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    maxLines: 1,
                    textDirection: TextDirection.rtl,
                    textScaler: TextScaler.noScaling,
                    style: AppType.subtitle.copyWith(
                      fontSize: compact ? 16 : 18,
                      height: 1.15,
                      color: c.text,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: cell(isAr ? 'نطقك' : 'Yours', predicted, c.red)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Center(
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: c.primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isAr ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                size: 13,
                color: c.primary,
              ),
            ),
          ),
        ),
        Expanded(child: cell(isAr ? 'الصواب' : 'Correct', expected, c.primary)),
      ],
    );
  }

  static final RegExp _dedupeLetterRe = RegExp(r'([\u0621-\u064A])\1+');
  static final RegExp _dedupeSyllableRe = RegExp(
    r'([\u0621-\u064A][\u064B-\u065F]?)(?:\1)+',
  );

  // ──────────────────────────────────────────────────────────────────────────
  // Phonetic Sanitizer Helper
  // ──────────────────────────────────────────────────────────────────────────
  static String _cleanPhonetic(String input, [bool isAr = true]) {
    if (input.isEmpty) return input;
    final s = input.trim();

    // Direct token mapping (tokens.txt)
    switch (s) {
      case 'a':
        return isAr ? 'فتحة' : 'Fathah';
      case 'i':
        return isAr ? 'كسرة' : 'Kasrah';
      case 'u':
        return isAr ? 'ضمة' : 'Dammah';
      case 'aa':
        return isAr ? 'ا' : 'Alif';
      case 'ii':
        return isAr ? 'ي' : 'Yaa';
      case 'uu':
        return isAr ? 'و' : 'Waaw';
      case 'ں':
        return isAr ? 'غنة' : 'Ghunnah';
    }

    // Consonant + short vowel (e.g. ba -> بَ, bi -> بِ, bu -> بُ)
    if (s.length == 2) {
      final c = s[0], v = s[1];
      if (v == 'a') return '$c\u064E';
      if (v == 'i') return '$c\u0650';
      if (v == 'u') return '$c\u064F';
    }

    // Consonant + madd (e.g. baa -> با, bii -> بي, buu -> بو)
    if (s.length == 3) {
      final c = s[0], m = s.substring(1);
      if (m == 'aa') return '$c\u0627';
      if (m == 'ii') return '$c\u064A';
      if (m == 'uu') return '$c\u0648';
    }

    String cleaned = s
        .replaceAll('aa', '\u0627')
        .replaceAll('ii', '\u064A')
        .replaceAll('uu', '\u0648')
        .replaceAll('a', '\u064E')
        .replaceAll('i', '\u0650')
        .replaceAll('u', '\u064F')
        .replaceAll('\u06e5', 'و')
        .replaceAll('\u06e6', 'ي')
        .replaceAll('\u06ba', 'ن')
        .replaceAll('\u06fe', 'م')
        .replaceAll('\u0687', '')
        .replaceAll('ڇ', '')
        .replaceAll('ۜ', '')
        .replaceAll('۪', '')
        .replaceAll('ؙ', '')
        .replaceAll('ٲ', 'أ')
        .replaceAll('\u0640', '')
        .replaceAll('\u200B', '')
        .replaceAll('\u200C', '')
        .replaceAll('\u200D', '');

    cleaned = cleaned.replaceAllMapped(
      _dedupeLetterRe,
      (match) => match.group(1)!,
    );

    cleaned = cleaned.replaceAllMapped(
      _dedupeSyllableRe,
      (match) => match.group(1)!,
    );

    return cleaned.trim();
  }
}

// ────────────────────────────────────────────────────────────────────────────
// QVP Vector Word Display Widget (Authentic Medina Mushaf Vector Rendering)
// ────────────────────────────────────────────────────────────────────────────
class QvpWordWidget extends StatelessWidget {
  final QvpPage page;
  final QvpWordInfo word;
  final Color color;
  final double height;

  const QvpWordWidget({
    super.key,
    required this.page,
    required this.word,
    required this.color,
    this.height = 44,
  });

  @override
  Widget build(BuildContext context) {
    final double wordW = word.x1 - word.x0;
    final double wordH = word.y1 - word.y0;
    if (wordW <= 0 || wordH <= 0) {
      return const SizedBox.shrink();
    }

    final double aspect = wordW / wordH;
    final double targetWidth = height * aspect;

    return SizedBox(
      height: height,
      width: targetWidth,
      child: CustomPaint(
        painter: _QvpWordPainter(page: page, word: word, color: color),
      ),
    );
  }
}

class _QvpWordPainter extends CustomPainter {
  final QvpPage page;
  final QvpWordInfo word;
  final Color color;

  _QvpWordPainter({
    required this.page,
    required this.word,
    required this.color,
  });

  static final Paint _wordPaint = Paint()..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Size size) {
    final double wordW = word.x1 - word.x0;
    final double wordH = word.y1 - word.y0;
    if (wordW <= 0 || wordH <= 0) return;

    final double scale = math.min(size.width / wordW, size.height / wordH);
    final double dx = (size.width - wordW * scale) / 2 - word.x0 * scale;
    final double dy = (size.height - wordH * scale) / 2 - word.y0 * scale;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);

    _wordPaint.color = color;

    for (int i = 0; i < word.nPaths; i++) {
      final p = page.path(word.firstPath + i);
      canvas.drawPath(p, _wordPaint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _QvpWordPainter oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.word.index != word.index ||
      oldDelegate.color != color;
}
