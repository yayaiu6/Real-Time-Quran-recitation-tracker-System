import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/engine/deafness_tracker.dart';

void main() {
  test('speech after a pause with no new tokens for >1200ms is deaf', () {
    final t = DeafnessTracker();
    t.onChunk(speech: true, tokens: 10, endMs: 1000);
    expect(t.shouldRecover, isFalse);
    // Pause ends at 2000ms; voice resumes but nothing is written.
    t.onChunk(speech: false, tokens: 10, endMs: 2000);
    t.onChunk(speech: true, tokens: 10, endMs: 3000);
    expect(t.shouldRecover, isFalse); // only 1000ms unwritten
    t.onChunk(speech: true, tokens: 10, endMs: 3300);
    expect(t.shouldRecover, isTrue); // 1300ms unwritten
  });

  test('written tokens after a pause clear deafness', () {
    final t = DeafnessTracker();
    t.onChunk(speech: false, tokens: 5, endMs: 2000);
    t.onChunk(speech: true, tokens: 5, endMs: 3100);
    expect(t.shouldRecover, isFalse);
    t.onChunk(speech: true, tokens: 6, endMs: 3200);
    expect(t.shouldRecover, isFalse);
    t.onChunk(speech: true, tokens: 6, endMs: 9000);
    expect(t.shouldRecover, isFalse);
  });

  test('silence and slow/prolonged sounds without a pause never trigger', () {
    final t = DeafnessTracker();
    // Long stretch of speech with stagnant token count but no pause:
    // not the deaf-after-pause signature.
    t.onChunk(speech: true, tokens: 3, endMs: 1000);
    t.onChunk(speech: true, tokens: 3, endMs: 8000);
    expect(t.shouldRecover, isFalse);
    // Pure silence keeps extending the pause end.
    t.onChunk(speech: false, tokens: 3, endMs: 20000);
    expect(t.shouldRecover, isFalse);
  });

  test('reset clears state for a new session', () {
    final t = DeafnessTracker();
    t.onChunk(speech: false, tokens: 5, endMs: 2000);
    t.onChunk(speech: true, tokens: 5, endMs: 3400);
    expect(t.shouldRecover, isTrue);
    t.reset();
    expect(t.shouldRecover, isFalse);
    t.onChunk(speech: true, tokens: 0, endMs: 4000);
    expect(t.shouldRecover, isFalse);
  });
}
