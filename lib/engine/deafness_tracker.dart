/// Detects the "deaf after a pause" recognition-session failure: the model
/// reports speech after a pause but writes no new tokens for over
/// [maxUnwrittenMs], while a healthy session writes within a few hundred ms.
///
/// Pure state machine fed from recognition chunks; no timers of its own.
class DeafnessTracker {
  /// Unwritten-speech budget after a pause before the session is deemed deaf.
  static const int maxUnwrittenMs = 1200;

  /// Lead-in audio (ms) a restarted session needs before the deaf speech.
  static const int leadInMs = 600;

  int? _pauseEndMs;
  int _writtenTokens = 0;
  bool _isDeaf = false;

  bool get shouldRecover => _isDeaf;

  /// Earliest take-time (ms) whose audio must be retained for lead-in replay.
  int retainFromMs(int nowMs) {
    final from = _pauseEndMs ?? nowMs;
    return from - leadInMs;
  }

  void onChunk({
    required bool speech,
    required int tokens,
    required int endMs,
  }) {
    if (!speech) {
      _pauseEndMs = endMs;
    } else if (tokens > _writtenTokens) {
      _pauseEndMs = null;
    }
    _writtenTokens = tokens;
    final from = _pauseEndMs ?? endMs;
    _isDeaf = endMs - from > maxUnwrittenMs;
  }

  void reset() {
    _pauseEndMs = null;
    _writtenTokens = 0;
    _isDeaf = false;
  }
}
