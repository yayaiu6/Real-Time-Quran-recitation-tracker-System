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

    final Widget primaryButton = AppPrimaryButton(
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

/// One-shot fade + subtle scale/slide so modals arrive smoothly on the GPU
/// compositor without an [Opacity] saveLayer or per-frame builder callbacks.
class AppDialogEntrance extends StatefulWidget {
  final Widget child;

  const AppDialogEntrance({super.key, required this.child});

  @override
  State<AppDialogEntrance> createState() => _AppDialogEntranceState();
}

class _AppDialogEntranceState extends State<AppDialogEntrance>
    with SingleTickerProviderStateMixin {
  static final Animatable<Offset> _slideTween = Tween<Offset>(
    begin: const Offset(0, 0.025),
    end: Offset.zero,
  );
  static final Animatable<double> _scaleTween = Tween<double>(
    begin: 0.98,
    end: 1.0,
  );

  AnimationController? _ctrl;
  CurvedAnimation? _curved;
  Animation<Offset>? _slide;
  Animation<double>? _scale;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduce = AppMotion.reduceMotion(context);
    if (reduce) {
      _reduceMotion = true;
      return;
    }
    if (_ctrl == null) {
      _ctrl = AnimationController(vsync: this, duration: AppMotion.base);
      _curved = CurvedAnimation(parent: _ctrl!, curve: AppMotion.emphasized);
      _slide = _slideTween.animate(_curved!);
      _scale = _scaleTween.animate(_curved!);
      _ctrl!.forward();
    }
  }

  @override
  void dispose() {
    _curved?.dispose();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion || _ctrl == null) return widget.child;

    return FadeTransition(
      opacity: _curved!,
      child: SlideTransition(
        position: _slide!,
        child: ScaleTransition(scale: _scale!, child: widget.child),
      ),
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
    final BorderRadius radius = BorderRadius.circular(
      DialogTokens.dialogRadius,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: DialogTokens.dialogShadow(),
        ),
        child: Material(
          color: c.surface,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Standardized dialog shell.
class AppDialog extends StatelessWidget {
  final Widget? heroIcon;
  final String? title;
  final TextStyle? titleStyle;
  final String? subtitle;
  final Widget? banner;
  final Widget? content;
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
    final c = app.colors;
    final bool isAr = app.isArabic;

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
            style: AppType.body.copyWith(color: c.textSecondary, height: 1.55),
          ),
          if (banner != null || content != null) const SizedBox(height: 16),
        ],
        if (banner != null) ...[
          banner!,
          if (content != null) const SizedBox(height: 16),
        ],
        if (content != null) ...[
          if (scrollable)
            Flexible(child: SingleChildScrollView(child: content))
          else
            content!,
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
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// 4. BASE FLOATING MODAL SHELL
// ──────────────────────────────────────────────────────────────────────────────

typedef AppBottomSheetContentBuilder =
    Widget Function(BuildContext context, ThemeColors colors, bool isArabic);

/// Floating modal used by sheets and full custom panels.
class AppFloatingModal extends StatelessWidget {
  final AppBottomSheetContentBuilder builder;
  final AppBottomSheetContentBuilder? headerBuilder;
  final double maxHeightFactor;
  final bool isFixed;
  final double maxWidth;
  final EdgeInsetsGeometry padding;
  final bool showCloseButton;

  const AppFloatingModal({
    super.key,
    required this.builder,
    this.headerBuilder,
    this.maxHeightFactor = DialogTokens.defaultSheetMaxHeightFactor,
    this.isFixed = false,
    this.maxWidth = 500,
    this.padding = EdgeInsets.zero,
    this.showCloseButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;
    final bool isAr = app.isArabic;
    final double maxHeight =
        MediaQuery.sizeOf(context).height * maxHeightFactor;
    final Widget? effectiveHeader = headerBuilder?.call(context, c, isAr);
    final Widget effectiveChild = builder(context, c, isAr);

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
                          child: effectiveHeader ?? const SizedBox.shrink(),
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
                    child: Padding(padding: padding, child: effectiveChild),
                  )
                else
                  Flexible(
                    child: Padding(padding: padding, child: effectiveChild),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
