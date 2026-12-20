import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/recommend.dart';

void main() {
  test('the official English title comes before how a Korean one sounds', () {
    const shelves = [
      CuratedShelf('s', 's', 's', [ShelfEntry('봄날', 'BTS', 270, aka: 'Spring Day')], lang: 'ko'),
    ];
    expect(Recommender.latinTitle('봄날', 'BTS', shelves), 'Spring Day');
    expect(Recommender.latinTitle('봄날', 'Another', shelves), 'Bomnal');
    expect(Recommender.latinTitle('Yellow', 'Coldplay', shelves), isNull);
  });
}
