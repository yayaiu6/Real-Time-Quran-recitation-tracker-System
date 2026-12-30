import 'package:flutter_test/flutter_test.dart';
import 'package:the_great_quran/core/app_state.dart';

void main() {
  test('a valid shared page takes precedence over the saved reader place', () {
    expect(AppState.resolveReaderPage('24', 42), 24);
    expect(AppState.resolveReaderPage('604', 42), 604);
  });

  test('invalid page links fall back to a valid saved reader place', () {
    expect(AppState.resolveReaderPage('605', 42), 42);
    expect(AppState.resolveReaderPage('not-a-page', 42), 42);
    expect(AppState.resolveReaderPage('0', 605), isNull);
  });
}
