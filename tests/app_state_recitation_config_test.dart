import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show MatchingStrictness, RecitationSpeed, WordEvaluationVerdict;
import 'package:the_great_quran/core/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'fresh preferences default to General and saved modes take precedence',
    () async {
      final app = AppState.instance;
      // Flutter tests in this repository live in tests/ rather than test/.
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({});
      await app.load();

      expect(app.trackerConfig.matchingStrictness, MatchingStrictness.general);
      expect(app.matchingStrictnessNotifier.value, MatchingStrictness.general);

      final prefs = await SharedPreferences.getInstance();
      for (final mode in MatchingStrictness.values) {
        await prefs.setString('matching_strictness', mode.name);
        await app.load();
        expect(app.trackerConfig.matchingStrictness, mode);
        expect(app.matchingStrictnessNotifier.value, mode);
      }
    },
  );

  test('tracker lookback config is consistent across reading modes', () {
    final app = AppState.instance;
    final originalMode = app.currentMode;
    addTearDown(() => app.currentMode = originalMode);

    for (final mode in AppMode.values) {
      app.currentMode = mode;
      final config = app.trackerConfig;
      expect(config.policy.maxLookbackWords, 30);
      expect(config.policy.maxLookaheadWords, 3);
      expect(config.policy.lookbackTargetVerdicts, {
        WordEvaluationVerdict.correct,
        WordEvaluationVerdict.skipped,
        WordEvaluationVerdict.tajweedWarning,
      });
      expect(config.reanchorStallThreshold, 30);
      expect(config.reanchor.maxDistRatio, 0.15);
      expect(config.enableAutoReanchor, isFalse);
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
