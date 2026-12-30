import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quran_tarteel/quran_tarteel.dart' show VoiceSearchResult;

import '../../core/app_state.dart';
import '../../mushaf/mushaf_provider.dart';
import '../widgets/dialogs/voice_search_dialog.dart'
    show VoiceSearchVersePreview;
import '../theme/tokens.dart';
import 'reader_shell.dart';
import 'reader_verse_index.dart';

typedef ReaderSearchVoice = ({
  ValueListenable<bool> active,
  ValueListenable<bool> preparing,
  ValueListenable<VoiceSearchResult?> results,
  Future<bool> Function() start,
  AsyncCallback finish,
  AsyncCallback cancel,
});

typedef _SelectAyah =
    void Function(int surah, int ayah, {required bool fromVoice});

Future<void> showReaderSearch(
  BuildContext context, {
  required bool isArabic,
  required ReaderSearchVoice? voice,
  required bool startWithVoice,
  required ValueChanged<int> onPage,
  required _SelectAyah onSelect,
}) => showGeneralDialog<void>(
  context: context,
  barrierColor: const Color(0xffe7e7ea),
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200),
  transitionBuilder: (context, animation, _, child) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final progress = Curves.easeOut.transform(animation.value);
      return Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, 40 * (1 - progress)),
          child: child,
        ),
      );
    },
  ),
  pageBuilder: (context, _, _) => LayoutBuilder(
    builder: (context, viewport) => Center(
      child: SizedBox(
        width: ReaderShell.readerWidth(viewport.maxWidth, viewport.maxHeight),
        child: ReaderSearch(
          isArabic: isArabic,
          voice: voice,
          startWithVoice: startWithVoice,
          onPage: onPage,
          onSelect: onSelect,
        ),
      ),
    ),
  ),
);

class ReaderSearch extends StatefulWidget {
  const ReaderSearch({
    super.key,
    required this.isArabic,
    required this.onSelect,
    required this.onPage,
    this.voice,
    this.startWithVoice = false,
  });

  final bool isArabic;
  final _SelectAyah onSelect;
  final ValueChanged<int> onPage;
  final ReaderSearchVoice? voice;
  final bool startWithVoice;

  @override
  State<ReaderSearch> createState() => _ReaderSearchState();
}

class _ReaderSearchState extends State<ReaderSearch> {
  static final _arabic = RegExp(r'[\u0621-\u064a]');
  static Future<({ReaderVerseIndex index, bool incomplete})>? _index;
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final _voiceChanges = Listenable.merge([
    widget.voice?.active,
    widget.voice?.preparing,
    widget.voice?.results,
  ]);
  final _chapters = <int>[];
  final _results = <ReaderVerseResult>[];
  Timer? _debounce;
  int _generation = 0;
  bool _working = false;
  bool _unavailable = false;
  int? _pageResult;
  int _visibleLimit = 30;
  bool _voiceMode = false;
  bool _voicePending = false;
  bool _voiceUnavailable = false;
  int _voiceAttempt = 0;

  String _label(String ar, String en) => widget.isArabic ? ar : en;
  String _number(int n) =>
      widget.isArabic ? QuranTypography.toArabicDigits(n) : '$n';
  String _name(int surah) => _label(
    QuranMetadata.getSurahNameArabic(surah),
    QuranMetadata.getSurahNameEnglish(surah),
  );
  String _page(int page) => '${_label('صفحة', 'Page')} ${_number(page)}';
  String _ayah(int ayah) => '${_label('آية', 'Verse')} ${_number(ayah)}';

  @override
  void initState() {
    super.initState();
    MushafProvider.instance.readiness.addListener(_refreshPageDetails);
    if (widget.startWithVoice && widget.voice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_toggleVoice());
      });
    }
  }

  @override
  void dispose() {
    MushafProvider.instance.readiness.removeListener(_refreshPageDetails);
    _leaveVoice();
    _generation++;
    _debounce?.cancel();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refreshPageDetails() => setState(() {});

  String _normalize(String text) => ReaderVerseIndex.normalize(text);

  void _queryChanged(String input) {
    _leaveVoice();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    final query = _normalize(input).replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (match) => '${match[0]!.codeUnitAt(0) & 15}',
    );
    final number = int.tryParse(query);
    final generation = ++_generation;
    _debounce?.cancel();
    setState(() {
      _chapters.clear();
      _results.clear();
      _pageResult = number != null && QuranMetadata.isValidPage(number)
          ? number
          : null;
      _visibleLimit = 30;
      _unavailable = false;
      _working = query.isNotEmpty && number == null;
    });
    if (_working) {
      _debounce = Timer(const Duration(milliseconds: 120), () {
        unawaited(_search(query, generation));
      });
    }
  }

  Future<void> _search(String query, int generation) async {
    final provider = MushafProvider.instance;
    try {
      if (!mounted || generation != _generation) return;
      final chapters = <int>[];
      final results = <ReaderVerseResult>[];
      for (var surah = 1; surah <= 114; surah++) {
        final name = QuranMetadata.getSurahNameArabic(surah);
        final english = QuranMetadata.getSurahNameEnglish(surah);
        if (_normalize(name).contains(query) ||
            _normalize(english).contains(query)) {
          chapters.add(surah);
          if (chapters.length == 6) break;
        }
      }
      final coordinate = RegExp(r'^(\d+):(\d+)$').firstMatch(query);
      if (coordinate != null) {
        final surah = int.tryParse(coordinate.group(1)!);
        final ayah = int.tryParse(coordinate.group(2)!);
        if (surah != null &&
            ayah != null &&
            QuranMetadata.isValidSurah(surah) &&
            QuranMetadata.isValidAyah(surah, ayah)) {
          results.add((surah: surah, ayah: ayah, text: ''));
        }
      }
      setState(() {
        _chapters.addAll(chapters);
        _results.addAll(results);
      });
      final searchesVerses = query.length >= 2 && _arabic.hasMatch(query);
      if (!searchesVerses && chapters.isEmpty && results.isEmpty) return;
      if (!provider.isReady) await provider.loadData();
      if (!mounted || generation != _generation) return;
      if (!provider.isReady) {
        _unavailable = true;
        return;
      }
      if (!searchesVerses) return;
      final pending = _index ??= _loadIndex(provider);
      final ready = await pending;
      if (ready.incomplete && identical(_index, pending)) _index = null;
      if (!mounted || generation != _generation) return;
      _unavailable = ready.incomplete;
      setState(() => _results.addAll(ready.index.search(query, limit: 400)));
    } catch (_) {
      if (mounted && generation == _generation) _unavailable = true;
    } finally {
      if (mounted && generation == _generation)
        setState(() => _working = false);
    }
  }

  void _openPage(int number) {
    Navigator.pop(context);
    widget.onPage(number);
  }

  void _openVerse(int surah, int ayah, {bool fromVoice = false}) {
    if (!fromVoice && !MushafProvider.instance.isReady) return;
    Navigator.pop(context);
    widget.onSelect(surah, ayah, fromVoice: fromVoice);
  }

  int? _chapterPage(int surah) =>
      MushafProvider.instance.getPageForAyah(surah, 1);

  void _openChapter(int surah) {
    _openVerse(surah, 1);
  }

  void _submit() {
    if (_voiceMode) return;
    if (_pageResult case final page?) {
      _openPage(page);
    } else if (_chapters.firstOrNull case final surah?) {
      _openChapter(surah);
    } else if (_results.firstOrNull case final result?) {
      _openVerse(result.surah, result.ayah);
    }
  }

  void _leaveVoice() {
    if (!_voiceMode) return;
    _voiceMode = false;
    _voicePending = false;
    _voiceAttempt++;
    unawaited(widget.voice!.cancel());
  }

  Future<void> _toggleVoice() async {
    final voice = widget.voice;
    if (voice == null || _voicePending) return;
    if (_voiceMode && voice.active.value) {
      await voice.finish();
      return;
    }
    _focus.unfocus();
    _generation++;
    _debounce?.cancel();
    final attempt = ++_voiceAttempt;
    setState(() {
      _voiceMode = true;
      _voicePending = true;
      _voiceUnavailable = false;
      _working = false;
    });
    var started = false;
    try {
      started = await voice.start();
    } finally {
      if (mounted && attempt == _voiceAttempt) {
        setState(() {
          _voicePending = false;
          _voiceUnavailable = !started;
        });
      }
    }
  }

  static Future<({ReaderVerseIndex index, bool incomplete})> _loadIndex(
    MushafProvider provider,
  ) async {
    final index = ReaderVerseIndex();
    var incomplete = false;
    for (var number = 1; number <= provider.atlas.pages; number++) {
      try {
        final page = await provider.getPage(number);
        if (page == null || page.isDisposed) {
          incomplete = true;
          continue;
        }
        for (final word in page.words) {
          if (word.surah < 1 || word.ayah < 1 || word.word < 1) continue;
          index.addWord(word.surah, word.ayah, word.word, word.text);
        }
      } catch (_) {
        incomplete = true;
      }
      await Future<void>.delayed(Duration.zero);
    }
    return (index: index, incomplete: incomplete);
  }

  static const _surface = AppBrand.surface;
  static const _ink = AppBrand.ink;
  static const _muted = AppBrand.muted;
  static const _accent = AppBrand.accent;
  static const _control = AppBrand.control;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leaveVoice();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.pop(context),
        },
        child: Scaffold(
          backgroundColor: _surface,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: AnimatedBuilder(
                animation: _voiceChanges,
                builder: (context, _) => Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: _label('رجوع', 'Back'),
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.chevron_left),
                          constraints: const BoxConstraints.tightFor(
                            width: 44,
                            height: 44,
                          ),
                          color: _muted,
                          style: IconButton.styleFrom(
                            backgroundColor: _control,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Semantics(
                          header: true,
                          child: Text(
                            _label('بحث', 'Search'),
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _field(),
                    const SizedBox(height: 16),
                    Expanded(
                      child: Scrollbar(
                        controller: _scroll,
                        scrollbarOrientation: widget.isArabic
                            ? ScrollbarOrientation.left
                            : ScrollbarOrientation.right,
                        child: CustomScrollView(
                          controller: _scroll,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          slivers: _voiceMode
                              ? _voiceResults()
                              : _textResults(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _field() {
    final hint = _label(
      'سورة، رقم صفحة، أو كلمات من آية',
      'A chapter, a page number, or words of a verse',
    );
    final listening = _voiceMode && widget.voice?.active.value == true;
    return ListenableBuilder(
      listenable: _focus,
      builder: (context, _) => Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white,
          border: Border.all(
            color: _focus.hasFocus ? AppBrand.accent : AppBrand.border,
          ),
          boxShadow: [
            BoxShadow(
              color: _focus.hasFocus
                  ? AppBrand.accent.withValues(alpha: AppStateLayer.pressed)
                  : AppBrand.ink.withValues(alpha: 0.05),
              spreadRadius: _focus.hasFocus ? 2 : 0,
              blurRadius: _focus.hasFocus ? 0 : 3,
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Icon(Icons.search, size: 20, color: _muted),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _input,
                focusNode: _focus,
                autofocus: !widget.startWithVoice,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                enableSuggestions: false,
                onTap: () {
                  if (_voiceMode) _queryChanged(_input.text);
                },
                onChanged: _queryChanged,
                onSubmitted: (_) => _submit(),
                style: const TextStyle(fontSize: 16, color: _ink),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: const TextStyle(color: _muted, fontSize: 14),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            if (_input.text.trim().isNotEmpty)
              IconButton(
                tooltip: _label('مسح', 'Clear'),
                icon: const Icon(Icons.close, size: 18),
                color: _muted,
                onPressed: () {
                  _input.clear();
                  _queryChanged('');
                  _focus.unfocus();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
                      _focus.requestFocus();
                    }
                  });
                },
              ),
            IconButton(
              tooltip: widget.voice == null
                  ? _label(
                      'البحث الصوتي غير متاح الآن',
                      'Voice search unavailable',
                    )
                  : _voicePending
                  ? _label('إلغاء البحث الصوتي', 'Cancel voice search')
                  : listening
                  ? _label('إيقاف البحث الصوتي', 'Stop voice search')
                  : _label('البحث الصوتي', 'Voice search'),
              onPressed: widget.voice == null
                  ? null
                  : _voicePending
                  ? () => _queryChanged(_input.text)
                  : _toggleVoice,
              color: _accent,
              style: IconButton.styleFrom(
                backgroundColor: listening ? AppBrand.selection : null,
              ),
              icon: Icon(
                listening || _voicePending
                    ? Icons.stop_rounded
                    : Icons.mic_none,
                size: 21,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _note(String text, {bool loading = false}) => SliverToBoxAdapter(
    child: Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            if (loading)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _accent,
                  ),
                ),
              ),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 14, height: 1.65),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _heading(String text, {VoidCallback? seeAll}) => SliverToBoxAdapter(
    child: Container(
      padding: EdgeInsets.symmetric(
        horizontal: 8,
        vertical: seeAll == null ? 12 : 0,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xffdce8e1))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ),
          ),
          if (seeAll != null)
            TextButton(
              onPressed: seeAll,
              child: Text(_label('عرض الكل', 'See all')),
            ),
        ],
      ),
    ),
  );

  Widget _card(
    String title,
    String subtitle,
    VoidCallback? open, {
    Widget? preview,
  }) {
    final radius = BorderRadius.circular(16);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: radius,
        child: InkWell(
          onTap: open,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
                if (preview != null) ...[const SizedBox(height: 8), preview],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _pageDetails(int page) {
    final provider = MushafProvider.instance;
    if (!provider.isReady) return '';
    final start = provider.atlas.pageRange(page)?.first;
    if (start == null) return '';
    final juz = provider.atlas.juzOf(start.$1, start.$2);
    return [
      _name(start.$1),
      if (juz != null) '${_label('الجزء', 'Juz')} ${_number(juz)}',
    ].join(' · ');
  }

  List<Widget> _textResults() {
    if (_input.text.trim().isEmpty) {
      return [
        _note(
          _label(
            'ابحث عن سورة باسمها، أو صفحة برقمها، أو آية ببعض كلماتها.',
            'Find a chapter by its name, a page by its number, or a verse by some of its words.',
          ),
        ),
      ];
    }
    return [
      if (_pageResult case final page?) ...[
        _heading(_label('الصفحة', 'Page')),
        SliverToBoxAdapter(
          child: _card(_page(page), _pageDetails(page), () => _openPage(page)),
        ),
      ],
      if (_chapters.isNotEmpty) ...[
        _heading(_label('السور', 'Chapter')),
        SliverList.builder(
          itemCount: _chapters.length,
          itemBuilder: (context, index) {
            final surah = _chapters[index];
            final page = _chapterPage(surah);
            final count = QuranMetadata.getAyahCount(surah);
            final verses = _label(
              count >= 3 && count <= 10 ? 'آيات' : 'آية',
              'Verses',
            );
            return _card(
              _name(surah),
              [
                if (page != null) _page(page),
                '${_number(count)} $verses',
              ].join(' · '),
              page == null ? null : () => _openChapter(surah),
            );
          },
        ),
      ],
      if (_results.isNotEmpty) ...[
        _heading(
          '${_label('الآيات', 'Verses')} (${_number(_results.length)}${_results.length >= 400 ? '+' : ''})',
          seeAll: _results.length > _visibleLimit
              ? () => setState(() => _visibleLimit = _results.length)
              : null,
        ),
        SliverList.builder(
          itemCount: _results.length.clamp(0, _visibleLimit),
          itemBuilder: (context, index) {
            final verse = _results[index];
            return _card(
              _name(verse.surah),
              _ayah(verse.ayah),
              MushafProvider.instance.isReady
                  ? () => _openVerse(verse.surah, verse.ayah)
                  : null,
              preview: verse.text.isEmpty
                  ? null
                  : Text(
                      verse.text,
                      textDirection: TextDirection.rtl,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 17,
                        height: 1.8,
                      ),
                    ),
            );
          },
        ),
      ],
      if (_working)
        _note(_label('جارٍ تجهيز البحث…', 'Preparing search…'), loading: true)
      else if (_unavailable) ...[
        _note(_label('بعض الصفحات غير متاحة', 'Some pages were unavailable')),
        TextButton(
          onPressed: () => _queryChanged(_input.text),
          child: Text(_label('إعادة المحاولة', 'Retry')),
        ),
      ] else if (_pageResult == null && _chapters.isEmpty && _results.isEmpty)
        _note(_label('لا توجد نتائج', 'No results')),
    ];
  }

  List<Widget> _voiceResults() {
    final voice = widget.voice!;
    final candidates = _voicePending || _voiceUnavailable
        ? null
        : voice.results.value?.candidates;
    return [
      if (_voiceUnavailable)
        _note(
          _label(
            'تعذّر بدء البحث الصوتي. حاول مرة أخرى.',
            'Could not start voice search. Try again.',
          ),
        )
      else if (_voicePending || voice.preparing.value)
        _note(
          _label('جارٍ تجهيز البحث الصوتي…', 'Preparing voice search…'),
          loading: true,
        )
      else if (voice.active.value)
        _note(
          _label(
            'جارٍ الاستماع… اقرأ كلمات من آية.',
            'Listening… recite a few words from a verse.',
          ),
        )
      else if (candidates == null || candidates.isEmpty)
        _note(
          _label(
            'لم يُعثر على آية مطابقة. حاول مرة أخرى.',
            'No matching verse. Try again.',
          ),
        ),
      if (candidates != null && candidates.isNotEmpty) ...[
        _heading(_label('نتائج البحث الصوتي', 'Voice search results')),
        SliverList.builder(
          itemCount: candidates.length,
          itemBuilder: (context, index) {
            final match = candidates[index];
            return _card(
              _name(match.surah),
              _ayah(match.ayah),
              () async {
                if (_voicePending) return;
                setState(() => _voicePending = true);
                final attempt = _voiceAttempt;
                await voice.cancel();
                if (!mounted || attempt != _voiceAttempt) return;
                _voiceMode = false;
                _openVerse(match.surah, match.ayah, fromVoice: true);
              },
              preview: VoiceSearchVersePreview(
                match: match,
                colors: AppState.instance.colors,
              ),
            );
          },
        ),
      ],
    ];
  }
}
