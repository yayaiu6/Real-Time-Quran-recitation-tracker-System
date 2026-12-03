import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

// ══════════════════════════════════════════════════════════════════════════════
// 1. APP GUIDE & HOW-TO DIALOG
// ══════════════════════════════════════════════════════════════════════════════

/// Ultra-lightweight user guide explaining:
/// 1. Voice recitation with mic & word status colors.
/// 2. Hifz / Hide Verse Mode (revealing words on recitation).
/// 3. Voice search inside Surah list.
class AppGuideDialog extends StatelessWidget {
  const AppGuideDialog({super.key});

  /// Displays the AppGuideDialog modal centered with zero eye strain.
  static Future<void> show(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: DialogTokens.barrierColor,
      builder: (_) => const AppGuideDialog(),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_app_guide_v1', true);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isAr = app.isArabic;
    final isDark = app.isDarkMode;

    return AppDialog(
      maxWidth: 400,
      scrollable: true,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      topTrailing: _GoldCloseButton(onTap: () => Navigator.of(context).pop()),
      title: isAr ? 'دليل الاستخدام' : 'How to Use',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 2),
          AppSectionLabel(isAr ? 'ثلاث خطوات فقط' : 'THREE THINGS TO KNOW'),
          Container(
            decoration: BoxDecoration(
              color: isDark ? c.surfaceHigh.withValues(alpha: 0.5) : c.surface,
              gradient: AppDesign.wash(c, isDark),
              borderRadius: BorderRadius.circular(AppDesign.rLg),
              border: Border.all(
                color: c.primary.withValues(alpha: isDark ? 0.22 : 0.15),
                width: 1,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
            child: Column(
              children: [
                _GuideRow(
                  icon: Icons.mic_rounded,
                  title: isAr ? 'التسميع الصوتي' : 'Voice Recitation',
                  text: isAr
                      ? 'اضغط زر الميكروفون بالأسفل وابدأ القراءة بصوتك.'
                      : 'Tap the bottom Mic key and start reciting aloud.',
                  extra: Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      AppChip(
                        isAr ? 'صحيح' : 'Correct',
                        color: c.green,
                        dense: true,
                      ),
                      AppChip(
                        isAr ? 'تجويد' : 'Tajweed',
                        color: c.warning,
                        dense: true,
                      ),
                      AppChip(
                        isAr ? 'خطأ' : 'Error',
                        color: c.red,
                        dense: true,
                      ),
                    ],
                  ),
                ),
                const AppHairline(opacity: 0.22),
                _GuideRow(
                  icon: Icons.visibility_off_rounded,
                  title: isAr ? 'وضع الحفظ' : 'Hifz Mode',
                  text: isAr
                      ? 'اضغط أيقونة العين لإخفاء الكلمات، وتظهر فور نطقك الصحيح لها.'
                      : 'Tap the Eye key to hide words; they reveal as you recite them correctly.',
                ),
                const AppHairline(opacity: 0.22),
                _GuideRow(
                  icon: Icons.graphic_eq_rounded,
                  title: isAr ? 'البحث الصوتي' : 'Voice Search',
                  text: isAr
                      ? 'من قائمة السور، انطق أي آية للانتقال إليها فوراً.'
                      : 'From the Surah list, recite any verse to jump straight to it.',
                ),
              ],
            ),
          ),
        ],
      ),
      primaryAction: AppDialogActionItem(
        label: isAr ? 'فهمت' : 'Got it',
        onPressed: () => Navigator.of(context).pop(),
      ),
    );
  }
}

/// One guide line: gold icon badge, title, quiet copy, optional chips.
class _GuideRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final Widget? extra;

  const _GuideRow({
    required this.icon,
    required this.title,
    required this.text,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIconBadge(icon: icon, size: 32, radius: 10),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'cairo',
                    color: c.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: TextStyle(
                    fontFamily: 'cairo',
                    color: c.textSecondary,
                    fontSize: 11.4,
                    height: 1.4,
                  ),
                ),
                if (extra != null) ...[
                  const SizedBox(height: 7),
                  extra!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Gold hairline close key — matches the modal header language.
class _GoldCloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _GoldCloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;
    return AppPressable(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              c.primary.withValues(alpha: isDark ? 0.20 : 0.12),
              c.primary.withValues(alpha: isDark ? 0.05 : 0.03),
            ],
          ),
          border: Border.all(
            color: c.primary.withValues(alpha: isDark ? 0.38 : 0.26),
            width: 0.9,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.close_rounded,
          size: 15,
          color: isDark ? AppDesign.gold200 : c.primary,
        ),
      ),
    );
  }
}

/// Backward compatibility alias
typedef WhatsNewDialog = AppGuideDialog;
