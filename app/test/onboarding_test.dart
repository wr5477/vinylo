import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppModel> model({bool onboarded = false, CollectionSnapshot? snap}) async {
    SharedPreferences.setMockInitialValues({});
    return AppModel.test(
        collection: snap ?? CollectionSnapshot(),
        settings: AppSettings()..hasOnboarded = onboarded,
        prefs: await SharedPreferences.getInstance(),
        baseDir: Directory.systemTemp.createTempSync());
  }

  test('song edit keeps unchanged lines and their saved state, retranslates the rest', () async {
    final snap = CollectionSnapshot();
    final song = Song(title: 'T', artist: 'A', lyricsType: LyricsType.plain, sourceProvider: 'manual', status: SongStatus.done);
    snap.addSong(song, LRCParser.parse('one\ntwo\nthree'));
    for (final l in snap.linesFor(song.id)) {
      snap.commit(Translated(l.index, 'k${l.index}'), songID: song.id, target: 'ko', engineID: 'demo');
    }
    snap.toggleSaved(song.id, 0);
    snap.toggleSaved(song.id, 1);
    final m = await model(onboarded: true, snap: snap);
    m.editSong(song.id, title: 'T2', artist: 'A', lyrics: 'one\nTWO\nthree');
    expect(m.collection.song(song.id)!.title, 'T2');
    expect(m.collection.linesFor(song.id).map((l) => l.text), ['one', 'TWO', 'three']);
    expect(m.collection.translationText(song.id, 0, 'ko'), 'k0');
    expect(m.collection.translationText(song.id, 1, 'ko'), isNull);
    expect(m.collection.isSaved(song.id, 0), isTrue);
    expect(m.collection.isSaved(song.id, 1), isFalse);
  });

  test('LRC lines are written back with their time tags', () {
    final doc = LRCParser.parse('[00:05.50]a\n[01:02.25]b');
    expect(LRCParser.format(doc.lyricLines('s')), '[00:05.50]a\n[01:02.25]b');
  });
}
