import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/mushaf/tracking_band_motion.dart';

TrackingBandTarget target(int word, int line, Rect rect) => (
  wordIndex: word,
  line: line,
  ayah: (1, 1),
  box: RRect.fromRectXY(rect, 2, 2),
);

class _PaintProbe extends CustomPainter {
  _PaintProbe(this.onPaint, {super.repaint});

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_PaintProbe oldDelegate) => false;
}

void main() {
  final first = target(1, 1, const Rect.fromLTWH(120, 5, 35, 17));
  final second = target(2, 1, const Rect.fromLTWH(80, 3, 38, 22));
  final third = target(3, 1, const Rect.fromLTWH(20, 2, 58, 28));
  final nextLine = target(4, 2, const Rect.fromLTWH(150, 40, 33, 16));

  testWidgets('tracking frames do not repaint sibling page ink', (
    tester,
  ) async {
    final motion = TrackingBandMotion(const TestVSync());
    addTearDown(motion.dispose);
    var inkPaints = 0;
    var trackingPaints = 0;
    await tester.pumpWidget(
      Stack(
        alignment: Alignment.topLeft,
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _PaintProbe(() => trackingPaints++, repaint: motion),
            ),
          ),
          RepaintBoundary(
            child: CustomPaint(painter: _PaintProbe(() => inkPaints++)),
          ),
        ],
      ),
    );
    final firstInkPaints = inkPaints;
    final firstTrackingPaints = trackingPaints;
    motion.setTarget(first, epoch: 0, animate: true);
    motion.setTarget(second, epoch: 0, animate: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pump(const Duration(milliseconds: 70));
    expect(trackingPaints, greaterThan(firstTrackingPaints));
    expect(inkPaints, firstInkPaints);
  });

  testWidgets(
    'interpolates all edges and retargets from the rendered geometry',
    (tester) async {
      final motion = TrackingBandMotion(const TestVSync());
      addTearDown(motion.dispose);
      motion.setTarget(first, epoch: 0, animate: true);
      motion.setTarget(second, epoch: 0, animate: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final intermediate = motion.current!.box.outerRect;
      expect(intermediate.left, inExclusiveRange(80, 120));
      expect(intermediate.top, inExclusiveRange(3, 5));
      expect(intermediate.width, inExclusiveRange(35, 38));
      expect(intermediate.height, inExclusiveRange(17, 22));
      motion.setTarget(third, epoch: 0, animate: true);
      expect(motion.current!.box.outerRect, intermediate);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(motion.current!.box, third.box);
    },
  );

  testWidgets(
    'moves one visible band between lines and retargets from the displayed box',
    (tester) async {
      final motion = TrackingBandMotion(const TestVSync());
      addTearDown(motion.dispose);
      motion.setTarget(third, epoch: 0, animate: true);
      motion.setTarget(nextLine, epoch: 0, animate: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));
      final transit = motion.current!.box.outerRect;
      expect(transit.left, inExclusiveRange(20, 150));
      expect(transit.top, inExclusiveRange(2, 40));
      expect(transit.width, inExclusiveRange(33, 58));
      expect(transit.height, inExclusiveRange(16, 28));
      expect(motion.currentOpacity, inExclusiveRange(0, 1));
      final opacity = motion.currentOpacity;
      final after = target(5, 2, const Rect.fromLTWH(108, 41, 40, 18));
      motion.setTarget(after, epoch: 0, animate: true);
      expect(motion.current!.box.outerRect, transit);
      expect(motion.currentOpacity, opacity);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 135));
      expect(motion.current!.box, after.box);
      expect(motion.currentOpacity, 1);
    },
  );

  testWidgets('a cross-line move finishes at 190 ms rather than 135 ms', (
    tester,
  ) async {
    final motion = TrackingBandMotion(const TestVSync());
    addTearDown(motion.dispose);
    motion.setTarget(third, epoch: 0, animate: true);
    motion.setTarget(nextLine, epoch: 0, animate: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 135));
    expect(motion.current!.box, isNot(nextLine.box));
    await tester.pump(const Duration(milliseconds: 55));
    expect(motion.current!.box, nextLine.box);
    expect(motion.currentOpacity, 1);
  });

  testWidgets('snaps on jumps, reanchors, reset and reduced motion', (
    tester,
  ) async {
    final motion = TrackingBandMotion(const TestVSync());
    addTearDown(motion.dispose);
    motion.setTarget(third, epoch: 0, animate: true);
    motion.setTarget(nextLine, epoch: 0, animate: true);
    motion.setTarget(first, epoch: 0, animate: true);
    expect(motion.current!.box, first.box);
    motion.setTarget(second, epoch: 1, animate: true);
    expect(motion.current!.box, second.box);
    motion.setTarget(third, epoch: 1, animate: false);
    expect(motion.current!.box, third.box);
    motion.setTarget(null, epoch: 1, animate: true);
    expect(motion.current, isNull);
  });
}
