import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show QuranRepository;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/highlighting_controller.dart';
import '../core/platform_utils.dart';
import '../core/pwa_install.dart';
import 'notifications/dock_notice.dart';
import 'widgets/dialogs/dialog_service.dart';
import '../core/app_state.dart';
import 'widgets/reader_banner.dart';
import 'reader/reader_index.dart';
import 'reader/reader_shell.dart';
import 'reader/reader_settings_sheet.dart';
import 'reader/reader_search.dart';
import 'reader/reader_mistakes.dart';
import 'reader/reader_install_dialog.dart';
import 'theme/tokens.dart';
import '../mushaf/mushaf_view.dart';

/// Main interactive screen for real-time recitation tracking and reading.
/// Renders the high-performance vector Mushaf.
class TrackingScreen extends StatefulWidget {
  final HighlightingController controller;
  final QuranRepository? repository;
  final bool isRecording;
  final bool isVoiceSearching;
  final ValueListenable<DockNotice?> dockNoticeListenable;
  final Future<void> Function() onToggleRecord;
  final VoidCallback onStartPagePractice;
  final ValueListenable<bool> waitingForTracking;
  final bool isLoadingEngine;
  final bool isStartingMicrophone;
  final ValueListenable<String>? searchTranscript;
  final ReaderSearchVoice? voiceSearch;
  final ValueListenable<bool>? readerInteractionBusy;

  const TrackingScreen({
    super.key,
    required this.controller,
    this.repository,
    required this.isRecording,
    required this.isVoiceSearching,
    required this.dockNoticeListenable,
    this.voiceSearch,
    required this.onToggleRecord,
    required this.onStartPagePractice,
    required this.waitingForTracking,
    this.isLoadingEngine = false,
    this.isStartingMicrophone = false,
    this.searchTranscript,
    this.readerInteractionBusy,
  });

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen>
    with WidgetsBindingObserver {
  late final ValueNotifier<int> _surahNotifier;
  late final ValueNotifier<bool> _isRecordingNotifier;

  int? _lastAyah;
  int? _lastSurah;
  final Set<int> _bookmarks = {};
  final _indexSelection = ReaderIndexSelection();
  SharedPreferences? _readerPreferences;
  VoidCallback? _stopInstallListener;
  bool _installCheckScheduled = false;
  bool _installRouteOpen = false;
  bool _manualInstallRequested = false;
  final Set<int> _readerPointers = {};

  void _scheduleInstallCheck() {
    if (!mounted || _installCheckScheduled || _installRouteOpen) return;
    _installCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final manual = _manualInstallRequested;
        if (!_canPresentInstall() || (!manual && !installAutoEligible)) return;
        final claimed = await markInstallPresented(
          manual: manual,
          canPresent: _canPresentInstall,
        );
        if (!claimed || !_canPresentInstall()) return;
        _manualInstallRequested = false;
        _installRouteOpen = true;
        showReaderInstallDialog(context, manual: manual).whenComplete(() {
          _installRouteOpen = false;
        });
      } finally {
        _installCheckScheduled = false;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _canPresentInstall() =>
      mounted &&
      installReaderReady &&
      installHelpAvailable &&
      _readerPointers.isEmpty &&
      !MushafProvider.instance.isPageScrolling.value &&
      widget.readerInteractionBusy?.value != true &&
      !widget.isRecording &&
      !widget.isVoiceSearching &&
      !widget.isStartingMicrophone &&
      !widget.isLoadingEngine &&
      !AppModalRouteObserver.instance.isModalOpen &&
      ModalRoute.of(context)?.isCurrent == true;

  void _releaseReaderPointer(PointerEvent event) {
    _readerPointers.remove(event.pointer);
    _scheduleInstallCheck();
  }

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _stopInstallListener = listenForInstallChanges(_scheduleInstallCheck);
      widget.readerInteractionBusy?.addListener(_scheduleInstallCheck);
      MushafProvider.instance.isPageScrolling.addListener(
        _scheduleInstallCheck,
      );
      AppModalRouteObserver.instance.activeModalsNotifier.addListener(
        _scheduleInstallCheck,
      );
      _scheduleInstallCheck();
    }
    _surahNotifier = ValueNotifier<int>(_effectiveSurah);
    _isRecordingNotifier = ValueNotifier<bool>(widget.isRecording);
    MushafProvider.instance.readiness.addListener(_refreshReaderLocation);
    SharedPreferences.getInstance().then((preferences) {
      if (!mounted) return;
      setState(() {
        _readerPreferences = preferences;
        _bookmarks.addAll(
          (preferences.getStringList('readerBookmarks') ?? [])
              .map(int.tryParse)
              .whereType<int>()
              .where(QuranMetadata.isValidPage),
        );
      });
    });

    if (!PlatformCapabilities.isWeb) {
      WidgetsBinding.instance.addObserver(this);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    widget.controller.addListener(_onControllerUpdate);
    widget.controller.activeAyah.addListener(_onActiveAyahChanged);
    AppState.instance.currentMushafPage.addListener(_onMushafPageChanged);
  }

  void _refreshReaderLocation() {
    _onMushafPageChanged();
    setState(() {});
  }

  Widget _buildMushafView() {
    return MushafView(
      key: const ValueKey('mushaf_view_main'),
      controller: widget.controller,
      isRecording: widget.isRecording,
      isRecordingListenable: _isRecordingNotifier,
      embedded: true,
      onMistakeTap: (word) => _showMistakes(focusedWord: word),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (PlatformCapabilities.isWeb) return;

    final bool isDesktop = PlatformCapabilities.isDesktop;

    if (state == AppLifecycleState.detached) {
      AppState.instance.saveMushafPage(
        AppState.instance.currentMushafPage.value,
      );
      if (widget.isRecording) widget.onToggleRecord();
      if (widget.isVoiceSearching) widget.voiceSearch?.cancel();
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      AppState.instance.saveMushafPage(
        AppState.instance.currentMushafPage.value,
      );
    }

    if (!isDesktop) {
      if (state == AppLifecycleState.resumed) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.inactive ||
          state == AppLifecycleState.hidden) {
        if (widget.isRecording) {
          widget.onToggleRecord();
        }
        if (widget.isVoiceSearching) {
          widget.voiceSearch?.cancel();
        }
      }
    }
  }

  @override
  void dispose() {
    if (kIsWeb) {
      _stopInstallListener?.call();
      widget.readerInteractionBusy?.removeListener(_scheduleInstallCheck);
      MushafProvider.instance.isPageScrolling.removeListener(
        _scheduleInstallCheck,
      );
      AppModalRouteObserver.instance.activeModalsNotifier.removeListener(
        _scheduleInstallCheck,
      );
    }
    MushafProvider.instance.readiness.removeListener(_refreshReaderLocation);
    if (!PlatformCapabilities.isWeb) {
      WidgetsBinding.instance.removeObserver(this);
    }
    widget.controller.removeListener(_onControllerUpdate);
    widget.controller.activeAyah.removeListener(_onActiveAyahChanged);
    AppState.instance.currentMushafPage.removeListener(_onMushafPageChanged);
    _isRecordingNotifier.dispose();
    _surahNotifier.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TrackingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (kIsWeb) {
      if (oldWidget.readerInteractionBusy != widget.readerInteractionBusy) {
        oldWidget.readerInteractionBusy?.removeListener(_scheduleInstallCheck);
        widget.readerInteractionBusy?.addListener(_scheduleInstallCheck);
      }
      _scheduleInstallCheck();
    }
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_onControllerUpdate);
      oldWidget.controller.activeAyah.removeListener(_onActiveAyahChanged);
      widget.controller.addListener(_onControllerUpdate);
      widget.controller.activeAyah.addListener(_onActiveAyahChanged);
      _surahNotifier.value = widget.controller.targetSurah;
    }
    if (widget.isRecording != oldWidget.isRecording) {
      _isRecordingNotifier.value = widget.isRecording;
    }
    if (widget.isRecording && !oldWidget.isRecording) {
      AppState.instance.dismissBanner();
      _lastAyah = widget.controller.activeAyah.value;
    }
  }

  void _onControllerUpdate() {
    final newSurah = widget.controller.targetSurah;
    if (newSurah == _lastSurah) return;
    _lastSurah = newSurah;
    _lastAyah = null;
    _surahNotifier.value = newSurah;
  }

  void _onActiveAyahChanged() {
    final active = widget.controller.activeAyah.value;
    if (active != null && active != _lastAyah) {
      _lastAyah = active;
      AppState.instance.saveLastPosition(widget.controller.targetSurah, active);
    }
  }

  void _onMushafPageChanged() {
    final newSurah = _effectiveSurah;
    if (_surahNotifier.value != newSurah) {
      _surahNotifier.value = newSurah;
    }
  }

  int get _effectiveSurah {
    final page = AppState.instance.currentMushafPage.value;
    final activeAyah = widget.controller.activeAyah.value;
    final activeSurah = widget.controller.targetSurah;
    if (activeAyah != null &&
        MushafProvider.instance.isAyahOnPage(
          pageNumber: page,
          surah: activeSurah,
          ayah: activeAyah,
        )) {
      return activeSurah;
    }
    final dominant = MushafProvider.instance.getDominantSurahOnPage(page);
    if (dominant != null) return dominant;
    return widget.controller.targetSurah;
  }

  String _label(String ar, String en) => AppState.instance.isArabic ? ar : en;

  void _goToPage(int page) => AppState.instance.currentMushafPage.value = page;

  void _showSearch() {
    showReaderSearch(
      context,
      isArabic: AppState.instance.isArabic,
      voice: widget.isRecording ? null : widget.voiceSearch,
      startWithVoice: false,
      onPage: _goToPage,
      onSelect: (surah, ayah, {required fromVoice}) {
        if (fromVoice) widget.controller.selectCoordinate(surah, ayah);
        MushafProvider.instance.syncPositionAndPage(surah, ayah);
      },
    );
  }

  Future<void> _showIndex() async {
    final app = AppState.instance;
    final provider = MushafProvider.instance;
    final target = await showReaderIndex(
      context,
      isArabic: app.isArabic,
      atlas: provider.isReady ? provider.atlas : null,
      loadAtlas: () async {
        await provider.loadData();
        if (!provider.isReady) return null;
        return provider.atlas;
      },
      currentPage: app.currentMushafPage.value,
      currentSurah: _effectiveSurah,
      bookmarks: Set.of(_bookmarks),
      selection: _indexSelection,
      loadPreview: (start) async {
        final words = <int, String>{};
        for (
          var number = start.page;
          QuranMetadata.isValidPage(number) && words.length < 4;
          number++
        ) {
          final page = await provider.getPage(number);
          if (page == null || page.isDisposed) break;
          for (final word in page.words) {
            if (word.surah == start.surah &&
                word.ayah == start.ayah &&
                word.word >= 1 &&
                word.word <= 4 &&
                word.text.isNotEmpty) {
              words[word.word] = word.text;
            }
          }
          if (provider.atlas.pageRange(number)?.last !=
              (start.surah, start.ayah)) {
            break;
          }
        }
        return [
          for (var i = 1; i <= 4; i++)
            if (words[i] case final text?) text,
        ].join(' ');
      },
    );
    if (!mounted || target == null) return;
    if (target.ayah case (final surah, final ayah)) {
      provider.syncPositionAndPage(surah, ayah);
    } else {
      _goToPage(target.page);
    }
  }

  Future<void> _showMistakes({
    ({int surah, int ayah, int word})? focusedWord,
  }) async {
    final target = await showModalBottomSheet<(int, int)>(
      context: context,
      backgroundColor: AppBrand.surface,
      constraints: const BoxConstraints(maxWidth: 560),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .85,
        ),
        child: ReaderMistakes(
          controller: widget.controller,
          isArabic: AppState.instance.isArabic,
          repository: widget.repository,
          isReciting: () => mounted && widget.isRecording,
          focusedWord: focusedWord,
        ),
      ),
    );
    if (!mounted || target == null) return;
    final (surah, ayah) = target;
    final page = MushafProvider.instance.getPageForAyah(surah, ayah);
    if (page == null) return;
    _goToPage(page);
    if (!widget.isRecording && !widget.isVoiceSearching) {
      widget.controller.selectCoordinate(surah, ayah, notifyCoordinator: false);
    }
  }

  Future<void> _showSettings() async {
    final platform = installPlatform;
    final action = await showReaderSettings(
      context,
      installLabel: !installHelpAvailable
          ? null
          : (arabic) => readerInstallLabel(platform, arabic),
    );
    if (!mounted) return;
    if (action == ReaderSettingsAction.tajweed) {
      DialogService.showTajweedSettings(context);
    } else if (action == ReaderSettingsAction.install) {
      _manualInstallRequested = true;
      _scheduleInstallCheck();
    }
  }

  Future<void> _showReadingActions(VoidCallback onHideControls) =>
      showReaderSettingsSheet<void>(
        context,
        title: (_) => _label('خيارات القراءة', 'Reading options'),
        body: (sheet, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.my_location),
              title: Text(_label('تسميع الصفحة', 'Recite this page')),
              enabled: !widget.isRecording && !widget.isVoiceSearching,
              onTap: () {
                Navigator.pop(sheet);
                widget.onStartPagePractice();
              },
            ),
            ListTile(
              leading: const Icon(Icons.fullscreen),
              title: Text(_label('إخفاء الأدوات', 'Hide controls')),
              onTap: () {
                Navigator.pop(sheet);
                onHideControls();
              },
            ),
          ],
        ),
      );

  Widget _header(AppState app, VoidCallback onHideControls) =>
      ValueListenableBuilder<int>(
        valueListenable: app.currentMushafPage,
        builder: (context, page, _) => Stack(
          fit: StackFit.expand,
          children: [
            _headerControls(app, page, onHideControls),
            PositionedDirectional(
              start: 4,
              end: 4,
              bottom: 4,
              child: ValueListenableBuilder<int>(
                valueListenable: _surahNotifier,
                builder: (context, surah, _) {
                  final provider = MushafProvider.instance;
                  final first = provider.getPageForAyah(surah, 1);
                  final last = provider.getPageForAyah(
                    surah,
                    QuranMetadata.getAyahCount(surah),
                  );
                  if (first == null || last == null || last < first)
                    return const SizedBox.shrink();
                  final total = last - first + 1;
                  final fraction = (page - first + 1).clamp(1, total) / total;
                  return TweenAnimationBuilder<double>(
                    tween: Tween(end: fraction),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    curve: const Cubic(0.4, 0, 0.2, 1),
                    // Quran page progress grows from the right in both locales.
                    builder: (context, value, _) => Directionality(
                      textDirection: TextDirection.rtl,
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 3,
                        borderRadius: BorderRadius.circular(3),
                        color: AppBrand.accent,
                        backgroundColor: AppBrand.control,
                        semanticsLabel: _label(
                          'موضع الصفحة في السورة',
                          'Page position in Surah',
                        ),
                        semanticsValue: '${(fraction * 100).round()}%',
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );

  Widget _headerControls(
    AppState app,
    int page,
    VoidCallback onHideControls,
  ) => Row(
    key: ValueKey(app.isArabic),
    children: [
      Expanded(
        child: TextButton(
          onPressed: _showIndex,
          onLongPress: () => _showReadingActions(onHideControls),
          style: TextButton.styleFrom(
            alignment: AlignmentDirectional.centerStart,
          ),
          child: Semantics(
            hint: _label(
              'فتح الفهرس، أو اضغط مطولاً لخيارات القراءة',
              'Open index. Long press for reading options.',
            ),
            child: ValueListenableBuilder<int>(
              valueListenable: _surahNotifier,
              builder: (context, surah, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          !MushafProvider.instance.isReady
                              ? _label('المصحف', 'Mushaf')
                              : _label(
                                  QuranMetadata.getSurahNameArabic(surah),
                                  QuranMetadata.getSurahNameEnglish(surah),
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppBrand.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.expand_more,
                        size: 14,
                        color: AppBrand.muted,
                      ),
                    ],
                  ),
                  Text(
                    _pageMetadata(page),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppBrand.muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: _label('إضافة علامة', 'Toggle bookmark'),
        icon: Icon(
          _bookmarks.contains(page) ? Icons.bookmark : Icons.bookmark_outline,
        ),
        onPressed: _readerPreferences == null
            ? null
            : () {
                setState(() {
                  if (!_bookmarks.remove(page)) _bookmarks.add(page);
                });
                _readerPreferences?.setStringList(
                  'readerBookmarks',
                  _bookmarks.map((page) => '$page').toList(),
                );
              },
      ),
      IconButton(
        tooltip: _label('البحث', 'Search'),
        onPressed: _showSearch,
        icon: const Icon(Icons.search),
      ),
      IconButton(
        tooltip: _label('الإعدادات', 'Settings'),
        onPressed: _showSettings,
        icon: const Icon(Icons.settings_outlined),
      ),
    ],
  );

  String _pageMetadata(int page) {
    final provider = MushafProvider.instance;
    final label = '${_label('صفحة', 'Page')} $page';
    if (!provider.isReady) return label;
    final first = provider.atlas.pageRange(page)?.first;
    if (first == null) return label;
    final juz = provider.atlas.juzOf(first.$1, first.$2);
    final hizb = provider.atlas.divisionOf('hizb', first.$1, first.$2);
    return [
      label,
      if (juz != null) '${_label('الجزء', 'Juz')} $juz',
      if (hizb != null) '${_label('الحزب', 'Hizb')} $hizb',
    ].join(' · ');
  }

  Widget _footer(AppState app) {
    final canStop = widget.isRecording || widget.isVoiceSearching;
    final action = widget.isLoadingEngine
        ? _label('جارٍ التجهيز', 'Preparing')
        : canStop
        ? _label('إيقاف', 'Stop')
        : _label('ابدأ التلاوة', 'Start reciting');
    const iconColor = AppBrand.recitationInk;
    final utilityStyle = TextButton.styleFrom(
      foregroundColor: iconColor,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(vertical: 6),
      textStyle: const TextStyle(
        fontFamily: AppType.family,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xfffcfefd),
        border: Border(top: BorderSide(color: AppBrand.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 7, 14, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.searchTranscript case final transcript?)
            ValueListenableBuilder<String>(
              valueListenable: transcript,
              builder: (context, text, _) =>
                  widget.isRecording && text.isNotEmpty
                  ? RollingRecitationText(text)
                  : _dockStatus(),
            )
          else
            _dockStatus(),
          Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<bool>(
                  valueListenable: app.blurModeNotifier,
                  builder: (context, hidden, _) => TextButton(
                    style: utilityStyle,
                    onPressed: app.toggleBlurMode,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 24,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hidden
                              ? _label('إظهار النص', 'Show text')
                              : _label('إخفاء النص', 'Hide text'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 140,
                child: Column(
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: AppBrand.recitationGradient,
                          stops: [0, 0.62, 1],
                        ),
                        boxShadow: [
                          BoxShadow(color: Color(0x3064dd99), blurRadius: 8),
                        ],
                      ),
                      child: FilledButton(
                        style:
                            FilledButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor: iconColor,
                              padding: EdgeInsets.zero,
                              shape: const CircleBorder(),
                            ).copyWith(
                              side: WidgetStateProperty.resolveWith(
                                (states) => states.contains(WidgetState.focused)
                                    ? const BorderSide(
                                        color: iconColor,
                                        width: 2,
                                      )
                                    : const BorderSide(
                                        color: Color(0x45ffffff),
                                        width: 1.5,
                                      ),
                              ),
                            ),
                        onPressed: () {
                          app.dismissBanner();
                          if (widget.isVoiceSearching) {
                            widget.voiceSearch?.cancel();
                          } else {
                            widget.onToggleRecord();
                          }
                        },
                        child: Icon(
                          canStop ? Icons.stop_rounded : Icons.mic_rounded,
                          size: canStop ? 25 : 29,
                          semanticLabel: action,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    ExcludeSemantics(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            action,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (widget.isRecording) ...[
                            const SizedBox(width: 6),
                            const ReaderElapsedTime(),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ValueListenableBuilder<int>(
                  valueListenable: widget.controller.mistakeRevision,
                  builder: (context, _, _) {
                    final count = widget.controller.takeMistakes.values
                        .where((corrected) => !corrected)
                        .length;
                    return TextButton(
                      style: utilityStyle,
                      onPressed: _showMistakes,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Badge(
                            isLabelVisible: count > 0,
                            label: Text('$count'),
                            child: const Icon(
                              Icons.description_outlined,
                              size: 24,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(_label('الأخطاء', 'Mistakes')),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dockStatus() => ValueListenableBuilder<DockNotice?>(
    valueListenable: widget.dockNoticeListenable,
    builder: (context, notice, _) => SizedBox(
      height: 20,
      child: Semantics(
        liveRegion: true,
        child: DefaultTextStyle.merge(
          style: const TextStyle(
            color: AppBrand.muted,
            fontSize: 11,
            fontFamily: AppType.family,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: ValueListenableBuilder<bool>(
                  valueListenable: widget.waitingForTracking,
                  builder: (context, waiting, _) => Text(
                    widget.isStartingMicrophone
                        ? _label(
                            'جارٍ تشغيل الميكروفون…',
                            'Starting microphone…',
                          )
                        : widget.isLoadingEngine
                        ? _label('جارٍ تهيئة المحرك…', 'Preparing engine…')
                        : notice != null
                        ? _label(notice.messageAr, notice.messageEn)
                        : !widget.isRecording
                        ? ''
                        : waiting
                        ? _label('بانتظار المتابعة', 'Waiting to follow')
                        : _label('متابعة التلاوة', 'Following recitation'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    final reader = ValueListenableBuilder<AppLanguage>(
      valueListenable: app.languageNotifier,
      builder: (context, _, _) => Directionality(
        textDirection: app.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ReaderShell(
              header: (onHideControls) => Directionality(
                textDirection: app.isArabic
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                child: _header(app, onHideControls),
              ),
              reader: _buildMushafView(),
              footer: _footer(app),
              restoreLabel: _label('إظهار الأدوات', 'Show controls'),
              forceControls: widget.isLoadingEngine,
            ),
            ValueListenableBuilder<AppBannerInfo?>(
              valueListenable: app.bannerNotifier,
              builder: (context, banner, _) => ReaderBanner(
                activeBanner: banner,
                onDismiss: app.dismissBanner,
              ),
            ),
          ],
        ),
      ),
    );
    if (!kIsWeb) return reader;
    return Listener(
      onPointerDown: (event) => _readerPointers.add(event.pointer),
      onPointerUp: _releaseReaderPointer,
      onPointerCancel: _releaseReaderPointer,
      child: reader,
    );
  }
}

/// Fits the newest complete words in reading order, independent of UI locale.
class RollingRecitationText extends StatelessWidget {
  const RollingRecitationText(this.text, {super.key});

  // The bundled Cairo face lacks these Quranic annotations. Keep the
  // letters and supported vowel marks from the matched display words.
  static final _annotations = RegExp(
    r'[\u0610-\u0613\u0616-\u061a\u0657\u0659-\u065f\u06d6-\u06ed]',
  );

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: AppType.family,
      fontSize: 16,
      height: 1.2,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return SizedBox(
      height: 20,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final words = text
              .replaceAll(_annotations, '')
              .trim()
              .split(RegExp(r'\s+'));
          final painter = TextPainter(
            textDirection: TextDirection.rtl,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          );
          var visible = words.last;
          for (final word in words.reversed.skip(1)) {
            final candidate = '$word $visible';
            painter.text = TextSpan(text: candidate, style: style);
            painter.layout();
            if (painter.width > constraints.maxWidth) break;
            visible = candidate;
          }
          painter.dispose();
          return Text(
            visible,
            style: style,
            maxLines: 1,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            overflow: TextOverflow.clip,
          );
        },
      ),
    );
  }
}
