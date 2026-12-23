import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/word_language.dart';

/// Spanish or English (QA #129). Every line here was written for the test; none is a real lyric.
const spanish = [
  'Camino solo por la calle mojada', 'y no sé si vas a volver', 'La luna mira desde el balcón', 'mientras cuento las horas sin ti',
  'Tengo tu nombre en la piel', 'y una canción que no quiero olvidar', 'Dime que todavía me esperas', 'cuando llegue el amanecer',
];
const english = [
  'I left my jacket on the kitchen chair', 'and the rain came in through the window', 'You said you would call me in the morning', 'but the phone is quiet again',
  'We were running down the empty road', 'with the summer in our hands', "Don't tell me that it's over now", 'I still hear you in the hall',
];

void main() {
  late WordLanguage guess;
  setUpAll(() => guess = WordLanguage.fromJson(decodeDictionary(File('assets/dict/es_en_words.json.gz').readAsBytesSync())));

  String word(String w, String line, List<String> song) => guess.word(w, line: line, song: guess.song([...song, line]));

  test('the song as a whole', () {
    expect(guess.song(spanish), 'es');
    expect(guess.song(english), 'en');
    expect(guess.song([...spanish.take(4), ...english.take(4)]), isNull);
    expect(guess.song([]), isNull);
  });

  test('every line of a plain song is in its language', () {
    for (final l in spanish) {
      expect(guess.line(l, song: 'es'), 'es', reason: l);
      expect(guess.line(l, song: null), 'es', reason: l);
    }
    for (final l in english) {
      expect(guess.line(l, song: 'en'), 'en', reason: l);
      expect(guess.line(l, song: null), 'en', reason: l);
    }
  });

  test('one Spanish line in an English song, one English line in a Spanish song', () {
    expect(word('once', 'Son las once y no llegas a casa', english), 'es');
    expect(word('once', 'I was only here once before', spanish), 'en');
    expect(word('sin', 'No puedo dormir sin tu voz', english), 'es');
    expect(word('sin', 'It was never a sin to love you', spanish), 'en');
    expect(word('pie', 'Me quedo de pie frente al mar', english), 'es');
    expect(word('pie', 'She baked an apple pie for the boys', spanish), 'en');
  });

  test('short lines go with the song', () {
    for (final l in ['No, no, no', 'Oh, oh', 'No', 'La la la', 'Solo', 'Once', 'Me', 'Ven']) {
      final w = l.split(RegExp('[, ]')).first;
      expect(word(w, l, spanish), 'es', reason: '$l in a Spanish song');
    }
    for (final l in ['No, no, no', 'Oh, oh', 'No', 'La la la', 'Solo', 'Once', 'Me', 'Pie']) {
      final w = l.split(RegExp('[, ]')).first;
      expect(word(w, l, english), 'en', reason: '$l in an English song');
    }
  });

  test('a mixed song goes line by line', () {
    final song = [...spanish.take(4), ...english.take(4)];
    expect(word('once', 'Te llamé a las once', song), 'es');
    expect(word('once', 'I called you once or twice', song), 'en');
    // a line that can't tell goes with the one before it, else the one after
    final by = ['Camino solo por la calle mojada', 'No, no, no', 'I left my jacket on the kitchen chair', 'Oh, me', 'You said you would call me in the morning', 'y no sé si vas a volver'];
    expect(guess.song(by), isNull);
    expect(guess.word('no', line: 'No, no, no', song: null, around: by), 'es');
    expect(guess.word('me', line: 'Oh, me', song: null, around: by), 'en');
    expect(guess.word('no', line: 'No, no', song: null, around: ['No, no', 'mientras cuento las horas sin ti']), 'es');
    expect(guess.word('no', line: 'No, no, no', song: null), 'en'); // nothing around tells
  });

  test('a piece of the other language inside a line', () {
    const l = 'I need you here tonight, mi amor';
    expect(word('amor', l, english), 'es');
    expect(word('need', l, english), 'en');
    const s = 'Baby, tú sabes que te quiero';
    expect(word('quiero', s, spanish), 'es');
    expect(word('sin', 'living in sin with you', english), 'en');
  });

  test('songs in other languages keep the cards they had', () {
    const portuguese = ['Eu não sei o que você quer de mim', 'mas o meu coração também é seu', 'Hoje a noite não tem fim', 'e eu vou ficar com você'];
    const italian = ['Non so più che cosa dire', 'perché tu sei già andata via', 'Questa notte è come il mare', 'e io sono qui con te'];
    const french = ['Je ne sais pas où tu vas ce soir', 'mais je reste avec toi dans la rue', 'La nuit est belle et je pense à nous', 'tu es dans mon cœur pour toujours'];
    for (final song in [portuguese, italian, french]) {
      expect(guess.song(song), isNot('es'), reason: song.first);
      for (final l in song) {
        for (final w in l.split(' ')) {
          expect(guess.word(w, line: l, song: guess.song(song)), 'en', reason: '$w in $l');
        }
      }
    }
  });

  test('an English song keeps English cards for every word', () {
    final song = guess.song(english);
    for (final l in english) {
      for (final w in l.split(' ')) {
        expect(guess.word(w, line: l, song: song), 'en', reason: '$w in $l');
      }
    }
    // Spanish loans and names in it too
    expect(guess.word('no', line: 'Oh no, not me', song: song), 'en');
    expect(guess.word('solo', line: 'I play the solo for you', song: song), 'en');
    expect(guess.word('me', line: 'Me and you', song: song), 'en');
  });
}
