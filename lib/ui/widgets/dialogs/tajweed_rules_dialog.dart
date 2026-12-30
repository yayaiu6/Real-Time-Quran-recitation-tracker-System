import 'package:flutter/material.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show MatchingStrictness, TajweedConfig;
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

// ══════════════════════════════════════════════════════════════════════════════
// TAJWEED VERIFICATION RULES MODAL DIALOG
// ══════════════════════════════════════════════════════════════════════════════

/// Ultra-lightweight modal dialog for toggling Tajweed verification rules.
///
/// Built on [AppDialog] and [DialogTokens]: a master "All" radio row followed
/// by flat toggle rows with a single gold accent, and Start / Stop actions.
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
  late MatchingStrictness _strictness;

  static const _rules = [
    ('checkTashkeel', 'التشكيل والحركات', 'Tashkeel (Diacritics)'),
    ('checkMadd', 'المد', 'Madd (Elongations)'),
    ('checkGhunnah', 'الغنة', 'Ghunnah (Nasalization)'),
    ('checkShaddah', 'الشدة', 'Shaddah (Gemination)'),
    ('checkLetterSwap', 'مخارج الحروف', 'Makharij & Letters'),
    ('checkPlainLetters', 'مدّ الحروف الساكنة', 'Plain-letter duration'),
    ('checkQalqalah', 'القلقلة', 'Qalqalah (Echo)'),
  ];

  static const String _qalqalahNoteAr =
      'لا ينصح بتفعيلها إلا في القراءة البطيئة';
  static const String _qalqalahNoteEn =
      'Not recommended except for slow recitation';

  @override
  void initState() {
    super.initState();
    _config = AppState.instance.tajweedConfig;
    _strictness = AppState.instance.matchingStrictness;
  }

  bool _isChecked(String key) => switch (key) {
    'checkMadd' => _config.checkMadd,
    'checkTashkeel' => _config.checkTashkeel,
    'checkGhunnah' => _config.checkGhunnah,
    'checkShaddah' => _config.checkShaddah,
    'checkQalqalah' => _config.checkQalqalah,
    'checkLetterSwap' => _config.checkLetterSwap,
    _ => _config.checkPlainLetters,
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
        'checkLetterSwap' => _config.copyWith(
          checkLetterSwap: !_config.checkLetterSwap,
        ),
        _ => _config.copyWith(checkPlainLetters: !_config.checkPlainLetters),
      };
    });
  }

  bool get _allSelected =>
      _config.checkMadd &&
      _config.checkTashkeel &&
      _config.checkGhunnah &&
      _config.checkShaddah &&
      _config.checkQalqalah &&
      _config.checkLetterSwap &&
      _config.checkPlainLetters;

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
        checkPlainLetters: selectAll,
      );
    });
  }

  void _onStart() {
    final app = AppState.instance;
    if (!_config.isAnyCheckEnabled) return;
    app.setTajweedConfig(_config);
    app.setMatchingStrictness(_strictness);
    app.setMode(AppMode.tajweed);
    app.showTajweedBanner();
    Navigator.of(context).pop();
  }

  void _onTurnOff() {
    final app = AppState.instance;
    app.setMatchingStrictness(_strictness);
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

    return AppDialog(
      maxWidth: 380,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      title: isAr ? 'أحكام التجويد' : 'Tajweed Rules',
      showCloseButton: false,
      scrollable: true,
      customActions: Row(
        // In RTL (Arabic), MainAxisAlignment.end aligns the action pair to the
        // left edge with the primary action ("تشغيل") at the far left.
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: _onTurnOff,
              style: OutlinedButton.styleFrom(
                foregroundColor: c.error,
                backgroundColor: c.error.withValues(alpha: 0.08),
                side: BorderSide(color: c.error.withValues(alpha: 0.24)),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 22),
                shape: const StadiumBorder(),
                textStyle: AppType.buttonFor(isAr),
              ),
              child: Text(isAr ? 'إيقاف' : 'Stop'),
            ),
          ),
          const SizedBox(width: AppSpace.xs),
          Tooltip(
            message: _config.isAnyCheckEnabled
                ? ''
                : (isAr
                      ? 'اختر قاعدة واحدة على الأقل للبدء'
                      : 'Select at least one rule to start'),
            child: AppGoldButton(
              label: isAr ? 'تشغيل' : 'Start',
              onPressed: _config.isAnyCheckEnabled ? _onStart : null,
              height: 48,
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),

          // ── Matching strictness ──
          SegmentedButton<MatchingStrictness>(
            segments: [
              ButtonSegment<MatchingStrictness>(
                value: MatchingStrictness.general,
                label: Text(isAr ? 'عام' : 'General'),
                icon: const Icon(Icons.speed_rounded, size: 16),
              ),
              ButtonSegment<MatchingStrictness>(
                value: MatchingStrictness.strict,
                label: Text(isAr ? 'دقيق' : 'Strict'),
                icon: const Icon(Icons.verified_rounded, size: 16),
              ),
            ],
            selected: {_strictness},
            onSelectionChanged: (s) => setState(() => _strictness = s.single),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              _strictness == MatchingStrictness.strict
                  ? (isAr
                        ? 'مطابقة حرفية دقيقة لكل كلمة'
                        : 'Exact letter-by-letter matching')
                  : (isAr
                        ? 'متسامح مع أخطاء النطق البسيطة'
                        : 'Tolerant of minor pronunciation slips'),
              style: AppType.micro.copyWith(color: c.muted),
            ),
          ),
          const SizedBox(height: 10),

          // ── Rules card ──
          ClipRRect(
            borderRadius: BorderRadius.circular(AppDesign.rLg),
            child: ColoredBox(
              color: c.surfaceHigh.withValues(alpha: 0.45),
              child: Column(
                children: [
                  // Master switch, pinned above the individual rules.
                  _SelectAllTile(
                    allSelected: allSelected,
                    isAr: isAr,
                    onTap: _toggleAll,
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: c.border.withValues(alpha: 0.50),
                  ),
                  for (var idx = 0; idx < _rules.length; idx++)
                    _RuleTile(
                      titleAr: _rules[idx].$2,
                      titleEn: _rules[idx].$3,
                      noteAr: _rules[idx].$1 == 'checkQalqalah'
                          ? _qalqalahNoteAr
                          : null,
                      noteEn: _rules[idx].$1 == 'checkQalqalah'
                          ? _qalqalahNoteEn
                          : null,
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
    );
  }
}

/// Radio-style master row: selects or clears every rule at once.
class _SelectAllTile extends StatelessWidget {
  final bool allSelected;
  final bool isAr;
  final VoidCallback onTap;

  const _SelectAllTile({
    required this.allSelected,
    required this.isAr,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final Duration morph = AppMotion.resolve(context, AppMotion.fast);

    return Material(
      color: allSelected
          ? c.primary.withValues(alpha: AppStateLayer.container)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: allSelected
                        ? c.primary
                        : c.muted.withValues(alpha: 0.40),
                    width: 1.6,
                  ),
                ),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: AnimatedScale(
                      duration: morph,
                      curve: AppDesign.ease,
                      scale: allSelected ? 1 : 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c.primary,
                        ),
                        child: const SizedBox(width: 10, height: 10),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  isAr ? 'الكل' : 'All',
                  style: AppType.body.copyWith(
                    color: allSelected ? c.text : c.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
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
  final String? noteAr;
  final String? noteEn;
  final bool isSelected;
  final bool isAr;
  final VoidCallback onTap;

  const _RuleTile({
    required this.titleAr,
    required this.titleEn,
    this.noteAr,
    this.noteEn,
    required this.isSelected,
    required this.isAr,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final Duration morph = AppMotion.resolve(context, AppMotion.fast);

    return Material(
      color: isSelected
          ? c.primary.withValues(alpha: AppStateLayer.container)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: isSelected ? c.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                  border: Border.all(
                    color: isSelected
                        ? c.primary
                        : c.muted.withValues(alpha: 0.40),
                    width: 1.6,
                  ),
                ),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: AnimatedScale(
                    duration: morph,
                    curve: AppDesign.ease,
                    scale: isSelected ? 1 : 0,
                    child: const Icon(
                      Icons.check_rounded,
                      size: AppSize.iconSm,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isAr ? titleAr : titleEn,
                      style: AppType.body.copyWith(
                        color: isSelected ? c.text : c.textSecondary,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    if ((isAr ? noteAr : noteEn) case final String note) ...[
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: AppType.micro.copyWith(
                          color: c.muted,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
