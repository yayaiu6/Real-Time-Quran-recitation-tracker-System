import 'package:quran_tarteel/quran_tarteel.dart';

/// Decides whether a Quran-wide search result clearly identifies a passage
/// outside the tracker's expected context.
///
/// Abstains (returns false) unless the search result is unique, confident,
/// and located beyond the expected ayah window, so ordinary speech, noise,
/// nearby repetition, and ambiguous matches never produce error feedback.
abstract final class OutsideContextClassifier {
  /// Minimum search score (`1 - distance/queryLength`) to trust a match.
  static const double minScore = 0.80;

  /// Ayahs within this distance of the expected ayah (same surah) are treated
  /// as nearby context, never as outside-context recitation.
  static const int nearbyAyahWindow = 2;

  static bool isOutside(
    VoiceSearchResult? result, {
    required int expectedSurah,
    required int expectedAyah,
  }) {
    final top = result?.topMatch;
    if (result == null || top == null || !result.isUnique) return false;
    if (top.score < minScore) return false;
    if (top.surah != expectedSurah) return true;
    return (top.ayah - expectedAyah).abs() > nearbyAyahWindow;
  }
}

/// Decides when continued recognition without tracking progression warrants
/// an outside-context check, and scopes evidence to the stalled segment.
abstract final class StallDetector {
  /// No word placement for this long while recording counts as a stall.
  static const Duration minStall = Duration(seconds: 8);

  /// Fresh recognition characters required since last progress.
  static const int minNewChars = 18;

  static bool shouldCheck({
    required DateTime now,
    required DateTime? lastProgressAt,
    required int newCharsSinceProgress,
    required bool recording,
  }) {
    if (!recording || lastProgressAt == null) return false;
    if (newCharsSinceProgress < minNewChars) return false;
    return now.difference(lastProgressAt) >= minStall;
  }

  /// Recognition text produced after [snapshot] (taken at last confirmed
  /// progress). Falls back to [current] when the transcript was rewritten.
  static String segmentSince(String snapshot, String current) {
    if (snapshot.isEmpty || !current.startsWith(snapshot)) return current;
    return current.substring(snapshot.length);
  }

  /// Two independent searches agree only when both are outside-context and
  /// identify the same surah/ayah.
  static bool agreesOutside(
    VoiceSearchResult? a,
    VoiceSearchResult? b, {
    required int expectedSurah,
    required int expectedAyah,
  }) {
    if (!OutsideContextClassifier.isOutside(
      a,
      expectedSurah: expectedSurah,
      expectedAyah: expectedAyah,
    )) {
      return false;
    }
    if (!OutsideContextClassifier.isOutside(
      b,
      expectedSurah: expectedSurah,
      expectedAyah: expectedAyah,
    )) {
      return false;
    }
    final ta = a!.topMatch!;
    final tb = b!.topMatch!;
    return ta.surah == tb.surah && ta.ayah == tb.ayah;
  }
}
