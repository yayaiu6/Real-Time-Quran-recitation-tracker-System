import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../mushaf/mushaf_provider.dart';

import 'reader_verse_index.dart';

class ReaderSearch extends StatefulWidget {
  const ReaderSearch({
    super.key,
    required this.isArabic,
    required this.onSelect,
    required this.onPage,
  });

  final bool isArabic;
  final void Function(int surah, int ayah) onSelect;
  final ValueChanged<int> onPage;

  @override
  State<ReaderSearch> createState() => _ReaderSearchState();
}

class _ReaderSearchState extends State<ReaderSearch> {
  static final _arabic = RegExp(r'[\u0621-\u064a]');
  static Future<({ReaderVerseIndex index, bool incomplete})>? _index;
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _results = <ReaderVerseResult>[];
  Timer? _debounce;
  int _generation = 0;
  bool _working = false;
  bool _unavailable = false;
  int? _pageResult;
  int _visibleLimit = 30;

  String _label(String ar, String en) => widget.isArabic ? ar : en;

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _normalize(String text) => ReaderVerseIndex.normalize(text);

  void _queryChanged(String input) {
    final query = _normalize(input).replaceAllMapped(
      RegExp(r'[\u0660-\u0669\u06f0-\u06f9]'),
      (match) => '${match[0]!.codeUnitAt(0) & 15}',
    );
    final number = int.tryParse(query);
    final generation = ++_generation;
    _debounce?.cancel();
    setState(() {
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
      if (!provider.isReady) await provider.loadData();
      if (!mounted || generation != _generation) return;
      final results = <ReaderVerseResult>[];
      for (var surah = 1; surah <= 114; surah++) {
        final name = QuranMetadata.getSurahNameArabic(surah);
        final english = QuranMetadata.getSurahNameEnglish(surah);
        if (_normalize(name).contains(query) ||
            _normalize(english).contains(query)) {
          results.add((surah: surah, ayah: 1, text: _label(name, english)));
          if (results.length == 6) break;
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
          results.add((surah: surah, ayah: ayah, text: '$surah:$ayah'));
        }
      }
      setState(() => _results.addAll(results));
      if (query.length < 2 || !_arabic.hasMatch(query)) return;
      final ready = await (_index ??= _loadIndex(provider));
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

  void _openVerse(ReaderVerseResult result) {
    Navigator.pop(context);
    widget.onSelect(result.surah, result.ayah);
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

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff7fcfa),
    appBar: AppBar(title: Text(_label('البحث في القرآن', 'Search the Quran'))),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _input,
            focusNode: _focus,
            autofocus: true,
            onChanged: _queryChanged,
            onSubmitted: (_) {
              final page = _pageResult;
              if (page != null) {
                _openPage(page);
              } else if (_results.isNotEmpty) {
                _openVerse(_results.first);
              }
            },
            decoration: InputDecoration(
              hintText: _label('صفحة أو سورة أو آية', 'Page, Surah or verse'),
              suffixIcon: IconButton(
                tooltip: _label('مسح', 'Clear'),
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _input.clear();
                  _queryChanged('');
                  _focus.requestFocus();
                },
              ),
            ),
          ),
        ),
        if (_working) const LinearProgressIndicator(),
        if (!_working && _unavailable)
          Text(_label('بعض الصفحات غير متاحة', 'Some pages were unavailable')),
        if (!_working &&
            _results.isEmpty &&
            _pageResult == null &&
            _input.text.trim().isNotEmpty)
          Text(_label('لا توجد نتائج', 'No results')),
        if (_input.text.trim().isEmpty)
          Text(
            _label(
              'ابحث برقم الصفحة أو اسم السورة أو نص الآية',
              'Search by page number, Surah name, or verse text',
            ),
          ),
        if (_pageResult case final page?)
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: Text('${_label('صفحة', 'Page')} $page'),
            onTap: () => _openPage(page),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: _results.length > _visibleLimit
                ? _visibleLimit + 1
                : _results.length,
            itemBuilder: (context, index) {
              if (index == _visibleLimit) {
                return TextButton(
                  onPressed: () =>
                      setState(() => _visibleLimit = _results.length),
                  child: Text(_label('عرض الكل', 'See all')),
                );
              }
              final result = _results[index];
              return ListTile(
                title: Text(
                  result.text,
                  textDirection: _arabic.hasMatch(result.text)
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                ),
                subtitle: Text('${result.surah}:${result.ayah}'),
                onTap: () => _openVerse(result),
              );
            },
          ),
        ),
      ],
    ),
  );
}
