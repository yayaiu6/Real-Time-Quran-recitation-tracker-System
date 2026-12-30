import 'package:quran_tarteel/quran_tarteel.dart';

final _marks = RegExp(r'[\u0640\u064b-\u0652\u0670\u06d6-\u06ed]');

String mistakeWordSpelling(String text) => text.replaceAll(_marks, '').trim();

/// Interprets an aligned slice as a possible Quran word, not a transcript.
/// Check complete pronunciation forms in the current surah without fuzzy
/// matching or changing the scorer's comparison data.
Future<String?> possibleRecitedWord({
  required QuranRepository repository,
  required int surah,
  required String? heard,
  required String? expected,
  required Future<String?> Function(QuranWordKey) readWord,
}) async {
  if (!repository.isLoaded ||
      heard == null ||
      heard.isEmpty ||
      expected == null ||
      heard == expected) {
    return null;
  }
  String? spelling;
  for (final verse in repository.getSurah(surah)) {
    for (var index = 0; index < verse.wordCount; index++) {
      if (verse.phonemeWords[index] != heard &&
          !verse.wordForms[index].any((form) => form.phoneme == heard)) {
        continue;
      }
      final word = await readWord((
        surah: surah,
        ayah: verse.ayah,
        word: index + 1,
      ));
      if (word == null) return null;
      final candidate = mistakeWordSpelling(word);
      if (candidate.isEmpty || (spelling != null && candidate != spelling)) {
        return null;
      }
      spelling = candidate;
    }
  }
  return spelling;
}
