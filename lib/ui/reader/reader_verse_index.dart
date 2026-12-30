typedef ReaderVerseResult = ({int surah, int ayah, String text});

class ReaderVerseIndex {
  static final _marks = RegExp(
    r'[\u0610-\u061a\u064b-\u065f\u0670\u06d6-\u06ed\u0640]',
  );
  static final _alifs = RegExp(r'[\u0622\u0623\u0625\u0671]');
  static final _spaces = RegExp(r'\s+');
  final _words = <(int, int), Map<int, String>>{};
  List<({ReaderVerseResult verse, String key})>? _entries;
  final _postings = <String, List<int>>{};

  static String normalize(String text) => text
      .toLowerCase()
      .replaceAll(_marks, '')
      .replaceAll(_alifs, '\u0627')
      .replaceAll(_spaces, ' ')
      .trim();

  void addWord(int surah, int ayah, int word, String text) {
    if (text.isEmpty) return;
    (_words[(surah, ayah)] ??= {})[word] = text;
    _entries = null;
  }

  List<ReaderVerseResult> search(String input, {int limit = 30}) {
    final query = normalize(input);
    if (query.length < 2 || limit <= 0) return [];
    final entries = _entries ??= _compile();
    final candidates = _postings[query.substring(0, 2)] ?? const [];
    final exact = <ReaderVerseResult>[];
    final prefix = <ReaderVerseResult>[];
    final contained = <ReaderVerseResult>[];
    for (final index in candidates) {
      final entry = entries[index];
      if (entry.key == query) {
        exact.add(entry.verse);
      } else if (entry.key.startsWith(query)) {
        prefix.add(entry.verse);
      } else if (entry.key.contains(query)) {
        contained.add(entry.verse);
      }
    }
    return [...exact, ...prefix, ...contained].take(limit).toList();
  }

  List<({ReaderVerseResult verse, String key})> _compile() {
    _postings.clear();
    final entries = <({ReaderVerseResult verse, String key})>[];
    final coordinates = _words.keys.toList()
      ..sort(
        (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
      );
    for (final (surah, ayah) in coordinates) {
      final words = _words[(surah, ayah)]!;
      final positions = words.keys.toList()..sort();
      final text = positions.map((position) => words[position]!).join(' ');
      final key = normalize(text);
      final grams = {
        for (var i = 0; i + 1 < key.length; i++) key.substring(i, i + 2),
      };
      for (final gram in grams) {
        (_postings[gram] ??= []).add(entries.length);
      }
      entries.add((verse: (surah: surah, ayah: ayah, text: text), key: key));
    }
    return entries;
  }
}
