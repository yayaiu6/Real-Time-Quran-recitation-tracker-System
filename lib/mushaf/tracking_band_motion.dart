import 'dart:ui' show RRect;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

typedef TrackingBandTarget = ({
  int wordIndex,
  int line,
  (int, int) ayah,
  RRect box,
});

/// The ticker repaints only the tracking bands. Resolving a target in paint
/// lets the band use the same QVP layout as the page without rebuilding it.
class TrackingBandMotion extends ChangeNotifier {
  TrackingBandMotion(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  TrackingBandTarget? _target;
  TrackingBandTarget? _from;
  double _startOpacity = 1;
  bool _crossesLine = false;
  double _progress = 1;
  int _durationMs = 135;
  Object? _epoch;

  TrackingBandTarget? get current {
    final target = _target;
    final from = _from;
    if (target == null || from == null || _progress == 1) return target;
    return (
      wordIndex: target.wordIndex,
      line: target.line,
      ayah: target.ayah,
      box: RRect.lerp(from.box, target.box, _progress)!,
    );
  }

  double get currentOpacity {
    final opacity = _startOpacity + (1 - _startOpacity) * _progress;
    // Keep a single visible band, but soften it while it crosses other words.
    return _crossesLine
        ? opacity * (1 - 2.2 * _progress * (1 - _progress))
        : opacity;
  }

  void setTarget(
    TrackingBandTarget? target, {
    required Object epoch,
    required bool animate,
  }) {
    final last = _target;
    if (target == last && _epoch == epoch && (animate || !_ticker.isActive)) {
      return;
    }
    final drawn = current;
    final drawnOpacity = currentOpacity;
    final contiguous =
        target != null &&
        last != null &&
        target.wordIndex == last.wordIndex + 1 &&
        epoch == _epoch;
    _ticker.stop();
    _target = target;
    _epoch = epoch;
    _from = null;
    _startOpacity = 1;
    _crossesLine = false;
    _progress = 1;
    if (!animate || !contiguous || drawn == null) return;

    _from = drawn;
    _startOpacity = drawnOpacity;
    _crossesLine = drawn.line != target.line;
    _durationMs = _crossesLine ? 190 : 135;
    _progress = 0;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final fraction = (elapsed.inMicroseconds / (_durationMs * 1000)).clamp(
      0.0,
      1.0,
    );
    _progress = (_crossesLine ? Curves.easeOut : Curves.easeOutCubic).transform(
      fraction,
    );
    if (fraction == 1) {
      _ticker.stop();
      _from = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
