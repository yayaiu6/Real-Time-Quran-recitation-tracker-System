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
/// Built on [AppDialog] and [DialogTokens]: a quiet live meter, a tonal
/// select-all control, and flat toggle rows with a single gold accent.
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
        'checkTashkeel' => _config.copyWith(
          checkTashkeel: !_config.checkTashkeel,
        ),
        'checkGhunnah' => _config.copyWith(checkGhunnah: !_config.checkGhunnah),
        'checkShaddah' => _config.copyWith(checkShaddah: !_config.checkShaddah),
        'checkQalqalah' => _config.copyWith(
          checkQalqalah: !_config.checkQalqalah,
        ),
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
    final allSelected = _allSelected;
    final isTajweedActive = app.currentMode == AppMode.tajweed;
    final int activeCount = _rules.where((r) => _isChecked(r.$1)).length;

    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: AppDialog(
        maxWidth: 380,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        title: isAr ? 'أحكام التجويد' : 'Tajweed Rules',
        titleFontSize: 18,
        scrollable: true,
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
            const SizedBox(height: 4),
            // ── Live meter + Select All ──
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              decoration: BoxDecoration(
                color: c.surfaceHigh.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppDesign.rLg),
              ),
              child: Row(
                children: [
                  Text(
                    '$activeCount / ${_rules.length}',
                    style: TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: c.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppGoldProgress(
                      value: activeCount / _rules.length,
                      height: 5,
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
            ),
            const SizedBox(height: 12),

            // ── Rules card ──
            ClipRRect(
              borderRadius: BorderRadius.circular(AppDesign.rLg),
              child: ColoredBox(
                color: c.surfaceHigh.withValues(alpha: 0.45),
                child: Column(
                  children: [
                    for (var idx = 0; idx < _rules.length; idx++)
                      _RuleTile(
                        titleAr: _rules[idx].$2,
                        titleEn: _rules[idx].$3,
                        isSelected: _isChecked(_rules[idx].$1),
                        isAr: isAr,
                        onTap: () => _toggle(_rules[idx].$1),
                      ),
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

/// Tonal pill that flips between Select All / Deselect All.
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
    final String label = allSelected
        ? (isAr ? 'إلغاء الكل' : 'Deselect All')
        : (isAr ? 'الكل' : 'Select All');

    return Material(
      color: allSelected
          ? c.primary.withValues(alpha: 0.14)
          : c.surface.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(AppDesign.rPill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                allSelected
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                size: 14,
                color: c.primary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'cairo',
                  fontSize: 10.5,
                  height: 1.0,
                  fontWeight: FontWeight.w700,
                  color: c.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One flat rule row: tonal fill when active, solid gold check square.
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

    return Material(
      color: isSelected
          ? c.primary.withValues(alpha: 0.07)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDesign.fast,
          curve: AppDesign.ease,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              AnimatedContainer(
                duration: AppDesign.fast,
                curve: AppDesign.ease,
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: isSelected ? c.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected
                        ? c.primary
                        : c.muted.withValues(alpha: 0.40),
                    width: 1.6,
                  ),
                ),
                child: AnimatedScale(
                  duration: AppDesign.fast,
                  curve: AppDesign.ease,
                  scale: isSelected ? 1 : 0,
                  child: const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: Colors.white,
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
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                  child: Text(isAr ? titleAr : titleEn),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
