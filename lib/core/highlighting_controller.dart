import 'package:flutter/foundation.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show QuranCoordinate, ReciterError;

/// Producer driving active highlighting and cursor progress.
enum HighlightSource { none, asr }

/// Word-level highlight verdict.
enum HighlightVerdict {
  none(0),
  green(1),
  yellow(2),
  red(3),
  neutral(4);

  final int code;
  const HighlightVerdict(this.code);

  static HighlightVerdict fromCode(int code) {
    return switch (code) {
      1 => HighlightVerdict.green,
      2 => HighlightVerdict.yellow,
      3 => HighlightVerdict.red,
      4 => HighlightVerdict.neutral,
      _ => HighlightVerdict.none,
    };
  }
}

/// Single word verdict update inside a [HighlightPacket].
class HighlightWordUpdate {
  final int wordIndex;
  final HighlightVerdict verdict;
  final List<ReciterError>? errors;

  const HighlightWordUpdate({
    required this.wordIndex,
    required this.verdict,
    this.errors,
  });
}

/// Unified highlight packet ingested from ASR.
class HighlightPacket {
  final HighlightSource source;
  final int? surah;
  final int? ayah;
  final int? cursorSurah;
  final int? cursorAyah;
  final int? leadWord;
  final bool clearLeadWord;
  final List<HighlightWordUpdate> words;
  final bool markAyahCompleted;
  final bool updateCoordinate;

  const HighlightPacket({
    required this.source,
    this.surah,
    this.ayah,
    this.cursorSurah,
    this.cursorAyah,
    this.leadWord,
    this.clearLeadWord = false,
    this.words = const [],
    this.markAyahCompleted = false,
    this.updateCoordinate = true,
  });
}

/// High-performance flat O(1) bit-packed key store for Quran word highlight states
/// (1: Green, 2: Yellow, 3: Red, 4: Neutral) and Tajweed recitation errors.
/// Serves as the single source of truth for local ASR tracking.
class HighlightStore {
  final Map<int, int> _states = {};
  final Map<int, List<ReciterError>> _errors = {};
  final Map<int, Set<int>> _completedAyahs = {};
  final Map<int, int> _ayahHighlightCounts = {};

  // ── Writes ──

  bool setWordStatus(
    int surah,
    int ayah,
    int wordIndex,
    int status, [
    List<ReciterError>? errors,
  ]) {
    if (surah <= 0 || ayah <= 0 || wordIndex < 0) return false;
    final key = QuranCoordinate.packWordKey(surah, ayah, wordIndex);
    final ayahKey = QuranCoordinate.packAyahKey(surah, ayah);
    final prev = _states[key];
    bool changed = prev != status;

    if (prev == null || prev == 0) {
      if (status > 0) {
        _ayahHighlightCounts[ayahKey] = (_ayahHighlightCounts[ayahKey] ?? 0) + 1;
      }
    } else if (status == 0) {
      final nextCount = (_ayahHighlightCounts[ayahKey] ?? 1) - 1;
      if (nextCount <= 0) {
        _ayahHighlightCounts.remove(ayahKey);
      } else {
        _ayahHighlightCounts[ayahKey] = nextCount;
      }
    }

    if (status == 0) {
      _states.remove(key);
    } else {
      _states[key] = status;
    }

    if (errors != null && errors.isNotEmpty && status == 2) {
      _errors[key] = errors;
      changed = true;
    } else if (status != 2 || prev != 2) {
      if (_errors.remove(key) != null) changed = true;
    }
    return changed;
  }

  bool applyVerdict(
    int surah,
    int ayah,
    int wordIndex,
    HighlightVerdict verdict, [
    List<ReciterError>? errors,
  ]) =>
      setWordStatus(surah, ayah, wordIndex, verdict.code, errors);

  void markGreen(int surah, int ayah, int wordIndex) =>
      setWordStatus(surah, ayah, wordIndex, 1);

  void markYellow(
    int surah,
    int ayah,
    int wordIndex, [
    List<ReciterError>? errors,
  ]) =>
      setWordStatus(surah, ayah, wordIndex, 2, errors);

  void markRed(int surah, int ayah, int wordIndex) =>
      setWordStatus(surah, ayah, wordIndex, 3);

  void markNeutral(int surah, int ayah, int wordIndex) =>
      setWordStatus(surah, ayah, wordIndex, 4);

  bool markAyahCompleted(int surah, int ayah) =>
      (_completedAyahs[surah] ??= {}).add(ayah);

  // ── Reads ──

  int getWordStatus(int surah, int ayah, int wordIndex) =>
      _states[QuranCoordinate.packWordKey(surah, ayah, wordIndex)] ?? 0;

  bool isGreen(int surah, int ayah, int wordIndex) =>
      getWordStatus(surah, ayah, wordIndex) == 1;

  bool isYellow(int surah, int ayah, int wordIndex) =>
      getWordStatus(surah, ayah, wordIndex) == 2;

  bool isRed(int surah, int ayah, int wordIndex) =>
      getWordStatus(surah, ayah, wordIndex) == 3;

  bool isNeutral(int surah, int ayah, int wordIndex) =>
      getWordStatus(surah, ayah, wordIndex) == 4;

  bool isRead(int surah, int ayah, int wordIndex) =>
      getWordStatus(surah, ayah, wordIndex) > 0;

  List<ReciterError>? errorsFor(int surah, int ayah, int wordIndex) {
    if (!isYellow(surah, ayah, wordIndex)) return null;
    return _errors[QuranCoordinate.packWordKey(surah, ayah, wordIndex)];
  }

  Set<int> completedAyahsFor(int surah) =>
      _completedAyahs[surah] ?? const <int>{};

  bool hasAyahHighlights(int surah, int ayah) =>
      (_ayahHighlightCounts[QuranCoordinate.packAyahKey(surah, ayah)] ?? 0) > 0;

  bool get hasHighlights => _states.isNotEmpty;

  // ── Clearing ──

  void clearAll() {
    _states.clear();
    _errors.clear();
    _completedAyahs.clear();
    _ayahHighlightCounts.clear();
  }

  void clearSurah(int surah) {
    _states.removeWhere(
      (key, _) => QuranCoordinate.unpackWordKey(key).$1 == surah,
    );
    _errors.removeWhere(
      (key, _) => QuranCoordinate.unpackWordKey(key).$1 == surah,
    );
    _completedAyahs.remove(surah);
    _ayahHighlightCounts.removeWhere(
      (key, _) => QuranCoordinate.unpackAyahKey(key).$1 == surah,
    );
  }

  void clearAllExceptSurah(int keepSurah) {
    _states.removeWhere(
      (key, _) => QuranCoordinate.unpackWordKey(key).$1 != keepSurah,
    );
    _errors.removeWhere(
      (key, _) => QuranCoordinate.unpackWordKey(key).$1 != keepSurah,
    );
    _completedAyahs.removeWhere((s, _) => s != keepSurah);
    _ayahHighlightCounts.removeWhere(
      (key, _) => QuranCoordinate.unpackAyahKey(key).$1 != keepSurah,
    );
  }

  void clearSurahFromAyah(int surah, int startAyah) {
    _completedAyahs[surah]?.removeWhere((ayah) => ayah >= startAyah);
    _completedAyahs.removeWhere((s, _) => s > surah);
    _states.removeWhere((key, _) {
      final (s, a, _) = QuranCoordinate.unpackWordKey(key);
      return s > surah || (s == surah && a >= startAyah);
    });
    _errors.removeWhere((key, _) {
      final (s, a, _) = QuranCoordinate.unpackWordKey(key);
      return s > surah || (s == surah && a >= startAyah);
    });
    _ayahHighlightCounts.removeWhere((key, _) {
      final (s, a) = QuranCoordinate.unpackAyahKey(key);
      return s > surah || (s == surah && a >= startAyah);
    });
  }
}

/// Isolated, packet-driven highlighting controller for local ASR recitation.
/// Holds no engine, dialog, or app-state references.
class HighlightingController extends ChangeNotifier {
  final HighlightStore _store = HighlightStore();

  final ValueNotifier<int?> activeAyah = ValueNotifier(null);
  final ValueNotifier<int> globalRevision = ValueNotifier(0);

  /// Optional coordinator callback invoked when a user/UI selects a coordinate.
  void Function(int surah, int? ayah)? onCoordinateSelected;

  int _targetSurah = 0;
  HighlightSource _activeSource = HighlightSource.none;
  int? _leadWordIndex;

  HighlightingController({int initialSurah = 1, int? initialAyah}) {
    _targetSurah = initialSurah;
    activeAyah.value = initialAyah;
  }

  @override
  void dispose() {
    activeAyah.dispose();
    globalRevision.dispose();
    super.dispose();
  }

  // ── Unified Packet Ingestion ──

  void applyPacket(HighlightPacket packet) {
    bool changed = false;

    if (_mergeVerdicts(
      surah: packet.surah ?? _targetSurah,
      ayah: packet.ayah ?? (activeAyah.value ?? 0),
      words: packet.words,
    )) {
      changed = true;
    }

    if (packet.markAyahCompleted &&
        packet.surah != null &&
        packet.surah! > 0 &&
        packet.ayah != null &&
        packet.ayah! > 0) {
      if (_store.markAyahCompleted(packet.surah!, packet.ayah!)) {
        changed = true;
      }
    }

    if (packet.updateCoordinate) {
      changed = _applyCoordinate(
            surah: packet.cursorSurah ?? packet.surah,
            ayah: packet.cursorAyah ?? packet.ayah,
            leadWord: packet.leadWord,
            clearLeadWord: packet.clearLeadWord,
            source: packet.source,
            updateCoordinate: true,
          ) ||
          changed;
    }

    if (changed) _commit();
  }

  bool _mergeVerdicts({
    required int surah,
    required int ayah,
    required List<HighlightWordUpdate> words,
  }) {
    bool changed = false;

    if (surah > 0 && ayah > 0) {
      for (final u in words) {
        if (_store.applyVerdict(surah, ayah, u.wordIndex, u.verdict, u.errors)) {
          changed = true;
        }
      }
    }

    return changed;
  }

  bool _applyCoordinate({
    required int? surah,
    required int? ayah,
    required int? leadWord,
    required bool clearLeadWord,
    required HighlightSource source,
    required bool updateCoordinate,
  }) {
    if (!updateCoordinate) return false;
    bool changed = false;

    if (_activeSource != source) {
      _activeSource = source;
      changed = true;
    }
    final bool coordMoved =
        (surah != null && surah > 0 && _targetSurah != surah) ||
        (ayah != null && ayah > 0 && activeAyah.value != ayah);

    if (_activeSource != source) {
      _activeSource = source;
      changed = true;
    }
    if (surah != null && surah > 0 && _targetSurah != surah) {
      _targetSurah = surah;
      changed = true;
    }
    if (clearLeadWord) {
      if (_leadWordIndex != null) {
        _leadWordIndex = null;
        changed = true;
      }
    } else if (leadWord != null) {
      if (_leadWordIndex != leadWord) {
        _leadWordIndex = leadWord;
        changed = true;
      }
    } else if (source == HighlightSource.asr &&
        coordMoved &&
        _leadWordIndex != null) {
      _leadWordIndex = null;
      changed = true;
    }
    if (ayah != null && ayah > 0 && activeAyah.value != ayah) {
      activeAyah.value = ayah;
      changed = true;
    }

    return changed;
  }

  void _commit() {
    globalRevision.value++;
    notifyListeners();
  }

  // ── Manual Coordinate Selection & Clearing ──

  /// Atomically sets the target surah and optional active ayah/lead word in
  /// one transaction so listeners never observe a half-switched `(newSurah, oldAyah)`.
  void setCoordinate(
    int surah,
    int? ayah, {
    int? leadWord,
    bool preserveOtherSurahStates = false,
    bool clearTargetSurah = true,
    bool notifyCoordinator = true,
  }) {
    if (surah <= 0 || (ayah != null && ayah <= 0)) return;
    if (!preserveOtherSurahStates) {
      _store.clearAllExceptSurah(surah);
    }
    if (clearTargetSurah) {
      _store.clearSurah(surah);
    }
    // Commit surah and leadWord before activeAyah so activeAyah listeners see a consistent tuple.
    _targetSurah = surah;
    _leadWordIndex = leadWord;
    activeAyah.value = ayah;
    if (notifyCoordinator) {
      onCoordinateSelected?.call(surah, ayah);
    }
    _commit();
  }

  void clearHighlightsFromAyah(int startAyah, {int? surah}) {
    final s = surah ?? targetSurah;
    _store.clearSurahFromAyah(s, startAyah);
    _commit();
  }

  void clearHighlightsForSurah(int surah) {
    _store.clearSurah(surah);
    _commit();
  }

  void clearHighlightsForwardFrom(int surah, int startAyah) {
    _store.clearSurahFromAyah(surah, startAyah);
    for (int s = surah + 1; s <= 114; s++) {
      _store.clearSurah(s);
    }
    _commit();
  }

  void clearHighlights() {
    _store.clearAll();
    _leadWordIndex = null;
    _targetSurah = 0;
    _activeSource = HighlightSource.none;
    _commit();
  }

  // ── Queries ──

  HighlightStore get highlightStore => _store;
  int get targetSurah => _targetSurah != 0 ? _targetSurah : 1;
  HighlightSource get activeSource {
    if (activeAyah.value != null && _activeSource == HighlightSource.asr) {
      return HighlightSource.asr;
    }
    return HighlightSource.none;
  }

  (int surah, int? ayah) get recitationCoordinate =>
      (targetSurah, activeAyah.value);

  (int surah, int ayah)? get activeAyahCoordinate =>
      (activeAyah.value != null && _targetSurah != 0)
          ? (_targetSurah, activeAyah.value!)
          : null;

  bool isAyahActive(int surah, int ayah) =>
      activeAyah.value == ayah && targetSurah == surah;

  bool isWordGreen(int ayah, int wordIndex, {int? surah}) =>
      _store.isGreen(surah ?? targetSurah, ayah, wordIndex);

  bool isWordYellow(int ayah, int wordIndex, {int? surah}) =>
      _store.isYellow(surah ?? targetSurah, ayah, wordIndex);

  bool isWordRed(int ayah, int wordIndex, {int? surah}) =>
      _store.isRed(surah ?? targetSurah, ayah, wordIndex);

  bool isWordNeutral(int ayah, int wordIndex, {int? surah}) =>
      _store.isNeutral(surah ?? targetSurah, ayah, wordIndex);

  bool isWordRead(int ayah, int wordIndex, {int? surah}) =>
      _store.isRead(surah ?? targetSurah, ayah, wordIndex);

  int? getWordStatus(int ayah, int wordIndex, {int? surah}) {
    final st = _store.getWordStatus(surah ?? targetSurah, ayah, wordIndex);
    return st > 0 ? st : null;
  }

  List<ReciterError>? getWordErrors(int ayah, int wordIndex, {int? surah}) =>
      _store.errorsFor(surah ?? targetSurah, ayah, wordIndex);

  Set<int> completedAyahsFor(int surah) => _store.completedAyahsFor(surah);
  Set<int> get completedAyahs => _store.completedAyahsFor(targetSurah);
  bool hasAyahHighlights(int surah, int ayah) =>
      _store.hasAyahHighlights(surah, ayah);

  int? getLeadWordIndex({
    required int surah,
    required int ayah,
    required int totalWords,
    bool isRecording = false,
  }) {
    if (activeAyah.value != ayah || targetSurah != surah) return null;
    if (isRecording) {
      if (_leadWordIndex != null) return _leadWordIndex;
      for (int i = 0; i < totalWords; i++) {
        if (!isWordRead(ayah, i, surah: surah)) return i;
      }
    }
    return null;
  }
}
