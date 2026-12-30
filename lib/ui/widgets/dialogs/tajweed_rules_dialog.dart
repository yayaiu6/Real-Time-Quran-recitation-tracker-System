import 'package:flutter/material.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show MatchingStrictness, TajweedConfig;
import '../../../core/app_state.dart';
import '../../reader/reader_settings_sheet.dart';
import '../../theme/app_theme.dart';

// ══════════════════════════════════════════════════════════════════════════════
// TAJWEED VERIFICATION RULES MODAL DIALOG
// ══════════════════════════════════════════════════════════════════════════════

/// Edits Tajweed rules and matching strictness before applying a reading mode.
class TajweedRulesDialog extends StatefulWidget {
  const TajweedRulesDialog({super.key});

  /// Displays the Tajweed rules dialog modally.
  static Future<void> show(BuildContext context) {
    return showReaderSettingsSheet<void>(
      context,
      title: (arabic) => arabic ? 'أحكام التجويد' : 'Tajweed Rules',
      body: (_, _) => const TajweedRulesDialog(),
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
    final isAr = app.isArabic;
    final allSelected = _allSelected;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),

        ReaderSettingsChoices<MatchingStrictness>(
          options: {
            MatchingStrictness.general: isAr ? 'عام' : 'General',
            MatchingStrictness.strict: isAr ? 'دقيق' : 'Strict',
          },
          selected: _strictness,
          onSelect: (value) => setState(() => _strictness = value),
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
            style: AppType.micro.copyWith(color: readerSettingsMuted),
          ),
        ),
        const SizedBox(height: 10),

        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: readerSettingsBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _RuleTile(
                titleAr: 'الكل',
                titleEn: 'All',
                isSelected: allSelected,
                isAr: isAr,
                onTap: _toggleAll,
              ),
              const Divider(
                height: 1,
                thickness: 1,
                color: readerSettingsBorder,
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
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed: _onTurnOff,
              style: TextButton.styleFrom(
                backgroundColor: readerSettingsControl,
                foregroundColor: readerSettingsMuted,
                minimumSize: const Size(88, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(isAr ? 'إيقاف' : 'Stop'),
            ),
            FilledButton(
              onPressed: _config.isAnyCheckEnabled ? _onStart : null,
              style: FilledButton.styleFrom(
                backgroundColor: readerSettingsAccent,
                foregroundColor: Colors.white,
                minimumSize: const Size(88, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(isAr ? 'تشغيل' : 'Start'),
            ),
          ],
        ),
      ],
    );
  }
}

/// A rule control with a directional switch and an optional explanation.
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
    final Duration morph = AppMotion.resolve(context, AppMotion.fast);

    return Semantics(
      toggled: isSelected,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isAr ? titleAr : titleEn,
                      style: AppType.bodySmall.copyWith(
                        color: readerSettingsInk,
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
                          color: readerSettingsMuted,
                          fontWeight: FontWeight.w500,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AnimatedContainer(
                duration: morph,
                curve: AppDesign.ease,
                width: 38,
                height: 22,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isSelected
                      ? readerSettingsAccent
                      : const Color(0xffb4c4bb),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: AnimatedAlign(
                  duration: morph,
                  curve: AppDesign.ease,
                  alignment: isSelected
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: const SizedBox.square(
                    dimension: 16,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                      ),
                    ),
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
