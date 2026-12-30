import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/core/feedback_policy.dart';

void main() {
  final t0 = DateTime(2026, 1, 1, 12);

  test('first error sounds; bursts within the interval do not', () {
    final p = FeedbackPolicy();
    expect(p.shouldPlay(now: t0, wordId: '2:10:3', isRevision: false), isTrue);
    expect(
      p.shouldPlay(
        now: t0.add(const Duration(milliseconds: 300)),
        wordId: '2:10:4',
        isRevision: false,
      ),
      isFalse,
    );
    expect(
      p.shouldPlay(
        now: t0.add(const Duration(seconds: 2)),
        wordId: '2:10:5',
        isRevision: false,
      ),
      isFalse,
    );
    // Independent later mistake sounds again.
    expect(
      p.shouldPlay(
        now: t0.add(const Duration(seconds: 3)),
        wordId: '2:10:6',
        isRevision: false,
      ),
      isTrue,
    );
  });

  test('same word never re-sounds within the suppression window', () {
    final p = FeedbackPolicy();
    expect(p.shouldPlay(now: t0, wordId: 'w1', isRevision: false), isTrue);
    expect(
      p.shouldPlay(now: t0.add(const Duration(seconds: 5)), wordId: 'w1', isRevision: false),
      isFalse,
    );
    expect(
      p.shouldPlay(now: t0.add(const Duration(seconds: 11)), wordId: 'w1', isRevision: false),
      isTrue,
    );
  });

  test('revisions never sound (visual updates only)', () {
    final p = FeedbackPolicy();
    expect(p.shouldPlay(now: t0, wordId: 'w1', isRevision: true), isFalse);
    expect(p.shouldPlay(now: t0, wordId: 'w1', isRevision: false), isTrue);
    expect(
      p.shouldPlay(now: t0.add(const Duration(seconds: 4)), wordId: 'w1', isRevision: true),
      isFalse,
    );
  });

  test('correction resets suppression for that word', () {
    final p = FeedbackPolicy();
    expect(p.shouldPlay(now: t0, wordId: 'w1', isRevision: false), isTrue);
    p.noteCorrection('w1');
    expect(
      p.shouldPlay(now: t0.add(const Duration(seconds: 4)), wordId: 'w1', isRevision: false),
      isTrue,
    );
  });

  test('reset clears session state', () {
    final p = FeedbackPolicy();
    expect(p.shouldPlay(now: t0, wordId: 'w1', isRevision: false), isTrue);
    p.reset();
    expect(p.shouldPlay(now: t0, wordId: 'w1', isRevision: false), isTrue);
  });
}
