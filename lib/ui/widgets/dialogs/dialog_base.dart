import 'package:flutter/material.dart';
import '../../../core/app_state.dart';
import '../common/app_controls.dart';
import '../../theme/app_theme.dart';

// ──────────────────────────────────────────────────────────────────────────────
// 1. DESIGN TOKENS
// ──────────────────────────────────────────────────────────────────────────────

/// Shared geometry and scrim values for every modal surface.
abstract final class DialogTokens {
  static const double dialogRadius = AppRadius.sheet;
  static const double sheetRadius = AppRadius.sheet;
  static const double cardRadius = AppRadius.lg;
  static const double buttonRadius = AppDesign.rPill;

  static const double defaultDialogMaxWidth = AppSize.dialogMaxWidth;
  static const double defaultSheetMaxHeightFactor = 0.85;
  static const EdgeInsets dialogInsetPadding = EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 24,
  );
  static const EdgeInsets dialogContentPadding = EdgeInsets.fromLTRB(
    24,
    20,
    24,
    24,
  );

  /// Standard Material scrim: dim the page, keep it recognizable.
  static final Color barrierColor = const Color(
    0xFF000000,
  ).withValues(alpha: 0.42);

  static List<BoxShadow> dialogShadow() =>
      AppDesign.lift(blur: 40, y: 16, alpha: 0.16);
}

// ──────────────────────────────────────────────────────────────────────────────
// 2. ATOMIC COMPONENTS
// ──────────────────────────────────────────────────────────────────────────────

/// Quiet circular close control used by every modal.
class AppCloseIconButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;

  const AppCloseIconButton({
    super.key,
    this.onPressed,
    this.tooltip,
    this.size = AppSize.touchTarget,
  });

  @override
  State<AppCloseIconButton> createState() => _AppCloseIconButtonState();
}

class _AppCloseIconButtonState extends State<AppCloseIconButton> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final bool isAr = app.isArabic;
    final String label = widget.tooltip ?? (isAr ? 'إغلاق' : 'Close');

    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        child: AppFocusRing(
          focusNode: _focus,
          radius: AppRadius.pill,
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              focusNode: _focus,
              onTap: widget.onPressed ?? () => Navigator.of(context).maybePop(),
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: Icon(
                  Icons.close_rounded,
                  size: AppSize.iconLg,
                  color: c.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Simple tonal hero icon displayed at the top of dialogs.
class AppDialogHeroIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double iconSize;

  const AppDialogHeroIcon({
    super.key,
    required this.icon,
    this.color,
    this.iconSize = AppSize.iconXl,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppState.instance.colors;
    final Color tint = color ?? c.primary;

    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tint.withValues(alpha: AppStateLayer.container),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: tint, size: iconSize),
    );
  }
}

/// Tonal information banner used inside dialogs for tips and caveats.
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
    this.textAlign = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final Color accent = accentColor ?? app.colors.primary;

    final Widget label = Text(
      text,
      textAlign: textAlign,
      style: AppType.bodySmall.copyWith(color: app.colors.textSecondary),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: AppStateLayer.container),
        borderRadius: BorderRadius.circular(AppDesign.rMd),
      ),
      child: icon == null
          ? label
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: AppSize.iconRow, color: accent),
                const SizedBox(width: AppSpace.xs),
                Expanded(child: label),
              ],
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

/// Dialog action row: quiet text action + filled primary, aligned to the end.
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
    final ThemeColors c = AppState.instance.colors;

    final Widget primaryButton = AppGoldButton(
      label: primary.label,
      onPressed: primary.isLoading ? null : primary.onPressed,
      destructive: primary.isDestructive,
      loading: primary.isLoading,
      expand: secondary == null,
      height: 48,
    );

    if (secondary == null) return primaryButton;

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: secondary!.isLoading ? null : secondary!.onPressed,
          style: TextButton.styleFrom(
            foregroundColor: secondary!.isDestructive ? c.error : c.primary,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: const StadiumBorder(),
            textStyle: AppType.buttonFor(AppState.instance.isArabic),
          ),
          child: Text(secondary!.label),
        ),
        const SizedBox(width: AppSpace.xxs),
        primaryButton,
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// 3. BASE DIALOG SHELL
// ──────────────────────────────────────────────────────────────────────────────

typedef AppDialogContentBuilder =
    Widget Function(BuildContext context, ThemeColors colors, bool isArabic);

/// One-shot fade + rise so modals arrive smoothly. Skipped for reduced motion.
class AppDialogEntrance extends StatelessWidget {
  final Widget child;

  const AppDialogEntrance({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: reduceMotion ? Duration.zero : AppMotion.base,
      // Decelerates longer than easeOutCubic, so the panel settles rather
      // than stopping.
      curve: AppMotion.emphasized,
      builder: (context, t, child) {
        final double eased = AppMotion.emphasized.transform(t);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - eased)),
            child: Transform.scale(scale: 0.98 + 0.02 * eased, child: child),
          ),
        );
      },
      child: child,
    );
  }
}

/// Clean Material 3 modal panel: white surface, large radius, soft shadow.
class _AppModalPanel extends StatelessWidget {
  final ThemeColors c;
  final double maxWidth;
  final double maxHeight;
  final EdgeInsetsGeometry padding;
  final Widget child;

  const _AppModalPanel({
    required this.c,
    required this.maxWidth,
    required this.maxHeight,
    required this.padding,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(DialogTokens.dialogRadius),
        boxShadow: DialogTokens.dialogShadow(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Standardized, theme-reactive dialog shell.
class AppDialog extends StatelessWidget {
  final Widget? heroIcon;
  final String? title;
  final TextStyle? titleStyle;
  final String? subtitle;
  final Widget? banner;
  final Widget? content;
  final AppDialogContentBuilder? contentBuilder;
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
    this.titleStyle,
    this.subtitle,
    this.banner,
    this.content,
    this.contentBuilder,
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
        listenable: app.languageNotifier,
        builder: (context, _) {
          final c = app.colors;
          final bool isAr = app.isArabic;

          final Widget? effectiveContent = contentBuilder != null
              ? contentBuilder!(context, c, isAr)
              : content;

          final Widget dialogContent = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null || showCloseButton) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: title == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: AppSpace.xxs),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  title!,
                                  textAlign: TextAlign.start,
                                  style:
                                      titleStyle ??
                                      AppType.title.copyWith(
                                        color: c.text,
                                        height: isAr ? 1.35 : 1.25,
                                      ),
                                ),
                              ),
                            ),
                    ),
                    if (showCloseButton) const AppCloseIconButton(),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (heroIcon != null) ...[
                Center(child: heroIcon!),
                const SizedBox(height: 16),
              ],
              if (subtitle != null) ...[
                Text(
                  subtitle!,
                  textAlign: TextAlign.start,
                  style: AppType.body.copyWith(
                    color: c.textSecondary,
                    height: 1.55,
                  ),
                ),
                if (banner != null || effectiveContent != null)
                  const SizedBox(height: 16),
              ],
              if (banner != null) ...[
                banner!,
                if (effectiveContent != null) const SizedBox(height: 16),
              ],
              if (effectiveContent != null) ...[
                if (scrollable)
                  Flexible(
                    child: SingleChildScrollView(child: effectiveContent),
                  )
                else
                  effectiveContent,
              ],
              if (customActions != null) ...[
                const SizedBox(height: 20),
                customActions!,
              ] else if (primaryAction != null) ...[
                const SizedBox(height: 24),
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
                child: _AppModalPanel(
                  c: c,
                  maxWidth: maxWidth,
                  maxHeight: maxHeight ?? double.infinity,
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

// ──────────────────────────────────────────────────────────────────────────────
// 4. BASE FLOATING MODAL SHELL
// ──────────────────────────────────────────────────────────────────────────────

typedef AppBottomSheetContentBuilder =
    Widget Function(BuildContext context, ThemeColors colors, bool isArabic);

/// Floating modal used by sheets and full custom panels.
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
  final bool showCloseButton;

  const AppFloatingModal({
    super.key,
    this.child,
    this.builder,
    this.header,
    this.headerBuilder,
    this.maxHeightFactor = DialogTokens.defaultSheetMaxHeightFactor,
    this.isFixed = false,
    this.maxWidth = 500,
    this.padding = EdgeInsets.zero,
    this.extraListenable,
    this.showCloseButton = true,
  }) : assert(
         child != null || builder != null,
         'Provide either child or builder',
       );

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;

    final listenables = extraListenable != null
        ? [app.languageNotifier, extraListenable!]
        : [app.languageNotifier];

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge(listenables),
        builder: (context, _) {
          final c = app.colors;
          final bool isAr = app.isArabic;
          final double maxHeight =
              MediaQuery.sizeOf(context).height * maxHeightFactor;

          final effectiveHeader = headerBuilder != null
              ? headerBuilder!(context, c, isAr)
              : header;

          final Widget effectiveChild = builder != null
              ? builder!(context, c, isAr)
              : child!;

          return Directionality(
            textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
            child: Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: DialogTokens.dialogInsetPadding,
              child: AppDialogEntrance(
                child: _AppModalPanel(
                  c: c,
                  maxWidth: maxWidth,
                  maxHeight: maxHeight,
                  padding: EdgeInsets.zero,
                  child: Column(
                    mainAxisSize: isFixed ? MainAxisSize.max : MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (effectiveHeader != null || showCloseButton)
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            AppSpace.xl,
                            AppSpace.md,
                            AppSpace.md,
                            0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child:
                                    effectiveHeader ?? const SizedBox.shrink(),
                              ),
                              if (showCloseButton) ...[
                                const SizedBox(width: 8),
                                const AppCloseIconButton(),
                              ],
                            ],
                          ),
                        ),
                      if (effectiveHeader != null)
                        const SizedBox(height: AppSpace.sm),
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
          );
        },
      ),
    );
  }
}
