import 'package:flutter/material.dart';
import '../../../core/app_state.dart';
import '../../theme/app_theme.dart';

// ══════════════════════════════════════════════════════════════════════════════
// 1. DESIGN TOKENS
// ══════════════════════════════════════════════════════════════════════════════

/// Centralized Design Tokens for all dialogs, modal sheets, and popups.
abstract final class DialogTokens {
  // ── Radii ──
  static const double dialogRadius = 6.0;
  static const double sheetRadius = 6.0;

  /// Dialog silhouette: uniform, tight corners. The earlier asymmetric pair
  /// read as accidental once the radii shrank, so every corner is the same.
  static BorderRadius dialogCorners(bool isArabic) =>
      BorderRadius.circular(dialogRadius);
  static const double handleRadius = 2.0;
  static const double cardRadius = 4.0;
  static const double buttonRadius = 4.0;
  static const double pillRadius = 6.0;

  // ── Handle Dimensions ──
  static const double handleWidth = 46.0;
  static const double handleHeight = 3.5;

  // ── Insets & Sizing ──
  static const double defaultDialogMaxWidth = 400.0;
  static const double defaultSheetMaxHeightFactor = 0.85;
  static const EdgeInsets dialogInsetPadding =
      EdgeInsets.symmetric(horizontal: 16, vertical: 16);
  static const EdgeInsets dialogContentPadding =
      EdgeInsets.fromLTRB(16, 10, 16, 16);

  // ── Barrier Dimming ──
  static final Color barrierColor = Colors.black.withValues(alpha: 0.42);

  // ── Borders ──
  /// A quiet machined edge, not a gold ring. The tinted gold outline fought
  /// the diagonal gradient and made panels look dusty; a neutral hairline
  /// lets the surface itself carry the look.
  static BorderSide borderSide(ThemeColors c, bool isDark) => BorderSide(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.06),
        width: 1.0,
      );

  static BorderSide sheetBorderSide(ThemeColors c, bool isDark) => BorderSide(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.black.withValues(alpha: 0.06),
        width: 1.0,
      );

  // ── Elevation ──
  /// Flat: no drop shadows on panels. Kept as an API so the shells read the
  /// same while every dialog sits flush on its scrim.
  static List<BoxShadow> dialogShadow(bool isDark) => const <BoxShadow>[];

  static List<BoxShadow> sheetShadow(bool isDark) => const <BoxShadow>[];
}

// ══════════════════════════════════════════════════════════════════════════════
// 2. ATOMIC MICRO-COMPONENTS
// ══════════════════════════════════════════════════════════════════════════════

/// Standardized drag handle bar for bottom sheets.
class AppDragHandle extends StatelessWidget {
  final double width;
  final double height;
  final EdgeInsetsGeometry padding;

  const AppDragHandle({
    super.key,
    this.width = DialogTokens.handleWidth,
    this.height = DialogTokens.handleHeight,
    this.padding = const EdgeInsets.only(top: 14, bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isDark = app.isDarkMode;

    return Center(
      child: Padding(
        padding: padding,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: c.primary.withValues(alpha: isDark ? 0.55 : 0.38),
            borderRadius: BorderRadius.circular(DialogTokens.handleRadius),
          ),
        ),
      ),
    );
  }
}

/// The single exit control shared by every modal: a neutral disc.
class AppCloseIconButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;

  const AppCloseIconButton({
    super.key,
    this.onPressed,
    this.tooltip,
    this.size = 32,
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isDark = app.isDarkMode;
    final isAr = app.isArabic;

    return Tooltip(
      message: tooltip ?? (isAr ? 'إغلاق' : 'Close'),
      child: InkWell(
        onTap: onPressed ?? () => Navigator.of(context).maybePop(),
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.05),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.09),
              width: 1,
            ),
          ),
          child: Icon(
            Icons.close_rounded,
            size: size * 0.52,
            color: c.muted,
          ),
        ),
      ),
    );
  }
}

/// Standardized signature modal header for bottom sheets and dialogs.
/// Displays Title + Subtitle on start, optional extra actions, and a tactile Close (X) button on end.
class AppModalHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget>? actions;
  final VoidCallback? onClose;
  final bool showCloseButton;
  final EdgeInsetsGeometry padding;

  const AppModalHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions,
    this.onClose,
    this.showCloseButton = true,
    this.padding = const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 6),
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isAr = app.isArabic;

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.text,
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: isAr ? 0.0 : -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: c.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actions != null) ...actions!,
          if (showCloseButton)
            AppCloseIconButton(
              onPressed: onClose ??
                  (Navigator.of(context).canPop()
                      ? () => Navigator.of(context).pop()
                      : null),
            ),
        ],
      ),
    );
  }
}

/// Tactile button wrapper with spring scale press feedback.
class AppScaleButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double scaleDown;
  final Duration duration;

  const AppScaleButton({
    super.key,
    required this.child,
    required this.onTap,
    this.scaleDown = 0.96,
    this.duration = const Duration(milliseconds: 110),
  });

  @override
  State<AppScaleButton> createState() => _AppScaleButtonState();
}

class _AppScaleButtonState extends State<AppScaleButton> {
  bool _isDown = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _isDown = true),
      onTapUp: (_) => setState(() => _isDown = false),
      onTapCancel: () => setState(() => _isDown = false),
      onTap: () {
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _isDown ? widget.scaleDown : 1.0,
        duration: widget.duration,
        curve: _isDown ? Curves.easeOutQuad : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Ultra-smooth segmented pill selector used across sheets and dialogs.
class AppSegmentedPillSelector extends StatelessWidget {
  final List<String> labels;
  final List<IconData>? icons;
  final int selected;
  final ThemeColors c;
  final ValueChanged<int> onSelected;
  final double height;

  const AppSegmentedPillSelector({
    super.key,
    required this.labels,
    this.icons,
    required this.selected,
    required this.c,
    required this.onSelected,
    this.height = 38.0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppState.instance.isDarkMode;

    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(DialogTokens.pillRadius),
        border: Border.all(
          color: c.primary.withValues(alpha: isDark ? 0.18 : 0.13),
          width: 0.9,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = constraints.maxWidth / labels.length;

          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: Directionality.of(context) == TextDirection.ltr
                    ? selected * pillWidth
                    : (labels.length - 1 - selected) * pillWidth,
                top: 0,
                bottom: 0,
                width: pillWidth,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppDesign.gold400,
                    borderRadius: BorderRadius.circular(DialogTokens.pillRadius - 2),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                      width: 0.9,
                    ),
                  ),
                ),
              ),
              Row(
                children: List.generate(labels.length, (i) {
                  final isSel = i == selected;
                  // Selected labels sit on the gold thumb, so they use ink.
                  final activeColor = AppDesign.ink;

                  return Expanded(
                    child: GestureDetector(
                      onTap: () {
                        onSelected(i);
                      },
                      behavior: HitTestBehavior.opaque,
                      // Scale the segment down instead of overflowing when
                      // the label is wider than its share of the track.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (icons != null && i < icons!.length) ...[
                              Icon(
                                icons![i],
                                size: 16,
                                color: isSel ? activeColor : c.muted,
                              ),
                              const SizedBox(width: 6),
                            ],
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 180),
                              style: TextStyle(
                                color: isSel ? activeColor : c.muted,
                                fontSize: 13,
                                fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                              ),
                              child: Text(labels[i], maxLines: 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Reusable Hero Icon badge displayed prominently at the top of dialogs.
class AppDialogHeroIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double iconSize;
  final double padding;
  final bool isCircle;

  const AppDialogHeroIcon({
    super.key,
    required this.icon,
    this.color,
    this.iconSize = 32,
    this.padding = 16,
    this.isCircle = true,
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isDark = app.isDarkMode;
    final tint = color ?? c.primary;

    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: isDark ? 0.14 : 0.09),
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(6),
        border: Border.all(
          color: tint.withValues(alpha: isDark ? 0.30 : 0.20),
          width: 1,
        ),
      ),
      child: Icon(
        icon,
        color: isDark ? AppDesign.gold200 : tint,
        size: iconSize,
      ),
    );
  }
}

/// Subtle informative banner used across dialogs to highlight tips or caveats.
class AppDialogInfoBanner extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? accentColor;
  final TextAlign textAlign;

  const AppDialogInfoBanner({
    super.key,
    required this.text,
    this.icon,
    this.accentColor,
    this.textAlign = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final isDark = app.isDarkMode;
    final accent = accentColor ?? c.primary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.09 : 0.06),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.20 : 0.14),
          width: 0.9,
        ),
      ),
      child: icon != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    textAlign: textAlign,
                    style: TextStyle(
                      color: accent,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            )
          : Text(
              text,
              textAlign: textAlign,
              style: TextStyle(
                color: accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
    );
  }
}

/// Action item specification for [AppDialogActionButtons].
class AppDialogActionItem {
  final String label;
  final VoidCallback onPressed;
  final bool isDestructive;
  final bool isLoading;

  const AppDialogActionItem({
    required this.label,
    required this.onPressed,
    this.isDestructive = false,
    this.isLoading = false,
  });
}

/// Unified dialog action button row (Primary + Optional Secondary).
class AppDialogActionButtons extends StatelessWidget {
  final AppDialogActionItem primary;
  final AppDialogActionItem? secondary;

  const AppDialogActionButtons({
    super.key,
    required this.primary,
    this.secondary,
  });

  @override
  Widget build(BuildContext context) {
    final primaryBtn = AppGoldButton(
      label: primary.label,
      onPressed: primary.isLoading ? null : primary.onPressed,
      destructive: primary.isDestructive,
      loading: primary.isLoading,
      expand: true,
      height: 48,
    );

    if (secondary == null) return primaryBtn;

    return Row(
      children: [
        Expanded(
          child: AppQuietButton(
            label: secondary!.label,
            onPressed: secondary!.isLoading ? null : secondary!.onPressed,
            destructive: secondary!.isDestructive,
            expand: true,
            height: 48,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: primaryBtn),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 3. BASE DIALOG SHELL (Centered Modal)
// ══════════════════════════════════════════════════════════════════════════════

typedef AppDialogContentBuilder = Widget Function(
  BuildContext context,
  ThemeColors colors,
  bool isArabic,
  bool isDark,
);

/// One-shot scale + fade so every modal arrives instead of popping.
///
/// The tween's end value never changes, so toggling a rule or switching theme
/// does not replay it. Skipped entirely when the OS asks for reduced motion.
class AppDialogEntrance extends StatelessWidget {
  final Widget child;
  const AppDialogEntrance({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.965 + 0.035 * t, child: child),
      ),
      child: child,
    );
  }
}

/// Standardized, theme-reactive modal dialog shell for Quran Tarteel.
class AppDialog extends StatelessWidget {
  final Widget? heroIcon;
  final String? title;
  final double? titleFontSize;
  final TextStyle? titleStyle;
  final String? subtitle;
  final Widget? banner;
  final Widget? content;
  final AppDialogContentBuilder? contentBuilder;
  final Widget? topTrailing;
  final AppDialogActionItem? primaryAction;
  final AppDialogActionItem? secondaryAction;
  final Widget? customActions;
  final double maxWidth;
  final double? maxHeight;
  final EdgeInsetsGeometry padding;
  final bool scrollable;
  final bool showCloseButton;

  const AppDialog({
    super.key,
    this.heroIcon,
    this.title,
    this.titleFontSize,
    this.titleStyle,
    this.subtitle,
    this.banner,
    this.content,
    this.contentBuilder,
    this.topTrailing,
    this.primaryAction,
    this.secondaryAction,
    this.customActions,
    this.maxWidth = DialogTokens.defaultDialogMaxWidth,
    this.maxHeight,
    this.padding = DialogTokens.dialogContentPadding,
    this.scrollable = false,
    this.showCloseButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([app.themeNotifier, app.languageNotifier]),
        builder: (context, _) {
          final c = app.colors;
          final isAr = app.isArabic;
          final isDark = app.isDarkMode;

          final effectiveContent = contentBuilder != null
              ? contentBuilder!(context, c, isAr, isDark)
              : content;

          final Widget dialogContent = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Title sits flush at the very top, level with the exit control.
              if (title != null ||
                  showCloseButton ||
                  topTrailing != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: title == null
                          ? const SizedBox.shrink()
                          : (titleStyle != null
                              ? Text(title!,
                                  textAlign: TextAlign.start,
                                  style: titleStyle)
                              : AppGoldText(
                                  title!,
                                  fontSize: titleFontSize ?? 19,
                                  textAlign: TextAlign.start,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  height: isAr ? 1.35 : 1.2,
                                )),
                    ),
                    if (topTrailing != null) topTrailing!,
                    if (topTrailing != null && showCloseButton)
                      const SizedBox(width: 6),
                    if (showCloseButton) const AppCloseIconButton(),
                  ],
                ),
                if (subtitle != null || banner != null || effectiveContent != null)
                  const SizedBox(height: 6),
              ],
              if (heroIcon != null) ...[
                Center(child: heroIcon!),
                const SizedBox(height: 10),
              ],
              if (subtitle != null) ...[
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.muted,
                    fontSize: 14.5,
                    height: 1.5,
                  ),
                ),
                if (banner != null || effectiveContent != null)
                  const SizedBox(height: 10),
              ],
              if (banner != null) ...[
                banner!,
                if (effectiveContent != null) const SizedBox(height: 10),
              ],
              if (effectiveContent != null) ...[
                if (scrollable)
                  Flexible(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: effectiveContent,
                    ),
                  )
                else
                  effectiveContent,
              ],
              if (customActions != null) ...[
                const SizedBox(height: 14),
                customActions!,
              ] else if (primaryAction != null) ...[
                const SizedBox(height: 14),
                AppDialogActionButtons(
                  primary: primaryAction!,
                  secondary: secondaryAction,
                ),
              ],
            ],
          );

          return Directionality(
            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
            child: Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: DialogTokens.dialogInsetPadding,
              child: AppDialogEntrance(
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: maxWidth,
                    maxHeight: maxHeight ?? double.infinity,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppDesign.panel(c, isDark),
                    borderRadius: DialogTokens.dialogCorners(isAr),
                    border: Border.fromBorderSide(
                      DialogTokens.borderSide(c, isDark),
                    ),
                    boxShadow: DialogTokens.dialogShadow(isDark),
                  ),
                  padding: padding,
                  child: dialogContent,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// 4. BASE BOTTOM SHEET SHELL
// ══════════════════════════════════════════════════════════════════════════════

typedef AppBottomSheetContentBuilder = Widget Function(
  BuildContext context,
  ThemeColors colors,
  bool isArabic,
  bool isDark,
);

/// The one floating modal shell: same silhouette, radius, scrim and exit
/// control as the voice-search dialog, used by every non-[AppDialog] modal.
class AppFloatingModal extends StatelessWidget {
  final Widget? child;
  final AppBottomSheetContentBuilder? builder;
  final Widget? header;
  final AppBottomSheetContentBuilder? headerBuilder;
  final double maxHeightFactor;
  final bool isFixed;
  final double maxWidth;
  final EdgeInsetsGeometry padding;
  final Listenable? extraListenable;

  const AppFloatingModal({
    super.key,
    this.child,
    this.builder,
    this.header,
    this.headerBuilder,
    this.maxHeightFactor = DialogTokens.defaultSheetMaxHeightFactor,
    this.isFixed = false,
    this.maxWidth = 480,
    this.padding = EdgeInsets.zero,
    this.extraListenable,
  }) : assert(child != null || builder != null, 'Provide either child or builder');

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;

    final listenables = extraListenable != null
        ? [app.themeNotifier, app.languageNotifier, extraListenable!]
        : [app.themeNotifier, app.languageNotifier];

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge(listenables),
        builder: (context, _) {
          final c = app.colors;
          final isAr = app.isArabic;
          final isDark = app.isDarkMode;
          final maxHeight = MediaQuery.sizeOf(context).height * maxHeightFactor;

          final effectiveHeader = headerBuilder != null
              ? headerBuilder!(context, c, isAr, isDark)
              : header;

          final effectiveChild =
              builder != null ? builder!(context, c, isAr, isDark) : child!;

          return Directionality(
            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
            child: Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: DialogTokens.dialogInsetPadding,
              child: AppDialogEntrance(
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: maxWidth,
                    maxHeight: maxHeight,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppDesign.panel(c, isDark),
                    borderRadius: DialogTokens.dialogCorners(isAr),
                    border: Border.fromBorderSide(
                      DialogTokens.borderSide(c, isDark),
                    ),
                    boxShadow: DialogTokens.dialogShadow(isDark),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisSize: isFixed ? MainAxisSize.max : MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header and exit control share the top line so the
                        // title never floats below an empty strip.
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            16,
                            4,
                            10,
                            0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: effectiveHeader ??
                                    const SizedBox.shrink(),
                              ),
                              const SizedBox(width: 8),
                              const AppCloseIconButton(),
                            ],
                          ),
                        ),
                        if (isFixed)
                          Expanded(
                            child: Padding(
                              padding: padding,
                              child: effectiveChild,
                            ),
                          )
                        else
                          Flexible(
                            child: Padding(
                              padding: padding,
                              child: effectiveChild,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
