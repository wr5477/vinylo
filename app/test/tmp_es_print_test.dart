import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/word_language.dart';

void main() => test('print', () {
      Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
      final es = EsDict.fromJson(read('es_ko')), g = WordLanguage.fromJson(read('es_en_words'));
      const songs = [
        ['Mami, si tú me dejas yo te llevo a la playa', 'quítate la ropa que hace calor', "to' el mundo está mirando cómo te mueves", 'no pares, sigue, dale suave', 'que la noche es larga y el ron se acaba', 'dame un beso antes de que salga el sol'],
        ['Ya no me duele tanto recordarte', 'aprendí a caminar sin tu mano', 'se me olvidó el color de tus ojos', 'pero sigo soñando contigo', 'si vuelves, no toques la puerta', 'cambié las llaves y el corazón'],
        ['Tráeme un vaso de agua, por favor', 'que vengo de muy lejos', 'crucé el río cantando bajito', 'mi madre me decía: hijo, ten cuidado', 'todo lo que brilla no es oro', 'y aquí estoy, cansao pero contento'],
        ['Tonight we ride until the morning', 'vamos a bailar hasta que salga el sol', 'put your hands up if you feel it', 'mi gente, no se cansen', 'one more time for the lonely ones', 'una vez más, con ganas'],
        ['Háblame claro, no me mientas más', 'te fuiste sin decirme nada', 'vuélvete loca, vuélvete mía', 'nos vamos conociendo poco a poco', 'me haces falta cuando cae la tarde', 'ojalá te enamores de quien no te quiera'],
      ];
      for (final s in songs) {
        final song = g.song(s);
        print('SONG $song');
        for (final l in s) {
          final ws = l.split(' ');
          final out = [];
          for (final (i, w) in ws.indexed) {
            final lang = g.word(w, line: l, song: song);
            final c = lang == 'es' ? es.card(w, before: ws.take(i).join(' '), after: ws.skip(i + 1).join(' ')) : null;
            out.add(lang == 'en' ? '$w[en]' : '$w=${c == null ? '??' : '${c.headword}(${c.meanings.first}${c.form == null ? '' : '; ${c.form}'})'}');
          }
          print('CARD ${out.join(' | ')}');
        }
      }
    });
