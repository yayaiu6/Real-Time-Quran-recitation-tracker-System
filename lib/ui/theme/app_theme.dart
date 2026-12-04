/// بسم الله الرحمن الرحيم
///
/// ══════════════════════════════════════════════════════════════════════════
///  APP DESIGN SYSTEM — single source of truth for the entire UI.
///
///  Gold-first, modern, glassy. Every button, dock, dialog, sheet, chip,
///  slider and card in the app derives its look from this file (plus the
///  [ThemeColors] palette in `core/app_state.dart`). Change a value here
///  and the whole application follows — no per-screen copies.
/// ══════════════════════════════════════════════════════════════════════════
library;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../core/app_state.dart';

/// Immutable design tokens shared by every visual surface.
abstract final class AppDesign {
  // ── Gold ramp (the fingerprint of the app) ───────────────────────────────
  // Slightly desaturated against the first pass: metal, not neon. Peak
  // luminance is capped so large gold fills never glare on an OLED panel.
  static const Color gold50 = Color(0xFFFBF7EE);
  static const Color gold100 = Color(0xFFF5EEDC);
  static const Color gold200 = Color(0xFFEDDFBD);
  static const Color gold300 = Color(0xFFE3CA91);
  static const Color gold400 = Color(0xFFD6B268);
  static const Color gold500 = Color(0xFFC49C3E);
  static const Color gold600 = Color(0xFFA9821F);
  static const Color gold700 = Color(0xFF8A6914);
  static const Color gold800 = Color(0xFF644D10);
  static const Color gold900 = Color(0xFF3A2C08);
  static const Color ink = Color(0xFF191510);
  static const Color cream = Color(0xFFF7F6F2);

  // ── Shape language ──────────────────────────────────────────────────────
  static const double rXs = 4.0;
  static const double rSm = 6.0;
  static const double rMd = 8.0;
  static const double rLg = 10.0;
  static const double rXl = 12.0;
  static const double rSheet = 14.0;
  static const double rPill = 999.0;

  // ── Motion ──────────────────────────────────────────────────────────────
  static const Duration instant = Duration(milliseconds: 90);
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 340);
  static const Curve ease = Curves.easeOutCubic;
  static const Curve easeInOutSoft = Curves.easeInOutCubic;
  static const Curve spring = Cubic(0.16, 1.0, 0.3, 1.0);

  // ── The signature gradients ─────────────────────────────────────────────
  /// Flat brass fill for hero elements (mic key, CTA buttons). Solid, no
  /// gradient: one calm colour instead of a diagonal ramp.
  static const LinearGradient goldGradient = LinearGradient(
    colors: [gold400, gold400],
  );

  /// Deeper flat gold, used for text and thin accents on light surfaces.
  static const LinearGradient goldDeepGradient = LinearGradient(
    colors: [gold600, gold600],
  );

  /// Kept for API compatibility; surfaces are flat now (no light sweep).
  static const LinearGradient sheen = LinearGradient(
    colors: [Color(0x00FFFFFF), Color(0x00FFFFFF)],
  );

  /// Kept for API compatibility; the ambient glow is gone (flat surfaces).
  static RadialGradient ambient(ThemeColors c, bool isDark) => RadialGradient(
    colors: [Colors.transparent, Colors.transparent],
  );

  /// Soft two-corner tint that gives surfaces a lit-from-above feel.
  ///
  /// The tint is blended into the surface colour itself, so every box that
  /// paints this gradient (dialogs, sheets, cards, banners) stays fully
  /// opaque. A gradient replaces `color` when both are set, so a transparent
  /// gradient here used to make whole dialogs see-through.
  /// A barely-there warm wash: the surface is *lifted* toward light at the
  /// top and settles back by the bottom edge. Tint strengths stay ≤6% so a
  /// sheet still reads as air over the page instead of a filled panel.
  static LinearGradient wash(ThemeColors c, bool isDark) {
    final Color base = isDark ? c.surfaceHigh : c.surface;
    // Flat: one solid surface colour, no diagonal tint drifting the panel.
    return LinearGradient(colors: [base, base]);
  }

  /// Dialog / popup panel fill — flat, quiet, professional.
  ///
  /// `wash` is a *diagonal* gradient with a gold-tinted corner: on a big
  /// dialog the surface colour drifted from corner to corner, so the panel
  /// looked smudged and the gold tint turned the cream grey-brown. Panels
  /// stay one calm colour and lift by ~3% only along the vertical, which
  /// still catches light at the top edge without painting a haze over it.
  static LinearGradient panel(ThemeColors c, bool isDark) {
    final Color base = isDark ? c.surfaceHigh : c.surface;
    // Flat fill: no gradient at all, so panels read as solid surfaces.
    return LinearGradient(colors: [base, base]);
  }

  /// Dock / floating-chrome fill: warm at the top edge, settling to the plain
  /// surface at the bottom. Fully opaque so content never shows through the
  /// bar while animating.
  static LinearGradient glass(ThemeColors c, bool isDark) => LinearGradient(
    colors: [isDark ? c.surfaceHigh : c.surface, isDark ? c.surfaceHigh : c.surface],
  );

  // ── Elevation ───────────────────────────────────────────────────────────
  /// No elevation: the app is flat. Kept as an API so every call site that
  /// asked for a shadow simply paints nothing instead of a soft halo.
  static List<BoxShadow> lift(bool isDark, {double blur = 24, double y = 10}) =>
      const <BoxShadow>[];

  static List<BoxShadow> glow(
    Color color, {
    double alpha = 0.30,
    double blur = 20,
    double spread = 0.0,
  }) =>
      const <BoxShadow>[];

  static BorderSide goldEdge(ThemeColors c, bool isDark, {double alpha = 0.28}) =>
      BorderSide(color: c.primary.withValues(alpha: isDark ? alpha + 0.10 : alpha), width: 1.0);

  static BorderSide neutralEdge(ThemeColors c, bool isDark) => BorderSide(
    color: isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.05),
    width: 1.0,
  );

  /// Gold ink that stays legible on the active theme.
  static Color inkOnGold(bool isDark) => ink;
}

// ══════════════════════════════════════════════════════════════════════════
//  Shared atoms
// ══════════════════════════════════════════════════════════════════════════

/// Gold gradient text (titles, brand marks). Uses a shader mask so it stays
/// crisp on every DPR.
class AppGoldText extends StatelessWidget {
  final String text;
  final double fontSize;
  final FontWeight fontWeight;
  final TextAlign? textAlign;
  final double height;
  final TextOverflow? overflow;
  final int? maxLines;

  const AppGoldText(
    this.text, {
    super.key,
    this.fontSize = 18,
    this.fontWeight = FontWeight.w800,
    this.textAlign,
    this.height = 1.25,
    this.overflow,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppState.instance.isDarkMode;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? const [AppDesign.gold100, AppDesign.gold300, AppDesign.gold500]
            : const [AppDesign.gold700, AppDesign.gold500, AppDesign.gold700],
      ).createShader(rect),
      child: Text(
        text,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
        style: TextStyle(
          fontFamily: 'cairo',
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: height,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// A 1px gold hairline that fades at both ends — the recurring "line" motif.
class AppHairline extends StatelessWidget {
  final double height;
  final double? width;
  final EdgeInsetsGeometry? margin;
  final double opacity;

  const AppHairline({
    super.key,
    this.height = 1,
    this.width,
    this.margin,
    this.opacity = 0.45,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    return Container(
      height: height,
      width: width,
      margin: margin,
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Four-stop brass rule. Gold only reads as metal when a dark brass, a mid
/// tone and a bright highlight sit next to each other; a single colour fades
/// into a glow instead. Used for section rules and header underlines.
class AppMetalRule extends StatelessWidget {
  final double height;
  final double opacity;
  final EdgeInsetsGeometry? margin;

  const AppMetalRule({
    super.key,
    this.height = 1.2,
    this.opacity = 0.55,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    return Container(
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        color: c.primary.withValues(alpha: opacity),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
//  Motion tokens
// ══════════════════════════════════════════════════════════════════════════

/// The app's motion physics, mirroring Material 3 Expressive's split between
/// *spatial* motion (position, size, scale — allowed to overshoot) and
/// *effects* motion (colour, opacity — must never overshoot).
///
/// Drive animations with `controller.animateWith(SpringSimulation(...))` or
/// `Curves` for the effect channel. Prefer these over new magic durations.
abstract final class AppMotion {
  /// Movement, scale and corner-radius changes. Light bounce.
  static const SpringDescription spatial = SpringDescription(
    mass: 1,
    stiffness: 400,
    damping: 28,
  );

  /// Heavier elements (sheets, docks, page transitions): softer landing.
  static const SpringDescription settle = SpringDescription(
    mass: 1,
    stiffness: 320,
    damping: 25,
  );

  /// Colour / opacity / shadow. Critically damped: no overshoot, ever.
  static const SpringDescription effects = SpringDescription(
    mass: 1,
    stiffness: 460,
    damping: 40,
  );

  /// Press-in is a fast ease; the spring only plays on release.
  static const Duration pressIn = Duration(milliseconds: 90);
}

/// Honeyed ambient backdrop used behind dialogs/sheets so gold light bleeds in.
class AppAmbient extends StatelessWidget {
  final Widget child;
  const AppAmbient({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}

/// Press feedback with a light haptic tick — used by every tappable control.
///
/// Press-in is a short ease; release is a real spring, so every button in the
/// app settles with a tiny overshoot instead of stopping dead (the Material 3
/// "spatial" idea, done with Flutter's own [SpringSimulation]).
class AppPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;

  const AppPressable({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = 0.96,
    this.haptic = true,
  });

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1.0,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _press() {
    _controller.animateTo(
      widget.scale,
      duration: AppMotion.pressIn,
      curve: Curves.easeOut,
    );
  }

  void _release() {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1.0;
      return;
    }
    _controller.animateWith(
      SpringSimulation(AppMotion.spatial, _controller.value, 1.0, 0.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _press(),
      onTapUp: widget.onTap == null ? null : (_) => _release(),
      onTapCancel: widget.onTap == null ? null : _release,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.scale(
          scale: _controller.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// The single filled CTA style of the app: gold gradient, ink text, soft glow.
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
    this.height = 48,
    this.destructive = false,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final bool enabled = onPressed != null;
    final gradient = destructive
        ? LinearGradient(colors: [c.red, c.red])
        : AppDesign.goldGradient;

    final button = AppPressable(
      onTap: onPressed,
      child: AnimatedOpacity(
        duration: AppDesign.fast,
        opacity: enabled ? 1.0 : 0.45,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(AppDesign.rMd),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.14),
              width: 1,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: AppDesign.sheen,
                      borderRadius: BorderRadius.circular(AppDesign.rMd),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          destructive ? Colors.white : AppDesign.ink,
                        ),
                      ),
                    )
                  else if (icon != null) ...[
                    Icon(
                      icon,
                      size: 19,
                      color: destructive ? Colors.white : AppDesign.ink,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.1,
                        color: destructive ? Colors.white : AppDesign.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Quiet secondary button (surface + hairline) matching [AppGoldButton].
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
    this.height = 46,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;
    final button = AppPressable(
      onTap: onPressed,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.black.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(AppDesign.rMd),
          border: Border.all(
            color: (destructive ? c.red : c.primary)
                .withValues(alpha: isDark ? 0.26 : 0.20),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 18,
                color: destructive ? c.red : c.primary,
              ),
              const SizedBox(width: 7),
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
                  color: destructive ? c.red : c.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Gold-tinted icon badge (settings tiles, guide rows, section markers).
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
    this.size = 38,
    this.radius = 12,
    this.tint,
  }) : assert(icon != null || child != null, 'icon or child required');

  @override
  Widget build(BuildContext context) {
    final isDark = AppState.instance.isDarkMode;
    final Color color = tint ?? AppState.instance.colors.primary;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.34 : 0.24),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: child ??
          Icon(
            icon,
            size: size * 0.52,
            color: color,
          ),
    );
  }
}

/// Elevated surface with a gold hairline and lit-from-above wash.
class AppSurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final bool glow;
  final VoidCallback? onTap;

  const AppSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.radius = AppDesign.rLg,
    this.glow = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;

    final Widget card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: isDark ? c.surfaceHigh : c.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : c.border,
          width: 1,
        ),
      ),
      child: child,
    );

    if (onTap == null) return card;
    return AppPressable(onTap: onTap, scale: 0.99, haptic: false, child: card);
  }
}

/// Gold progress line used by download / countdown surfaces.
class AppGoldProgress extends StatelessWidget {
  final double? value;
  final double height;
  const AppGoldProgress({super.key, required this.value, this.height = 3});

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final isDark = AppState.instance.isDarkMode;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDesign.rPill),
      child: LinearProgressIndicator(
        value: value,
        minHeight: height,
        backgroundColor: c.primary.withValues(alpha: isDark ? 0.16 : 0.10),
        valueColor: AlwaysStoppedAnimation<Color>(c.primary),
      ),
    );
  }
}

/// Small gold-tinted status pill (permission tags, model specs, rule counts).
/// The one chip style used across dialogs and sheets.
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
    final app = AppState.instance;
    final isDark = app.isDarkMode;
    final tint = color ?? app.colors.primary;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 7.5 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(AppDesign.rSm),
        border: Border.all(
          color: tint.withValues(alpha: isDark ? 0.24 : 0.16),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 11 : 12.5, color: tint),
            const SizedBox(width: 4.5),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'cairo',
              fontSize: dense ? 9.8 : 10.8,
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

/// Micro section heading: gold dot, label, then a hairline that fades out.
/// Gives every sheet and dialog the same rhythm of "line + label".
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
    final app = AppState.instance;
    final c = app.colors;
    final isDark = app.isDarkMode;

    return Padding(
      padding: margin,
      child: Row(
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: c.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              fontFamily: 'cairo',
              fontSize: 10.5,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w800,
              color: isDark ? AppDesign.gold200 : c.primary,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: AppMetalRule(height: 1)),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}
