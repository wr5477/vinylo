import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/energy.dart';

void main() {
  test('a question costs one; it fills back one each 30 minutes, up to 25', () {
    final t0 = DateTime(2026, 12, 23, 9);
    final e = Energy(at: t0);
    for (var i = 0; i < 3; i++) {
      expect(e.spend(t0), isTrue);
    }
    expect(e.valueAt(t0), 22);
    expect(e.untilFull(t0), const Duration(minutes: 90));
    expect(e.valueAt(t0.add(const Duration(minutes: 31))), 23);
    expect(e.untilFull(t0.add(const Duration(minutes: 31))), const Duration(minutes: 59));
    expect(e.valueAt(t0.add(const Duration(hours: 5))), 25);
    e.give(10, t0);
    expect(e.valueAt(t0), 25);
    final empty = Energy(value: 0, at: t0);
    expect(empty.spend(t0), isFalse);
    expect(Energy.decode(Energy(value: 7, at: t0).encode())!.valueAt(t0), 7);
  });
}
