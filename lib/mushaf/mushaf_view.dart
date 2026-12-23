import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:quran_tarteel/quran_tarteel.dart'
    show WordEvaluationVerdict;
import 'package:qvp_flutter/qvp_flutter.dart';
import '../core/app_state.dart';
import '../core/highlighting_controller.dart';
import '../core/platform_utils.dart';
import '../ui/widgets/dialogs/dialog_service.dart';
import '../ui/theme/app_theme.dart';
import 'mushaf_overlays.dart';
import 'mushaf_page_loading.dart';
import 'mushaf_provider.dart';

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
  final bool showBottomPageNumber;

  const MushafView({
    super.key,
    required this.controller,
    required this.isRecording,
    this.isRecordingListenable,
    this.showBottomPageNumber = true,
  });

  @override
  State<MushafView> createState() => _MushafViewState();
}

class _MushafViewState extends State<MushafView> {
  bool get _isRecording =>
      widget.isRecordingListenable?.value ?? widget.isRecording;
  int _currentPage = 1;
  QvpPage? _currentPageObject;
  bool _isLoading = true;
  Timer? _pageLoadRetry;
  final FocusNode _focusNode = FocusNode();
  int? _lastProgressRev;
  int? _lastHandledAyah;
  int? _lastHandledSurah;

  // Interactive PageController driving train-style horizontal page transitions
  late PageController _pageController;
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
  final ValueNotifier<List<int>> _yellowWordsNotifier =
      ValueNotifier<List<int>>(const []);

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
    final provider = MushafProvider.instance;
    _currentPage = _findInitialPage();
    final coord = widget.controller.recitationCoordinate;
    _lastHandledSurah = coord.$1;
    _lastHandledAyah = coord.$2;
    _pageController = PageController(initialPage: _currentPage - 1);
    _isLoading = !provider.isReady;

    final app = AppState.instance;
    _underlayRepaintListenable = Listenable.merge([
      _underlayRepaintTrigger,
      app.modeNotifier,
      app.blurModeNotifier,
    ]);
    _overlayRepaintListenable = Listenable.merge([
      _underlayRepaintTrigger,
      _overlayRepaintTrigger,
      app.hasClickedTajweedNotifier,
      _yellowWordsNotifier,
    ]);

    widget.controller.addListener(_onControllerProgress);
    widget.isRecordingListenable?.addListener(_onRecordingChanged);
    app.currentMushafPage.addListener(_onExternalPageChanged);
    app.blurModeNotifier.addListener(_onVisualSettingsChanged);
    app.modeNotifier.addListener(_onVisualSettingsChanged);
    AppModalRouteObserver.instance.activeModalsNotifier.addListener(
      _onModalStateChanged,
    );

    if (provider.isReady) {
      _isLoading = false;
      _loadCurrentPage(_currentPage, notify: false);
    } else {
      _initMushafData();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppState.instance.currentMushafPage.value = _currentPage;
        MushafProvider.instance.preloadAdjacentPages(
          _currentPage,
          MushafProvider.instance.lastViewportSize,
        );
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
    }
  }

  int _findInitialPage() => MushafProvider.instance.resolveInitialPage();

  Future<void> _initMushafData() async {
    await MushafProvider.instance.loadData();
    if (mounted) {
      final initialPage = _findInitialPage();
      _currentPage = initialPage;
      AppState.instance.currentMushafPage.value = _currentPage;
      await _loadCurrentPage(_currentPage);
      if (_pageController.hasClients) {
        _pageController.jumpToPage(_currentPage - 1);
      } else {
        _pageController.dispose();
        _pageController = PageController(initialPage: _currentPage - 1);
      }
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _pageLoadRetry?.cancel();
    _clearPageVisuals(_currentPageObject);
    _pageController.dispose();
    _underlayRepaintTrigger.dispose();
    _overlayRepaintTrigger.dispose();
    _yellowWordsNotifier.dispose();
    AppModalRouteObserver.instance.activeModalsNotifier.removeListener(
      _onModalStateChanged,
    );
    widget.isRecordingListenable?.removeListener(_onRecordingChanged);
    widget.controller.removeListener(_onControllerProgress);
    final app = AppState.instance;
    app.currentMushafPage.removeListener(_onExternalPageChanged);
    app.blurModeNotifier.removeListener(_onVisualSettingsChanged);
    app.modeNotifier.removeListener(_onVisualSettingsChanged);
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
    _pageLoadRetry?.cancel();
    _pageLoadRetry = null;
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

    if (page == null || page.isDisposed) {
      _pageLoadRetry = Timer(const Duration(seconds: 2), () {
        if (mounted &&
            _currentPage == pageNumber &&
            (_currentPageObject == null || _currentPageObject!.isDisposed)) {
          _loadCurrentPage(pageNumber);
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
    if (_yellowWordsNotifier.value.isNotEmpty) {
      _yellowWordsNotifier.value = const [];
    }
  }

  // Visual synchronization & recitation highlights
  bool _needsSyncAfterModal = false;
  (QvpPage, int, bool, bool)? _lastVisualState;

  void _onVisualSettingsChanged() {
    _syncVisuals();
    _underlayRepaintTrigger.value++;
    _overlayRepaintTrigger.value++;
    if (mounted) {
      setState(() {});
      MushafProvider.instance.preloadAdjacentPages(_currentPage);
    }
  }

  void _syncVisuals() {
    final page = _currentPageObject;
    if (page == null || page.isDisposed || !mounted) return;

    final app = AppState.instance;
    final ctrl = widget.controller;
    final bool isSessionActive = _isRecording;
    final bool isBlurEffective = app.isBlurEffective(
      isRecording: isSessionActive,
    );
    final bool needsTajweedTooltip =
        !app.hasClickedTajweedWord && app.currentMode == AppMode.tajweed;
    final state = (
      page,
      ctrl.verdictRevision.value,
      isBlurEffective,
      needsTajweedTooltip,
    );
    if (state == _lastVisualState) return;
    _lastVisualState = state;

    if (!isBlurEffective &&
        !needsTajweedTooltip &&
        !_hasMasks &&
        _yellowWordsNotifier.value.isEmpty) {
      return;
    }

    final int wordCount = page.words.length;
    final List<int> yellowWords = [];
    final List<int> hiddenWords = [];
    final Set<(int, int)> seenAyahsWithYellow = {};

    for (int i = 0; i < wordCount; i++) {
      final w = page.words[i];
      final verdict = ctrl.wordVerdict(w.surah, w.ayah, w.word - 1);

      if (needsTajweedTooltip &&
          verdict == WordEvaluationVerdict.tajweedWarning) {
        final ayahKey = (w.surah, w.ayah);
        if (seenAyahsWithYellow.add(ayahKey)) {
          yellowWords.add(i);
        }
      } else if (isBlurEffective && verdict == null) {
        hiddenWords.add(i);
      }
    }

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

    // Notify Tajweed tooltips
    if (!listEquals(_yellowWordsNotifier.value, yellowWords)) {
      _yellowWordsNotifier.value = yellowWords;
    }
  }

  void _onWordTap(BuildContext context, QvpPage page, int wordIndex) {
    if (wordIndex < 0 || wordIndex >= page.words.length) return;
    int effectiveIndex = wordIndex;
    var w = page.words[effectiveIndex];
    var surah = w.surah;
    var ayah = w.ayah;
    var wordIndex0 = w.word - 1;

    bool isWordYellow(int s, int a, int w0) =>
        widget.controller.isWordYellow(s, a, w0);

    // Proximity snap: if tapped adjacent to a yellow word on the same line, snap to it.
    if (!isWordYellow(surah, ayah, wordIndex0)) {
      if (effectiveIndex > 0 &&
          page.words[effectiveIndex - 1].line == w.line &&
          isWordYellow(
            page.words[effectiveIndex - 1].surah,
            page.words[effectiveIndex - 1].ayah,
            page.words[effectiveIndex - 1].word - 1,
          )) {
        effectiveIndex = effectiveIndex - 1;
        w = page.words[effectiveIndex];
        surah = w.surah;
        ayah = w.ayah;
        wordIndex0 = w.word - 1;
      } else if (effectiveIndex + 1 < page.words.length &&
          page.words[effectiveIndex + 1].line == w.line &&
          isWordYellow(
            page.words[effectiveIndex + 1].surah,
            page.words[effectiveIndex + 1].ayah,
            page.words[effectiveIndex + 1].word - 1,
          )) {
        effectiveIndex = effectiveIndex + 1;
        w = page.words[effectiveIndex];
        surah = w.surah;
        ayah = w.ayah;
        wordIndex0 = w.word - 1;
      }
    }

    QuranInteractionService.handleWordTap(
      context: context,
      surah: surah,
      ayah: ayah,
      wordIndex: wordIndex0,
      wordText: w.text,
      controller: widget.controller,
      isRecording: _isRecording,
      onAyahTap: _notifyUnderlayIfRelevant,
    );
  }

  void _onDecorationTap(QvpDecorationInfo dec) {
    if (dec.surah > 0 && dec.ayah > 0) {
      widget.controller.selectCoordinate(dec.surah, dec.ayah);
      _notifyUnderlayIfRelevant(surah: dec.surah, ayah: dec.ayah);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final c = app.colors;

    if (_isLoading) {
      return const MushafPageLoading();
    }

    final padding = MediaQuery.paddingOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final safeTop = math.max(padding.top, viewPadding.top);
    final safeBottom = math.max(padding.bottom, viewPadding.bottom);
    final safeLeft = math.max(padding.left, viewPadding.left);

    final double topPadding = safeTop > 0 ? safeTop + 4.0 : 8.0;
    final double bottomPadding = safeBottom + ReaderChrome.mushafBottomInset;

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

            final double pageLabelLeft =
                isWideScreen && constraints.maxWidth > pageContainerWidth
                ? ((constraints.maxWidth - pageContainerWidth) / 2 +
                      ReaderChrome.mushafPageLabelInset)
                : (safeLeft + ReaderChrome.mushafPageLabelInset);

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
                  if (widget.showBottomPageNumber)
                    // Recording: the badge drops into the left clearance below
                    // the ayah via GPU transform (zero Stack/Text layout).
                    Positioned(
                      left: pageLabelLeft,
                      bottom: safeBottom + 62.0,
                      child: _PageNumberBadge(
                        isRecordingListenable: widget.isRecordingListenable,
                        fallbackIsRecording: widget.isRecording,
                        fallbackPage: _currentPage,
                        textColor: c.textSecondary,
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
      isCurrent: pageNum == _currentPage,
      controller: widget.controller,
      isRecording: widget.isRecording,
      isRecordingListenable: widget.isRecordingListenable,
      yellowWordsNotifier: _yellowWordsNotifier,
      underlayRepaintListenable: _underlayRepaintListenable,
      overlayRepaintListenable: _overlayRepaintListenable,
      onWordTap: (ctx, page, wordIdx) => _onWordTap(ctx, page, wordIdx),
      onDecorationTap: (dec) => _onDecorationTap(dec),
    );
  }
}

class _PageNumberBadge extends StatelessWidget {
  final ValueListenable<bool>? isRecordingListenable;
  final bool fallbackIsRecording;
  final int fallbackPage;
  final Color textColor;

  const _PageNumberBadge({
    required this.isRecordingListenable,
    required this.fallbackIsRecording,
    required this.fallbackPage,
    required this.textColor,
  });

  Widget _buildLabel(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppState.instance.currentMushafPage,
      builder: (context, currentPage, _) {
        final int page = currentPage > 0 ? currentPage : fallbackPage;
        return Text(
          QuranTypography.toArabicDigits(page),
          textDirection: TextDirection.rtl,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontFamily: 'cairo',
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: textColor,
            height: 1.0,
          ),
        );
      },
    );
  }

  Widget _buildAnimated(BuildContext context, bool isRecording, Widget child) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: isRecording ? 35.0 : 0.0),
      duration: AppMotion.resolve(context, const Duration(milliseconds: 320)),
      curve: Curves.easeInOutCubic,
      builder: (context, dy, child) =>
          Transform.translate(offset: Offset(0, dy), child: child),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget label = _buildLabel(context);
    final listenable = isRecordingListenable;
    if (listenable == null) {
      return _buildAnimated(context, fallbackIsRecording, label);
    }
    return ValueListenableBuilder<bool>(
      valueListenable: listenable,
      child: label,
      builder: (context, isRecording, child) =>
          _buildAnimated(context, isRecording, child!),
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
  final bool isCurrent;
  final HighlightingController controller;
  final bool isRecording;
  final ValueListenable<bool>? isRecordingListenable;
  final ValueListenable<List<int>> yellowWordsNotifier;
  final Listenable underlayRepaintListenable;
  final Listenable overlayRepaintListenable;
  final void Function(BuildContext context, QvpPage page, int wordIndex)
  onWordTap;
  final void Function(QvpDecorationInfo dec) onDecorationTap;

  const _MushafPageItem({
    super.key,
    required this.pageNum,
    required this.isCurrent,
    required this.controller,
    required this.isRecording,
    this.isRecordingListenable,
    required this.yellowWordsNotifier,
    required this.underlayRepaintListenable,
    required this.overlayRepaintListenable,
    required this.onWordTap,
    required this.onDecorationTap,
  });

  @override
  State<_MushafPageItem> createState() => _MushafPageItemState();
}

class _MushafPageItemState extends State<_MushafPageItem>
    with AutomaticKeepAliveClientMixin {
  QvpPage? _page;
  bool _showedPlaceholder = false;
  int _loadGen = 0;
  Timer? _retryTimer;
  late final QvpViewController _pageViewCtrl = QvpViewController();
  late Listenable _underlayListenable;
  late Listenable _overlayListenable;

  @override
  bool get wantKeepAlive {
    final cur = AppState.instance.currentMushafPage.value;
    return (widget.pageNum - cur).abs() <= 2;
  }

  @override
  void initState() {
    super.initState();
    _rebuildMergedListenables();
    AppState.instance.currentMushafPage.addListener(_onPageWindowChanged);
    _resolvePage();
  }

  void _rebuildMergedListenables() {
    _underlayListenable = Listenable.merge([
      widget.underlayRepaintListenable,
      _pageViewCtrl,
    ]);
    _overlayListenable = Listenable.merge([
      widget.overlayRepaintListenable,
      _pageViewCtrl,
      widget.yellowWordsNotifier,
    ]);
  }

  void _onPageWindowChanged() {
    if (mounted) {
      updateKeepAlive();
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    AppState.instance.currentMushafPage.removeListener(_onPageWindowChanged);
    _pageViewCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_MushafPageItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.underlayRepaintListenable !=
            widget.underlayRepaintListenable ||
        oldWidget.overlayRepaintListenable != widget.overlayRepaintListenable ||
        oldWidget.yellowWordsNotifier != widget.yellowWordsNotifier) {
      _rebuildMergedListenables();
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

  void _resolvePage() {
    _retryTimer?.cancel();
    final int requested = widget.pageNum;
    final cached = MushafProvider.instance.getCachedPage(requested);
    if (cached != null && !cached.isDisposed) {
      _loadGen++;
      _page = cached;
      return;
    }
    _page = null;
    final int gen = ++_loadGen;
    unawaited(
      MushafProvider.instance.getPage(requested).then<void>((p) {
        if (!mounted || gen != _loadGen) return;
        if (p != null && !p.isDisposed) {
          setState(() => _page = p);
          return;
        }
        _retryTimer = Timer(const Duration(seconds: 2), () {
          if (!mounted || gen != _loadGen) return;
          final cached = MushafProvider.instance.getCachedPage(requested);
          if (cached != null && !cached.isDisposed) {
            setState(() => _page = cached);
            return;
          }
          _resolvePage();
        });
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    var page = _page;
    if (page == null || page.isDisposed) {
      final cached = MushafProvider.instance.getCachedPage(widget.pageNum);
      if (cached != null && !cached.isDisposed) page = _page = cached;
    }

    final c = AppState.instance.colors;
    if (page == null || page.isDisposed) {
      _showedPlaceholder = true;
      return const MushafPageLoading();
    }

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
                painter: _MushafUnderlayPainter(
                  page: page,
                  viewCtrl: _pageViewCtrl,
                  controller: widget.controller,
                  isRecording: widget.isRecording,
                  isRecordingListenable: widget.isRecordingListenable,
                  repaint: _underlayListenable,
                ),
              ),
            ),
          ),
        ),
        QvpPageView(
          page: page,
          controller: _pageViewCtrl,
          panZoomEnabled: false,
          selectionEnabled: false,
          layout: MushafProvider.mushafLayout,
          hitMaxDistance: 28.0,
          paper: null,
          paperShadow: false,
          defaultInk: c.text,
          onSwipe: null, // Critical: let outer PageView drive horizontal motion
          onWordTap: (word, _) => widget.onWordTap(context, page!, word.index),
          onDecorationTap: (dec, _) => widget.onDecorationTap(dec),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _MushafOverlayPainter(
                  page: page,
                  viewCtrl: _pageViewCtrl,
                  controller: widget.controller,
                  yellowWordsNotifier: widget.yellowWordsNotifier,
                  repaint: _overlayListenable,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return _showedPlaceholder
        ? MushafPageReveal(key: ObjectKey(page), child: content)
        : content;
  }
}

({double scale, double offsetX, double offsetY}) _resolveMushafTransform(
  QvpPage page,
  QvpViewController viewCtrl,
) {
  final bool hasCustomOffset =
      viewCtrl.offsetX != 0 || viewCtrl.offsetY != 0;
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

  _MushafUnderlayPainter({
    required this.page,
    required this.viewCtrl,
    required this.controller,
    required this.isRecording,
    this.isRecordingListenable,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (page.isDisposed) return;
    final transform = _resolveMushafTransform(page, viewCtrl);

    canvas.save();
    canvas.translate(transform.offsetX, transform.offsetY);
    canvas.scale(transform.scale);
    try {
      final app = AppState.instance;
      MushafOverlays.paintSurahHeaders(
        canvas,
        page,
        page.currentLayout,
        colors: app.colors,
      );
      MushafOverlays.paintAyahHighlights(
        canvas,
        page,
        page.currentLayout,
        controller: controller,
        app: app,
        isRecording: isRecordingListenable?.value ?? isRecording,
      );
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MushafUnderlayPainter oldDelegate) =>
      oldDelegate.page != page ||
      oldDelegate.isRecording != isRecording ||
      oldDelegate.isRecordingListenable != isRecordingListenable;
}

class _MushafOverlayPainter extends CustomPainter {
  final QvpPage page;
  final QvpViewController viewCtrl;
  final HighlightingController controller;
  final ValueListenable<List<int>> yellowWordsNotifier;

  _MushafOverlayPainter({
    required this.page,
    required this.viewCtrl,
    required this.controller,
    required this.yellowWordsNotifier,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (page.isDisposed) return;
    final transform = _resolveMushafTransform(page, viewCtrl);

    canvas.save();
    canvas.translate(transform.offsetX, transform.offsetY);
    canvas.scale(transform.scale);
    try {
      final app = AppState.instance;
      final c = app.colors;

      MushafOverlays.paintWordColorHighlights(
        canvas,
        page,
        page.currentLayout,
        controller: controller,
        app: app,
      );

      if (!app.hasClickedTajweedWord &&
          app.currentMode == AppMode.tajweed &&
          yellowWordsNotifier.value.isNotEmpty) {
        MushafOverlays.paintTajweedTooltip(
          canvas,
          size,
          page,
          page.currentLayout,
          app: app,
          goldColor: c.gold,
          yellowWords: yellowWordsNotifier.value,
        );
      }
    } finally {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MushafOverlayPainter oldDelegate) =>
      oldDelegate.page != page;
}
