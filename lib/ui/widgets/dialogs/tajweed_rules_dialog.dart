import 'package:flutter/material.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show TajweedConfig;
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

// ══════════════════════════════════════════════════════════════════════════════
// TAJWEED VERIFICATION RULES MODAL DIALOG
// ══════════════════════════════════════════════════════════════════════════════

/// Ultra-lightweight modal dialog for toggling Tajweed verification rules.
///
/// Fingerprint:
/// - Built on [AppDialog] and [DialogTokens] for consistent modal styling.
/// - Live "n of 6 active" gold meter, select-all pill, and gold gradient rows.
class TajweedRulesDialog extends StatefulWidget {
  const TajweedRulesDialog({super.key});

  /// Displays the Tajweed rules dialog modally.
  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: DialogTokens.barrierColor,
      builder: (_) => const TajweedRulesDialog(),
    );
  }

  @override
  State<TajweedRulesDialog> createState() => _TajweedRulesDialogState();
}

class _TajweedRulesDialogState extends State<TajweedRulesDialog> {
  late TajweedConfig _config;

  static const _rules = [
    ('checkTashkeel', 'التشكيل والحركات', 'Tashkeel (Diacritics)'),
    ('checkLetterSwap', 'مخارج الحروف', 'Makharij & Letters'),
    ('checkMadd', 'المدود', 'Madd (Elongations)'),
    ('checkGhunnah', 'الغنة', 'Ghunnah (Nasalization)'),
    ('checkQalqalah', 'القلقلة', 'Qalqalah (Echo)'),
    ('checkShaddah', 'الشدة', 'Shaddah (Gemination)'),
  ];

  @override
  void initState() {
    super.initState();
    _config = AppState.instance.tajweedConfig;
  }

  bool _isChecked(String key) => switch (key) {
        'checkMadd' => _config.checkMadd,
        'checkTashkeel' => _config.checkTashkeel,
        'checkGhunnah' => _config.checkGhunnah,
        'checkShaddah' => _config.checkShaddah,
        'checkQalqalah' => _config.checkQalqalah,
        _ => _config.checkLetterSwap,
      };

  void _toggle(String key) {
    setState(() {
      _config = switch (key) {
        'checkMadd' => _config.copyWith(checkMadd: !_config.checkMadd),
        'checkTashkeel' =>
          _config.copyWith(checkTashkeel: !_config.checkTashkeel),
        'checkGhunnah' => _config.copyWith(checkGhunnah: !_config.checkGhunnah),
        'checkShaddah' => _config.copyWith(checkShaddah: !_config.checkShaddah),
        'checkQalqalah' =>
          _config.copyWith(checkQalqalah: !_config.checkQalqalah),
        _ => _config.copyWith(checkLetterSwap: !_config.checkLetterSwap),
      };
    });
  }

  bool get _allSelected =>
      _config.checkMadd &&
      _config.checkTashkeel &&
      _config.checkGhunnah &&
      _config.checkShaddah &&
      _config.checkQalqalah &&
      _config.checkLetterSwap;

  void _toggleAll() {
    setState(() {
      final selectAll = !_allSelected;
      _config = _config.copyWith(
        checkMadd: selectAll,
        checkTashkeel: selectAll,
        checkGhunnah: selectAll,
        checkShaddah: selectAll,
        checkQalqalah: selectAll,
        checkLetterSwap: selectAll,
      );
    });
  }

  void _onDone() {
    final app = AppState.instance;
    app.setTajweedConfig(_config);
    if (!_config.isAnyCheckEnabled) {
      app.setMode(AppMode.wordChecker);
      app.dismissTajweedBanner();
    } else {
      app.setMode(AppMode.tajweed);
      app.showTajweedBanner();
    }
    Navigator.of(context).pop();
  }

  void _onTurnOff() {
    final app = AppState.instance;
    app.setMode(AppMode.wordChecker);
    app.dismissTajweedBanner();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isAr = app.isArabic;
    final isDark = app.isDarkMode;
    final allSelected = _allSelected;
    final isTajweedActive = app.currentMode == AppMode.tajweed;
    final int activeCount = _rules.where((r) => _isChecked(r.$1)).length;

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: AppDialog(
        maxWidth: 370,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        title: isAr ? 'أحكام التجويد' : 'Tajweed Rules',
        titleFontSize: 15.0,
        primaryAction: AppDialogActionItem(
          label: isAr ? 'تم' : 'Done',
          onPressed: _onDone,
        ),
        secondaryAction: isTajweedActive
            ? AppDialogActionItem(
                label: isAr ? 'إيقاف التجويد' : 'Turn Off',
                isDestructive: true,
                onPressed: _onTurnOff,
              )
            : AppDialogActionItem(
                label: isAr ? 'إلغاء' : 'Cancel',
                onPressed: () => Navigator.of(context).pop(),
              ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 6),
            // ── Live meter + Select All ──
            Row(
              children: [
                AppGoldText(
                  '$activeCount / ${_rules.length}',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppGoldProgress(
                    value: activeCount / _rules.length,
                    height: 4,
                  ),
                ),
                const SizedBox(width: 10),
                _SelectAllPill(
                  allSelected: allSelected,
                  isAr: isAr,
                  onTap: _toggleAll,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ── Rules card ──
            Container(
              decoration: BoxDecoration(
                color: isDark
                    ? c.surfaceHigh.withValues(alpha: 0.45)
                    : c.surface,
                gradient: AppDesign.wash(c, isDark),
                borderRadius: BorderRadius.circular(DialogTokens.cardRadius),
                border: Border.all(
                  color: c.primary.withValues(alpha: isDark ? 0.22 : 0.15),
                  width: 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(DialogTokens.cardRadius),
                child: Column(
                  children: [
                    for (var idx = 0; idx < _rules.length; idx++) ...[
                      if (idx > 0)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: AppHairline(opacity: 0.20),
                        ),
                      _RuleTile(
                        titleAr: _rules[idx].$2,
                        titleEn: _rules[idx].$3,
                        isSelected: _isChecked(_rules[idx].$1),
                        isAr: isAr,
                        onTap: () => _toggle(_rules[idx].$1),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gold pill that flips between Select All / Deselect All.
class _SelectAllPill extends StatelessWidget {
  final bool allSelected;
  final bool isAr;
  final VoidCallback onTap;

  const _SelectAllPill({
    required this.allSelected,
    required this.isAr,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;
    final String label = allSelected
        ? (isAr ? 'إلغاء الكل' : 'None')
        : (isAr ? 'الكل' : 'All');

    return AppPressable(
      onTap: onTap,
      scale: 0.93,
      child: AnimatedContainer(
        duration: AppDesign.fast,
        height: 27,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          gradient: allSelected ? AppDesign.goldGradient : null,
          color: allSelected
              ? null
              : c.primary.withValues(alpha: isDark ? 0.12 : 0.07),
          borderRadius: BorderRadius.circular(AppDesign.rPill),
          border: Border.all(
            color: allSelected
                ? Colors.white.withValues(alpha: 0.32)
                : c.primary.withValues(alpha: isDark ? 0.32 : 0.22),
            width: 0.9,
          ),
          boxShadow: allSelected
              ? AppDesign.glow(c.primary, alpha: 0.24, blur: 9)
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              allSelected
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 14,
              color: allSelected
                  ? AppDesign.ink
                  : (isDark ? AppDesign.gold200 : c.primary),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'cairo',
                fontSize: 10.2,
                height: 1.0,
                fontWeight: FontWeight.w800,
                color: allSelected
                    ? AppDesign.ink
                    : (isDark ? AppDesign.gold200 : c.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One rule: animated gold gradient fill, gold check square, ink label.
class _RuleTile extends StatelessWidget {
  final String titleAr;
  final String titleEn;
  final bool isSelected;
  final bool isAr;
  final VoidCallback onTap;

  const _RuleTile({
    required this.titleAr,
    required this.titleEn,
    required this.isSelected,
    required this.isAr,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: c.primary.withValues(alpha: 0.08),
        highlightColor: Colors.transparent,
        child: AnimatedContainer(
          duration: AppDesign.base,
          curve: AppDesign.ease,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12.5),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    colors: [
                      c.primary.withValues(alpha: isDark ? 0.16 : 0.10),
                      c.primary.withValues(alpha: 0.01),
                    ],
                  )
                : null,
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: AppDesign.fast,
                curve: AppDesign.ease,
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  gradient: isSelected ? AppDesign.goldGradient : null,
                  color: isSelected
                      ? null
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.black.withValues(alpha: 0.03)),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.34)
                        : c.muted.withValues(alpha: 0.34),
                    width: 1,
                  ),
                  boxShadow: isSelected
                      ? AppDesign.glow(c.primary, alpha: 0.26, blur: 7)
                      : null,
                ),
                child: AnimatedScale(
                  duration: AppDesign.fast,
                  curve: AppDesign.spring,
                  scale: isSelected ? 1 : 0,
                  child: const Icon(
                    Icons.check_rounded,
                    size: 14,
                    color: AppDesign.ink,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: AppDesign.fast,
                  style: TextStyle(
                    fontFamily: 'cairo',
                    color: isSelected ? c.text : c.textSecondary,
                    fontSize: 14,
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  child: Text(isAr ? titleAr : titleEn),
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.verified_rounded,
                  size: 15,
                  color: isDark ? AppDesign.gold200 : c.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
