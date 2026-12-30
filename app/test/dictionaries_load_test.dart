import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/dictionaries.dart';

/// The dictionaries read as the app reads them, from its assets and on another isolate: the other tests hand
/// them in ready made, and so did not see that the Japanese ones failed to load.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (word, target) in [('rain', 'ko'), ('rain', 'ja'), ('rain', 'es'), ('비', 'en'), ('비', 'ja'), ('비', 'es')]) {
    test('$word has a card in $target', () async {
      final card = (await Dictionaries.instance.cardMaker(word, target))(null);
      expect(card?.meanings, isNotEmpty);
    });
  }
}
