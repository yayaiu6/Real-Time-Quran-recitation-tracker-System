/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  MOTION TOKENS — Material 3
///
///  Durations and easings are the Material 3 motion tokens
///  (m3.material.io/styles/motion/easing-and-duration/tokens-specs):
///
///    md.sys.motion.duration.short2    100ms  press feedback
///    md.sys.motion.duration.short4    200ms  small in-place change
///    md.sys.motion.duration.medium1   250ms  component change
///    md.sys.motion.duration.medium2   300ms  content swap
///    md.sys.motion.duration.medium4   400ms  element entering the screen
///
///    emphasized            cubic-bezier(0.2, 0, 0, 1)       start + end on screen
///    emphasizedDecelerate  cubic-bezier(0.05, 0.7, 0.1, 1) entering
///    emphasizedAccelerate  cubic-bezier(0.3, 0, 0.8, 0.15) leaving
///
///  Rules for everything inside `lib/ui/`:
///  1. Animate transform + opacity only; never layout in a hot path.
///  2. Repaint with `CustomPainter(repaint: controller)` instead of rebuilding
///     widgets every frame.
///  3. Route every duration through [resolve] so reduce-motion is honoured.
///  4. Enter and leave with different curves: `ease` in, `exit` out.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'package:flutter/material.dart';

abstract final class AppMotion {
  // ── Durations (md.sys.motion.duration) ──────────────────────────────────
  static const Duration short2 = Duration(milliseconds: 100);
  static const Duration short4 = Duration(milliseconds: 200);
  static const Duration medium1 = Duration(milliseconds: 250);
  static const Duration medium2 = Duration(milliseconds: 300);
  static const Duration medium4 = Duration(milliseconds: 400);

  // ── Semantic durations used across the app ──────────────────────────────
  static const Duration instant = short2; // press feedback
  static const Duration fast = short4; // small change in place
  static const Duration base = medium1; // component change
  static const Duration slow = medium2; // content swap

  // ── Curves (md.sys.motion.easing) ───────────────────────────────────────
  static const Curve emphasized = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  /// Decelerating ease: content arriving and settling into place.
  static const Curve ease = emphasizedDecelerate;

  /// Accelerating ease: content leaving the screen.
  static const Curve exit = emphasizedAccelerate;

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration resolve(BuildContext context, Duration duration) =>
      reduceMotion(context) ? Duration.zero : duration;
}
