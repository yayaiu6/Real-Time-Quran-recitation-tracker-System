import 'package:flutter/foundation.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show ReciterError, WordEvaluationVerdict;

typedef _WordKey = (int surah, int ayah, int wordIndex);
typedef _AyahKey = (int surah, int ayah);

/// Isolated, minimal highlighting controller driven directly by `quran_tarteel`
/// responses ([WordPlacementEvent], [WordVerdictEvent], [AutoReanchorEvent],
/// and page anchors).
///
/// Highlighting rules:
/// - [WordEvaluationVerdict.correct] -> green
/// - [WordEvaluationVerdict.skipped] -> red
/// - [WordEvaluationVerdict.tajweedWarning] -> yellow (with [ReciterError]s)
/// - Unhighlighted / skipped-over words (e.g. before auto-reanchor) -> black (`null`)
/// - Colors are never cleared in-session or out-of-session, except forward from
///   the target ayah when starting a recording take (or its first post-record anchor)
///   and forward from the auto-reanchor coordinate.
class HighlightingController extends ChangeNotifier {
  final Map<_WordKey, WordEvaluationVerdict> _verdicts = {};
  final Map<_WordKey, List<ReciterError>> _tajweedErrors = {};
  final Map<_AyahKey, int> _ayahHighlightCounts = {};

  final ValueNotifier<int?> activeAyah = ValueNotifier(null);
  final ValueNotifier<int> revision = ValueNotifier(0);

  /// Incremented only when word verdicts or Tajweed errors change, so visual
  /// layers can skip rescans on cursor-only progress updates.
  final ValueNotifier<int> verdictRevision = ValueNotifier(0);

  /// Optional coordinator callback invoked when a user/UI selects a coordinate.
  void Function(int surah, int? ayah)? onCoordinateSelected;

  int _targetSurah = 1;
  int? _leadWord;

  HighlightingController({int initialSurah = 1, int? initialAyah}) {
    if (initialSurah > 0) _targetSurah = initialSurah;
    if (initialAyah != null && initialAyah > 0) activeAyah.value = initialAyah;
  }

  @override
  void dispose() {
    activeAyah.dispose();
    revision.dispose();
    verdictRevision.dispose();
    super.dispose();
  }

  // ── Direct quran_tarteel Response Ingestion ──

  /// Advances the active cursor from a committed word placement. Placements
  /// carry no pronunciation/Tajweed verdict. Coordinates are resolved from the
  /// scorer's track-local word index (`wordIndex` is 0-based within the ayah).
  void applyWordPlaced({
    required int surah,
    required int ayah,
    required int wordInAyah,
    int ayahWordCount = 0,
    (int surah, int ayah)? nextAyah,
  }) {
    if (surah <= 0 || ayah <= 0 || wordInAyah < 0) return;

    final bool ayahDone =
        ayahWordCount > 0 && wordInAyah >= ayahWordCount - 1;
    final int cursorSurah = ayahDone && nextAyah != null
        ? nextAyah.$1
        : surah;
    final int cursorAyah = ayahDone && nextAyah != null
        ? nextAyah.$2
        : ayah;
    final int? nextLead = ayahDone
        ? (nextAyah != null ? 0 : null)
        : wordInAyah + 1;

    if (_setCursor(
      surah: cursorSurah,
      ayah: cursorAyah,
      leadWord: nextLead,
    )) {
      _commit();
    }
  }

  /// Applies a word verdict and optional Tajweed errors without moving the
  /// cursor. [wordInAyah] is 0-based within the ayah.
  void applyWordVerdict({
    required int surah,
    required int ayah,
    required int wordInAyah,
    required WordEvaluationVerdict verdict,
    List<ReciterError>? errors,
  }) {
    if (surah <= 0 || ayah <= 0 || wordInAyah < 0) return;

    if (_setWordVerdict(
      surah: surah,
      ayah: ayah,
      wordIndex: wordInAyah,
      verdict: verdict,
      errors: errors,
    )) {
      _commit();
    }
  }

  /// Clears highlights from the re-anchored word forward and moves the cursor
  /// onto it. [wordInAyah] is 0-based within the ayah.
  void applyAutoReanchored({
    required int surah,
    required int ayah,
    required int wordInAyah,
  }) {
    if (surah <= 0 || ayah <= 0) return;
    final int targetWord = wordInAyah >= 0 ? wordInAyah : 0;
    bool changed = _clearFromWord(surah, ayah, targetWord);
    changed =
        _setCursor(surah: surah, ayah: ayah, leadWord: targetWord) ||
        changed;
    if (changed) _commit();
  }

  void applyPageAnchor({
    required int surah,
    required int ayah,
    required int wordInAyah,
    bool clearForward = false,
  }) {
    if (surah <= 0 || ayah <= 0) return;
    bool changed = false;
    if (clearForward) {
      changed = _clearForwardFrom(surah, ayah);
    }
    changed =
        _setCursor(
          surah: surah,
          ayah: ayah,
          leadWord: wordInAyah >= 0 ? wordInAyah : 0,
        ) ||
        changed;
    if (changed) _commit();
  }

  // ── Session Start & Manual Selection ──

  /// Clears highlights from `(surah, ayah)` forward and positions the recording
  /// cursor at word 0 of that ayah.
  void startRecordingAt(int surah, int ayah) {
    if (surah <= 0 || ayah <= 0) return;
    final cleared = _clearForwardFrom(surah, ayah);
    final moved = _setCursor(surah: surah, ayah: ayah, leadWord: 0);
    if (cleared || moved) _commit();
  }

  /// Moves the active coordinate without ever clearing any word colors.
  void selectCoordinate(
    int surah,
    int? ayah, {
    int? leadWord,
    bool notifyCoordinator = true,
  }) {
    if (surah <= 0 || (ayah != null && ayah <= 0)) return;
    final moved = _setCursor(surah: surah, ayah: ayah, leadWord: leadWord);
    if (notifyCoordinator) {
      onCoordinateSelected?.call(surah, ayah);
    }
    if (moved) _commit();
  }

  // ── Queries ──

  int get targetSurah => _targetSurah;
  int? get leadWord => _leadWord;

  (int surah, int? ayah) get recitationCoordinate =>
      (_targetSurah, activeAyah.value);

  (int surah, int ayah)? get activeAyahCoordinate =>
      activeAyah.value != null ? (_targetSurah, activeAyah.value!) : null;

  WordEvaluationVerdict? wordVerdict(int surah, int ayah, int wordIndex) {
    if (surah <= 0 || ayah <= 0 || wordIndex < 0) return null;
    return _verdicts[(surah, ayah, wordIndex)];
  }

  bool isWordYellow(int surah, int ayah, int wordIndex) =>
      wordVerdict(surah, ayah, wordIndex) ==
      WordEvaluationVerdict.tajweedWarning;

  List<ReciterError>? wordErrors(int surah, int ayah, int wordIndex) {
    if (!isWordYellow(surah, ayah, wordIndex)) return null;
    return _tajweedErrors[(surah, ayah, wordIndex)];
  }

  bool hasAyahHighlights(int surah, int ayah) =>
      (_ayahHighlightCounts[(surah, ayah)] ?? 0) > 0;

  int? activeLeadWord(int surah, int ayah, {required bool isRecording}) =>
      (isRecording && _targetSurah == surah && activeAyah.value == ayah)
          ? _leadWord
          : null;

  // ── Internal State Mutations ──

  bool _setWordVerdict({
    required int surah,
    required int ayah,
    required int wordIndex,
    required WordEvaluationVerdict verdict,
    List<ReciterError>? errors,
  }) {
    final _WordKey key = (surah, ayah, wordIndex);
    final _AyahKey ayahKey = (surah, ayah);
    final prev = _verdicts[key];
    bool changed = prev != verdict;

    if (prev == null) {
      _ayahHighlightCounts[ayahKey] = (_ayahHighlightCounts[ayahKey] ?? 0) + 1;
    }
    _verdicts[key] = verdict;

    if (verdict == WordEvaluationVerdict.tajweedWarning &&
        errors != null &&
        errors.isNotEmpty) {
      _tajweedErrors[key] = errors;
      changed = true;
    } else if (_tajweedErrors.remove(key) != null) {
      changed = true;
    }
    if (changed) verdictRevision.value++;
    return changed;
  }

  bool _setCursor({
    required int surah,
    required int? ayah,
    required int? leadWord,
  }) {
    bool changed = false;
    if (_targetSurah != surah) {
      _targetSurah = surah;
      changed = true;
    }
    if (_leadWord != leadWord) {
      _leadWord = leadWord;
      changed = true;
    }
    if (activeAyah.value != ayah) {
      activeAyah.value = ayah;
      changed = true;
    }
    return changed;
  }

  bool _clearWhere(bool Function(_WordKey key) test) {
    final int before = _verdicts.length;
    _verdicts.removeWhere((key, _) => test(key));
    _tajweedErrors.removeWhere((key, _) => test(key));
    if (_verdicts.length == before) return false;
    _ayahHighlightCounts.clear();
    for (final (s, a, _) in _verdicts.keys) {
      final ayahKey = (s, a);
      _ayahHighlightCounts[ayahKey] = (_ayahHighlightCounts[ayahKey] ?? 0) + 1;
    }
    verdictRevision.value++;
    return true;
  }

  bool _clearForwardFrom(int surah, int startAyah) => _clearWhere((key) {
    final (s, a, _) = key;
    return s > surah || (s == surah && a >= startAyah);
  });

  bool _clearFromWord(int surah, int ayah, int wordInAyah) =>
      _clearWhere((key) {
        final (s, a, w) = key;
        return s == surah && (a > ayah || (a == ayah && w >= wordInAyah));
      });

  void _commit() {
    revision.value++;
    notifyListeners();
  }
}
