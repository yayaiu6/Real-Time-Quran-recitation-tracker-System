/// بسم الله الرحمن الرحيم
///
/// ──────────────────────────────────────────────────────────────────────────
///  DOCK NOTICE — shared status vocabulary for the reader dock
///
///  One model for every message that can appear beside the record key:
///  page-anchor waiting, skipped-word mistakes, tajweed hints, and anything
///  added later.
///
///  Contract:
///  • A [DockNotice] is presentation data only: bilingual copy, an icon, a
///    tone and a lifetime. Widgets never branch on message text.
///  • [DockNoticeController] owns visibility. Transient notices are throttled
///    by [DockNoticeController.minimumGap] and coalesced, so a burst of
///    mistakes produces one calm update instead of a flashing queue.
///  • Persistent notices (for example “recite to find your place”) own the
///    dock until cleared and outrank transient ones.
/// ──────────────────────────────────────────────────────────────────────────
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show IconData;

/// Visual severity of a dock notice. The pill resolves the actual colour from
/// the active [ThemeColors] palette; the model stays theme-free.
enum DockNoticeTone { info, warning, error }

/// Immutable payload for one dock notice.
@immutable
class DockNotice {
  /// Stable identity of the message kind. Consecutive shows of the same kind
  /// share [id]; the controller stamps [revision] so the dock can animate a
  /// fresh appearance.
  final String id;
  final String messageAr;
  final String messageEn;
  final IconData icon;
  final DockNoticeTone tone;

  /// How long a transient notice remains on screen. Null uses the controller
  /// default ([DockNoticeController.transientVisibleFor]).
  final Duration? visibleFor;

  /// Stamped by [DockNoticeController]; not set by callers.
  final int revision;

  const DockNotice({
    required this.id,
    required this.messageAr,
    required this.messageEn,
    required this.icon,
    this.tone = DockNoticeTone.info,
    this.visibleFor,
    this.revision = 0,
  });

  DockNotice copyWith({int? revision}) => DockNotice(
    id: id,
    messageAr: messageAr,
    messageEn: messageEn,
    icon: icon,
    tone: tone,
    visibleFor: visibleFor,
    revision: revision ?? this.revision,
  );
}

/// Owns the dock's single notice slot.
///
/// Transient behaviour:
/// • At most one notice appears per [minimumGap] (default: 2 seconds).
/// • Calls inside that window coalesce to the latest notice, so a burst of
///   mistakes never builds a backlog or stutters through every event.
/// • Each presented notice dismisses after its [DockNotice.visibleFor] or
///   [transientVisibleFor].
///
/// Persistent behaviour:
/// • [showPersistent] takes the slot until [clearPersistent]; transient
///   notices are ignored while it owns the dock.
class DockNoticeController {
  DockNoticeController({
    this.minimumGap = const Duration(seconds: 2),
    this.transientVisibleFor = const Duration(milliseconds: 2600),
    this.onPresent,
  });

  /// Minimum time between two transient presentations.
  final Duration minimumGap;

  /// Default on-screen lifetime of a transient notice.
  final Duration transientVisibleFor;

  /// Called once each time a notice actually takes the dock. The host can map
  /// visible feedback to sound without duplicating the throttle logic.
  final ValueChanged<DockNotice>? onPresent;

  final ValueNotifier<DockNotice?> _visible = ValueNotifier<DockNotice?>(null);

  DockNotice? _persistent;
  DockNotice? _transient;
  DockNotice? _pending;
  Timer? _gapTimer;
  Timer? _dismissTimer;
  bool _gapOpen = false;
  int _revision = 0;
  bool _disposed = false;

  /// The notice currently shown, or null when the dock should return to its
  /// regular live controls.
  ValueListenable<DockNotice?> get listenable => _visible;

  /// Shows a notice that owns the dock until [clearPersistent].
  void showPersistent(DockNotice notice) {
    if (_disposed || _persistent?.id == notice.id) return;
    final DockNotice stamped = _stamp(notice);
    _persistent = stamped;
    // A persistent prompt is the whole message; stale transient copy must not
    // resurface when it resolves.
    _pending = null;
    _dismissTimer?.cancel();
    _transient = null;
    _sync();
    onPresent?.call(stamped);
  }

  /// Releases a persistent notice. The regular dock returns immediately.
  void clearPersistent() {
    if (_disposed || _persistent == null) return;
    _persistent = null;
    _sync();
  }

  /// Queues a transient notice behind the 2-second presentation gate.
  ///
  /// Ignored while a persistent notice owns the dock.
  void showTransient(DockNotice notice) {
    if (_disposed || _persistent != null) return;
    _pending = notice;
    _pump();
  }

  /// Dismisses the visible transient notice and drops any queued one.
  void dismissTransient() {
    if (_disposed || (_transient == null && _pending == null)) return;
    _pending = null;
    _dismissTimer?.cancel();
    _transient = null;
    _sync();
  }

  /// Clears every notice and cancels all timers.
  void clear() {
    if (_disposed) return;
    _gapTimer?.cancel();
    _dismissTimer?.cancel();
    _gapTimer = null;
    _dismissTimer = null;
    _gapOpen = false;
    _pending = null;
    _transient = null;
    _persistent = null;
    _sync();
  }

  void _pump() {
    if (_disposed || _pending == null || _persistent != null || _gapOpen) {
      return;
    }
    final DockNotice notice = _stamp(_pending!);
    _pending = null;
    _transient = notice;

    _gapOpen = true;
    _gapTimer?.cancel();
    _gapTimer = Timer(minimumGap, () {
      _gapOpen = false;
      _pump();
    });

    _dismissTimer?.cancel();
    _dismissTimer = Timer(notice.visibleFor ?? transientVisibleFor, () {
      if (!identical(_transient, notice)) return;
      _transient = null;
      _sync();
    });

    _sync();
    onPresent?.call(notice);
  }

  void _sync() {
    if (_disposed) return;
    _visible.value = _persistent ?? _transient;
  }

  DockNotice _stamp(DockNotice notice) =>
      notice.copyWith(revision: ++_revision);

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _gapTimer?.cancel();
    _dismissTimer?.cancel();
    _visible.dispose();
  }
}
