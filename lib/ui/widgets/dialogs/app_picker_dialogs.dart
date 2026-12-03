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
              gradient: isSelected
                  ? AppDesign.goldGradient
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        c.border.withValues(alpha: isDark ? 0.55 : 0.9),
                        c.border.withValues(alpha: isDark ? 0.25 : 0.45),
                      ],
                    ),
              boxShadow: isSelected
                  ? AppDesign.glow(c.primary, alpha: 0.30, blur: 18)
                  : AppDesign.lift(isDark, blur: 10, y: 4),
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

// ══════════════════════════════════════════════════════════════════════════════
// 2. AUTO-SCROLL SPEED SELECTION MODAL
// ══════════════════════════════════════════════════════════════════════════════

class SpeedSelectionDialog extends StatefulWidget {
  final VoidCallback onSpeedSelected;

  const SpeedSelectionDialog({super.key, required this.onSpeedSelected});

  @override
  State<SpeedSelectionDialog> createState() => _SpeedSelectionDialogState();
}

class _SpeedSelectionDialogState extends State<SpeedSelectionDialog> {
  int? _selectedIndex;

  void _selectSpeed(AppState app, int speedIndex) {
    setState(() => _selectedIndex = speedIndex);
    app.setAutoScrollSpeed(speedIndex);
    Future.delayed(const Duration(milliseconds: 100), widget.onSpeedSelected);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final isAr = app.isArabic;

    final current = _selectedIndex ?? app.autoScrollSpeed;

    return AppDialog(
      maxWidth: 355,
      heroIcon: const AppDialogHeroIcon(
        icon: Icons.speed_rounded,
        iconSize: 24,
        isCircle: false,
        padding: 12,
      ),
      title: isAr ? 'سرعة التمرير التلقائي' : 'Auto-Scroll Speed',
      banner: AppDialogInfoBanner(
        icon: Icons.tune_rounded,
        text: isAr
            ? 'اضغط مطولاً على زر التمرير لتغييرها في أي وقت'
            : 'Hold the scroll key anytime to change this',
      ),
      content: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SpeedTile(
              title: isAr ? 'بطيء' : 'Slow',
              caption: isAr ? 'تلاوة متمهلة' : 'Measured pace',
              speedBadge: '0.5x',
              bars: 1,
              isSelected: current == 1,
              onTap: () => _selectSpeed(app, 1),
            ),
            const SizedBox(height: 8),
            _SpeedTile(
              title: isAr ? 'عادي' : 'Normal',
              caption: isAr ? 'السرعة المعتادة' : 'Everyday pace',
              speedBadge: '1.0x',
              bars: 2,
              isSelected: current == 2,
              onTap: () => _selectSpeed(app, 2),
            ),
            const SizedBox(height: 8),
            _SpeedTile(
              title: isAr ? 'سريع' : 'Fast',
              caption: isAr ? 'مراجعة سريعة' : 'Quick review',
              speedBadge: '2.0x',
              bars: 3,
              isSelected: current == 4,
              onTap: () => _selectSpeed(app, 4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Speed row: gradient gold when active (ink copy), quiet wash otherwise,
/// with a three-bar speed meter that lights up with the choice.
class _SpeedTile extends StatelessWidget {
  final String title;
  final String caption;
  final String speedBadge;
  final int bars;
  final bool isSelected;
  final VoidCallback onTap;

  const _SpeedTile({
    required this.title,
    required this.caption,
    required this.speedBadge,
    required this.bars,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;
    final fg = isSelected ? AppDesign.ink : c.text;

    return AppPressable(
      onTap: onTap,
      scale: 0.98,
      child: AnimatedContainer(
        duration: AppDesign.base,
        curve: AppDesign.ease,
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          gradient: isSelected
              ? AppDesign.goldGradient
              : AppDesign.wash(c, isDark),
          color: isSelected
              ? null
              : (isDark
                  ? Colors.white.withValues(alpha: 0.035)
                  : c.surface),
          borderRadius: BorderRadius.circular(AppDesign.rMd),
          border: Border.all(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.30)
                : c.primary.withValues(alpha: isDark ? 0.18 : 0.12),
            width: isSelected ? 1.1 : 0.9,
          ),
          boxShadow: isSelected
              ? [
                  ...AppDesign.glow(c.primary, alpha: 0.28, blur: 14),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            _SpeedMeter(
              bars: bars,
              active: isSelected,
              fg: fg,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 14.5,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                  Text(
                    caption,
                    style: TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 9.8,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? AppDesign.ink.withValues(alpha: 0.62)
                          : c.muted,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: AppDesign.base,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppDesign.ink.withValues(alpha: 0.14)
                    : c.primary.withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(AppDesign.rSm - 2),
              ),
              child: Text(
                speedBadge,
                style: TextStyle(
                  fontFamily: 'cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: isSelected
                      ? AppDesign.ink
                      : (isDark ? AppDesign.gold200 : c.primary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Three ascending bars; filled bars use the tile foreground colour.
class _SpeedMeter extends StatelessWidget {
  final int bars;
  final bool active;
  final Color fg;

  const _SpeedMeter({
    required this.bars,
    required this.active,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22,
      height: 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 2.5),
            AnimatedContainer(
              duration: AppDesign.fast,
              width: 4,
              height: 8.0 + i * 5.0,
              decoration: BoxDecoration(
                color: i < bars
                    ? fg
                    : fg.withValues(alpha: active ? 0.28 : 0.20),
                borderRadius: BorderRadius.circular(AppDesign.rPill),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
