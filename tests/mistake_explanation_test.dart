import 'package:flutter_test/flutter_test.dart';
import 'package:quran_tarteel/quran_tarteel.dart';
import 'package:the_great_quran/ui/reader/mistake_explanation.dart';

void main() {
  test(
    'uses orthography only for exact, unambiguous reference matches',
    () async {
      final repository = QuranRepository()
        ..loadJsonString('{"1:1":[{"p":"عalayhim"},{"p":"عalaykum"}]}');
      Future<String?> word(QuranWordKey key) async =>
          key.word == 1 ? 'عَلَيْهِمْ' : 'عَلَيْكُمْ';
      expect(
        await possibleRecitedWord(
          repository: repository,
          surah: 1,
          heard: 'عalayhim',
          expected: 'عalaykum',
          readWord: word,
        ),
        'عليهم',
      );
      expect(
        await possibleRecitedWord(
          repository: repository,
          surah: 1,
          heard: 'عalayhi',
          expected: 'عalaykum',
          readWord: word,
        ),
        isNull,
      );
      expect(
        await possibleRecitedWord(
          repository: repository,
          surah: 1,
          heard: 'عalayhim',
          expected: 'عalaykum',
          readWord: (_) async => null,
        ),
        isNull,
      );
    },
  );

  test('rejects a pronunciation shared by different spellings', () async {
    final repository = QuranRepository()
      ..loadJsonString('{"1:1":[{"p":"سaلaم"},{"p":"سaلaم"}]}');
    expect(
      await possibleRecitedWord(
        repository: repository,
        surah: 1,
        heard: 'سaلaم',
        expected: 'سaلaaم',
        readWord: (key) async => key.word == 1 ? 'سلم' : 'سلام',
      ),
      isNull,
    );
  });
}
