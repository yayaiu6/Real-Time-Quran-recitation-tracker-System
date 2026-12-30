/// Centralized audible-feedback policy for recitation session.
///
/// Visual verdicts are never affected by this policy; it only decides
/// whether an error event may play the mistake sound. Bursts of verdicts,
/// revisions of the same word, and repeats within a short window are
/// coalesced into at most one sound per [minSoundInterval], with no
/// queued or delayed playback: suppressed events are simply dropped.
class FeedbackPolicy {
  /// Minimum spacing between two mistake sounds.
  static const Duration minSoundInterval = Duration(milliseconds: 2500);

  /// How long the same word cannot re-trigger a sound.
  static const Duration sameWordWindow = Duration(seconds: 10);

  DateTime? _lastPlayedAt;
  final Map<String, DateTime> _lastSoundedByWord = {};

  /// Whether an error on [wordId] may sound now. Revisions (later looks at
  /// the same recitation) never sound — they only update the visual state.
  bool shouldPlay({
    required DateTime now,
    required String wordId,
    required bool isRevision,
  }) {
    if (isRevision) return false;
    final lastForWord = _lastSoundedByWord[wordId];
    if (lastForWord != null && now.difference(lastForWord) < sameWordWindow) {
      return false;
    }
    final last = _lastPlayedAt;
    if (last != null && now.difference(last) < minSoundInterval) {
      return false;
    }
    _lastPlayedAt = now;
    _lastSoundedByWord[wordId] = now;
    return true;
  }

  /// A word corrected to correct clears its own suppression so a future
  /// genuine new mistake on it can sound again (subject to spacing).
  void noteCorrection(String wordId) => _lastSoundedByWord.remove(wordId);

  void reset() {
    _lastPlayedAt = null;
    _lastSoundedByWord.clear();
  }
}
