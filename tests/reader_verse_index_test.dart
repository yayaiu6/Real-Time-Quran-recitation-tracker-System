import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/ui/reader/reader_verse_index.dart';

void main() {
  test('joins page fragments by word number and ranks exact verses first', () {
    final index = ReaderVerseIndex()
      ..addWord(2, 5, 2, 'ٱلنَّاسِ')
      ..addWord(2, 5, 1, 'رَبِّ')
      ..addWord(2, 5, 2, 'ٱلنَّاسِ')
      ..addWord(3, 6, 1, 'بِرَبِّ')
      ..addWord(3, 6, 2, 'النَّاسِ');
    final results = index.search('رَبّ   الناس');
    expect(results.map((hit) => (hit.surah, hit.ayah)), [(2, 5), (3, 6)]);
    expect(results.first.text, 'رَبِّ ٱلنَّاسِ');
  });
}
