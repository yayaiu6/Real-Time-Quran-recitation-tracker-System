import 'package:flutter/foundation.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show
        AutoReanchorEvent,
        QuranCoordinate,
        ReciterError,
        WordEvaluationVerdict,
        WordMatchedEvent;

/// Isolated, minimal highlighting controller driven directly by `quran_tarteel`
/// responses ([WordMatchedEvent], [AutoReanchorEvent], and page anchors).
///
/// Highlighting rules:
/// - [WordEvaluationVerdict.correct] -> green
/// - [WordEvaluationVerdict.skipped] -> red
/// - [WordEvaluationVerdict.tajweedWarning] -> yellow (with [ReciterError]s)
/// - Unhighlighted / skipped-over words (e.g. before auto-reanchor) -> black (`null`)
/// - Colors are never cleared in-session or out-of-session, except forward from
///   the target ayah when starting a recording take (or its first post-record anchor).
class HighlightingController extends ChangeNotifier {
  final Map<int, WordEvaluationVerdict> _verdicts = {};
  final Map<int, List<ReciterError>> _tajweedErrors = {};
  final Map<int, int> _ayahHighlightCounts = {};

  final ValueNotifier<int?> activeAyah = ValueNotifier(null);
  final ValueNotifier<int> revision = ValueNotifier(0);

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
    super.dispose();
  }

  // ── Direct quran_tarteel Response Ingestion ──

  void applyWordEvaluated(
    WordMatchedEvent event, {
    int ayahWordCount = 0,
    (int surah, int ayah)? nextAyah,
  }) {
    if (event.surah <= 0 || event.ayah <= 0 || event.wordInAyah < 0) return;

    bool changed = _setWordVerdict(
      surah: event.surah,
      ayah: event.ayah,
      wordIndex: event.wordInAyah,
      verdict: event.verdict,
      errors: event.tajweedErrors,
    );

    final bool ayahDone =
        ayahWordCount > 0 && event.wordInAyah >= ayahWordCount - 1;
    final int cursorSurah = ayahDone && nextAyah != null
        ? nextAyah.$1
        : event.surah;
    final int cursorAyah = ayahDone && nextAyah != null
        ? nextAyah.$2
        : event.ayah;
    final int? nextLead = ayahDone
        ? (nextAyah != null ? 0 : null)
        : event.wordInAyah + 1;

    changed =
        _setCursor(
          surah: cursorSurah,
          ayah: cursorAyah,
          leadWord: nextLead,
        ) ||
        changed;

    if (changed) _commit();
  }

  void applyAutoReanchored(AutoReanchorEvent event) {
    if (event.surah <= 0 || event.ayah <= 0) return;
    if (_setCursor(
      surah: event.surah,
      ayah: event.ayah,
      leadWord: event.wordInAyah >= 0 ? event.wordInAyah : 0,
    )) {
      _commit();
    }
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
    return _verdicts[QuranCoordinate.packWordKey(surah, ayah, wordIndex)];
  }

  bool isWordYellow(int surah, int ayah, int wordIndex) =>
      wordVerdict(surah, ayah, wordIndex) ==
      WordEvaluationVerdict.tajweedWarning;

  List<ReciterError>? wordErrors(int surah, int ayah, int wordIndex) {
    if (!isWordYellow(surah, ayah, wordIndex)) return null;
    return _tajweedErrors[QuranCoordinate.packWordKey(surah, ayah, wordIndex)];
  }

  bool hasAyahHighlights(int surah, int ayah) =>
      (_ayahHighlightCounts[QuranCoordinate.packAyahKey(surah, ayah)] ?? 0) > 0;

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
    final key = QuranCoordinate.packWordKey(surah, ayah, wordIndex);
    final ayahKey = QuranCoordinate.packAyahKey(surah, ayah);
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

  bool _clearForwardFrom(int surah, int startAyah) {
    final int prevWords = _verdicts.length;
    _verdicts.removeWhere((key, _) {
      final (s, a, _) = QuranCoordinate.unpackWordKey(key);
      return s > surah || (s == surah && a >= startAyah);
    });
    _tajweedErrors.removeWhere((key, _) {
      final (s, a, _) = QuranCoordinate.unpackWordKey(key);
      return s > surah || (s == surah && a >= startAyah);
    });
    _ayahHighlightCounts.removeWhere((key, _) {
      final (s, a) = QuranCoordinate.unpackAyahKey(key);
      return s > surah || (s == surah && a >= startAyah);
    });
    return _verdicts.length != prevWords;
  }

  void _commit() {
    revision.value++;
    notifyListeners();
  }
}
