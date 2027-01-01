import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Scrolls lazily in both directions from a page, including after a distant
/// navigation. QVP supplies the height and content of each mounted page.
class ContinuousPageStrip extends StatefulWidget {
  const ContinuousPageStrip({
    super.key,
    required this.initialPage,
    required this.pageCount,
    required this.buildPage,
    required this.onPosition,
    required this.onScrolling,
  });

  final int initialPage;
  final int pageCount;
  final Widget Function(int page) buildPage;
  final void Function(int page, double pageY) onPosition;
  final ValueChanged<bool> onScrolling;

  @override
  State<ContinuousPageStrip> createState() => ContinuousPageStripState();
}

class ContinuousPageStripState extends State<ContinuousPageStrip> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _center = const ValueKey('continuous-page-center');
  final _pageKeys = <int, GlobalKey>{};
  late int _anchor = widget.initialPage;
  bool _navigating = false;
  double? _followingOffset;
  bool _manualScroll = false;

  ({double start, double height})? _bounds(int page) {
    final render = _pageKeys[page]?.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize)
      return null;
    return (
      start: RenderAbstractViewport.of(
        render,
      ).getOffsetToReveal(render, 0).offset,
      height: render.size.height,
    );
  }

  void goToPage(int page) {
    _followingOffset = null;
    if (!_scroll.hasClients) {
      setState(() => _anchor = page);
      return;
    }
    final bounds = _bounds(page);
    if (bounds != null) {
      _jump(bounds.start);
      return;
    }
    setState(() {
      _pageKeys.clear();
      _anchor = page;
    });
    _jump(0);
  }

  void _jump(double offset) {
    final position = _scroll.position;
    final wasScrolling = position.isScrollingNotifier.value;
    _navigating = true;
    position.jumpTo(
      offset.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
    _navigating = false;
    if (wasScrolling && !position.isScrollingNotifier.value) {
      if (_manualScroll) {
        _manualScroll = false;
        widget.onScrolling(false);
      }
    }
  }

  bool reveal(int page, double y, {bool align = false}) {
    if (!_scroll.hasClients) return false;
    final bounds = _bounds(page);
    if (bounds == null) return false;
    final position = _scroll.position;
    final offset = bounds.start + y;
    if (align) {
      _followingOffset = null;
      _jump(offset);
      reportPosition();
    } else if (!_manualScroll) {
      final centered = (offset - position.viewportDimension / 2).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      final prior = _followingOffset ?? position.pixels;
      if ((prior - centered).abs() < 2) return true;
      if (MediaQuery.disableAnimationsOf(context)) {
        _jump(centered);
        reportPosition();
      } else {
        _followingOffset = centered;
        unawaited(_animateFollow(position, centered));
      }
    }
    return true;
  }

  Future<void> _animateFollow(ScrollPosition position, double offset) async {
    await position.animateTo(
      offset,
      duration: const Duration(milliseconds: 230),
      curve: Curves.easeOutCubic,
    );
    if (!mounted || _followingOffset != offset) return;
    _followingOffset = null;
    if (!_manualScroll) reportPosition();
  }

  void reportPosition() {
    if (!_scroll.hasClients) return;
    final offset = _scroll.offset + 1;
    for (final page in _pageKeys.keys) {
      final bounds = _bounds(page);
      if (bounds != null &&
          offset >= bounds.start &&
          offset < bounds.start + bounds.height) {
        widget.onPosition(page, offset - bounds.start);
        return;
      }
    }
  }

  Widget _page(int page) => KeyedSubtree(
    key: _pageKeys.putIfAbsent(page, GlobalKey.new),
    child: widget.buildPage(page),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth != 0 || _navigating) return false;
          if ((notification is ScrollStartNotification &&
                  (notification.dragDetails != null ||
                      _followingOffset == null)) ||
              (notification is ScrollUpdateNotification &&
                  notification.dragDetails != null &&
                  !_manualScroll) ||
              (notification is UserScrollNotification &&
                  notification.direction != ScrollDirection.idle &&
                  !_manualScroll)) {
            _followingOffset = null;
            _manualScroll = true;
            widget.onScrolling(true);
          } else if (notification is ScrollEndNotification && _manualScroll) {
            _manualScroll = false;
            widget.onScrolling(false);
            reportPosition();
          }
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          scrollCacheExtent: const ScrollCacheExtent.viewport(1),
          scrollBehavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              ...ScrollConfiguration.of(context).dragDevices,
              PointerDeviceKind.mouse,
            },
          ),
          center: _center,
          slivers: [
            SliverList.builder(
              key: ValueKey(('earlier', _anchor)),
              itemCount: _anchor - 1,
              itemBuilder: (_, index) => _page(_anchor - 1 - index),
            ),
            SliverList.builder(
              key: _center,
              itemCount: widget.pageCount - _anchor + 1,
              itemBuilder: (_, index) => _page(_anchor + index),
            ),
          ],
        ),
      );
}
