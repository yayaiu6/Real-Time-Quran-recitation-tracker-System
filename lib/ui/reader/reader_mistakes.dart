import 'package:flutter/material.dart';
import 'package:quran_tarteel/quran_tarteel.dart';

import '../../core/app_state.dart';
import '../../core/highlighting_controller.dart';
import '../../mushaf/mushaf_provider.dart';
import 'mistake_explanation.dart';

typedef _Entry = ({int surah, int ayah, int word});

class ReaderMistakes extends StatefulWidget {
  const ReaderMistakes({
    super.key,
    required this.controller,
    required this.isArabic,
    required this.isReciting,
    this.repository,
    this.focusedWord,
  });

  final HighlightingController controller;
  final bool isArabic;
  final bool Function() isReciting;
  final QuranRepository? repository;
  final _Entry? focusedWord;

  @override
  State<ReaderMistakes> createState() => _ReaderMistakesState();
}

class _ReaderMistakesState extends State<ReaderMistakes> {
  final _verses = <(int, int), Future<Map<int, String>>>{};
  final _possibleWords = <(int, String?, String?), Future<String?>>{};

  String _label(String ar, String en) => widget.isArabic ? ar : en;
  String _number(int value) => widget.isArabic
      ? QuranTypography.toArabicDigits(value)
      : MaterialLocalizations.of(context).formatDecimal(value);

  String _place(int surah, int ayah) =>
      '${_label(QuranMetadata.getSurahNameArabic(surah), QuranMetadata.getSurahNameEnglish(surah))} ${_number(ayah)}';

  Future<Map<int, String>> _loadVerse(int surah, int ayah) async {
    final provider = MushafProvider.instance;
    if (!provider.isReady) await provider.loadData();
    final first = provider.getPageForAyah(surah, ayah);
    if (first == null) return {};
    final words = <int, String>{};
    for (var number = first; QuranMetadata.isValidPage(number); number++) {
      final page = await provider.getPage(number);
      if (page == null || page.isDisposed) break;
      for (final word in page.words) {
        if (word.surah == surah && word.ayah == ayah && word.word > 0) {
          words[word.word - 1] = word.text;
        }
      }
      final range = provider.atlas.pageRange(number);
      if (range?.last != (surah, ayah)) break;
    }
    return words;
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
    child: _buildSheet(),
  );

  Widget _buildSheet() => SafeArea(
    child: ValueListenableBuilder<int>(
      valueListenable: widget.controller.mistakeRevision,
      builder: (context, _, _) {
        final controller = widget.controller;
        final entries = controller.takeMistakes;
        final sorted = entries.keys.toList()
          ..sort(
            (a, b) => HighlightingController.compareWords(
              (a.surah, a.ayah, a.word),
              (b.surah, b.ayah, b.word),
            ),
          );
        final groups = <List<_Entry>>[];
        final counts = [0, 0, 0];
        for (final entry in sorted) {
          final detail = controller.mistakeDetails(
            entry.surah,
            entry.ayah,
            entry.word,
          )!;
          final corrected = entries[entry]!;
          final tajweed =
              detail.verdict == WordEvaluationVerdict.tajweedWarning;
          counts[corrected
              ? 2
              : tajweed
              ? 1
              : 0]++;
          final previous = groups.isEmpty ? null : groups.last.last;
          if (!tajweed &&
              !detail.mismatch &&
              previous != null &&
              previous.surah == entry.surah &&
              previous.ayah == entry.ayah &&
              previous.word + 1 == entry.word &&
              entries[previous] == corrected) {
            final previousDetail = controller.mistakeDetails(
              previous.surah,
              previous.ayah,
              previous.word,
            )!;
            if (previousDetail.verdict == WordEvaluationVerdict.skipped &&
                !previousDetail.mismatch) {
              groups.last.add(entry);
              continue;
            }
          }
          groups.add([entry]);
        }
        final focused = widget.focusedWord;
        if (focused != null) {
          final index = groups.indexWhere((group) => group.contains(focused));
          if (index > 0) groups.insert(0, groups.removeAt(index));
        }
        final range = controller.mistakeRange;
        final started = range != null || widget.isReciting();
        final labels = [
          _label('أخطاء الكلمات', 'Word mistakes'),
          _label('التجويد', 'Tajweed'),
          _label('صُحّحت', 'Corrected'),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(_label('الأخطاء', 'Mistakes')),
              trailing: IconButton(
                tooltip: _label('إغلاق', 'Close'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                _label(
                  'قد يخطئ التقييم الآلي للتجويد، وهو لا يُغني عن معلّم متقن.',
                  'Automatic Tajweed feedback can be wrong. It does not replace a qualified teacher.',
                ),
              ),
            ),
            if (range != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Text(
                      '${_place(range.first.$1, range.first.$2)} — ${_place(range.last.$1, range.last.$2)}',
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (var i = 0; i < counts.length; i++)
                          if (counts[i] > 0)
                            _badge(
                              '${labels[i]} ${_number(counts[i])}',
                              const Color(0xff28604d),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            if (groups.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  started
                      ? _label('لا توجد أخطاء حتى الآن', 'No mistakes so far')
                      : _label(
                          'ابدأ التلاوة، وستظهر أخطاؤك هنا.',
                          'Start reciting, and your mistakes will show here.',
                        ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  itemCount: groups.length,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    return _card(group, entries[group.first]!);
                  },
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _card(List<_Entry> group, bool corrected) {
    final first = group.first;
    final detail = widget.controller.mistakeDetails(
      first.surah,
      first.ayah,
      first.word,
    )!;
    final tajweed = detail.verdict == WordEvaluationVerdict.tajweedWarning;
    final title = tajweed
        ? _label('تنبيه تجويد', 'Tajweed warning')
        : detail.mismatch
        ? _label('كلمة غير مطابقة', 'Wrong word')
        : group.length == 1
        ? _label('كلمة متجاوزة', 'Skipped word')
        : _label('كلمات متجاوزة', 'Skipped words');
    final color = corrected
        ? const Color(0xff087c5c)
        : tajweed
        ? const Color(0xff895b0b)
        : const Color(0xff963824);
    final verse = _verse(first.surah, first.ayah);
    final theme = Theme.of(context).textTheme;
    final place = _place(first.surah, first.ayah);
    return Semantics(
      container: true,
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xffdce8e1)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    place,
                    style: theme.labelLarge?.copyWith(
                      color: const Color(0xff425a50),
                    ),
                  ),
                  if (corrected) _badge(_label('صُحّحت', 'Corrected'), color),
                ],
              ),
              const SizedBox(height: 5),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FutureBuilder<Map<int, String>>(
                future: verse,
                builder: (context, snapshot) {
                  final words = snapshot.data ?? const <int, String>{};
                  final target = [
                    for (final entry in group)
                      if (words[entry.word] case final word?) word,
                  ].join(' ');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (words.isEmpty)
                        Text(
                          snapshot.connectionState != ConnectionState.done
                              ? _label(
                                  'جارٍ تحميل سياق الآية…',
                                  'Loading verse context…',
                                )
                              : _label(
                                  'سياق الآية غير متاح',
                                  'Verse context unavailable',
                                ),
                          style: theme.bodySmall,
                        ),
                      if (detail.mismatch)
                        _mismatch(first, detail.heard, detail.expected, target)
                      else if (target.isNotEmpty)
                        _wordPanel(
                          _label('الصواب', 'Expected recitation'),
                          target,
                          true,
                        ),
                      if (detail.errors.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          _label('ما يحتاج إلى انتباه', 'What to listen for'),
                          style: theme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        for (final explanation
                            in detail.errors.map(_describeRule).toSet())
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              explanation,
                              style: theme.bodyMedium?.copyWith(height: 1.55),
                            ),
                          ),
                      ],
                      if (words.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _context(words, first.word, group.last.word, color),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () =>
                      Navigator.pop(context, (first.surah, first.ayah)),
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: Text(
                    _label('راجع الآية', 'Review ayah'),
                    semanticsLabel: _label(
                      'راجع الآية $place',
                      'Review ayah $place',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    ),
  );

  Widget _wordPanel(String label, String word, bool expected) => DecoratedBox(
    decoration: BoxDecoration(
      color: expected ? const Color(0xffeaf6ee) : const Color(0xfff7f1e7),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          Text(
            word,
            textDirection: TextDirection.rtl,
            textAlign: widget.isArabic ? TextAlign.right : TextAlign.left,
            style: TextStyle(
              fontFamily: 'cairo',
              fontSize: 25,
              fontWeight: FontWeight.w700,
              height: 1.6,
              color: expected
                  ? const Color(0xff174d37)
                  : const Color(0xff694414),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _context(Map<int, String> words, int first, int last, Color color) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xfff3f8f5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _label('موضعها في الآية', 'In the ayah'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              Text.rich(
                TextSpan(
                  children: [
                    if (first > 4) const TextSpan(text: '… '),
                    for (final entry in words.entries)
                      if (entry.key >= first - 4 && entry.key <= last + 4)
                        TextSpan(
                          text: '${entry.value} ',
                          style: entry.key >= first && entry.key <= last
                              ? TextStyle(
                                  backgroundColor: color.withValues(alpha: .14),
                                  color: color,
                                  fontWeight: FontWeight.w700,
                                )
                              : null,
                        ),
                    if (words.keys.any((word) => word > last + 4))
                      const TextSpan(text: '…'),
                  ],
                ),
                textDirection: TextDirection.rtl,
                style: const TextStyle(
                  fontFamily: 'cairo',
                  fontSize: 20,
                  height: 1.9,
                ),
              ),
            ],
          ),
        ),
      );

  Future<Map<int, String>> _verse(int surah, int ayah) =>
      _verses.putIfAbsent((surah, ayah), () => _loadVerse(surah, ayah));

  Widget _mismatch(
    _Entry entry,
    String? heard,
    String? expected,
    String written,
  ) {
    final repository = widget.repository;
    final candidate = repository == null
        ? null
        : _possibleWords.putIfAbsent(
            (entry.surah, heard, expected),
            () => possibleRecitedWord(
              repository: repository,
              surah: entry.surah,
              heard: heard,
              expected: expected,
              readWord: (key) async =>
                  (await _verse(key.surah, key.ayah))[key.word - 1],
            ),
          );
    return FutureBuilder<String?>(
      future: candidate,
      builder: (context, match) {
        final possible = match.data;
        final expectedLabel = _label('الصواب', 'Expected recitation');
        if (written.isNotEmpty &&
            possible != null &&
            possible != mistakeWordSpelling(written)) {
          final correct = _wordPanel(expectedLabel, written, true);
          final uncertain = _wordPanel(
            _label('الكلمة المحتملة', 'Possible recited word'),
            possible,
            false,
          );
          return LayoutBuilder(
            builder: (context, bounds) {
              if (bounds.maxWidth >= 360 &&
                  MediaQuery.textScalerOf(context).scale(16) <= 22) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: correct),
                    const SizedBox(width: 8),
                    Expanded(child: uncertain),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [correct, const SizedBox(height: 8), uncertain],
              );
            },
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (written.isNotEmpty) ...[
              _wordPanel(expectedLabel, written, true),
              const SizedBox(height: 8),
            ],
            Text(
              _label(
                'النطق لم يطابق الكلمة المحددة، ولم تتضح الكلمة المقروءة.',
                'The pronunciation did not match the highlighted word. The recited word could not be identified reliably.',
              ),
            ),
          ],
        );
      },
    );
  }

  String _describeRule(ReciterError error) {
    final rule = error.expectedRule;
    if (rule?.ruleType == TajweedRuleType.qalqalah) {
      return _label('القلقلة غير واضحة', 'Qalqalah was not heard clearly');
    }
    if (rule != null && rule.ruleType.isMadd) {
      final beats = rule.goldenLen;
      final issue = switch (error.durationStatus) {
        TajweedDurationStatus.underheld => _label(
          'المدّ أقصر من المطلوب.',
          'The Madd was too short.',
        ),
        TajweedDurationStatus.overheld => _label(
          'المدّ أطول من المطلوب.',
          'The Madd was too long.',
        ),
        _ => _label('راجع مقدار المدّ.', 'Review the length of the Madd.'),
      };
      return '$issue ${_label('المقدار المطلوب: $beats حركات.', 'Expected length: $beats beats.')}';
    }
    return switch (rule?.ruleType) {
      TajweedRuleType.ghunnah => _label(
        'راجع أداء الغنة في الكلمة المحددة.',
        'Review the nasal sound in the highlighted word.',
      ),
      TajweedRuleType.shaddah => _label(
        'راجع نطق الحرف المشدّد.',
        'Review how the doubled letter is pronounced.',
      ),
      TajweedRuleType.plainLetter => _label(
        'راجع طول صوت الحرف في الكلمة المحددة.',
        'Review the length of the letter sound in this word.',
      ),
      _ when error.errorType == ErrorCategory.tashkeel => _label(
        'إحدى الحركات لم تُنطَق كما في الكلمة المحددة.',
        'A vowel sound did not match the highlighted word.',
      ),
      _ => switch (error.speechErrorType) {
        SpeechErrorType.insert => _label(
          'سُمِع صوت زائد في الكلمة.',
          'An extra sound was detected in the word.',
        ),
        SpeechErrorType.delete => _label(
          'لم يتّضح أحد أصوات الكلمة.',
          'One of the expected sounds was not heard clearly.',
        ),
        SpeechErrorType.replace => _label(
          'أحد الأصوات لم يطابق النطق المتوقع.',
          'One sound did not match the expected pronunciation.',
        ),
      },
    };
  }
}
