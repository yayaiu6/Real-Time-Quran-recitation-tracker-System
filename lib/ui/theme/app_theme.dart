/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  APP DESIGN SYSTEM — single source of truth for the entire UI.
///
///  "Quiet Quran Reader": a calm Material 3 surface language inspired by
///  modern Google and Microsoft apps. White cards, warm neutral grounds,
///  generous whitespace, soft elevation and one restrained green accent.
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
  static const Color ink = Color(0xFF1C1B18);
  static const Color cream = Color(0xFFFAF8F2);

  // ── Shape language ──────────────────────────────────────────────────────
  static const double rMd = AppRadius.md;
  static const double rLg = AppRadius.lg;
  static const double rSheet = AppRadius.sheet;
  static const double rPill = AppRadius.pill;

  // ── Motion ──────────────────────────────────────────────────────────────
  static const Curve ease = AppMotion.ease;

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
class AppPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool expand;
  final double height;
  final bool destructive;
  final bool loading;

  const AppPrimaryButton({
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
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return foreground.withValues(alpha: AppStateLayer.pressed);
          }
          if (states.contains(WidgetState.focused)) {
            return foreground.withValues(alpha: AppStateLayer.focus);
          }
          if (states.contains(WidgetState.hovered)) {
            return foreground.withValues(alpha: AppStateLayer.hover);
          }
          return null;
        }),
        customBorder: const StadiumBorder(),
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
