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
import 'motion.dart';
import 'tokens.dart';

export 'motion.dart';
export 'tokens.dart';
export 'package:the_great_quran/ui/widgets/dialogs/dialog_base.dart'
    show DialogTokens;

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
  static const String fontFamily = AppType.family;

  // ── Shape language ──────────────────────────────────────────────────────
  static const double rXs = AppRadius.xs;
  static const double rSm = AppRadius.sm;
  static const double rMd = AppRadius.md;
  static const double rLg = AppRadius.lg;
  static const double rXl = AppRadius.xl;
  static const double rSheet = AppRadius.sheet;
  static const double rPill = AppRadius.pill;

  // ── Motion ──────────────────────────────────────────────────────────────
  static const Duration fast = AppMotion.fast;
  static const Duration base = AppMotion.base;
  static const Curve ease = AppMotion.ease;
  static const Curve spring = AppMotion.spring;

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
    final bool isAr = AppState.instance.isArabic;

    return Padding(
      padding: margin,
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              // Never track Arabic: it breaks the joins between glyphs.
              style: AppType.labelFor(isAr).copyWith(color: c.textSecondary),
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
    // Disabled keys sit on a light tonal fill, so the ink has to change with
    // them: white on surfaceVariant is effectively invisible.
    final Color foreground = enabled ? Colors.white : c.muted;

    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(foreground),
            ),
          )
        else if (icon != null) ...[
          Icon(icon, size: AppSize.icon, color: foreground),
          const SizedBox(width: AppSpace.xs),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.buttonFor(
              AppState.instance.isArabic,
            ).copyWith(color: foreground),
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
            // Optical alignment: with a leading icon the icon side takes one
            // step less padding, otherwise the icon reads as pushed outward
            // (icon-side = text-side - n).
            padding: icon == null
                ? const EdgeInsetsDirectional.symmetric(horizontal: AppSpace.xl)
                : const EdgeInsetsDirectional.only(
                    start: AppSpace.lg,
                    end: AppSpace.xl,
                  ),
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
          ? accent.withValues(alpha: AppStateLayer.selected)
          : c.surfaceVariant.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(AppDesign.rPill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: icon == null
                ? const EdgeInsetsDirectional.symmetric(horizontal: AppSpace.lg)
                : const EdgeInsetsDirectional.only(
                    start: AppSpace.md,
                    end: AppSpace.lg,
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: AppSize.iconRow,
                    color: enabled ? accent : c.muted,
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.buttonFor(
                      AppState.instance.isArabic,
                    ).copyWith(color: enabled ? accent : c.muted),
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
    this.radius = AppRadius.md,
    this.tint,
  }) : assert(icon != null || child != null, 'icon or child required');

  @override
  Widget build(BuildContext context) {
    final Color color = tint ?? AppState.instance.colors.primary;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: AppStateLayer.container),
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
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: fraction,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.primary,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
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
        horizontal: dense ? AppSpace.xs : AppSpace.sm,
        vertical: dense ? AppSpace.xxs : AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: AppStateLayer.container),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: AppSize.iconXs, color: tint),
            const SizedBox(width: AppSpace.xxs),
          ],
          Text(
            label,
            // 11 is the floor of the type ramp; there is no denser chip.
            style: AppType.micro.copyWith(color: tint),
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
