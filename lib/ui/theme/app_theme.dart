/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  APP DESIGN SYSTEM — single source of truth for the entire UI.
///
///  "Quiet Quran Reader": a calm Material 3 surface language inspired by
///  modern Google and Microsoft apps. White cards, warm neutral grounds,
///  generous whitespace, soft elevation and one restrained gold accent.
///  No ornamental frames, no surrounding borders, no decorative patterns.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';

/// Immutable design tokens shared by every visual surface.
abstract final class AppDesign {
  // ── Gold accent ramp ─────────────────────────────────────────────────────
  // Gold is the brand fingerprint, but it is used as an accent — never as a
  // texture covering every surface.
  static const Color gold50 = Color(0xFFFBF8F1);
  static const Color gold100 = Color(0xFFF6F0E1);
  static const Color gold200 = Color(0xFFEDE0C4);
  static const Color gold300 = Color(0xFFDFC89B);
  static const Color gold400 = Color(0xFFCBAA68);
  static const Color gold500 = Color(0xFFB08A3E);
  static const Color gold600 = Color(0xFF96722E);
  static const Color gold700 = Color(0xFF7A5B24);
  static const Color gold800 = Color(0xFF5C451C);
  static const Color gold900 = Color(0xFF3B2C12);
  static const Color ink = Color(0xFF1C1B18);
  static const Color cream = Color(0xFFFAF8F2);
  static const Color crimson = Color(0xFFB3261E);

  // ── Shape language ──────────────────────────────────────────────────────
  static const double rXs = 8.0;
  static const double rSm = 10.0;
  static const double rMd = 12.0;
  static const double rLg = 16.0;
  static const double rXl = 20.0;
  static const double rSheet = 28.0;
  static const double rPill = 999.0;

  // ── Motion ──────────────────────────────────────────────────────────────
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 220);
  static const Curve ease = Curves.easeOutCubic;
  static const Curve spring = Cubic(0.2, 0.9, 0.3, 1.0);

  // ── Elevation ───────────────────────────────────────────────────────────
  /// Soft Material elevation: one wide ambient shadow plus a tight contact
  /// shadow. Neutral, never decorative.
  static List<BoxShadow> lift({
    double blur = 24,
    double y = 8,
    double alpha = 0.08,
  }) {
    const Color shade = Color(0xFF1F1B16);
    return <BoxShadow>[
      BoxShadow(
        color: shade.withValues(alpha: alpha),
        blurRadius: blur,
        offset: Offset(0, y),
      ),
      BoxShadow(
        color: shade.withValues(alpha: alpha * 0.30),
        blurRadius: blur * 0.25,
        offset: Offset(0, y * 0.25),
      ),
    ];
  }
}

// ──────────────────────────────────────────────────────────────────────────
//  Shared components
// ──────────────────────────────────────────────────────────────────────────

/// Quiet section label used above grouped content. No rules, no ornaments.
class AppSectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry margin;

  const AppSectionLabel(
    this.text, {
    super.key,
    this.trailing,
    this.margin = const EdgeInsets.only(bottom: 8),
  });

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = AppState.instance.colors;

    return Padding(
      padding: margin,
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'cairo',
                fontSize: 11,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w700,
                color: c.textSecondary,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Primary filled action. Material 3 filled button: pill shape, solid accent,
/// ripple feedback, no borders or bevels.
class AppGoldButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;
  final double height;
  final bool destructive;
  final bool loading;

  const AppGoldButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.expand = false,
    this.height = 52,
    this.destructive = false,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = AppState.instance.colors;
    final bool enabled = onPressed != null;
    final Color background = destructive ? c.error : c.primary;
    const Color foreground = Colors.white;

    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          )
        else if (icon != null) ...[
          Icon(icon, size: 19, color: foreground),
          const SizedBox(width: 9),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'cairo',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
              color: foreground,
            ),
          ),
        ),
      ],
    );

    final Widget button = Material(
      color: enabled ? background : c.surfaceVariant,
      borderRadius: BorderRadius.circular(AppDesign.rPill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Center(child: content),
          ),
        ),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Secondary tonal action. No outline; a soft accent tint communicates rank.
class AppQuietButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;
  final double height;
  final bool destructive;

  const AppQuietButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.expand = false,
    this.height = 52,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = AppState.instance.colors;
    final Color accent = destructive ? c.error : c.primary;
    final bool enabled = onPressed != null;

    final Widget button = Material(
      color: enabled
          ? accent.withValues(alpha: 0.09)
          : c.surfaceVariant.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(AppDesign.rPill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: accent),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: enabled ? accent : c.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Soft tonal icon container used in lists, dialogs and settings rows.
class AppIconBadge extends StatelessWidget {
  final IconData? icon;
  final Widget? child;
  final double size;
  final double radius;
  final Color? tint;

  const AppIconBadge({
    super.key,
    this.icon,
    this.child,
    this.size = 40,
    this.radius = 12,
    this.tint,
  }) : assert(icon != null || child != null, 'icon or child required');

  @override
  Widget build(BuildContext context) {
    final Color color = tint ?? AppState.instance.colors.primary;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: child ?? Icon(icon, size: size * 0.52, color: color),
    );
  }
}

/// Rounded progress track used by downloads and countdown surfaces.
class AppGoldProgress extends StatelessWidget {
  final double? value;
  final double height;

  const AppGoldProgress({super.key, required this.value, this.height = 5});

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = AppState.instance.colors;
    final double fraction = (value ?? 0).clamp(0.0, 1.0);

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.surfaceVariant,
              borderRadius: BorderRadius.circular(AppDesign.rPill),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: fraction,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.primary,
                  borderRadius: BorderRadius.circular(AppDesign.rPill),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact tonal status pill (permissions, model specs, counts).
class AppChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? color;
  final bool dense;

  const AppChip(
    this.label, {
    super.key,
    this.icon,
    this.color,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color tint = color ?? AppState.instance.colors.primary;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 9 : 11,
        vertical: dense ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(AppDesign.rPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 13, color: tint),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'cairo',
              fontSize: dense ? 10 : 11,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: tint,
            ),
          ),
        ],
      ),
    );
  }
}

/// Flat app background. A barely-there vertical tint keeps large reading
/// surfaces from feeling clinical without introducing texture.
class AppBackdrop extends StatelessWidget {
  final Widget? child;

  const AppBackdrop({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = AppState.instance.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            c.bg,
            Color.alphaBlend(c.primary.withValues(alpha: 0.015), c.bg),
          ],
        ),
      ),
      child: child ?? const SizedBox.expand(),
    );
  }
}
