import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import '../core/app_state.dart';
import '../core/highlighting_controller.dart';

/// Ultra-lightweight, zero-allocation single-pass overlay/underlay painters
/// for Surah headers and Tajweed tutorial tooltips.
class MushafOverlays {
  static const mistakeMarkerRadius = 1.2;
  static final Paint _surahFrameInk = Paint()
    ..color = const Color(0xff1b1b1b)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  /// Ornaments follow the renderer's laid-out title band and leave the Quran
  /// glyph paths and hit geometry unchanged.
  static void paintReaderSurahFrames(Canvas canvas, QvpPage page) {
    for (final header in page.surahHeadersView()) {
      final width = header.x1 - header.x0;
      final height = (header.y1 - header.y0) * .84;
      if (width <= 0 || height <= 4) continue;
      final centerY = (header.titleY0 + header.titleY1) / 2;
      final frame = Rect.fromCenter(
        center: Offset((header.x0 + header.x1) / 2, centerY),
        width: width,
        height: height,
      );
      canvas.drawRect(frame, _surahFrameInk);
      canvas.drawRect(frame.deflate(2), _surahFrameInk);
      final center = Rect.fromCenter(
        center: frame.center,
        width: width * .50,
        height: height - 5,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(center, Radius.circular(height / 3)),
        _surahFrameInk,
      );
      for (final x in [frame.left + width * .17, frame.right - width * .17]) {
        final radius = height * .30;
        canvas.drawCircle(Offset(x, centerY), radius, _surahFrameInk);
        final lozenge = Path()
          ..moveTo(x, centerY - radius * .75)
          ..quadraticBezierTo(
            x + radius * .25,
            centerY - radius * .25,
            x + radius * .75,
            centerY,
          )
          ..quadraticBezierTo(
            x + radius * .25,
            centerY + radius * .25,
            x,
            centerY + radius * .75,
          )
          ..quadraticBezierTo(
            x - radius * .25,
            centerY + radius * .25,
            x - radius * .75,
            centerY,
          )
          ..quadraticBezierTo(
            x - radius * .25,
            centerY - radius * .25,
            x,
            centerY - radius * .75,
          )
          ..close();
        canvas.drawPath(lozenge, _surahFrameInk);
      }
    }
  }

  MushafOverlays._();

  static final Paint _highlightFillPaint = Paint()..style = PaintingStyle.fill;
  static final Paint _wordFillPaint = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  static final Paint _wordEraserStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  static final Paint _wordEraserFillPaint = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  static const Radius _highlightCornerRadius = Radius.circular(2);

  static final Expando<_PageWordLayoutCache> _pageWordCaches =
      Expando<_PageWordLayoutCache>();

  static _PageWordLayoutCache _getLayoutCache(QvpPage page, QvpLayout? layout) {
    final l = layout ?? page.currentLayout ?? page.readLayout();
    final cached = _pageWordCaches[page];
    if (cached == null || cached.layout != l) {
      final cache = _PageWordLayoutCache.fromPage(page, l);
      _pageWordCaches[page] = cache;
      return cache;
    }
    return cached;
  }

  /// Single-pass underlay: Paints continuous Ayah background highlight box
  /// and current waited word beacon band matching the official quran-engine specification.
  /// Evaluated words (green/yellow/red) do NOT have background highlight bands —
  /// only the word's text changes color via [paintWordColorHighlights].
  static void paintAyahHighlights(
    Canvas canvas,
    QvpPage page,
    QvpLayout? layout, {
    required HighlightingController controller,
    required AppState app,
    required bool isRecording,
  }) {
    if (page.isDisposed) return;

    // 1. Resolve Active Ayah Coordinate (surah, ayah)
    final coord = controller.activeAyahCoordinate;
    final int activeSurah = coord?.$1 ?? 0;
    final int activeAyah = coord?.$2 ?? 0;

    if (activeSurah == 0 || activeAyah == 0) return;

    final cache = _getLayoutCache(page, layout);
    final wordsByAyah = cache.wordsByAyah;
    final activeWords = wordsByAyah[(activeSurah, activeAyah)];
    if (activeWords == null || activeWords.isEmpty) return;

    final palette = QuranHighlightPalette.fromTheme(colors: app.colors);

    // 2. Resolve Active / Waited Lead Word on this page with zero FFI calls.
    int? activeWordPageIdx;
    final leadW0 = controller.activeLeadWord(
      activeSurah,
      activeAyah,
      isRecording: isRecording,
    );
    if (leadW0 != null) {
      final targetWord1Based = leadW0 + 1;
      for (final w in activeWords) {
        if (w.word == targetWord1Based) {
          activeWordPageIdx = w.index;
          break;
        }
      }
    }

    // 3. Render continuous line boxes for the active ayah:
    // - Waited word has leadWordBand.
    // - All other words of the active ayah have activeAyahBand.
    // - Evaluated words do NOT have green/yellow/red background bands.
    final lines = cache.lineGeometriesFor(page, activeSurah, activeAyah);
    if (lines.isEmpty) return;

    for (final line in lines) {
      final rects = line.wordRects;
      final k = rects.length;
      if (k == 0) continue;

      // Fast path: if the awaited word is not on this line, draw the entire ayah line in 1 call.
      int activeWordIdx = -1;
      if (activeWordPageIdx != null) {
        for (var j = 0; j < k; j++) {
          if (rects[j].word.index == activeWordPageIdx) {
            activeWordIdx = j;
            break;
          }
        }
      }

      if (activeWordIdx == -1) {
        _highlightFillPaint.color = palette.activeAyahBand;
        canvas.drawRRect(line.outerRRect, _highlightFillPaint);
        continue;
      }

      // The awaited word is on this line: render split runs with zero overlap and zero gap.
      final top = line.outerRRect.top;
      final bottom = line.outerRRect.bottom;
      final left = line.outerRRect.left;
      final right = line.outerRRect.right;

      if (k == 1) {
        _highlightFillPaint.color = palette.leadWordBand;
        canvas.drawRRect(line.outerRRect, _highlightFillPaint);
      } else if (activeWordIdx == 0) {
        final splitX = rects[0].rect.left;
        _highlightFillPaint.color = palette.leadWordBand;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(splitX, top, right, bottom),
            topRight: _highlightCornerRadius,
            bottomRight: _highlightCornerRadius,
          ),
          _highlightFillPaint,
        );
        _highlightFillPaint.color = palette.activeAyahBand;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(left, top, splitX, bottom),
            topLeft: _highlightCornerRadius,
            bottomLeft: _highlightCornerRadius,
          ),
          _highlightFillPaint,
        );
      } else if (activeWordIdx == k - 1) {
        final splitX = rects[k - 1].rect.right;
        _highlightFillPaint.color = palette.activeAyahBand;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(splitX, top, right, bottom),
            topRight: _highlightCornerRadius,
            bottomRight: _highlightCornerRadius,
          ),
          _highlightFillPaint,
        );
        _highlightFillPaint.color = palette.leadWordBand;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(left, top, splitX, bottom),
            topLeft: _highlightCornerRadius,
            bottomLeft: _highlightCornerRadius,
          ),
          _highlightFillPaint,
        );
      } else {
        final splitRight = rects[activeWordIdx].rect.right;
        final splitLeft = rects[activeWordIdx].rect.left;
        _highlightFillPaint.color = palette.activeAyahBand;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(splitRight, top, right, bottom),
            topRight: _highlightCornerRadius,
            bottomRight: _highlightCornerRadius,
          ),
          _highlightFillPaint,
        );
        _highlightFillPaint.color = palette.leadWordBand;
        canvas.drawRect(
          Rect.fromLTRB(splitLeft, top, splitRight, bottom),
          _highlightFillPaint,
        );
        _highlightFillPaint.color = palette.activeAyahBand;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(left, top, splitLeft, bottom),
            topLeft: _highlightCornerRadius,
            bottomLeft: _highlightCornerRadius,
          ),
          _highlightFillPaint,
        );
      }
    }
  }

  /// Single-pass overlay: Paints colored vector glyphs directly over base ink
  /// ONLY for evaluated words (Right: green, Tajweed warning: yellow, Mistake: red).
  ///
  /// Text ink is pure vector fill with subpixel-exact placement from layoutPlacements:
  /// zero blur, zero halation, zero FFI on recitation ticks, zero allocations.
  static void paintWordColorHighlights(
    Canvas canvas,
    QvpPage page,
    QvpLayout? layout, {
    required HighlightingController controller,
    required AppState app,
  }) {
    if (page.isDisposed) return;

    final coord = controller.activeAyahCoordinate;
    final int activeSurah = coord?.$1 ?? 0;
    final int activeAyah = coord?.$2 ?? 0;

    final cache = _getLayoutCache(page, layout);
    final l = cache.layout;
    if (l == null) return;
    final wordsByAyah = cache.wordsByAyah;

    final c = app.colors;
    final double ls = l.scale;
    final double ox = l.offsetX;
    final double oy = l.offsetY;

    final palette = QuranHighlightPalette.fromTheme(colors: c);
    final Color activeAyahBg = Color.alphaBlend(
      palette.activeAyahBand,
      c.surface,
    );
    final Color defaultBg = c.surface;
    _wordEraserStrokePaint.strokeWidth = 0.65 / ls;

    for (final entry in wordsByAyah.entries) {
      final key = entry.key;
      if (!controller.hasAyahHighlights(key.$1, key.$2)) continue;

      final bool isActive = (key.$1 == activeSurah && key.$2 == activeAyah);
      final Color eraserColor = isActive ? activeAyahBg : defaultBg;
      _wordEraserStrokePaint.color = eraserColor;
      _wordEraserFillPaint.color = eraserColor;

      final ayahWords = entry.value;
      for (final w in ayahWords) {
        if (w.nPaths <= 0) continue;

        final verdict = controller.wordVerdict(w.surah, w.ayah, w.word - 1);
        final Color? color = QuranHighlightPalette.inkForVerdict(verdict, c);

        if (color == null) continue;

        _wordFillPaint.color = color;
        QvpPlacement? curQ;
        bool open = false;
        final end = w.firstPath + w.nPaths;

        for (var p = w.firstPath; p < end; p++) {
          final q = cache.placementOfPath[p] ?? QvpPlacement.identity;
          if (!open || curQ != q) {
            if (open) canvas.restore();
            canvas.save();
            canvas.translate(ox + q.dx * ls, oy + q.dy * ls);
            canvas.scale(ls * q.kx, ls * q.ky);
            open = true;
            curQ = q;
          }
          final path = page.path(p);
          // 1. Wipe out underlying black raster ink & bilinear edge bleed:
          canvas.drawPath(path, _wordEraserStrokePaint);
          canvas.drawPath(path, _wordEraserFillPaint);
          // 2. Draw pristine, crisp colored vector glyph:
          canvas.drawPath(path, _wordFillPaint);
        }
        if (open) canvas.restore();
        if (ls > 0 &&
            (verdict?.name == 'skipped' || verdict?.name == 'tajweedWarning')) {
          final box = page.wordBoxFast(w.index, layout: l);
          final radius = mistakeMarkerRadius * ls;
          final y = box.y1 - radius;
          for (var x = box.x0 + radius; x <= box.x1 - radius; x += radius * 4) {
            canvas.drawCircle(Offset(x, y), radius, _wordFillPaint);
          }
        }
      }
    }
  }
}

class _LineHighlightGeometry {
  final RRect outerRRect;
  final List<({QvpWordInfo word, Rect rect})> wordRects;

  const _LineHighlightGeometry({
    required this.outerRRect,
    required this.wordRects,
  });
}

class _PageWordLayoutCache {
  final QvpLayout? layout;
  final Map<(int, int), List<QvpWordInfo>> wordsByAyah;
  final Map<int, QvpPlacement> placementOfPath;
  final Map<(int, int), List<_LineHighlightGeometry>> _lineGeometriesCache = {};

  _PageWordLayoutCache._({
    required this.layout,
    required this.wordsByAyah,
    required this.placementOfPath,
  });

  factory _PageWordLayoutCache.fromPage(
    QvpPage page, [
    QvpLayout? currentLayout,
  ]) {
    final wordsByAyah = <(int, int), List<QvpWordInfo>>{};
    for (final w in page.words) {
      (wordsByAyah[(w.surah, w.ayah)] ??= []).add(w);
    }

    final placementOfPath = <int, QvpPlacement>{};
    if (!page.isDisposed) {
      try {
        final draws = page.layoutDrawList();
        final places = page.layoutPlacements();
        for (final d in draws) {
          if (d.placement >= 0 && d.placement < places.length) {
            placementOfPath[d.path] = places[d.placement];
          }
        }
      } catch (_) {}
    }

    return _PageWordLayoutCache._(
      layout: currentLayout,
      wordsByAyah: wordsByAyah,
      placementOfPath: placementOfPath,
    );
  }

  /// Lazily computes continuous midpoint-split line geometries for one ayah on demand,
  /// using zero-FFI layout box math via [QvpPage.wordBoxView].
  List<_LineHighlightGeometry> lineGeometriesFor(
    QvpPage page,
    int surah,
    int ayah,
  ) {
    final ayahKey = (surah, ayah);
    final existing = _lineGeometriesCache[ayahKey];
    if (existing != null) return existing;

    final ayahWords = wordsByAyah[ayahKey];
    if (ayahWords == null || ayahWords.isEmpty) {
      return _lineGeometriesCache[ayahKey] = const [];
    }

    final byLine = <int, List<QvpWordInfo>>{};
    for (final w in ayahWords) {
      (byLine[w.line] ??= []).add(w);
    }

    final list = <_LineHighlightGeometry>[];
    for (final lineWords in byLine.values) {
      if (lineWords.isEmpty) continue;
      if (lineWords.length > 1) {
        lineWords.sort((w1, w2) => w1.word.compareTo(w2.word));
      }
      final int k = lineWords.length;

      final boxes = List<QvpBox>.generate(
        k,
        (i) => page.wordBoxFast(lineWords[i].index, layout: layout),
      );

      double lineX0 = double.infinity;
      double lineX1 = double.negativeInfinity;
      double lineY0 = double.infinity;
      double lineY1 = double.negativeInfinity;

      for (var i = 0; i < k; i++) {
        final b = boxes[i];
        if (b.x0 < lineX0) lineX0 = b.x0;
        if (b.x1 > lineX1) lineX1 = b.x1;
        if (b.y0 < lineY0) lineY0 = b.y0;
        if (b.y1 > lineY1) lineY1 = b.y1;
      }

      if (lineX1 <= lineX0 || lineY1 <= lineY0) continue;

      final outerRect = Rect.fromLTRB(lineX0, lineY0, lineX1, lineY1);
      final outerRRect = RRect.fromRectAndRadius(
        outerRect,
        MushafOverlays._highlightCornerRadius,
      );

      final rects = <({QvpWordInfo word, Rect rect})>[];
      for (var i = 0; i < k; i++) {
        final w = lineWords[i];
        final b = boxes[i];

        final double right = (i == 0)
            ? lineX1
            : ((boxes[i - 1].x0 + b.x1) / 2.0).clamp(lineX0, lineX1);

        final double left = (i == k - 1)
            ? lineX0
            : ((b.x0 + boxes[i + 1].x1) / 2.0).clamp(lineX0, lineX1);

        final double minX = math.min(left, right);
        final double maxX = math.max(left, right);
        if (maxX > minX) {
          rects.add((word: w, rect: Rect.fromLTRB(minX, lineY0, maxX, lineY1)));
        }
      }

      list.add(
        _LineHighlightGeometry(outerRRect: outerRRect, wordRects: rects),
      );
    }

    return _lineGeometriesCache[ayahKey] = list;
  }
}

/// Standalone extension providing zero-FFI layout box calculation on [QvpPage].
/// Guarantees 100% decoupling from any vendor fork modifications to [QvpPage].
extension QvpPageWordBoxExtension on QvpPage {
  QvpBox wordBoxFast(int i, {double padY = 2.0, QvpLayout? layout}) {
    final w = words[i];
    final l = layout ?? currentLayout;
    if (l != null && !l.reflowed) {
      final dy = (w.lineIndex >= 0 && w.lineIndex < l.lineDy.length)
          ? l.lineDy[w.lineIndex]
          : 0.0;
      final scale = l.scale;
      return QvpBox(
        id: i,
        line: w.line,
        x0: l.offsetX + w.x0 * scale,
        y0: l.offsetY + (w.y0 + dy) * scale - padY,
        x1: l.offsetX + w.x1 * scale,
        y1: l.offsetY + (w.y1 + dy) * scale + padY,
        color: 0,
        radius: 0.0,
      );
    }
    final b = wordBoundsView(i);
    return QvpBox(
      id: i,
      line: w.line,
      x0: b.x0,
      y0: b.y0 - padY,
      x1: b.x1,
      y1: b.y1 + padY,
      color: 0,
      radius: 0.0,
    );
  }
}
