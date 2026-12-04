import 'package:flutter/material.dart';
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';
import 'dialog_base.dart';

// ══════════════════════════════════════════════════════════════════════════════
// 1. THEME SELECTION MODAL
// ══════════════════════════════════════════════════════════════════════════════

class ThemeSelectionDialog extends StatefulWidget {
  final VoidCallback onThemeSelected;

  const ThemeSelectionDialog({super.key, required this.onThemeSelected});

  @override
  State<ThemeSelectionDialog> createState() => _ThemeSelectionDialogState();
}

class _ThemeSelectionDialogState extends State<ThemeSelectionDialog> {
  int? _selectedIndex;

  void _pick(AppState app, int index, AppTheme theme) {
    setState(() => _selectedIndex = index);
    app.setTheme(theme);
    Future.delayed(const Duration(milliseconds: 150), widget.onThemeSelected);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final isAr = app.isArabic;

    return AppDialog(
      maxWidth: 370,
      title: isAr ? 'اختر مظهر التطبيق' : 'Choose App Theme',
      banner: AppDialogInfoBanner(
        icon: Icons.palette_rounded,
        text: isAr
            ? 'نفس الذهب، إضاءة مختلفة — يمكنك التغيير لاحقاً'
            : 'Same gold, different light — change it anytime',
      ),
      content: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Row(
          children: [
            Expanded(
              child: _ThemeSwatch(
                title: isAr ? 'أبيض' : 'White',
                caption: isAr ? 'نهاري' : 'Day',
                color: const Color(0xFFFBF7EF),
                isSelected: _selectedIndex == 0 ||
                    (_selectedIndex == null && app.theme == AppTheme.white),
                onTap: () => _pick(app, 0, AppTheme.white),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ThemeSwatch(
                title: isAr ? 'أسود' : 'Black',
                caption: isAr ? 'ليلي' : 'Night',
                color: const Color(0xFF080705),
                isSelected: _selectedIndex == 1 ||
                    (_selectedIndex == null && app.theme == AppTheme.black),
                onTap: () => _pick(app, 1, AppTheme.black),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A theme preview disc: gold ring when active, soft lift when not.
class _ThemeSwatch extends StatelessWidget {
  final String title;
  final String caption;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _ThemeSwatch({
    required this.title,
    required this.caption,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;

    return AppPressable(
      onTap: onTap,
      scale: 0.94,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: AppDesign.base,
            curve: AppDesign.ease,
            width: 84,
            height: 84,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: isSelected ? AppDesign.goldGradient : null,
              color: isSelected
                  ? null
                  : c.border.withValues(alpha: isDark ? 0.55 : 0.9),
            ),
            child: Container(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.white.withValues(alpha: 0.70),
                  width: 1,
                ),
              ),
              alignment: Alignment.center,
              child: AnimatedScale(
                duration: AppDesign.fast,
                curve: AppDesign.spring,
                scale: isSelected ? 1 : 0.6,
                child: AnimatedOpacity(
                  duration: AppDesign.fast,
                  opacity: isSelected ? 1 : 0,
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      gradient: AppDesign.goldGradient,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.45),
                        width: 0.9,
                      ),
                      boxShadow: AppDesign.glow(
                        AppDesign.gold500,
                        alpha: 0.35,
                        blur: 10,
                      ),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: AppDesign.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (isSelected)
            AppGoldText(title, fontSize: 13, fontWeight: FontWeight.w800)
          else
            Text(
              title,
              style: TextStyle(
                fontFamily: 'cairo',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
          const SizedBox(height: 3),
          Text(
            caption,
            style: TextStyle(
              fontFamily: 'cairo',
              fontSize: 10,
              letterSpacing: 0.4,
              fontWeight: FontWeight.w600,
              color: c.muted,
            ),
          ),
        ],
      ),
    );
  }
}
