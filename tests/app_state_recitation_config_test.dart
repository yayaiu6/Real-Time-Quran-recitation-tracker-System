import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show MatchingStrictness, RecitationSpeed, WordEvaluationVerdict;
import 'package:the_great_quran/core/app_state.dart';

void main() {
  test('tracker lookback config is consistent across reading modes', () {
    final app = AppState.instance;
    final originalMode = app.currentMode;
    addTearDown(() => app.currentMode = originalMode);

    for (final mode in AppMode.values) {
      app.currentMode = mode;
      final config = app.trackerConfig;
      expect(config.policy.maxLookbackWords, 30);
      expect(config.policy.maxLookaheadWords, 3);
      expect(
        config.policy.lookbackTargetVerdicts,
        {
          WordEvaluationVerdict.correct,
          WordEvaluationVerdict.skipped,
          WordEvaluationVerdict.tajweedWarning,
        },
      );
      expect(config.reanchorStallThreshold, 30);
      expect(config.reanchor.maxDistRatio, 0.15);
      expect(config.enableAutoReanchor, isTrue);
      expect(config.reanchor.allowBackward, isFalse);
    }
  });

  test('mode retains configured speed and user-selected strictness', () {
    final app = AppState.instance;
    final originalMode = app.currentMode;
    final originalStrictness = app.matchingStrictness;
    addTearDown(() {
      app.currentMode = originalMode;
      app.setMatchingStrictness(originalStrictness);
    });

    app.setMatchingStrictness(MatchingStrictness.strict);
    app.currentMode = AppMode.tajweed;
    expect(app.trackerConfig.recitationSpeed, RecitationSpeed.normal);
    expect(app.trackerConfig.matchingStrictness, MatchingStrictness.strict);

    app.currentMode = AppMode.wordChecker;
    expect(app.trackerConfig.recitationSpeed, RecitationSpeed.fast);
    expect(app.trackerConfig.matchingStrictness, MatchingStrictness.strict);
  });
}
