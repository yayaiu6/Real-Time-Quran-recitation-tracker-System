import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/tokens.dart';

class ReaderElapsedTime extends StatefulWidget {
  const ReaderElapsedTime({super.key});

  @override
  State<ReaderElapsedTime> createState() => _ReaderElapsedTimeState();
}

class _ReaderElapsedTimeState extends State<ReaderElapsedTime> {
  final _elapsed = Stopwatch()..start();
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    _elapsed.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = _elapsed.elapsed.inSeconds;
    return Text(
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
    );
  }
}

class ReaderShell extends StatefulWidget {
  const ReaderShell({
    super.key,
    required this.header,
    required this.reader,
    required this.footer,
    required this.restoreLabel,
    this.forceControls = false,
  });

  final Widget Function(VoidCallback onHideControls) header;
  final Widget reader;
  final Widget footer;
  final String restoreLabel;
  final bool forceControls;

  static double readerWidth(double width, double height) =>
      math.min(width, math.max(400, (height - 176) / 1.5));

  @override
  State<ReaderShell> createState() => _ReaderShellState();
}

class _ReaderShellState extends State<ReaderShell> {
  bool _showControls = true;

  void _toggleControls() => setState(() => _showControls = !_showControls);

  @override
  void didUpdateWidget(ReaderShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.forceControls) _showControls = true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffe7e7ea),
      body: LayoutBuilder(
        builder: (context, bounds) => Center(
          child: SizedBox(
            width: ReaderShell.readerWidth(bounds.maxWidth, bounds.maxHeight),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xfffbfbfb),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 40,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    Stack(
                      children: [
                        Visibility(
                          visible: _showControls,
                          maintainState: true,
                          maintainAnimation: true,
                          maintainSize: true,
                          child: ColoredBox(
                            color: AppBrand.surface,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: SizedBox(
                                height: 72,
                                child: widget.header(_toggleControls),
                              ),
                            ),
                          ),
                        ),
                        if (!_showControls)
                          Positioned.fill(
                            child: Center(
                              child: IconButton(
                                tooltip: widget.restoreLabel,
                                onPressed: _toggleControls,
                                icon: const Icon(Icons.keyboard_arrow_down),
                              ),
                            ),
                          ),
                      ],
                    ),
                    Expanded(
                      key: const ValueKey('reader-viewport'),
                      child: widget.reader,
                    ),
                    Visibility(
                      visible: _showControls,
                      maintainState: true,
                      maintainAnimation: true,
                      maintainSize: true,
                      child: widget.footer,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
