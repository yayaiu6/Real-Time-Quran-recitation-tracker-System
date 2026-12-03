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
  static const Color gold50 = Color(0xFFFDF8EC);
  static const Color gold100 = Color(0xFFF8EDD3);
  static const Color gold200 = Color(0xFFF0D69B);
  static const Color gold300 = Color(0xFFE4BC6B);
  static const Color gold400 = Color(0xFFD3A24B);
  static const Color gold500 = Color(0xFFB98A35);
  static const Color gold600 = Color(0xFFA0711C);
  static const Color gold700 = Color(0xFF845A12);
  static const Color gold800 = Color(0xFF65440C);
  static const Color gold900 = Color(0xFF3F2A08);
  static const Color ink = Color(0xFF221A0E);
  static const Color cream = Color(0xFFF7F1E4);

  // ── Shape language ──────────────────────────────────────────────────────
  static const double rXs = 8.0;
  static const double rSm = 12.0;
  static const double rMd = 16.0;
  static const double rLg = 20.0;
  static const double rXl = 26.0;
  static const double rSheet = 30.0;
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
  /// Solid gold used for filled hero elements (mic key, CTA buttons).
  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gold200, gold400, gold600],
    stops: [0.0, 0.48, 1.0],
  );

  /// Deeper gold, used for text and thin accents on light surfaces.
  static const LinearGradient goldDeepGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gold500, gold700, gold900],
    stops: [0.0, 0.55, 1.0],
  );

  /// Diagonal light sweep laid over gold fills.
  static const LinearGradient sheen = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x40FFFFFF), Color(0x00FFFFFF), Color(0x1AFFFFFF)],
    stops: [0.0, 0.45, 1.0],
  );

  /// Quiet ambient wash behind dialogs, sheets and the reading canvas.
  static RadialGradient ambient(ThemeColors c, bool isDark) => RadialGradient(
    center: const Alignment(0.0, -1.05),
    radius: 1.35,
    colors: [
      c.primary.withValues(alpha: isDark ? 0.14 : 0.07),
      Colors.transparent,
    ],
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
    // Light theme lifts with white (a gold lift turns the cream tan and makes
    // the panel feel heavy); dark theme can only lift with a little gold.
    final Color lit = Color.alphaBlend(
      (isDark ? c.primary : Colors.white).withValues(
        alpha: isDark ? 0.06 : 0.45,
      ),
      base,
    );
    final Color settled = Color.alphaBlend(
      c.primary.withValues(alpha: isDark ? 0.02 : 0.025),
      base,
    );
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [lit, base, settled],
      stops: const [0.0, 0.55, 1.0],
    );
  }

  /// Dock / floating-chrome fill: warm at the top edge, settling to the plain
  /// surface at the bottom. Fully opaque so content never shows through the
  /// bar while animating.
  static LinearGradient glass(ThemeColors c, bool isDark) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: isDark
        ? [
            Color.alphaBlend(c.primary.withValues(alpha: 0.12), c.surfaceHigh),
            c.surfaceHigh,
            c.surface,
          ]
        : [
            c.surface,
            Color.alphaBlend(c.primary.withValues(alpha: 0.05), c.surfaceHigh),
          ],
    stops: isDark ? const [0.0, 0.45, 1.0] : const [0.0, 1.0],
  );

  // ── Elevation ───────────────────────────────────────────────────────────
  static List<BoxShadow> lift(bool isDark, {double blur = 24, double y = 10}) => [
    BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.09),
      blurRadius: blur,
      offset: Offset(0, y),
    ),
  ];

  static List<BoxShadow> glow(
    Color color, {
    double alpha = 0.30,
    double blur = 20,
    double spread = 0.0,
  }) => [
    BoxShadow(
      color: color.withValues(alpha: alpha),
      blurRadius: blur,
      spreadRadius: spread,
    ),
  ];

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
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            c.primary.withValues(alpha: opacity),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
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
    final isDark = AppState.instance.isDarkMode;
    return Container(
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
          colors: [
            c.primary.withValues(alpha: 0.08),
            c.primary.withValues(alpha: opacity * 0.55),
            AppDesign.gold200.withValues(alpha: isDark ? 0.95 : 0.80),
            c.primary.withValues(alpha: opacity * 0.45),
            c.primary.withValues(alpha: 0.06),
          ],
          stops: const [0.0, 0.28, 0.5, 0.72, 1.0],
        ),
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
  Widget build(BuildContext context) {
    final app = AppState.instance;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: AppDesign.ambient(app.colors, app.isDarkMode),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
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
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.red.withValues(alpha: 0.92), c.red.withValues(alpha: 0.72)],
          )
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
              color: Colors.white.withValues(alpha: 0.28),
              width: 1,
            ),
            boxShadow: destructive
                ? AppDesign.glow(c.red, alpha: 0.24, blur: 16)
                : [
                    ...AppDesign.glow(AppDesign.gold500, alpha: 0.34, blur: 18),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.10),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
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
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'cairo',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.1,
                      color: destructive ? Colors.white : AppDesign.ink,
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
            Text(
              label,
              style: TextStyle(
                fontFamily: 'cairo',
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: destructive ? c.red : c.textSecondary,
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: isDark ? 0.20 : 0.14),
            color.withValues(alpha: isDark ? 0.08 : 0.05),
          ],
        ),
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
        color: isDark ? c.surfaceHigh.withValues(alpha: 0.62) : c.surface,
        gradient: isDark ? AppDesign.wash(c, true) : null,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : c.border.withValues(alpha: 0.85),
          width: 1,
        ),
        boxShadow: glow ? AppDesign.lift(isDark, blur: 18, y: 6) : null,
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tint.withValues(alpha: isDark ? 0.18 : 0.12),
            tint.withValues(alpha: isDark ? 0.06 : 0.04),
          ],
        ),
        borderRadius: BorderRadius.circular(AppDesign.rPill),
        border: Border.all(
          color: tint.withValues(alpha: isDark ? 0.34 : 0.24),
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
              gradient: AppDesign.goldGradient,
              shape: BoxShape.circle,
              boxShadow: AppDesign.glow(c.primary, alpha: 0.32, blur: 6),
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
