import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:qvp_flutter/qvp_flutter.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show WordEvaluationVerdict;
import '../core/app_state.dart';
import '../core/highlighting_controller.dart';
import '../core/platform_utils.dart';
import '../core/reader_startup.dart'
    if (dart.library.js_interop) '../core/reader_startup_web.dart';
import '../ui/theme/app_theme.dart';
import 'mushaf_overlays.dart';
import 'mushaf_page_loading.dart';
import 'mushaf_provider.dart';
import 'tracking_band_motion.dart';
import 'continuous_page_strip.dart';

export 'mushaf_provider.dart';

/// Single-view Mushaf architecture matching Native Android (MainActivity.kt).
///
/// Instead of mounting multi-page PageViews and competing gesture recognizers,
/// this view hosts a single [QvpPageView] with native swipe fling detection
/// and instant zero-latency page transitions.
class MushafView extends StatefulWidget {
  final HighlightingController controller;
  final bool isRecording;
  final ValueListenable<bool>? isRecordingListenable;
  final bool embedded;
  final ValueChanged<({int surah, int ayah, int word})>? onMistakeTap;

  const MushafView({
    super.key,
    required this.controller,
    required this.isRecording,
    this.isRecordingListenable,
    this.embedded = false,
    this.onMistakeTap,
  });

  @override
  State<MushafView> createState() => _MushafViewState();
}

class _MushafViewState extends State<MushafView> {
  bool get _isRecording =>
      widget.isRecordingListenable?.value ?? widget.isRecording;
  int _currentPage = 1;
  QvpPage? _currentPageObject;
  final FocusNode _focusNode = FocusNode();
  int? _lastProgressRev;
  int? _lastHandledAyah;
  int? _lastHandledSurah;

  // Interactive PageController driving train-style horizontal page transitions
  late PageController _pageController;
  final _continuousStrip = GlobalKey<ContinuousPageStripState>();
  int? _restoreWord;
  bool _followScheduled = false;
  double? _continuousWidth;
  AppState get _app => AppState.instance;
  bool get _continuous => _app.continuousReading.value;
  bool _isProgrammaticScroll = false;
  int _programmaticNavEpoch = 0;

  void _onScrollEnd() {
    MushafProvider.instance.isPageScrolling.value = false;
    if (_isProgrammaticScroll) return;
    _settleOnPage(_currentPage);
  }

  // Fine-grained layer repaint triggers
  final ValueNotifier<int> _underlayRepaintTrigger = ValueNotifier<int>(0);
  final ValueNotifier<int> _overlayRepaintTrigger = ValueNotifier<int>(0);
  late final Listenable _underlayRepaintListenable;
  late final Listenable _overlayRepaintListenable;

  ({bool onPage, int surah, int? ayah, int? lead, int rev, bool recording})?
  _lastUnderlayState;

  List<int> _lastHiddenWords = const [];
  bool _hasMasks = false;

  // Keyboard navigation: Left = Next page (+1 in RTL), Right = Prev page (-1 in RTL)
  KeyEventResult _controlRLByKeyboard(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _nextPage();
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _prevPage();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  int _lastWheelMs = 0;

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastWheelMs < 240) return;

      final double delta =
          event.scrollDelta.dy.abs() > event.scrollDelta.dx.abs()
          ? event.scrollDelta.dy
          : -event.scrollDelta.dx;

      if (delta.abs() > 12.0) {
        _lastWheelMs = now;
        if (delta > 0) {
          _nextPage();
        } else {
          _prevPage();
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _currentPage = _findInitialPage();
    final coord = widget.controller.recitationCoordinate;
    _lastHandledSurah = coord.$1;
    _lastHandledAyah = coord.$2;
    _pageController = PageController(initialPage: _currentPage - 1);
    _restoreReadingWord();

    final app = AppState.instance;
    _underlayRepaintListenable = Listenable.merge([
      _underlayRepaintTrigger,
      app.modeNotifier,
      app.blurModeNotifier,
    ]);
    _overlayRepaintListenable = Listenable.merge([
      _underlayRepaintTrigger,
      _overlayRepaintTrigger,
    ]);

    widget.controller.addListener(_onControllerProgress);
    widget.isRecordingListenable?.addListener(_onRecordingChanged);
    app.currentMushafPage.addListener(_onExternalPageChanged);
    app.blurModeNotifier.addListener(_onVisualSettingsChanged);
    app.modeNotifier.addListener(_onVisualSettingsChanged);
    app.continuousReading.addListener(_onReadingModeChanged);
    app.readingTextSize.addListener(_onReadingSizeChanged);
    AppModalRouteObserver.instance.activeModalsNotifier.addListener(
      _onModalStateChanged,
    );

    _loadCurrentPage(_currentPage, notify: false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppState.instance.currentMushafPage.value = _currentPage;
      }
    });
  }

  @override
  void didUpdateWidget(MushafView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerProgress);
      widget.controller.addListener(_onControllerProgress);
      _onControllerProgress();
    }
    if (oldWidget.isRecordingListenable != widget.isRecordingListenable) {
      oldWidget.isRecordingListenable?.removeListener(_onRecordingChanged);
      widget.isRecordingListenable?.addListener(_onRecordingChanged);
      _onRecordingChanged();
    } else if (oldWidget.isRecording != widget.isRecording) {
      _onRecordingChanged();
    }
  }

  void _onRecordingChanged() {
    _syncVisuals();
    _notifyUnderlayIfRelevant();
  }

  void _restoreReadingWord() {
    final saved = _app.continuousPosition;
    _restoreWord = saved?.$1 == _currentPage ? saved?.$2 : null;
  }

  void _onReadingModeChanged() {
    ++_programmaticNavEpoch;
    _isProgrammaticScroll = false;
    MushafProvider.instance.isPageScrolling.value = false;
    _clearPageVisuals(_currentPageObject);
    _restoreReadingWord();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_continuous && _pageController.hasClients) {
        _pageController.jumpToPage(_currentPage - 1);
        _syncVisuals();
      }
      _scheduleContinuousFollow();
    });
  }

  void _onReadingSizeChanged() {
    if (!_continuous) return;
    _continuousStrip.currentState?.reportPosition();
    _restoreReadingWord();
    setState(() {});
  }

  void _onContinuousPosition(int page, double pageY) {
    final pageChanged = _currentPage != page;
    _onPageChangedFromScroll(page - 1);
    if (pageChanged) {
      _settleOnPage(page);
      setState(() {});
    }
    final qvp = MushafProvider.instance.getCachedPage(page);
    if (qvp == null || qvp.isDisposed || qvp.currentLayout?.reflowed != true)
      return;
    final slots = qvp.currentLayout!.slots;
    int? lastWord;
    for (var row = 0; row < slots.length; row++) {
      final words = qvp.layoutRowWords(row);
      if (words.isEmpty) continue;
      lastWord = words.first;
      if (slots[row].$2 >= pageY) break;
    }
    if (lastWord != null)
      unawaited(_app.saveContinuousPosition(page, lastWord));
  }

  void _scheduleContinuousFollow() {
    if (!_continuous || _followScheduled) return;
    _followScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _followScheduled = false;
      if (!mounted ||
          !_continuous ||
          MushafProvider.instance.isPageScrolling.value ||
          AppModalRouteObserver.instance.isModalOpen)
        return;
      final provider = MushafProvider.instance;
      final restore = _restoreWord;
      final coord = widget.controller.activeAyahCoordinate;
      final lead = coord == null
          ? null
          : widget.controller.activeLeadWord(
              coord.$1,
              coord.$2,
              isRecording: _isRecording,
            );
      if (restore == null && lead == null) return;
      for (final pageNumber in [
        _currentPage,
        if (restore == null) ...[_currentPage + 1, _currentPage - 1],
      ]) {
        final page = provider.getCachedPage(pageNumber);
        final layout = page?.currentLayout;
        if (page == null || layout == null || !layout.reflowed) continue;
        final target =
            restore ??
            page.words
                .where(
                  (word) =>
                      word.surah == coord!.$1 &&
                      word.ayah == coord.$2 &&
                      word.word == lead! + 1,
                )
                .firstOrNull
                ?.index;
        if (target == null || target >= page.words.length) continue;
        final row = page.layoutWordRow(target);
        if (row == null || row >= layout.slots.length) continue;
        final (top, bottom) = layout.slots[row];
        if (_continuousStrip.currentState?.reveal(
              pageNumber,
              restore == null ? (top + bottom) / 2 : top,
              align: restore != null,
            ) ==
            true) {
          _restoreWord = null;
          return;
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onModalStateChanged() {
    if (!mounted) return;
    if (!AppModalRouteObserver.instance.isModalOpen) {
      final ctrl = widget.controller;
      final (int activeSurah, int? activeAyah) = ctrl.recitationCoordinate;
      if (activeSurah != _lastHandledSurah || activeAyah != _lastHandledAyah) {
        _lastHandledSurah = activeSurah;
        _lastHandledAyah = activeAyah;
        _syncPageFollow(activeSurah, activeAyah);
        _needsSyncAfterModal = true;
      }
      if (_needsSyncAfterModal) {
        _needsSyncAfterModal = false;
        _lastProgressRev = ctrl.revision.value;
        _syncVisuals();
        _notifyUnderlayIfRelevant();
      }
      _scheduleContinuousFollow();
    }
  }

  int _findInitialPage() => MushafProvider.instance.resolveInitialPage();

  @override
  void dispose() {
    _clearPageVisuals(_currentPageObject);
    _pageController.dispose();
    _underlayRepaintTrigger.dispose();
    _overlayRepaintTrigger.dispose();
    AppModalRouteObserver.instance.activeModalsNotifier.removeListener(
      _onModalStateChanged,
    );
    widget.isRecordingListenable?.removeListener(_onRecordingChanged);
    widget.controller.removeListener(_onControllerProgress);
    final app = AppState.instance;
    app.currentMushafPage.removeListener(_onExternalPageChanged);
    app.blurModeNotifier.removeListener(_onVisualSettingsChanged);
    app.modeNotifier.removeListener(_onVisualSettingsChanged);
    app.continuousReading.removeListener(_onReadingModeChanged);
    app.readingTextSize.removeListener(_onReadingSizeChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onControllerProgress() {
    final provider = MushafProvider.instance;
    if (!mounted || !provider.isReady) return;
    if (AppModalRouteObserver.instance.isModalOpen) {
      _needsSyncAfterModal = true;
      return;
    }

    final ctrl = widget.controller;
    final (int activeSurah, int? activeAyah) = ctrl.recitationCoordinate;
    if (activeSurah != _lastHandledSurah || activeAyah != _lastHandledAyah) {
      _lastHandledSurah = activeSurah;
      _lastHandledAyah = activeAyah;
      _syncPageFollow(activeSurah, activeAyah);
    }

    final int rev = ctrl.revision.value;
    if (rev == _lastProgressRev) return;
    _lastProgressRev = rev;

    _syncVisuals();
    _notifyUnderlayIfRelevant(surah: activeSurah, ayah: activeAyah, rev: rev);
    _scheduleContinuousFollow();
  }

  void _onExternalPageChanged() {
    if (!mounted) return;
    final targetPage = AppState.instance.currentMushafPage.value;
    if (targetPage > 0 &&
        targetPage != _currentPage &&
        QuranMetadata.isValidPage(targetPage)) {
      _goToPage(targetPage);
    }
  }

  /// Follows the controller's current coordinate to its page.
  void _syncPageFollow(int surah, int? ayah) {
    final provider = MushafProvider.instance;
    if (surah == 0 || ayah == null || !provider.isReady) return;
    if (provider.isAyahOnPage(
      pageNumber: _currentPage,
      surah: surah,
      ayah: ayah,
    )) {
      return;
    }
    final targetPage = provider.getPageForAyah(surah, ayah);
    if (targetPage == null || targetPage == _currentPage) return;
    if (_continuous && (_currentPage - targetPage).abs() == 1) {
      _scheduleContinuousFollow();
      return;
    }
    _goToPage(targetPage);
  }

  void _notifyUnderlayIfRelevant({int? surah, int? ayah, int? lead, int? rev}) {
    final ctrl = widget.controller;
    final int s;
    final int? a;
    if (surah != null) {
      s = surah;
      a = ayah;
    } else {
      (s, a) = ctrl.recitationCoordinate;
    }
    final provider = MushafProvider.instance;
    final bool coordOnPage =
        s != 0 &&
        a != null &&
        provider.isReady &&
        provider.isAyahOnPage(pageNumber: _currentPage, surah: s, ayah: a);
    final int resolvedRev = rev ?? ctrl.revision.value;
    final int? resolvedLead = coordOnPage
        ? (lead ?? ctrl.activeLeadWord(s, a, isRecording: _isRecording))
        : null;
    final nextState = (
      onPage: coordOnPage,
      surah: coordOnPage ? s : 0,
      ayah: coordOnPage ? a : null,
      lead: resolvedLead,
      rev: resolvedRev,
      recording: _isRecording,
    );
    final bool revChanged = resolvedRev != _lastUnderlayState?.rev;
    final bool wasOnPage = _lastUnderlayState?.onPage ?? false;
    if (_lastUnderlayState != nextState &&
        (coordOnPage || wasOnPage || revChanged)) {
      _lastUnderlayState = nextState;
      _underlayRepaintTrigger.value++;
    } else if (!coordOnPage && !wasOnPage && !revChanged) {
      _lastUnderlayState = nextState;
    }
  }

  void _stepPage(int dir) {
    final target = QuranMetadata.clampPage(_currentPage + dir);
    if (target == _currentPage) return;
    _goToPage(target);
  }

  void _nextPage() => _stepPage(1);

  void _prevPage() => _stepPage(-1);

  void _goToPage(int page, {bool animated = true}) {
    final clamped = QuranMetadata.clampPage(page);
    if (clamped == _currentPage && _currentPageObject != null) return;

    final int navEpoch = ++_programmaticNavEpoch;
    _currentPage = clamped;
    if (AppState.instance.currentMushafPage.value != clamped) {
      AppState.instance.currentMushafPage.value = clamped;
    }
    if (_continuous) {
      _restoreWord = null;
      _continuousStrip.currentState?.goToPage(clamped);
      _settleOnPage(clamped);
      setState(() {});
      _scheduleContinuousFollow();
      return;
    }
    MushafProvider.instance.preloadAdjacentPages(
      clamped,
      MushafProvider.instance.lastViewportSize,
    );

    if (_pageController.hasClients) {
      final targetIndex = clamped - 1;
      final currentIndex =
          _pageController.page?.round() ?? _pageController.initialPage;
      if (currentIndex != targetIndex) {
        _isProgrammaticScroll = true;
        final distance = (currentIndex - targetIndex).abs();
        if (animated && distance <= 2) {
          _pageController
              .animateToPage(
                targetIndex,
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
              )
              .whenComplete(() {
                if (!mounted || navEpoch != _programmaticNavEpoch) return;
                _isProgrammaticScroll = false;
                _settleOnPage(clamped);
              });
          return;
        } else {
          _pageController.jumpToPage(targetIndex);
          _isProgrammaticScroll = false;
          _settleOnPage(clamped);
          return;
        }
      }
    }
    _isProgrammaticScroll = false;
    _settleOnPage(clamped);
  }

  void _onPageChangedFromScroll(int index) {
    if (_isProgrammaticScroll) return;
    final targetPage = index + 1;
    if (targetPage == _currentPage) return;
    _currentPage = targetPage;
    if (AppState.instance.currentMushafPage.value != targetPage) {
      AppState.instance.currentMushafPage.value = targetPage;
    }
    MushafProvider.instance.preloadAdjacentPages(
      targetPage,
      MushafProvider.instance.lastViewportSize,
    );
  }

  void _settleOnPage(int pageNumber) {
    if (!mounted) return;
    AppState.instance.saveMushafPage(pageNumber);
    _loadCurrentPage(pageNumber);
  }

  Future<void> _loadCurrentPage(
    int pageNumber, {
    QvpPage? oldPage,
    bool notify = true,
  }) async {
    final bool alreadyLoaded =
        MushafProvider.instance.getCachedPage(pageNumber) != null;
    var page = MushafProvider.instance.getCachedPage(pageNumber);
    if (page == null || page.isDisposed) {
      page = await MushafProvider.instance.getPage(pageNumber);
      if (!mounted || pageNumber != _currentPage) return;
    }
    _clearPageVisuals(oldPage ?? _currentPageObject);
    _currentPageObject = page;
    _lastUnderlayState = null;
    _syncVisuals();
    _notifyUnderlayIfRelevant();

    if (page != null && !page.isDisposed && !alreadyLoaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _currentPage == pageNumber) {
          MushafProvider.instance.preloadAdjacentPages(pageNumber);
        }
      });
    }

    if (notify && mounted && !alreadyLoaded) {
      setState(() {});
    }
  }

  void _clearPageVisuals(QvpPage? page) {
    _lastVisualState = null;
    if (page == null || page.isDisposed) return;
    if (_hasMasks) {
      page.unmask();
      _hasMasks = false;
    }
    _lastHiddenWords = const [];
  }

  // Visual synchronization & recitation highlights
  bool _needsSyncAfterModal = false;
  (QvpPage, (int, int, int)?)? _lastVisualState;

  void _onVisualSettingsChanged() {
    _syncVisuals();
    _underlayRepaintTrigger.value++;
    _overlayRepaintTrigger.value++;
    if (mounted) {
      setState(() {});
      if (!_continuous) {
        MushafProvider.instance.preloadAdjacentPages(_currentPage);
      }
    }
  }

  void _syncVisuals() {
    if (_continuous) return;
    final page = _currentPageObject;
    if (page == null || page.isDisposed || !mounted) return;

    final app = AppState.instance;
    final ctrl = widget.controller;
    final hiddenFrom = app.isBlurMode ? ctrl.nextUnrecitedWord : null;
    final state = (page, hiddenFrom);
    if (state == _lastVisualState) return;
    _lastVisualState = state;

    if (hiddenFrom == null && !_hasMasks) return;

    final hiddenWords = _hiddenWordsOnPage(page, hiddenFrom);

    // Hifz Concealing masks (Native vector invisible ink)
    if (hiddenWords.isNotEmpty) {
      if (!listEquals(_lastHiddenWords, hiddenWords) || !_hasMasks) {
        page.mask(T.words(hiddenWords), 'hide');
        _hasMasks = true;
        _lastHiddenWords = List<int>.from(hiddenWords);
      }
    } else if (_hasMasks || _lastHiddenWords.isNotEmpty) {
      page.unmask();
      _hasMasks = false;
      _lastHiddenWords = const [];
    }
  }

  void _onWordTap(BuildContext context, QvpPage page, int wordIndex) {
    if (wordIndex < 0 || wordIndex >= page.words.length) return;
    final word = page.words[wordIndex];
    final mistake = (surah: word.surah, ayah: word.ayah, word: word.word - 1);
    final controller = widget.controller;
    final verdict = controller.wordVerdict(
      mistake.surah,
      mistake.ayah,
      mistake.word,
    );
    final openMistake = widget.onMistakeTap;
    if (openMistake != null &&
        (verdict == WordEvaluationVerdict.skipped ||
            verdict == WordEvaluationVerdict.tajweedWarning) &&
        controller.mistakeDetails(mistake.surah, mistake.ayah, mistake.word) !=
            null) {
      openMistake(mistake);
      return;
    }
    if (_isRecording) return;
    if (widget.controller.activeAyahCoordinate == (word.surah, word.ayah))
      return;
    widget.controller.selectCoordinate(word.surah, word.ayah);
    _notifyUnderlayIfRelevant();
  }

  void _onDecorationTap(QvpDecorationInfo dec) {
    if (_isRecording) return;
    if (dec.surah > 0 && dec.ayah > 0) {
      widget.controller.selectCoordinate(dec.surah, dec.ayah);
      _notifyUnderlayIfRelevant(surah: dec.surah, ayah: dec.ayah);
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final safeTop = math.max(padding.top, viewPadding.top);
    final safeBottom = math.max(padding.bottom, viewPadding.bottom);

    final double topPadding = widget.embedded
        ? safeTop
        : (safeTop > 0 ? safeTop + 4.0 : 8.0);
    final double bottomPadding =
        safeBottom + (widget.embedded ? 0 : ReaderChrome.mushafBottomInset);

    if (_continuous) {
      return Padding(
        padding: EdgeInsets.only(top: topPadding, bottom: bottomPadding),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                if (_continuousWidth != null &&
                    width != _continuousWidth &&
                    !_isRecording) {
                  _restoreReadingWord();
                }
                _continuousWidth = width;
                return ContinuousPageStrip(
                  key: _continuousStrip,
                  initialPage: _currentPage,
                  pageCount: QuranMetadata.maxPage,
                  buildPage: (page) => _buildPageItem(context, page),
                  onPosition: _onContinuousPosition,
                  onScrolling: (scrolling) {
                    MushafProvider.instance.isPageScrolling.value = scrolling;
                    if (!scrolling) _scheduleContinuousFollow();
                  },
                );
              },
            ),
          ),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _controlRLByKeyboard,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double usableHeight = math.max(
              0.0,
              constraints.maxHeight - topPadding - bottomPadding,
            );
            final bool isWideScreen =
                constraints.maxWidth > ReaderChrome.mushafWideBreakpoint;
            final double pageContainerWidth = isWideScreen
                ? math.min(
                    constraints.maxWidth,
                    usableHeight * ReaderChrome.mushafPageWidthFactor,
                  )
                : constraints.maxWidth;

            final viewportSize = Size(pageContainerWidth, usableHeight);
            if (MushafProvider.instance.lastViewportSize != viewportSize) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  MushafProvider.instance.lastViewportSize = viewportSize;
                }
              });
            }

            return Listener(
              onPointerSignal: _onPointerSignal,
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      top: topPadding,
                      bottom: bottomPadding,
                    ),
                    child: Center(
                      child: SizedBox(
                        width: pageContainerWidth,
                        height: usableHeight,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (notification) {
                            if (notification is ScrollStartNotification) {
                              if (notification.dragDetails != null) {
                                _isProgrammaticScroll = false;
                                _programmaticNavEpoch++;
                              }
                              MushafProvider.instance.isPageScrolling.value =
                                  true;
                            } else if (notification is ScrollEndNotification) {
                              _onScrollEnd();
                            } else if (notification is UserScrollNotification) {
                              if (notification.direction ==
                                  ScrollDirection.idle) {
                                _onScrollEnd();
                              } else {
                                MushafProvider.instance.isPageScrolling.value =
                                    true;
                              }
                            }
                            return false;
                          },
                          child: PageView.builder(
                            controller: _pageController,
                            scrollBehavior: ScrollConfiguration.of(context)
                                .copyWith(
                                  dragDevices: {
                                    ...ScrollConfiguration.of(
                                      context,
                                    ).dragDevices,
                                    PointerDeviceKind.mouse,
                                  },
                                ),
                            itemCount: QuranMetadata.maxPage,
                            padEnds: false,
                            physics: const ClampingScrollPhysics(),
                            onPageChanged: _onPageChangedFromScroll,
                            itemBuilder: (context, index) =>
                                _buildPageItem(context, index + 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Builds a single page item inside the horizontal train strip.
  Widget _buildPageItem(BuildContext context, int pageNum) {
    return _MushafPageItem(
      key: ValueKey<int>(pageNum),
      pageNum: pageNum,
      readingSize: _continuous ? _app.readingTextSize.value : null,
      onReflowReady: _scheduleContinuousFollow,
      isCurrent: pageNum == _currentPage,
      controller: widget.controller,
      isRecording: widget.isRecording,
      isRecordingListenable: widget.isRecordingListenable,
      underlayRepaintListenable: _underlayRepaintListenable,
      overlayRepaintListenable: _overlayRepaintListenable,
      onWordTap: (ctx, page, wordIdx) => _onWordTap(ctx, page, wordIdx),
      onDecorationTap: (dec) => _onDecorationTap(dec),
      onRetried: () {
        if (pageNum == _currentPage) _loadCurrentPage(pageNum);
      },
    );
  }
}

/// Autonomous single-page host within the horizontal PageView.
///
/// Resolves and loads its own [QvpPage] independently from the parent view.
/// When the page decodes off-thread, this widget triggers its own local [setState],
/// eliminating race conditions, dropped rebuilds, and stuck blank white pages.
class _MushafPageItem extends StatefulWidget {
  final int pageNum;
  final int? readingSize;
  final VoidCallback onReflowReady;
  final bool isCurrent;
  final HighlightingController controller;
  final bool isRecording;
  final ValueListenable<bool>? isRecordingListenable;
  final Listenable underlayRepaintListenable;
  final Listenable overlayRepaintListenable;
  final void Function(BuildContext context, QvpPage page, int wordIndex)
  onWordTap;
  final void Function(QvpDecorationInfo dec) onDecorationTap;
  final VoidCallback onRetried;

  const _MushafPageItem({
    super.key,
    required this.pageNum,
    this.readingSize,
    required this.onReflowReady,
    required this.isCurrent,
    required this.controller,
    required this.isRecording,
    this.isRecordingListenable,
    required this.underlayRepaintListenable,
    required this.overlayRepaintListenable,
    required this.onWordTap,
    required this.onDecorationTap,
    required this.onRetried,
  });

  @override
  State<_MushafPageItem> createState() => _MushafPageItemState();
}

class _MushafPageItemState extends State<_MushafPageItem>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  QvpPage? _page;
  bool _showedPlaceholder = false;
  int _loadGen = 0;
  bool _loadFailed = false;
  late final QvpViewController _pageViewCtrl = QvpViewController();
  late Listenable _underlayListenable;
  late Listenable _overlayListenable;
  late final _bandMotion = TrackingBandMotion(this);
  final _readerViewKey = GlobalKey<QvpPageViewState>();
  (QvpPage, double, int)? _reflowRequest;
  (QvpPage, double, int)? _readyReflow;
  double _reflowHeight = 0;
  (QvpPage, (int, int, int)?)? _readingMask;

  @override
  bool get wantKeepAlive {
    if (widget.readingSize != null) return false;
    final cur = AppState.instance.currentMushafPage.value;
    return (widget.pageNum - cur).abs() <= 2;
  }

  @override
  void initState() {
    super.initState();
    _rebuildMergedListenables();
    AppState.instance.currentMushafPage.addListener(_onPageWindowChanged);
    widget.underlayRepaintListenable.addListener(_syncReadingMask);
    _resolvePage();
  }

  void _rebuildMergedListenables() {
    _underlayListenable = Listenable.merge([
      widget.underlayRepaintListenable,
      _pageViewCtrl,
      widget.controller.cursorDiscontinuity,
      _bandMotion,
    ]);
    _overlayListenable = Listenable.merge([
      widget.overlayRepaintListenable,
      _pageViewCtrl,
    ]);
  }

  void _onPageWindowChanged() {
    if (mounted) {
      updateKeepAlive();
    }
  }

  @override
  void dispose() {
    widget.underlayRepaintListenable.removeListener(_syncReadingMask);
    _clearReadingMask();
    AppState.instance.currentMushafPage.removeListener(_onPageWindowChanged);
    _pageViewCtrl.dispose();
    _bandMotion.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_MushafPageItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.underlayRepaintListenable !=
            widget.underlayRepaintListenable ||
        oldWidget.overlayRepaintListenable != widget.overlayRepaintListenable ||
        oldWidget.controller != widget.controller) {
      _rebuildMergedListenables();
    }
    if (oldWidget.underlayRepaintListenable !=
        widget.underlayRepaintListenable) {
      oldWidget.underlayRepaintListenable.removeListener(_syncReadingMask);
      widget.underlayRepaintListenable.addListener(_syncReadingMask);
    }
    if (oldWidget.pageNum != widget.pageNum) {
      _showedPlaceholder = false;
      _resolvePage();
    } else if (_page != null && _page!.isDisposed) {
      _resolvePage();
    }
    if (oldWidget.isCurrent != widget.isCurrent) {
      updateKeepAlive();
    }
  }

  void _resolvePage({bool retry = false}) {
    _clearReadingMask();
    _loadFailed = false;
    final int requested = widget.pageNum;
    final cached = MushafProvider.instance.getCachedPage(requested);
    if (cached != null && !cached.isDisposed) {
      _loadGen++;
      _page = cached;
      if (retry) widget.onRetried();
      return;
    }
    _page = null;
    final int gen = ++_loadGen;
    unawaited(
      MushafProvider.instance.getPage(requested).then<void>((p) {
        if (!mounted || gen != _loadGen) return;
        if (p != null && !p.isDisposed) {
          setState(() => _page = p);
          if (retry) widget.onRetried();
          return;
        }
        setState(() => _loadFailed = true);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final size = widget.readingSize;
    if (size != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final page = _page;
          if (page == null || page.isDisposed) {
            return SizedBox(height: width * 1.4, child: _buildPage(context));
          }
          final layout = _ContinuousViewLayout(width * 1.5);
          _prepareReflow(page, layout, width, size);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: _reflowHeight,
                child: _buildPage(context, readingLayout: layout),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppState.instance.colors.surfaceHigh,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      AppState.instance.isArabic
                          ? 'صفحة ${widget.pageNum}'
                          : 'Page ${widget.pageNum}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    }
    return _buildPage(context);
  }

  void _prepareReflow(
    QvpPage page,
    _ContinuousViewLayout layout,
    double width,
    int step,
  ) {
    final request = (page, width, step);
    if (request == _reflowRequest) return;
    _reflowRequest = request;
    final spec = page.zoomSpec(layout.toSpec(width, 0), QvpZoom(step: step));
    _reflowHeight = page.layout(spec).contentH.ceilToDouble();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || page.isDisposed || request != _reflowRequest) return;
      _readerViewKey.currentState?.zoomToStep(step);
      // The strip owns vertical positioning. Do not retain the QVP zoom
      // control's pan, which anchors a word inside a fixed viewport.
      _pageViewCtrl.set(scale: 1, offsetX: 0, offsetY: 0);
      final height = page.currentLayout?.contentH.ceilToDouble();
      _syncReadingMask();
      setState(() {
        _readyReflow = request;
        if (height != null && height > 0) _reflowHeight = height;
      });
      widget.onReflowReady();
    });
  }

  void _clearReadingMask() {
    final mask = _readingMask;
    if (mask != null && mask.$2 != null && !mask.$1.isDisposed)
      mask.$1.unmask();
    _readingMask = null;
  }

  void _syncReadingMask() {
    final page = _page;
    if (widget.readingSize == null || page == null || page.isDisposed) return;
    final hiddenFrom = AppState.instance.isBlurMode
        ? widget.controller.nextUnrecitedWord
        : null;
    if (_readingMask == (page, hiddenFrom)) return;
    _clearReadingMask();
    _readingMask = (page, hiddenFrom);
    if (hiddenFrom == null) return;
    final hidden = _hiddenWordsOnPage(page, hiddenFrom);
    if (hidden.isNotEmpty) page.mask(T.words(hidden), 'hide');
  }

  Widget _buildPage(BuildContext context, {QvpViewLayout? readingLayout}) {
    var page = _page;
    if (page == null || page.isDisposed) {
      final cached = MushafProvider.instance.getCachedPage(widget.pageNum);
      if (cached != null && !cached.isDisposed) page = _page = cached;
    }

    final c = AppState.instance.colors;
    final startupPage = widget.isCurrent && isReaderStartupPending;
    if (page == null || page.isDisposed) {
      if (startupPage && _loadFailed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.isCurrent && _loadFailed) {
            reportReaderStartup(painted: false);
          }
        });
      }
      _showedPlaceholder = true;
      return MushafPageLoading(
        onRetry: _loadFailed
            ? () => setState(() => _resolvePage(retry: true))
            : null,
      );
    }

    final overlay = _MushafOverlayPainter(
      page: page,
      viewCtrl: _pageViewCtrl,
      controller: widget.controller,
      repaint: _overlayListenable,
    );
    final content = Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        // Quiet paper surface: a white reading card with a soft shadow.
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(color: c.surface)),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _MushafSurahFramesPainter(
                  page,
                  _pageViewCtrl,
                  continuous: readingLayout != null,
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _MushafUnderlayPainter(
                  page: page,
                  viewCtrl: _pageViewCtrl,
                  controller: widget.controller,
                  isRecording: widget.isRecording,
                  isRecordingListenable: widget.isRecordingListenable,
                  motion: _bandMotion,
                  animate:
                      widget.isCurrent &&
                      !MediaQuery.disableAnimationsOf(context),
                  repaint: _underlayListenable,
                ),
              ),
            ),
          ),
        ),
        QvpPageView(
          key: readingLayout == null ? null : _readerViewKey,
          page: page,
          controller: _pageViewCtrl,
          panZoomEnabled: false,
          selectionEnabled: false,
          layout: readingLayout ?? MushafProvider.layoutFor(page),
          hitMaxDistance: 28.0,
          paper: null,
          paperShadow: false,
          defaultInk: c.text,
          onSwipe: null, // Critical: let outer PageView drive horizontal motion
          onWordTap: (word, _) => widget.onWordTap(context, page!, word.index),
          onDecorationTap: (dec, _) => widget.onDecorationTap(dec),
        ),
        Positioned.fill(
          child: GestureDetector(
            excludeFromSemantics: true,
            onTapUp: (tap) {
              final index = overlay.mistakeMarkerAt(tap.localPosition);
              if (index != null) widget.onWordTap(context, page!, index);
            },
            child: RepaintBoundary(child: CustomPaint(painter: overlay)),
          ),
        ),
      ],
    );
    if (readingLayout != null && _readyReflow != _reflowRequest) {
      return Opacity(opacity: 0, child: content);
    }
    if (startupPage) {
      final paintedPage = page;
      // The HTML splash already covers this first frame; paint the page at
      // full opacity before handing off instead of starting another reveal.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.isCurrent &&
            identical(_page, paintedPage) &&
            !paintedPage.isDisposed) {
          reportReaderStartup(painted: true);
        }
      });
      _showedPlaceholder = false;
      return content;
    }
    return _showedPlaceholder
        ? MushafPageReveal(key: ObjectKey(page), child: content)
        : content;
  }
}

List<int> _hiddenWordsOnPage(QvpPage page, (int, int, int)? boundary) {
  if (boundary == null) return const [];
  return [
    for (final word in page.words)
      if (HighlightingController.compareWords((
            word.surah,
            word.ayah,
            word.word - 1,
          ), boundary) >=
          0)
        word.index,
  ];
}

class _ContinuousViewLayout extends QvpViewLayout {
  const _ContinuousViewLayout(this.referenceHeight)
    : super(
        padTop: 12,
        padBottom: 8,
        padSide: 16,
        lineSpacing: 1.2,
        surahFrames: false,
      );

  final double referenceHeight;

  @override
  QvpLayoutSpec toSpec(double viewportW, double viewportH) => super
      .toSpec(viewportW, referenceHeight)
      .copyWith(reflow: const QvpReflowSpec(fill: 'justified'));
}

({double scale, double offsetX, double offsetY}) _resolveMushafTransform(
  QvpPage page,
  QvpViewController viewCtrl,
) {
  final bool hasCustomOffset = viewCtrl.offsetX != 0 || viewCtrl.offsetY != 0;
  final double scale = viewCtrl.scale != 1.0 || hasCustomOffset
      ? viewCtrl.scale
      : (page.currentLayout?.fitScale ?? 1.0);
  final double offsetX = hasCustomOffset
      ? viewCtrl.offsetX
      : (page.currentLayout?.fitX.roundToDouble() ?? 0.0);
  final double offsetY = hasCustomOffset
      ? viewCtrl.offsetY
      : (page.currentLayout?.fitY.roundToDouble() ?? 0.0);
  return (scale: scale, offsetX: offsetX, offsetY: offsetY);
}

class _MushafUnderlayPainter extends CustomPainter {
  final QvpPage page;
  final QvpViewController viewCtrl;
  final HighlightingController controller;
  final bool isRecording;
  final ValueListenable<bool>? isRecordingListenable;
  final TrackingBandMotion motion;
  final bool animate;

  _MushafUnderlayPainter({
    required this.page,
    required this.viewCtrl,
    required this.controller,
    required this.isRecording,
    this.isRecordingListenable,
    required this.motion,
    required this.animate,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (page.isDisposed) {
      motion.setTarget(null, epoch: page, animate: false);
      return;
    }
    final transform = _resolveMushafTransform(page, viewCtrl);

    canvas.save();
    canvas.translate(transform.offsetX, transform.offsetY);
    canvas.scale(transform.scale);
    try {
      final app = AppState.instance;
      MushafOverlays.paintAyahHighlights(
        canvas,
        page,
        page.currentLayout,
        controller: controller,
        app: app,
        isRecording: isRecordingListenable?.value ?? isRecording,
        motion: motion,
        animate: animate,
      );
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MushafUnderlayPainter oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.controller != controller ||
      oldDelegate.animate != animate ||
      oldDelegate.isRecording != isRecording ||
      oldDelegate.isRecordingListenable != isRecordingListenable;
}

class _MushafSurahFramesPainter extends CustomPainter {
  _MushafSurahFramesPainter(
    this.page,
    this.viewCtrl, {
    required this.continuous,
  }) : super(repaint: viewCtrl);

  final QvpPage page;
  final QvpViewController viewCtrl;
  final bool continuous;

  @override
  void paint(Canvas canvas, Size size) {
    if (page.isDisposed) return;
    final transform = _resolveMushafTransform(page, viewCtrl);
    canvas.save();
    canvas.translate(transform.offsetX, transform.offsetY);
    canvas.scale(transform.scale);
    try {
      if (continuous) {
        final fill = Paint()..color = AppState.instance.colors.surfaceHigh;
        for (final header in page.surahHeadersView()) {
          final title = Rect.fromLTRB(
            header.titleX0,
            header.titleY0,
            header.titleX1,
            header.titleY1,
          );
          if (!title.isEmpty) {
            final capsule = title.inflate(7);
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                capsule,
                Radius.circular(capsule.height / 2),
              ),
              fill,
            );
          }
        }
      } else {
        MushafOverlays.paintReaderSurahFrames(canvas, page);
      }
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MushafSurahFramesPainter oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.viewCtrl != viewCtrl ||
      oldDelegate.continuous != continuous;
}

class _MushafOverlayPainter extends CustomPainter {
  final QvpPage page;
  final QvpViewController viewCtrl;
  final HighlightingController controller;

  _MushafOverlayPainter({
    required this.page,
    required this.viewCtrl,
    required this.controller,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  bool hitTest(Offset position) => mistakeMarkerAt(position) != null;

  // Only the app-drawn marker strip participates in this overlay's hit test.
  // All other taps still go through QVP's normal word and decoration routing.
  int? mistakeMarkerAt(Offset local) {
    if (page.isDisposed) return null;
    final layout = page.currentLayout;
    if (layout == null || layout.scale <= 0) return null;
    final transform = _resolveMushafTransform(page, viewCtrl);
    final point = Offset(
      (local.dx - transform.offsetX) / transform.scale,
      (local.dy - transform.offsetY) / transform.scale,
    );
    final radius = MushafOverlays.mistakeMarkerRadius * layout.scale;
    int? nearest;
    var distance = radius + 2;
    for (final word in page.words) {
      if (word.word < 1 || word.nPaths <= 0) continue;
      final verdict = controller.wordVerdict(
        word.surah,
        word.ayah,
        word.word - 1,
      );
      if (verdict != WordEvaluationVerdict.skipped &&
          verdict != WordEvaluationVerdict.tajweedWarning)
        continue;
      if (controller.mistakeDetails(word.surah, word.ayah, word.word - 1) ==
          null)
        continue;
      final box = page.wordBoxFast(word.index, layout: layout);
      if (point.dx < box.x0 || point.dx > box.x1) continue;
      final offset = (point.dy - (box.y1 - radius)).abs();
      if (offset >= distance) continue;
      nearest = word.index;
      distance = offset;
    }
    return nearest;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (page.isDisposed) return;
    final transform = _resolveMushafTransform(page, viewCtrl);

    canvas.save();
    canvas.translate(transform.offsetX, transform.offsetY);
    canvas.scale(transform.scale);
    try {
      final app = AppState.instance;

      MushafOverlays.paintWordColorHighlights(
        canvas,
        page,
        page.currentLayout,
        controller: controller,
        app: app,
      );
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MushafOverlayPainter oldDelegate) =>
      oldDelegate.page != page;
}
