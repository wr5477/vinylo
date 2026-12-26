import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/spanish_match.dart';

/// Finding a Spanish meaning in a Spanish translation, whatever its form. The sentences were written for the test.
void main() {
  String? found(String meaning, String line) => switch (spanishMeaningSpan(meaning, line)) { (final a, final b) => line.substring(a, b), _ => null };

  test('verbs in any form, stem changes and pronouns too', () {
    const cases = [
      ('amar, querer', 'Te quiero más que ayer', 'quiero'), ('rendirse', 'Nunca me rindo', 'rindo'), ('volver', 'Vuelve a mi lado', 'Vuelve'), //
      ('dormir', 'Anoche no durmió nadie', 'durmió'), ('buscar', 'Te busqué en la lluvia', 'busqué'), ('conocer', 'No conozco esta calle', 'conozco'),
      ('besar', 'Bésame despacio', 'Bésame'), ('dar', 'Dámelo todo', 'Dámelo'), ('decir', 'Dime la verdad', 'Dime'), ('perder', 'Pierdes la cabeza', 'Pierdes'),
      ('romper', 'Tengo el corazón roto', 'roto'), ('tener', 'Tuvimos una casa', 'Tuvimos'), ('mirar', 'Mirándote bailar', 'Mirándote'), ('ir', 'Fuimos al mar', 'Fuimos'),
      ('jugar', 'No juegues conmigo', 'juegues'), ('hacer', 'Lo haré mañana', 'haré'), ('empezar', 'Empecé de nuevo', 'Empecé'), ('sentir', 'Lo sintió en la piel', 'sintió'),
      ('huir', 'Huyes de mí', 'Huyes'), ('poner', 'Ponte el abrigo', 'Ponte'), ('reír', 'Se ríe de todo', 'ríe'), ('sostener', 'Sostenme fuerte', 'Sostenme'),
    ];
    for (final (m, line, want) in cases) {
      expect(found(m, line), want, reason: '$m / $line');
    }
  });

  test('nouns and adjectives in the plural and the other gender', () {
    const cases = [
      ('hermoso', 'Qué hermosas son', 'hermosas'), ('luz', 'Se apagan las luces', 'luces'), ('corazón', 'Dos corazones', 'corazones'), ('solo', 'Bailo sola', 'sola'), //
      ('bueno', 'Un buen día', 'buen'), ('beso', 'Dame besitos', 'besitos'), ('grande', 'Una gran ciudad', 'gran'), ('sueño', '¿Sueños? Ninguno.', 'Sueños'),
    ];
    for (final (m, line, want) in cases) {
      expect(found(m, line), want, reason: '$m / $line');
    }
  });

  test('phrases, with words between', () {
    expect(found('extrañar, echar de menos', 'Te echo mucho de menos hoy'), 'echo mucho de menos');
    expect(found('ir a (hacer algo)', 'Voy a cantar toda la noche'), 'Voy a');
    expect(found('enamorarse', 'Me enamoré de ti'), 'enamoré');
    expect(found('estar cerca, andar por aquí', 'Siempre cerca de ti'), 'cerca');
    expect(found('por qué', 'No sé por qué lloras'), 'por qué');
    expect(found('romperle el corazón a alguien', 'Me rompiste el corazón'), 'rompiste el corazón');
  });

  test('what only looks like it', () {
    const cases = [
      ('casa', 'No es el caso'), ('puerta', 'Un barco en el puerto'), ('ir', 'Voy a cantar'), ('amar', 'La flor amarga'), ('cantar', 'Cuánta gente'), //
      ('lugar', 'Luces de ciudad'), ('contar', 'Estoy contento'), ('mar', 'No me marches'), ('ver', 'Es verdad'), ('dejar', 'Lejos de aquí'),
    ];
    for (final (m, line) in cases) {
      expect(found(m, line), isNull, reason: '$m / $line');
    }
  });
}
