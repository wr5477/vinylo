import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

// LP coins and the study streak on a phone without an account (QA #108); the server has the same
// rules (server/aws/test).
void main() {
  test('3 to start; a song costs 1; conquering gives 1 back once, with no cap', () {
    final w = Wallet();
    expect([w.coins, w.canAddSong], [3, true]);
    expect(w.conquered('a'), (1, false)); // past 3 too
    expect(w.conquered('a'), (0, false)); // never again
    expect(w.coins, 4);
    for (var i = 0; i < 4; i++) {
      w.spend();
    }
    expect([w.coins, w.spend(), w.canAddSong], [0, false, false]);
    w.addCoupon(5);
    expect(w.coins, 5, reason: 'every coin of a coupon');
  });

  test('streak: once a day, broken by a missed day; its coins are on hold', () {
    final w = Wallet(coins: 0);
    String day(int n) => Wallet.dayOf(DateTime.utc(2026, 12, 1, 3).add(Duration(days: n)));
    for (var n = 0; n < 6; n++) {
      w.studied(day(n));
    }
    expect(w.studied(day(5)), isNull);
    final r = w.studied(day(6))!;
    expect([w.streakDays, r.reached, r.coins, w.coins], [7, <int>[], 0, 0]);
    expect(w.nextReward, isNull);
    expect(w.streakOn(day(8)), 0);
    w.studied(day(8));
    expect(w.streakDays, 1);
    expect(Wallet.decode(w.encode())!.toJson(), w.toJson());
  });

  test('the model pays for a song and keeps the phone wallet', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final m = AppModel.test(collection: CollectionSnapshot(), settings: AppSettings(), prefs: prefs, baseDir: Directory.systemTemp.createTempSync());
    for (var i = 0; i < 3; i++) {
      expect(await m.payForSong(), isTrue);
    }
    expect(await m.payForSong(), isFalse);
    expect(m.wallet.coins, 0);
    expect(Wallet.decode(prefs.getString('wallet.guest.v1'))!.coins, 0);
    m.setStreakGoal(30);
    expect(m.wallet.streakGoal, 30);
  });
}
