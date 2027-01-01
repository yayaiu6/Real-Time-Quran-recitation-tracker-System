import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qvp_flutter/qvp_flutter.dart';

import '../core/app_state.dart';
import 'web/mushaf_web_storage.dart'
    if (dart.library.js_interop) 'web/mushaf_web_storage_web.dart'
    as web_storage;

/// Typed word reference within a Mushaf page for recitation tracking.
class MushafWordRef {
  final int surah;
  final int ayah;
  final int wordIndex1;
  final int wordIndex0;
  final String text;

  const MushafWordRef({
    required this.surah,
    required this.ayah,
    required this.wordIndex1,
    required this.wordIndex0,
    required this.text,
  });
}

/// High-performance data provider for the Mushaf layout backed by pristine qvp_flutter.
/// On Web, manages on-demand CDN streaming, IndexedDB persistence, and pre-rasterization.
/// On Native, manages isolate archive extraction and local filesystem page access.
class MushafProvider {
  MushafProvider._();
  static final MushafProvider instance = MushafProvider._();

  /// Canonical layout configuration for Quran Mushaf page view rendering and preloading.
  static final _layouts = Expando<QvpViewLayout>();

  static QvpViewLayout layoutFor(QvpPage page) =>
      _layouts[page] ??= _ReaderPageLayout.forPage(page);

  QvpEngine? _engine;
  QvpAtlas? _atlas;
  final _ready = ValueNotifier<bool>(false);
  bool _isLoading = false;
  Completer<void>? _loadingCompleter;
  String? _extractedPagesPath;

  final ValueNotifier<bool> isPageScrolling = ValueNotifier<bool>(false);
  ValueListenable<bool> get readiness => _ready;
  bool get isReady => _ready.value;
  QvpEngine get engine => _engine!;
  QvpAtlas get atlas => _atlas!;

  Size? _lastViewportSize;
  Size? get lastViewportSize => _lastViewportSize;
  set lastViewportSize(Size? size) {
    if (size != null && size.width > 0 && size.height > 0) {
      _lastViewportSize = size;
    }
  }

  final LinkedHashMap<int, QvpPage> _pageCache = LinkedHashMap<int, QvpPage>();
  final Map<int, Size> _pageLayoutSizes = {};
  static const int _maxCachedPages = 8;
  final Map<int, Future<QvpPage?>> _pendingLoads = {};
  int? _preloadingTargetPage;
  Timer? _preloadTimer;

  Future<void> _prepareNeighborPage(
    int neighborPage,
    int requestedForPage,
    Size targetSize,
    Color inkColor,
    double dpr,
  ) async {
    if (AppState.instance.continuousReading.value ||
        !QuranMetadata.isValidPage(neighborPage)) return;
    if (_preloadingTargetPage != requestedForPage) return;

    QvpPage? page = getCachedPage(neighborPage);
    if (page == null || page.isDisposed) {
      page = await getPage(neighborPage);
    }
    if (page == null ||
        page.isDisposed ||
        AppState.instance.continuousReading.value ||
        _preloadingTargetPage != requestedForPage) {
      return;
    }

    final layout = layoutFor(page);
    final spec = layout.toSpec(targetSize.width, targetSize.height);
    if (page.currentLayout == null ||
        _pageLayoutSizes[neighborPage] != targetSize) {
      page.layout(spec);
      _pageLayoutSizes[neighborPage] = targetSize;
    }
    QvpPageView.prepare(
      page,
      inkColor: inkColor,
      surahFrames: layout.surahFrames,
      dpr: dpr,
    );
  }

  void preloadAdjacentPages(int pageNumber, [Size? viewportSize]) {
    if (AppState.instance.continuousReading.value) return;
    if (viewportSize != null &&
        viewportSize.width > 0 &&
        viewportSize.height > 0) {
      lastViewportSize = viewportSize;
    }

    _preloadingTargetPage = pageNumber;

    final targetSize = lastViewportSize;
    if (targetSize == null || targetSize.width <= 0 || targetSize.height <= 0) {
      return;
    }

    _preloadTimer?.cancel();
    _preloadTimer = Timer(const Duration(milliseconds: 16), () async {
      if (_preloadingTargetPage != pageNumber) return;

      final currentInkColor = AppState.instance.colors.text;
      final dpr = ui.PlatformDispatcher.instance.views.isNotEmpty
          ? ui.PlatformDispatcher.instance.views.first.devicePixelRatio
          : 1.0;

      // Warm forward (+1) and backward (-1) neighbors concurrently in background
      try {
        await Future.wait([
          _prepareNeighborPage(
            pageNumber + 1,
            pageNumber,
            targetSize,
            currentInkColor,
            dpr,
          ),
          _prepareNeighborPage(
            pageNumber - 1,
            pageNumber,
            targetSize,
            currentInkColor,
            dpr,
          ),
        ]);
      } catch (e) {
        debugPrint('Error preparing neighbor pages: $e');
      }
    });
  }

  void preloadData({bool force = false}) {
    if ((isReady && !force) || _isLoading) return;
    unawaited(loadData(force: force));
  }

  Future<void> _ensureExtracted({bool force = false}) async {
    if (kIsWeb || (_extractedPagesPath != null && !force)) return;
    try {
      final appDir = await getApplicationSupportDirectory();
      final dir = Directory('${appDir.path}/mushaf_pages');
      final marker = File('${dir.path}/.extracted');
      final atlasFile = File('${dir.path}/atlas.qva');
      if (!force &&
          dir.existsSync() &&
          marker.existsSync() &&
          atlasFile.existsSync() &&
          atlasFile.lengthSync() > 0) {
        _extractedPagesPath = dir.path;
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
          try {
            // TODO: Update MethodChannel prefix when changing iOS bundle ID for the new Quran Tarteel app.
            const MethodChannel(
              'com.recitequran.app/storage',
            ).invokeMethod('excludeFromBackup', {'path': dir.path});
          } catch (_) {}
        }
        return;
      }

      final ByteData archiveData;
      try {
        archiveData = await rootBundle.load('assets/pages.tar.xz');
      } catch (_) {
        return;
      }

      final bytes = archiveData.buffer.asUint8List(
        archiveData.offsetInBytes,
        archiveData.lengthInBytes,
      );
      final targetPath = dir.path;
      await compute(_extractTarXzIsolate, (bytes, targetPath));
      _extractedPagesPath = targetPath;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        try {
          // TODO: Update MethodChannel prefix when changing iOS bundle ID for the new Quran Tarteel app.
          const MethodChannel(
            'com.recitequran.app/storage',
          ).invokeMethod('excludeFromBackup', {'path': targetPath});
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error extracting pages.tar.xz: $e');
    }
  }

  static void _extractTarXzIsolate((Uint8List bytes, String targetPath) args) {
    try {
      final tarBytes = XZDecoder().decodeBytes(args.$1);
      final archive = TarDecoder().decodeBytes(tarBytes);
      final outDir = Directory(args.$2);
      if (!outDir.existsSync()) outDir.createSync(recursive: true);
      for (final file in archive) {
        if (file.isFile) {
          final fileName = file.name.replaceAll(r'\', '/').split('/').last;
          if (fileName.isEmpty) continue;
          final out = File('${outDir.path}/$fileName');
          out.writeAsBytesSync(file.content as List<int>);
        }
      }
      File('${outDir.path}/.extracted').writeAsStringSync('ok');
    } catch (e) {
      debugPrint('Error inside _extractTarXzIsolate: $e');
    }
  }

  /// Resolves the initial Mushaf page from explicit coordinates or the saved page.
  int resolveInitialPage({int? surah, int? ayah}) {
    if (surah != null && surah > 0 && ayah != null && ayah > 0) {
      final mapped = _atlas?.pageOf(surah, ayah);
      if (mapped != null && QuranMetadata.isValidPage(mapped)) {
        return mapped;
      }
    }
    return QuranMetadata.clampPage(AppState.instance.currentMushafPage.value);
  }

  Future<void> loadData({bool force = false}) async {
    if (isReady && !force) return;
    if (_isLoading) {
      await _loadingCompleter?.future;
      return;
    }
    _isLoading = true;
    _loadingCompleter = Completer<void>();

    try {
      if (kIsWeb) {
        final initialPage = AppState.instance.currentMushafPage.value;
        if (!force && !_pendingLoads.containsKey(initialPage)) {
          final bytes = _readWebPage(initialPage);
          // Decode only after the shared atlas and QVP engine are ready.
          final page = _loadingCompleter!.future.then(
            (_) => isReady
                ? _loadPageInternal(initialPage, webBytes: bytes)
                : null,
          );
          _pendingLoads[initialPage] = page;
          unawaited(page.whenComplete(() => _pendingLoads.remove(initialPage)));
        }
        Uint8List? atlasBytes;
        await Future.wait<void>([
          QvpEngine.initWeb(),
          if (_atlas == null || force)
            _readWebAsset('atlas.qva').then((bytes) => atlasBytes = bytes),
        ]);
        _engine ??= QvpEngine.open();

        if (_atlas == null || force) {
          final bytes = atlasBytes;
          if (bytes != null && bytes.isNotEmpty) {
            _atlas = _engine!.loadAtlas(bytes);
          } else {
            throw StateError(
              'Mushaf atlas.qva could not be loaded from CDN or Cache',
            );
          }
        }
      } else {
        _engine ??= QvpEngine.open();
        await _ensureExtracted(force: force);
        if (_atlas == null || force) {
          final localAtlas = _extractedPagesPath != null
              ? File('$_extractedPagesPath/atlas.qva')
              : null;
          if (localAtlas != null && localAtlas.existsSync()) {
            final atlasBytes = await localAtlas.readAsBytes();
            _atlas = _engine!.loadAtlas(atlasBytes);
          } else {
            throw StateError(
              'Mushaf atlas.qva not found at ${localAtlas?.path}',
            );
          }
        }
        // Pre-load the first visible page before marking ready so MushafView
        // renders synchronously from _pageCache on its first frame.
        await _loadPageInternal(resolveInitialPage());
      }
      _ready.value = true;

      if (kIsWeb) {
        final initialPage = QuranMetadata.clampPage(
          AppState.instance.currentMushafPage.value,
        );
        unawaited(getPage(initialPage));
      }
    } catch (e, st) {
      debugPrint('Error loading MushafProvider QVP data: $e\n$st');
    } finally {
      _isLoading = false;
      _loadingCompleter?.complete();
    }
  }

  Future<QvpPage?> getPage(int pageNumber) async {
    if (!isReady) {
      await loadData();
    }
    if (!isReady || _engine == null) return null;

    final cached = getCachedPage(pageNumber);
    if (cached != null) return cached;

    final pending = _pendingLoads[pageNumber];
    if (pending != null) return pending;

    final future = _loadPageInternal(pageNumber);
    _pendingLoads[pageNumber] = future;
    return future.whenComplete(() => _pendingLoads.remove(pageNumber));
  }

  Future<Uint8List?> _readWebAsset(String key, {String? legacyKey}) async {
    var bytes = await web_storage.getPageFromIndexedDb(key);
    if ((bytes == null || bytes.isEmpty) && legacyKey != null) {
      bytes = await web_storage.getPageFromIndexedDb(legacyKey);
    }
    if (bytes == null || bytes.isEmpty) {
      bytes = await web_storage.fetchPageFromCdn(key);
      if (bytes != null && bytes.isNotEmpty) {
        unawaited(web_storage.savePageToIndexedDb(key, bytes));
      }
    }
    return bytes;
  }

  Future<Uint8List?> _readWebPage(int pageNumber) => _readWebAsset(
    QuranMetadata.formatPageKey(pageNumber),
    legacyKey: '$pageNumber.qvp',
  );

  Future<QvpPage?> _loadPageInternal(
    int pageNumber, {
    Future<Uint8List?>? webBytes,
  }) async {
    final cached = _pageCache.remove(pageNumber);
    if (cached != null && !cached.isDisposed) {
      _pageCache[pageNumber] = cached;
      return cached;
    }

    try {
      Uint8List? pageBytes;
      if (kIsWeb) {
        pageBytes = await (webBytes ?? _readWebPage(pageNumber));
      } else {
        File? localPage;
        if (_extractedPagesPath != null) {
          localPage = File(
            '$_extractedPagesPath/${QuranMetadata.formatPageKey(pageNumber)}',
          );
        }
        if (localPage == null || !(await localPage.exists())) {
          await _ensureExtracted(force: true);
          localPage = _extractedPagesPath != null
              ? File(
                  '$_extractedPagesPath/${QuranMetadata.formatPageKey(pageNumber)}',
                )
              : null;
        }
        if (localPage != null) {
          try {
            pageBytes = await localPage.readAsBytes();
          } catch (_) {
            pageBytes = null;
          }
        }
      }

      if (pageBytes != null && pageBytes.isNotEmpty) {
        final page = _engine!.loadPage(pageBytes);
        final currentInkColor = AppState.instance.colors.text;
        page.setDefaultColor(currentInkColor);

        while (_pageCache.length >= _maxCachedPages) {
          final currentPage = AppState.instance.currentMushafPage.value;
          int? evictKey;
          int maxDistance = -1;
          for (final k in _pageCache.keys) {
            final distance = (k - currentPage).abs();
            if (distance > maxDistance) {
              maxDistance = distance;
              evictKey = k;
            }
          }
          if (evictKey != null &&
              evictKey != pageNumber &&
              (evictKey - currentPage).abs() > 2) {
            final oldestPage = _pageCache.remove(evictKey);
            oldestPage?.dispose();
            _pageLayoutSizes.remove(evictKey);
          } else {
            break;
          }
        }
        _pageCache[pageNumber] = page;
        return page;
      }
      return null;
    } catch (e) {
      debugPrint('Error loading QVP page $pageNumber: $e');
      return null;
    }
  }

  QvpPage? getCachedPage(int pageNumber) {
    final page = _pageCache[pageNumber];
    if (page != null && page.isDisposed) {
      _pageCache.remove(pageNumber);
      return null;
    }
    if (page != null) {
      _pageCache.remove(pageNumber);
      _pageCache[pageNumber] = page;
    }
    return page;
  }

  (int surah, int ayah)? getFirstAyahOnPage(int pageNumber) {
    if (!isReady || _atlas == null) return null;
    return _atlas!.pageRange(pageNumber)?.first;
  }

  int? getDominantSurahOnPage(int pageNumber) {
    if (!isReady || _atlas == null) return null;
    return _atlas!.pageRange(pageNumber)?.first.$1;
  }

  static int _compareCoords((int, int) a, (int, int) b) =>
      a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2);

  bool isAyahOnPage({
    required int pageNumber,
    required int surah,
    required int ayah,
  }) {
    if (!isReady ||
        !QuranMetadata.isValidPage(pageNumber) ||
        surah <= 0 ||
        ayah <= 0) {
      return false;
    }
    final page = _pageCache[pageNumber];
    if (page != null && !page.isDisposed && page.words.isNotEmpty) {
      return page.words.any((w) => w.surah == surah && w.ayah == ayah);
    }
    final range = _atlas?.pageRange(pageNumber);
    if (range != null) {
      final coord = (surah, ayah);
      return _compareCoords(coord, range.first) >= 0 &&
          _compareCoords(coord, range.last) <= 0;
    }
    return _atlas?.pageOf(surah, ayah) == pageNumber;
  }

  int? getPageForAyah(int surah, int ayah) {
    if (!isReady || _atlas == null) return null;
    return _atlas!.pageOf(surah, ayah);
  }

  /// Persists the active coordinate (when an ayah is selected) and its mapped Mushaf page.
  int? syncPositionAndPage(int surah, int? ayah, {int? preferredPage}) {
    if (ayah != null) {
      AppState.instance.saveLastPosition(surah, ayah);
    }
    final int lookupAyah = ayah ?? 1;
    final int? mappedPage =
        (preferredPage != null &&
            isAyahOnPage(
              pageNumber: preferredPage,
              surah: surah,
              ayah: lookupAyah,
            ))
        ? preferredPage
        : getPageForAyah(surah, lookupAyah);
    if (mappedPage != null) {
      AppState.instance.saveMushafPage(mappedPage);
    }
    return mappedPage;
  }
}

class _ReaderPageLayout extends QvpViewLayout {
  const _ReaderPageLayout(this.left, this.right)
    : super(
        padTop: 8,
        padBottom: 8,
        padSide: 6,
        fillHeight: true,
        surahFrames: false,
      );

  factory _ReaderPageLayout.forPage(QvpPage page) {
    final crop = page.cropBounds('page', pad: 1);
    if (crop == null) return const _ReaderPageLayout(0, 0);
    final slack = page.nLines < 15
        ? (crop.x1 - crop.x0) * (1359 / 1196 - 1) / 2
        : 0.0;
    return _ReaderPageLayout(
      math.max(0.0, crop.x0 - slack),
      math.max(0.0, page.width - crop.x1 - slack),
    );
  }

  final double left;
  final double right;

  @override
  QvpLayoutSpec toSpec(double viewportW, double viewportH) => super
      .toSpec(viewportW, viewportH)
      .copyWith(
        cropLeft: left,
        cropRight: right,
        bannerZoom: 1,
        maxAspectSlack: 0,
      );
}
