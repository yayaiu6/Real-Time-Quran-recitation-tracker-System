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
  final Map<_WordKey, ({int generation, int revision})> _verdictVersions = {};
  final Map<_WordKey, (String heard, String expected)> _mismatchDetails = {};
  final Map<_AyahKey, int> _ayahHighlightCounts = {};
  final _takeMistakes =
      <
        _WordKey,
        ({
          bool corrected,
          WordEvaluationVerdict verdict,
          bool mismatch,
          List<ReciterError> errors,
          String? heard,
          String? expected,
        })
      >{};

  Map<({int surah, int ayah, int word}), bool> get takeMistakes => {
    for (final entry in _takeMistakes.entries)
      (surah: entry.key.$1, ayah: entry.key.$2, word: entry.key.$3):
          entry.value.corrected,
  };

  ({
    WordEvaluationVerdict verdict,
    bool mismatch,
    List<ReciterError> errors,
    String? heard,
    String? expected,
  })?
  mistakeDetails(int surah, int ayah, int word) {
    final entry = _takeMistakes[(surah, ayah, word)];
    if (entry == null) return null;
    return (
      verdict: entry.verdict,
      mismatch: entry.mismatch,
      errors: entry.errors,
      heard: entry.heard,
      expected: entry.expected,
    );
  }

  void resetMistakeHistory() {
    _takeMistakes.clear();
    mistakeRange = null;
    mistakeRevision.value++;
    if (_setNextUnrecitedWord(1, 1, 0)) _commit();
  }

  final mistakeRevision = ValueNotifier<int>(0);
  ({_WordKey first, _WordKey last})? mistakeRange;

  static int compareWords(_WordKey a, _WordKey b) {
    final surah = a.$1.compareTo(b.$1);
    if (surah != 0) return surah;
    final ayah = a.$2.compareTo(b.$2);
    return ayah == 0 ? a.$3.compareTo(b.$3) : ayah;
  }

  final ValueNotifier<int?> activeAyah = ValueNotifier(null);
  final ValueNotifier<int> revision = ValueNotifier(0);

  /// Visual discontinuities must snap even if the new word is adjacent.
  final ValueNotifier<int> cursorDiscontinuity = ValueNotifier(0);

  /// Incremented only when word verdicts or Tajweed errors change, so visual
  /// layers can skip rescans on cursor-only progress updates.
  final ValueNotifier<int> verdictRevision = ValueNotifier(0);

  /// Optional coordinator callback invoked when a user/UI selects a coordinate.
  void Function(int surah, int? ayah)? onCoordinateSelected;

  int _targetSurah = 1;
  int? _leadWord;
  _WordKey _nextUnrecitedWord = (1, 1, 0);

  HighlightingController({int initialSurah = 1, int? initialAyah}) {
    if (initialSurah > 0) _targetSurah = initialSurah;
    if (initialAyah != null && initialAyah > 0) activeAyah.value = initialAyah;
  }

  @override
  void dispose() {
    cursorDiscontinuity.dispose();
    activeAyah.dispose();
    revision.dispose();
    verdictRevision.dispose();
    mistakeRevision.dispose();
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

    final bool ayahDone = ayahWordCount > 0 && wordInAyah >= ayahWordCount - 1;
    final int cursorSurah = ayahDone && nextAyah != null ? nextAyah.$1 : surah;
    final int cursorAyah = ayahDone && nextAyah != null ? nextAyah.$2 : ayah;
    final int? nextLead = ayahDone
        ? (nextAyah != null ? 0 : null)
        : wordInAyah + 1;

    final boundaryMoved = _setNextUnrecitedWord(
      cursorSurah,
      cursorAyah,
      nextLead ?? wordInAyah + 1,
    );
    final cursorMoved = _setCursor(
      surah: cursorSurah,
      ayah: cursorAyah,
      leadWord: nextLead,
    );
    if (boundaryMoved || cursorMoved) _commit();
  }

  /// Records a confirmed verse jump without changing scorer verdict versions.
  void recordWrongVerseAtExpectedWord() {
    final key = nextUnrecitedWord;
    if (key.$1 < 1 || key.$2 < 1 || key.$3 < 0) return;
    if (_takeMistakes[key]?.corrected == false) return;
    _takeMistakes[key] = (
      corrected: false,
      verdict: WordEvaluationVerdict.skipped,
      mismatch: true,
      errors: const <ReciterError>[],
      heard: null,
      expected: null,
    );
    _includeInMistakeRange(key);
    mistakeRevision.value++;
  }

  /// Applies a word verdict and optional Tajweed errors without moving the
  /// cursor. [wordInAyah] is 0-based within the ayah.
  void applyWordVerdict({
    required int surah,
    required int ayah,
    required int wordInAyah,
    required WordEvaluationVerdict verdict,
    List<ReciterError>? errors,
    int generation = 0,
    int revision = 1,
    bool isMismatch = false,
    String? heardPhonemes,
    String? expectedPhonemes,
  }) {
    if (surah <= 0 || ayah <= 0 || wordInAyah < 0) return;

    final _WordKey key = (surah, ayah, wordInAyah);
    final current = _verdictVersions[key];
    if (current != null &&
        (generation < current.generation ||
            (generation == current.generation &&
                revision <= current.revision))) {
      return;
    }

    _verdictVersions[key] = (generation: generation, revision: revision);
    // Keep mismatch evidence for the error-detail UI only when the heard
    // slice is close in length to the expected word; long/unrelated slices
    // are usually noise or several words together.
    if (verdict == WordEvaluationVerdict.skipped &&
        isMismatch &&
        heardPhonemes != null &&
        heardPhonemes.isNotEmpty &&
        expectedPhonemes != null &&
        (heardPhonemes.length - expectedPhonemes.length).abs() <= 2) {
      _mismatchDetails[key] = (heardPhonemes, expectedPhonemes);
    } else {
      _mismatchDetails.remove(key);
    }
    final previousMistake = _takeMistakes[key];
    if (verdict != WordEvaluationVerdict.correct) {
      _takeMistakes[key] = (
        corrected: false,
        verdict: verdict,
        mismatch: isMismatch,
        errors: List.unmodifiable(errors ?? const <ReciterError>[]),
        heard: _mismatchDetails[key]?.$1,
        expected: _mismatchDetails[key]?.$2,
      );
    } else if (previousMistake != null) {
      _takeMistakes[key] = (
        corrected: true,
        verdict: previousMistake.verdict,
        mismatch: previousMistake.mismatch,
        errors: previousMistake.errors,
        heard: previousMistake.heard,
        expected: previousMistake.expected,
      );
    }
    final range = mistakeRange;
    _includeInMistakeRange(key);
    if (range != mistakeRange || previousMistake != _takeMistakes[key]) {
      mistakeRevision.value++;
    }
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

  void _includeInMistakeRange(_WordKey key) {
    final range = mistakeRange;
    mistakeRange = (
      first: range == null || compareWords(key, range.first) < 0
          ? key
          : range.first,
      last: range == null || compareWords(key, range.last) > 0
          ? key
          : range.last,
    );
  }

  /// Clears highlights from the re-anchored word forward and moves the cursor
  /// onto it. [wordInAyah] is 0-based within the ayah.
  void applyAutoReanchored({
    required int surah,
    required int ayah,
    required int wordInAyah,
  }) {
    if (surah <= 0 || ayah <= 0) return;
    cursorDiscontinuity.value++;
    final int targetWord = wordInAyah >= 0 ? wordInAyah : 0;
    bool changed = _clearFromWord(surah, ayah, targetWord);
    changed =
        _setCursor(surah: surah, ayah: ayah, leadWord: targetWord) || changed;
    changed = _setNextUnrecitedWord(surah, ayah, targetWord) || changed;
    if (changed) _commit();
  }

  void applyPageAnchor({
    required int surah,
    required int ayah,
    required int wordInAyah,
    bool clearForward = false,
  }) {
    if (surah <= 0 || ayah <= 0) return;
    cursorDiscontinuity.value++;
    final targetWord = wordInAyah >= 0 ? wordInAyah : 0;
    bool changed = false;
    if (clearForward) {
      changed = _clearForwardFrom(surah, ayah);
    }
    changed =
        _setCursor(surah: surah, ayah: ayah, leadWord: targetWord) || changed;
    changed = _setNextUnrecitedWord(surah, ayah, targetWord) || changed;
    if (changed) _commit();
  }

  // ── Session Start & Manual Selection ──

  /// Clears highlights from `(surah, ayah)` forward and positions the recording
  /// cursor at word 0 of that ayah.
  void startRecordingAt(int surah, int ayah) {
    if (surah <= 0 || ayah <= 0) return;
    cursorDiscontinuity.value++;
    final cleared = _clearForwardFrom(surah, ayah);
    final moved = _setCursor(surah: surah, ayah: ayah, leadWord: 0);
    final boundaryMoved = _setNextUnrecitedWord(surah, ayah, 0);
    if (cleared || moved || boundaryMoved) _commit();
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
    if (moved) cursorDiscontinuity.value++;
    if (notifyCoordinator) {
      onCoordinateSelected?.call(surah, ayah);
    }
    if (moved) _commit();
  }

  // ── Queries ──

  int get targetSurah => _targetSurah;
  int? get leadWord => _leadWord;
  _WordKey get nextUnrecitedWord => _nextUnrecitedWord;

  bool _setNextUnrecitedWord(int surah, int ayah, int word) {
    final next = (surah, ayah, word);
    if (_nextUnrecitedWord == next) return false;
    _nextUnrecitedWord = next;
    return true;
  }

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

  /// Heard/expected phonetic evidence for a mismatch-skipped word, when it
  /// was close enough to be suitable for user-facing detail display.
  (String heard, String expected)? mismatchDetail(
    int surah,
    int ayah,
    int wordIndex,
  ) => _mismatchDetails[(surah, ayah, wordIndex)];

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

  bool _clearWhere(
    bool Function(_WordKey key) test, {
    bool keepVersions = false,
  }) {
    final int before = _verdicts.length;
    _verdicts.removeWhere((key, _) => test(key));
    _tajweedErrors.removeWhere((key, _) => test(key));
    // Reanchor clears keep generation/revision tombstones so stale verdicts
    // from superseded attempts cannot resurrect cleared words; new-take
    // clears drop them because a fresh track restarts generations.
    if (!keepVersions) {
      _verdictVersions.removeWhere((key, _) => test(key));
    }
    _mismatchDetails.removeWhere((key, _) => test(key));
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
      }, keepVersions: true);

  void _commit() {
    revision.value++;
    notifyListeners();
  }
}
