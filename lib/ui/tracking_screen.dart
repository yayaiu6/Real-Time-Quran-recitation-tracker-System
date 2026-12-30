import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show QuranRepository;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/highlighting_controller.dart';
import '../core/platform_utils.dart';
import 'notifications/dock_notice.dart';
import 'widgets/dialogs/dialog_service.dart';
import '../core/app_state.dart';
import 'widgets/reader_banner.dart';
import 'reader/reader_shell.dart';
import 'reader/reader_search.dart';
import 'reader/reader_mistakes.dart';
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
  final VoidCallback onVoiceSearchToggle;
  final bool isLoadingEngine;
  final ValueListenable<bool>? isVoiceSearchLoading;
  final ValueListenable<VoiceSearchResult?>? voiceSearchResultNotifier;
  final void Function(int surah, int ayah)? onSelectVoiceCandidate;
  final ValueChanged<bool>? onVoiceSearchHoldChanged;

  const TrackingScreen({
    super.key,
    required this.controller,
    this.repository,
    required this.isRecording,
    required this.isVoiceSearching,
    required this.dockNoticeListenable,
    this.voiceSearchResultNotifier,
    this.onSelectVoiceCandidate,
    this.onVoiceSearchHoldChanged,
    required this.onToggleRecord,
    required this.onStartPagePractice,
    required this.waitingForTracking,
    required this.onVoiceSearchToggle,
    this.isLoadingEngine = false,
    this.isVoiceSearchLoading,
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
  SharedPreferences? _readerPreferences;

  @override
  void initState() {
    super.initState();
    _surahNotifier = ValueNotifier<int>(_effectiveSurah);
    _isRecordingNotifier = ValueNotifier<bool>(widget.isRecording);
    _refreshReaderLocation();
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

  Future<void> _refreshReaderLocation() async {
    final provider = MushafProvider.instance;
    if (provider.isReady) return;
    try {
      await provider.loadData();
      if (!mounted || !provider.isReady) return;
      _onMushafPageChanged();
      setState(() {});
    } catch (_) {
      // The reader owns the loading and retry surface for failed pages.
    }
  }

  Widget _buildMushafView() {
    return MushafView(
      key: const ValueKey('mushaf_view_main'),
      controller: widget.controller,
      isRecording: widget.isRecording,
      isRecordingListenable: _isRecordingNotifier,
      showBottomPageNumber: true,
      embedded: true,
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
      if (widget.isVoiceSearching) widget.onVoiceSearchToggle();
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
          widget.onVoiceSearchToggle();
        }
      }
    }
  }

  @override
  void dispose() {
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

    if (widget.isVoiceSearching && !oldWidget.isVoiceSearching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isVoiceSearching) {
          DialogService.showVoiceSearch(
            context,
            onStop: widget.onVoiceSearchToggle,
            isLoading: widget.isVoiceSearchLoading,
            searchResultNotifier: widget.voiceSearchResultNotifier,
            onSelectCandidate: widget.onSelectVoiceCandidate,
            onHoldChanged: widget.onVoiceSearchHoldChanged,
          );
        }
      });
    } else if (!widget.isVoiceSearching && oldWidget.isVoiceSearching) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      });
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

  Future<void> _showIndex() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xfffbfbfb),
    constraints: const BoxConstraints(maxWidth: 560),
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) {
      final provider = MushafProvider.instance;
      final bookmarks = _bookmarks.toList()..sort();
      final surahs = List.generate(114, (index) => index + 1);
      final currentPage = AppState.instance.currentMushafPage.value;
      final currentPlace = provider.isReady
          ? provider.atlas.pageRange(currentPage)?.first
          : null;
      final currentPart = currentPlace == null
          ? null
          : provider.atlas.juzOf(currentPlace.$1, currentPlace.$2);
      var alphabetical = false;
      void openPage(int page) {
        Navigator.pop(sheet);
        _goToPage(page);
      }

      void openAyah(int surah, int ayah) {
        Navigator.pop(sheet);
        provider.syncPositionAndPage(surah, ayah);
      }

      String name(int surah) => _label(
        QuranMetadata.getSurahNameArabic(surah),
        QuranMetadata.getSurahNameEnglish(surah),
      );

      return FractionallySizedBox(
        heightFactor: .85,
        child: SafeArea(
          child: DefaultTabController(
            length: 3,
            child: Column(
              children: [
                ListTile(
                  title: Text(_label('الفهرس', 'Index')),
                  trailing: IconButton(
                    tooltip: _label('إغلاق الفهرس', 'Close index'),
                    onPressed: () => Navigator.pop(sheet),
                    icon: const Icon(Icons.close),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(_label('موضع القراءة', 'Current place')),
                  subtitle: Text(
                    currentPlace == null
                        ? '${_label('صفحة', 'Page')} $currentPage'
                        : '${name(currentPlace.$1)} · ${currentPlace.$2} · ${_label('صفحة', 'Page')} $currentPage',
                  ),
                  onTap: () {
                    if (currentPlace == null) {
                      openPage(currentPage);
                    } else {
                      openAyah(currentPlace.$1, currentPlace.$2);
                    }
                  },
                ),
                TabBar(
                  tabs: [
                    Tab(text: _label('السور', 'Surahs')),
                    Tab(text: _label('الأجزاء', 'Parts')),
                    Tab(text: _label('العلامات', 'Bookmarks')),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      StatefulBuilder(
                        builder: (context, update) => Column(
                          children: [
                            TextButton.icon(
                              icon: const Icon(Icons.sort),
                              label: Text(
                                alphabetical
                                    ? _label('ترتيب أبجدي', 'Alphabetical')
                                    : _label('ترتيب المصحف', 'Quran order'),
                              ),
                              onPressed: () => update(() {
                                alphabetical = !alphabetical;
                                surahs.sort(
                                  alphabetical
                                      ? (a, b) => name(a).compareTo(name(b))
                                      : (a, b) => a.compareTo(b),
                                );
                              }),
                            ),
                            Expanded(
                              child: ListView.builder(
                                itemCount: surahs.length,
                                itemBuilder: (context, index) {
                                  final surah = surahs[index];
                                  final page = provider.getPageForAyah(
                                    surah,
                                    1,
                                  );
                                  return ListTile(
                                    selected: surah == _effectiveSurah,
                                    leading: Text('$surah'),
                                    title: Text(name(surah)),
                                    subtitle: page == null
                                        ? null
                                        : Text(
                                            '${_label('صفحة', 'Page')} $page',
                                          ),
                                    onTap: page == null
                                        ? null
                                        : () => openPage(page),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      ListView.builder(
                        itemCount: 30,
                        itemBuilder: (context, index) {
                          final part = index + 1;
                          final start = provider.isReady
                              ? provider.atlas.juz(part)
                              : null;
                          if (start == null) return const SizedBox.shrink();
                          return ExpansionTile(
                            key: PageStorageKey(('reader-part', part)),
                            initiallyExpanded: part == currentPart,
                            title: Text('${_label('الجزء', 'Part')} $part'),
                            subtitle: Text(
                              '${name(start.surah)} · ${start.ayah}',
                            ),
                            children: [
                              for (var quarter = 0; quarter < 8; quarter++)
                                if (provider.atlas.rubuAlHizb(
                                      index * 8 + quarter + 1,
                                    )
                                    case final location?)
                                  ListTile(
                                    leading: quarter % 4 == 0
                                        ? Text(
                                            '${_label('الحزب', 'Hizb')} ${index * 2 + quarter ~/ 4 + 1}',
                                          )
                                        : const Icon(Icons.circle, size: 6),
                                    title: Text(
                                      '${name(location.surah)} · ${location.ayah}',
                                    ),
                                    subtitle: Text(
                                      '${_label('صفحة', 'Page')} ${location.page}',
                                    ),
                                    onTap: () =>
                                        openAyah(location.surah, location.ayah),
                                  ),
                            ],
                          );
                        },
                      ),
                      if (bookmarks.isEmpty)
                        Center(
                          child: Text(
                            _label('لا توجد علامات', 'No bookmarks yet'),
                          ),
                        )
                      else
                        ListView(
                          children: [
                            for (final page in bookmarks)
                              ListTile(
                                title: Text('${_label('صفحة', 'Page')} $page'),
                                onTap: () => openPage(page),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Future<void> _showMistakes() async {
    final target = await showModalBottomSheet<(int, int)>(
      context: context,
      backgroundColor: const Color(0xfff7fcfa),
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

  Future<void> _showTools(
    VoidCallback onHideControls,
  ) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xfff7fcfa),
    constraints: const BoxConstraints(maxWidth: 560),
    showDragHandle: true,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<AppLanguage>(
          valueListenable: AppState.instance.languageNotifier,
          builder: (context, language, _) => ListTile(
            leading: const Icon(Icons.language),
            title: Text(_label('لغة الواجهة', 'Interface language')),
            trailing: DropdownButton<AppLanguage>(
              value: language,
              items: const [
                DropdownMenuItem(value: AppLanguage.ar, child: Text('العربية')),
                DropdownMenuItem(value: AppLanguage.en, child: Text('English')),
              ],
              onChanged: (value) {
                if (value != null) AppState.instance.setLanguage(value);
              },
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.mic_none),
          title: Text(_label('البحث الصوتي', 'Voice search')),
          enabled: !widget.isRecording,
          onTap: () {
            Navigator.pop(sheet);
            widget.onVoiceSearchToggle();
          },
        ),
        ListTile(
          leading: const Icon(Icons.tune),
          title: Text(_label('أحكام التجويد', 'Tajweed settings')),
          onTap: () {
            Navigator.pop(sheet);
            DialogService.showTajweedSettings(context);
          },
        ),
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
                  return LinearProgressIndicator(
                    value:
                        (page - first + 1).clamp(1, last - first + 1) /
                        (last - first + 1),
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(3),
                    color: const Color(0xff0b8a57),
                    backgroundColor: const Color(0xffe2ece7),
                    semanticsLabel: _label(
                      'موضع الصفحة في السورة',
                      'Page position in Surah',
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );

  Widget _headerControls(AppState app, int page, VoidCallback onHideControls) =>
      Row(
        children: [
          Expanded(
            child: TextButton(
              onPressed: _showIndex,
              style: TextButton.styleFrom(
                alignment: AlignmentDirectional.centerStart,
              ),
              child: ValueListenableBuilder<int>(
                valueListenable: _surahNotifier,
                builder: (context, surah, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.isArabic
                          ? QuranMetadata.getSurahNameArabic(surah)
                          : QuranMetadata.getSurahNameEnglish(surah),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xff14251d),
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _pageMetadata(page),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xff62736a),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: _label('إضافة علامة', 'Toggle bookmark'),
            icon: Icon(
              _bookmarks.contains(page)
                  ? Icons.bookmark
                  : Icons.bookmark_outline,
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
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => ReaderSearch(
                  isArabic: app.isArabic,
                  onPage: _goToPage,
                  onSelect: (surah, ayah) {
                    MushafProvider.instance.syncPositionAndPage(surah, ayah);
                  },
                ),
              ),
            ),
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: _label('الإعدادات', 'Settings'),
            onPressed: () => _showTools(onHideControls),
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

  Widget _footer(AppState app) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<DockNotice?>(
          valueListenable: widget.dockNoticeListenable,
          builder: (context, notice, _) => SizedBox(
            height: 24,
            child: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  Expanded(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: widget.waitingForTracking,
                      builder: (context, waiting, _) => Text(
                        notice != null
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
                  if (widget.isRecording)
                    const ExcludeSemantics(child: ReaderElapsedTime()),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 240),
                height: 56,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xff20bf91),
                      Color(0xff087c5c),
                      Color(0xff00634c),
                    ],
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33047857),
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () {
                    app.dismissBanner();
                    if (widget.isVoiceSearching) {
                      widget.onVoiceSearchToggle();
                    } else {
                      widget.onToggleRecord();
                    }
                  },
                  icon: Icon(
                    widget.isRecording || widget.isVoiceSearching
                        ? Icons.stop_rounded
                        : Icons.mic_none,
                  ),
                  label: Text(
                    widget.isLoadingEngine
                        ? _label('جارٍ التجهيز', 'Preparing')
                        : widget.isRecording || widget.isVoiceSearching
                        ? _label('إيقاف', 'Stop')
                        : _label('ابدأ التلاوة', 'Start reciting'),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: const Color(0xffedf0f3),
              ),
              child: SizedBox(
                height: 56,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ValueListenableBuilder<bool>(
                      valueListenable: app.blurModeNotifier,
                      builder: (context, hidden, _) => IconButton(
                        tooltip: _label(
                          'إخفاء أو إظهار النص',
                          'Hide or reveal text',
                        ),
                        onPressed: app.toggleBlurMode,
                        icon: Icon(
                          hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: widget.controller.mistakeRevision,
                      builder: (context, _, _) {
                        final count = widget.controller.takeMistakes.values
                            .where((corrected) => !corrected)
                            .length;
                        return TextButton.icon(
                          onPressed: _showMistakes,
                          label: Text(_label('الأخطاء', 'Mistakes')),
                          icon: Badge(
                            isLabelVisible: count > 0,
                            label: Text('$count'),
                            child: const Icon(
                              Icons.description_outlined,
                              size: 20,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: app.languageNotifier,
      builder: (context, _, _) => Directionality(
        textDirection: app.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ReaderShell(
              header: (onHideControls) => _header(app, onHideControls),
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
  }
}
