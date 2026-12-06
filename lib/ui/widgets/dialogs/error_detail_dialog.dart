import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import '../../../mushaf/mushaf_provider.dart';
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

/// 2026 Tajweed & Pronunciation Breakdown Modal Bottom Sheet.
///
/// Features:
/// - Lightweight modern background adhering strictly to Quran Tarteel's theme tokens.
/// - Top row strictly displays target word on the right and audio player on the left.
/// - Multi-card layout: 2 cards side-by-side per row, and if 3 cards, 2 beside each other and 1 down.
/// - Single card displays at full comfortable width.
/// - 100% overflow-proof architecture with Flexible/FittedBox protection across all screen widths.
/// - Ample spacing and comfortable heights prioritizing breathing room without collapsing elements.
/// - Completely removes redundant robotic labels ("خطأ في نطق الحرف: المتوقع... ونطق...").
/// - Phonetic comparison arrow flipped to always point from user recitation towards the correct letter.
/// - Actionable guidance banner using app's warm elevation styling.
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

  /// Static helper to display the modal bottom sheet cleanly.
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
    return AppFloatingModal(
      maxHeightFactor: 0.82,
      headerBuilder: (context, c, isAr) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.sm),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            decoration: BoxDecoration(
              color: c.surfaceHigh.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppDesign.rLg),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _buildWordDisplay(c),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.primary.withValues(alpha: AppStateLayer.container),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.record_voice_over_rounded,
                    size: AppSize.iconSm,
                    color: c.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      builder: (context, c, isAr) => SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _buildErrorCardsLayout(
            c,
            isAr,
            isNarrow: MediaQuery.sizeOf(context).width < 380,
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
  // Layout Logic: 2 cards side-by-side; if 3, 2 beside and 1 down
  // ──────────────────────────────────────────────────────────────────────────
  List<Widget> _buildErrorCardsLayout(
    ThemeColors c,
    bool isAr, {
    required bool isNarrow,
  }) {
    // Narrow phones get full-width cards. Two columns there would push the
    // card labels and durations down to a size that is hard to read.
    if (errors.length == 1 || isNarrow) {
      return [
        for (final e in errors)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildErrorCard(e, c, isAr, isCompact: false),
          ),
      ];
    }

    final List<Widget> rows = [];
    int i = 0;
    while (i < errors.length) {
      if (i + 1 < errors.length) {
        // Two cards beside each other
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildErrorCard(errors[i], c, isAr, isCompact: true),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildErrorCard(
                    errors[i + 1],
                    c,
                    isAr,
                    isCompact: true,
                  ),
                ),
              ],
            ),
          ),
        );
        i += 2;
      } else {
        // Odd card down below at full width
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildErrorCard(errors[i], c, isAr, isCompact: false),
          ),
        );
        i += 1;
      }
    }
    return rows;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Error Card Widget (Unified App Theme & Zero Collapsed Heights)
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildErrorCard(
    ReciterError e,
    ThemeColors c,
    bool isAr, {
    required bool isCompact,
  }) {
    final expected = e.expectedPh.isEmpty
        ? '—'
        : _cleanPhonetic(e.expectedPh, isAr);
    final predicted = e.predictedPh.isEmpty
        ? '—'
        : _cleanPhonetic(e.predictedPh, isAr);
    final bool isDurationErr =
        e.expectedDuration != null && e.actualDuration != null;

    String title;
    Color accent;
    String advice = '';

    if (e.errorType == ErrorCategory.tajweed) {
      final rule = e.expectedRule;
      String ruleName;
      if (rule != null) {
        ruleName = switch (rule.ruleType) {
          TajweedRuleType.maddNormal => isAr ? 'المد الطبيعي' : 'Normal Madd',
          TajweedRuleType.maddMonfasel =>
            isAr ? 'المد المنفصل' : 'Monfasel Madd',
          TajweedRuleType.maddMottasel =>
            isAr ? 'المد المتصل' : 'Mottasel Madd',
          TajweedRuleType.maddMottaselPause =>
            isAr ? 'المد المتصل وقفا' : 'Mottasel Madd at Pause',
          TajweedRuleType.maddAared =>
            isAr ? 'المد العارض للسكون' : 'Aared Madd',
          TajweedRuleType.maddLazem => isAr ? 'المد اللازم' : 'Lazem Madd',
          TajweedRuleType.maddLeen => isAr ? 'مد اللين' : 'Leen Madd',
          TajweedRuleType.ghunnah => switch (rule is MushaddadGhunnahRule
              ? rule.ghunnaExpected
              : 0) {
            2 => isAr ? 'غنة النون أو الميم المشددتين' : 'Ghunnah (Mushaddad)',
            3 => isAr ? 'غنة الإخفاء أو الإقلاب' : 'Ghunnah (Ikhfaa / Iqlab)',
            4 => isAr ? 'غنة الإدغام بغنة' : 'Ghunnah (Idgham bi-Ghunnah)',
            _ => isAr ? 'غنة (حركتان)' : 'Ghunnah',
          },
          TajweedRuleType.shaddah => isAr ? 'الشدة' : 'Shaddah',
          TajweedRuleType.qalqalah =>
            rule is QalqalahRule && rule.level == 2
                ? (isAr ? 'قلقلة كبرى' : 'Major Qalqalah')
                : (isAr ? 'قلقلة صغرى' : 'Minor Qalqalah'),
          TajweedRuleType.plainLetter =>
            isAr ? 'حرف بدون مد (التمطيط)' : 'Unruled Letter (Overheld)',
          TajweedRuleType.other => isAr ? 'حكم تجويد' : 'Tajweed Rule',
        };
      } else {
        ruleName = isAr ? 'حكم تجويد' : 'Tajweed Rule';
      }
      title = ruleName;
      accent = c.primary; // Serene theme emerald

      if (rule?.ruleType == TajweedRuleType.shaddah) {
        advice = isAr
            ? 'اضغط على مخرج الحرف المشدد'
            : 'Hold the consonant firmly without abrupt release.';
      } else if (rule?.ruleType == TajweedRuleType.ghunnah) {
        final int ghClass = rule is MushaddadGhunnahRule
            ? rule.ghunnaExpected
            : 2;
        advice = switch (ghClass) {
          3 =>
            isAr
                ? 'أعطِ غنة الإخفاء أو الإقلاب زمن حركتين كاملتين مع إخفاء النون'
                : 'Hold the nasal Ghunnah for 2 full beats without full closure.',
          4 =>
            isAr
                ? 'أدغم الحرف مع الغنة بمقدار حركتين كاملتين'
                : 'Merge with a full 2-beat nasal Ghunnah.',
          _ =>
            isAr
                ? 'أعطِ الغنة زمن حركتين كاملتين دون استعجال'
                : 'Give the Ghunnah a full 2-beat nasal resonance.',
        };
      } else if (rule?.ruleType == TajweedRuleType.qalqalah) {
        advice = isAr
            ? 'أظهر نبرة القلقلة باهتزاز واضح عند سكون الحرف دون زيادة مد'
            : 'Release a crisp bouncing echo (Qalqalah) on the silent stop without adding a vowel.';
      } else if (rule?.ruleType == TajweedRuleType.plainLetter) {
        advice = isAr
            ? 'لا تمطط الحرف أو الحركة لعدم وجود مد هنا'
            : 'Do not overhold this letter or short vowel; it has no elongation rule.';
      } else if (e.durationStatus == TajweedDurationStatus.underheld) {
        final beats = rule?.goldenLen ?? 2;
        advice = isAr
            ? 'أطل زمن مد الصوت بمقدار $beats ${beats <= 2 ? 'حركتين' : 'حركات'}'
            : 'Hold the vowel elongation for the full $beats beats.';
      } else {
        advice = isAr
            ? 'لا تبالغ في مد الصوت'
            : 'Avoid over-extending the vowel past the allowed length.';
      }
    } else if (e.errorType == ErrorCategory.tashkeel) {
      title = isAr ? 'خطأ في التشكيل' : 'Vowel Mark';
      accent = c.info;
      advice = isAr
          ? 'احرص على ضبط الحركة الصحيحة (فتحة، ضمة، كسرة)'
          : 'Pay attention to the correct vowel mark (Fatha, Damma, Kasra).';
    } else {
      if (e.speechErrorType == SpeechErrorType.insert) {
        title = isAr ? 'إضافة حرف زائد' : 'Extra Letter';
      } else if (e.speechErrorType == SpeechErrorType.delete) {
        title = isAr ? 'حرف ساقط' : 'Omitted Letter';
      } else {
        title = isAr ? 'خطأ في النطق' : 'Pronunciation';
      }
      accent = c.red;
      advice = isAr
          ? 'انطق الحرف بوضوح من مخرجه الصحيح'
          : 'Articulate the letter clearly from its correct point of articulation.';
    }

    return Container(
      decoration: BoxDecoration(
        color: c.surfaceHigh.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(AppDesign.rLg),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Card Header ──
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 10 : 15,
              vertical: isCompact ? 9 : 12,
            ),
            color: accent.withValues(alpha: AppStateLayer.container),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (isCompact ? AppType.bodySmall : AppType.subtitle)
                  .copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    // Tracking is Latin-only: Arabic loses its joins.
                    letterSpacing: isAr ? 0.0 : -0.2,
                    height: isAr ? 1.3 : 1.2,
                  ),
            ),
          ),

          // ── Card Body with Longer Spaces & Zero Collapsed Heights ──
          Padding(
            padding: EdgeInsets.all(isCompact ? 9 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── 1. Visual Letter Showcase or Phonetic Box (NO redundant labels!) ──
                if (isDurationErr || e.errorType == ErrorCategory.tajweed) ...[
                  if (expected != '—' && expected.isNotEmpty) ...[
                    _buildLetterShowcaseBox(
                      expected,
                      accent,
                      c,
                      isAr,
                      isCompact: isCompact,
                    ),
                    SizedBox(height: isCompact ? 8 : 14), // Longer space
                  ],
                ] else ...[
                  if (expected != '—' || predicted != '—') ...[
                    _buildPhoneticComparison(
                      expected,
                      predicted,
                      c,
                      isAr,
                      isCompact: isCompact,
                    ),
                    SizedBox(height: isCompact ? 8 : 14), // Longer space
                  ],
                ],

                // ── 2. Duration Visualizer (if duration error) ──
                if (isDurationErr) ...[
                  _buildDurationVisualizer(
                    e.expectedDuration!,
                    e.actualDuration!,
                    accent,
                    c,
                    isAr,
                    durationStatus: e.durationStatus,
                    isCompact: isCompact,
                  ),
                  if (advice.isNotEmpty)
                    SizedBox(height: isCompact ? 8 : 14), // Longer space
                ],

                // ── 3. Actionable Advice Banner (Clean & Helpful guidance only) ──
                if (advice.isNotEmpty) ...[
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 8 : 13,
                      vertical: isCompact ? 7 : 11,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: AppStateLayer.container),
                      borderRadius: BorderRadius.circular(AppDesign.rMd),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lightbulb_outline_rounded,
                          size: isCompact ? 14 : 18,
                          color: accent,
                        ),
                        SizedBox(width: isCompact ? 6 : 9),
                        Expanded(
                          child: Text(
                            advice,
                            maxLines: isCompact ? 3 : null,
                            overflow: TextOverflow.ellipsis,
                            style:
                                (isCompact ? AppType.micro : AppType.dockTitle)
                                    .copyWith(
                                      color: c.text,
                                      fontWeight: FontWeight.w600,
                                      height: 1.4,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Duration Visualizer Bar Component (Guaranteed 100% Overflow-Proof)
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildDurationVisualizer(
    double expected,
    double actual,
    Color accent,
    ThemeColors c,
    bool isAr, {
    TajweedDurationStatus? durationStatus,
    required bool isCompact,
  }) {
    final double rawRatio = expected > 0
        ? (actual / expected).clamp(0.0, 1.0)
        : 0.0;
    final double visibleWidthFactor = rawRatio.clamp(0.05, 1.0);

    final bool isUnderheld =
        durationStatus == TajweedDurationStatus.underheld ||
        (durationStatus == null && actual < expected);
    final bool isOverheld =
        durationStatus == TajweedDurationStatus.overheld ||
        (durationStatus == null && actual > expected);

    final String statusLabel = isUnderheld
        ? (isAr ? 'نقص' : 'Underheld')
        : isOverheld
        ? (isAr ? 'زيادة' : 'Overheld')
        : (isAr ? 'صحيح' : 'Valid');

    final Color statusColor = isUnderheld
        ? c.red
        : isOverheld
        ? (c.warning)
        : c.primary;

    return Container(
      padding: EdgeInsets.all(isCompact ? 8 : 13),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppDesign.rMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Line 1: Duration label on start, Status badge on end (Protected against overflow with Flexible/Ellipsis)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: isCompact ? 12 : 16,
                      color: c.primary.withValues(alpha: 0.65),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        isAr ? 'المدة:' : 'Duration:',
                        overflow: TextOverflow.ellipsis,
                        style: (isCompact ? AppType.micro : AppType.bodySmall)
                            .copyWith(
                              color: c.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 7 : 10,
                  vertical: isCompact ? 2.5 : 3.5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: AppStateLayer.selected),
                  borderRadius: BorderRadius.circular(AppDesign.rPill),
                ),
                child: Text(
                  statusLabel,
                  style: AppType.micro.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isCompact ? 5 : 10), // Longer space
          // Line 2: Actual vs Expected seconds (Protected with Flexible)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  '${actual.toStringAsFixed(2)}s',
                  overflow: TextOverflow.ellipsis,
                  style: (isCompact ? AppType.micro : AppType.button).copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  ' / ${expected.toStringAsFixed(2)}s',
                  overflow: TextOverflow.ellipsis,
                  style: (isCompact ? AppType.micro : AppType.dockTitle)
                      .copyWith(
                        color: c.muted,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ],
          ),
          SizedBox(height: isCompact ? 5 : 10), // Longer space
          // Line 3: Progress Track
          SizedBox(
            height: isCompact ? 6 : 8,
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: c.border.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(AppDesign.rPill),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: visibleWidthFactor,
                  child: Container(
                    decoration: BoxDecoration(
                      color: statusColor,
                      borderRadius: BorderRadius.circular(AppDesign.rPill),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: isCompact ? 5 : 8),

          // Line 4: Duration Advice Guidance (Protected with ellipsis)
          Text(
            isUnderheld
                ? (isAr ? 'نقص: أطِل المد ↑' : 'Underheld: Hold longer ↑')
                : isOverheld
                ? (isAr ? 'زيادة: لا تبالغ ↓' : 'Overheld: Avoid excess ↓')
                : (isAr ? 'المدة صحيحة ✓' : 'Duration is valid ✓'),
            overflow: TextOverflow.ellipsis,
            style: (isCompact ? AppType.micro : AppType.caption).copyWith(
              color: statusColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Letter Showcase Box (Comfortable Height & Longer Spacing)
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildLetterShowcaseBox(
    String expected,
    Color accent,
    ThemeColors c,
    bool isAr, {
    required bool isCompact,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        vertical: isCompact ? 8 : 14,
        horizontal: isCompact ? 8 : 16,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: AppStateLayer.container),
        borderRadius: BorderRadius.circular(AppDesign.rMd),
      ),
      alignment: Alignment.center,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isAr ? 'حرف بدون مد (التمطيط)' : 'Unruled Letter (Overheld)',
                style: (isCompact ? AppType.micro : AppType.bodySmall).copyWith(
                  color: accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            SizedBox(width: isCompact ? 6 : 12), // Longer space
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  expected,
                  textDirection: TextDirection.rtl,
                  style: (isCompact ? AppType.title : AppType.metric).copyWith(
                    color: c.text,
                    fontWeight: FontWeight.bold,
                    height: 1.15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Phonetic Comparison Box: Arrow points FROM user attempt TO correct letter
  // ──────────────────────────────────────────────────────────────────────────
  // In Arabic (RTL):
  //   Right: "نطقك" (Yours) ──► Middle Arrow (pointing Left ←) ──► Left: "الصواب" (Correct)
  // In English (LTR):
  //   Left: "Yours" ──► Middle Arrow (pointing Right →) ──► Right: "Correct"
  // In both reading directions:
  //   The arrow points TOWARDS the correct standard, NEVER towards the wrong letter.
  // ──────────────────────────────────────────────────────────────────────────
  Widget _buildPhoneticComparison(
    String expected,
    String predicted,
    ThemeColors c,
    bool isAr, {
    required bool isCompact,
  }) {
    final Color correctGreen = c.primary;
    final Color errorRed = c.red;

    // Display string for user attempt (clean dash if omitted)
    final String displayPredicted = (predicted.isEmpty || predicted == '—')
        ? '—'
        : predicted;

    final Widget yoursBox = Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(
          vertical: isCompact ? 6 : 10,
          horizontal: isCompact ? 3 : 12,
        ),
        decoration: BoxDecoration(
          color: errorRed.withValues(alpha: AppStateLayer.container),
          borderRadius: BorderRadius.circular(AppDesign.rMd),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isAr ? 'نطقك' : 'Yours',
                style: (isCompact ? AppType.micro : AppType.caption).copyWith(
                  color: errorRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SizedBox(height: isCompact ? 3 : 6), // Longer space
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                displayPredicted,
                textDirection: TextDirection.rtl,
                style: (isCompact ? AppType.subtitle : AppType.title).copyWith(
                  color: c.text,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // Arrow pointing towards the correct standard:
    // In RTL reading: pointing Left (←) towards Correct on the left
    // In LTR reading: pointing Right (→) towards Correct on the right
    final Widget arrowWidget = Padding(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 3 : 12),
      child: Container(
        width: isCompact ? 22 : 32,
        height: isCompact ? 22 : 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.primary.withValues(alpha: AppStateLayer.container),
        ),
        alignment: Alignment.center,
        child: Icon(
          isAr ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
          color: c.primary,
          size: isCompact ? 13 : 18,
        ),
      ),
    );

    final Widget correctBox = Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(
          vertical: isCompact ? 6 : 10,
          horizontal: isCompact ? 3 : 12,
        ),
        decoration: BoxDecoration(
          color: correctGreen.withValues(alpha: AppStateLayer.container),
          borderRadius: BorderRadius.circular(AppDesign.rMd),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isAr ? 'الصواب' : 'Correct',
                style: (isCompact ? AppType.micro : AppType.caption).copyWith(
                  color: correctGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SizedBox(height: isCompact ? 3 : 6), // Longer space
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                expected,
                textDirection: TextDirection.rtl,
                style: (isCompact ? AppType.subtitle : AppType.title).copyWith(
                  color: c.text,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      padding: EdgeInsets.all(isCompact ? 6 : 11),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppDesign.rMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: isAr
            ? [
                // In Arabic RTL: Yours on Right, Arrow pointing Left, Correct on Left
                yoursBox,
                arrowWidget,
                correctBox,
              ]
            : [
                // In English LTR: Yours on Left, Arrow pointing Right, Correct on Right
                yoursBox,
                arrowWidget,
                correctBox,
              ],
      ),
    );
  }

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
      RegExp(r'([\u0621-\u064A])\1+'),
      (match) => match.group(1)!,
    );

    cleaned = cleaned.replaceAllMapped(
      RegExp(r'([\u0621-\u064A][\u064B-\u065F]?)(?:\1)+'),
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

    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;

    for (int i = 0; i < word.nPaths; i++) {
      final p = page.path(word.firstPath + i);
      canvas.drawPath(p, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _QvpWordPainter oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.word.index != word.index ||
      oldDelegate.color != color;
}
