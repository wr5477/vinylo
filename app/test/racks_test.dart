import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/racks.dart';

void main() {
  List<String> songs(int n) => [for (var i = 1; i <= n; i++) 's$i'];

  test('the eleventh song opens the next rack by itself', () {
    expect([for (final r in Racks().plan(songs(10)).racks) r.length], [10]);
    expect([for (final r in Racks().plan(songs(12)).racks) r.length], [10, 2]);
    expect([for (final r in Racks().plan([]).racks) r.length], [0]);
  });

  test('taking a song out moves no other, and it can go back', () {
    final r = Racks()..store(songs(12), 's3');
    var p = r.plan(songs(12));
    expect([for (final x in p.racks) x.length], [9, 2]);
    expect(p.stored, ['s3']);
    expect(p.racks[1], ['s11', 's12']);
    // A new song still goes to the newest rack.
    expect(r.plan(songs(13)).racks[1], ['s11', 's12', 's13']);
    expect(r.putBack(songs(13), 's3'), 0);
    p = r.plan(songs(13));
    expect(p.stored, isEmpty);
    expect([for (final x in p.racks) x.length], [10, 3]);
  });

  test('a rack opened by hand takes the next song, and survives a restart', () {
    final r = Racks();
    expect(r.add(songs(8)), 1);
    r.rename(songs(8), 1, ' Daily pop ');
    final back = Racks.fromJson(jsonDecode(jsonEncode(r.toJson())));
    expect([for (final x in back.plan(songs(9)).racks) x.length], [8, 1]);
    expect(back.nameOf(0), 'My first crate');
    expect(back.nameOf(1), 'Daily pop');
    back.rename(songs(9), 1, '');
    expect(back.nameOf(1), 'Crate 2');
  });

  test('a deleted song leaves, and broken data is no reason to lose a record', () {
    final r = Racks()..store(songs(3), 's1');
    expect(r.plan(['s2', 's3']).stored, isEmpty);
    expect(Racks.fromJson('x').plan(songs(2)).racks.single, hasLength(2));
    expect(Racks.fromJson({'names': [], 'placed': {'s1': 7, 's2': 'x'}}).plan(songs(2)).racks.single, hasLength(2));
  });

  test('only an empty rack can be taken away, and the others keep their songs', () {
    final ids = [for (var i = 0; i < 12; i++) '$i'];
    final r = Racks();
    final last = r.add(ids);
    r.remove(ids, 0);
    expect(r.names, hasLength(last + 1));
    r.store(ids, '10');
    r.store(ids, '11');
    r.putBack(ids, '10');
    r.remove(ids, last);
    final p = r.plan(ids);
    expect(p.racks, hasLength(2));
    expect(p.racks[1], ['10']);
    expect(p.stored, ['11']);
  });
}
