/// بسم الله الرحمن الرحيم
///
/// Shared interactive primitives for the UI layer. They centralise touch
/// targets, semantics, press feedback and haptics so individual screens do not
/// re-implement (and drift from) the same behaviour.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_state.dart';
import '../../theme/motion.dart';
import '../../theme/tokens.dart';

/// Small, intentional haptic vocabulary. Calls are fire-and-forget so a
/// platform without haptics can never block a gesture.
abstract final class AppHaptics {
  static void select() => unawaited(HapticFeedback.selectionClick());

  static void impact() => unawaited(HapticFeedback.lightImpact());

  static void confirm() => unawaited(HapticFeedback.mediumImpact());
}

/// Accessible icon-only action with a stable 48dp target.
///
/// Uses [IconButton] so the semantics, tooltip, ripple and focus behaviour stay
/// consistent with the platform.
class AppIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool isActive;
  final Color? tint;
  final double size;
  final double iconSize;
  final bool haptic;

  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isActive = false,
    this.tint,
    this.size = AppSize.touchTarget,
    this.iconSize = 21,
    this.haptic = true,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeColors c = AppState.instance.colors;
    final Color accent = tint ?? c.primary;
    final bool enabled = onTap != null;

    return IconButton(
      onPressed: enabled
          ? () {
              if (haptic) AppHaptics.select();
              onTap!();
            }
          : null,
      tooltip: tooltip,
      icon: Icon(icon, size: iconSize),
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        maximumSize: Size.square(size),
        padding: EdgeInsets.zero,
        backgroundColor: isActive
            ? accent.withValues(alpha: AppStateLayer.selected)
            : Colors.transparent,
        foregroundColor: enabled
            ? (isActive ? accent : c.textSecondary)
            : c.muted.withValues(alpha: 0.55),
        disabledForegroundColor: c.muted.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

/// Inset focus ring for controls built on [InkWell].
///
/// Flutter's default focus overlay is a faint tint, not an indicator; the
/// Web Interface Guidelines require a visible, unobscured focus ring on every
/// focusable element. The ring paints *inside* the control so focusing never
/// shifts layout, and it appears only for focus (never for pointer input).
class AppFocusRing extends StatefulWidget {
  final FocusNode focusNode;
  final double radius;
  final Widget child;

  const AppFocusRing({
    super.key,
    required this.focusNode,
    required this.radius,
    required this.child,
  });

  @override
  State<AppFocusRing> createState() => _AppFocusRingState();
}

class _AppFocusRingState extends State<AppFocusRing> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(covariant AppFocusRing old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_sync);
      widget.focusNode.addListener(_sync);
      _sync();
    }
  }

  void _sync() {
    final bool next = widget.focusNode.hasFocus;
    if (next != _visible && mounted) setState(() => _visible = next);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_sync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: AppMotion.resolve(context, AppMotion.instant),
              opacity: _visible ? 1 : 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: Border.all(
                    color: AppState.instance.colors.text,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Large filled primary action with press-scale feedback.
///
/// Semantics are explicit because the visual content may be an animated
/// waveform, spinner, or icon that a screen reader cannot infer.
class AppPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String semanticLabel;
  final bool toggled;
  final bool enabled;
  final double pressedScale;

  /// Corner radius of the keyboard focus ring. Defaults to the reader key's
  /// 18dp radius so the ring hugs the control it outlines.
  final double focusRingRadius;

  const AppPressable({
    super.key,
    required this.child,
    required this.onTap,
    required this.semanticLabel,
    this.toggled = false,
    this.enabled = true,
    this.pressedScale = 0.96,
    this.focusRingRadius = 18,
  });

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (!mounted || _pressed == value) return;
    setState(() => _pressed = value);
  }

  void _setFocused(bool value) {
    if (!mounted || _focused == value) return;
    setState(() => _focused = value);
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.enabled && widget.onTap != null;
    final Duration duration = AppMotion.resolve(context, AppMotion.instant);
    final ThemeColors c = AppState.instance.colors;

    return Semantics(
      button: true,
      enabled: enabled,
      toggled: widget.toggled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: _setFocused,
        // Desktop and TV remotes can reach this control with Tab + Enter.
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              AppHaptics.select();
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onTap: enabled ? widget.onTap : null,
          child: AnimatedScale(
            scale: _pressed ? widget.pressedScale : 1.0,
            duration: duration,
            curve: AppMotion.ease,
            child: Stack(
              children: [
                widget.child,
                // Inset focus ring: drawn over the child so focusing never
                // shifts layout or resizes the control.
                if (_focused)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            widget.focusRingRadius,
                          ),
                          border: Border.all(color: c.text, width: 2),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
