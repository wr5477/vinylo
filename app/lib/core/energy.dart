import 'dart:convert';
import 'dart:math';

/// Quiz energy (레벨제도·수익화 확정안, 2026-12-22): a question costs one, a mistake asked again
/// is free. It fills back by one every [refill], up to [max]; a run of right answers gives some
/// back ([streakGifts]), an ad [adGift]. Premium has no limit. Kept on the phone for now.
class Energy {
  static const max = 25;
  static const refill = Duration(minutes: 30);
  static const adGift = 5;

  /// Right answers in a row, within a stage, and what they give.
  static const streakGifts = {5: 2, 10: 3};

  /// What there was at [at]; it has grown since, by one each [refill], while under [max].
  int value;
  DateTime at;

  Energy({this.value = max, DateTime? at}) : at = at ?? DateTime.now();

  /// Takes in what [now] has refilled.
  void _settle(DateTime now) {
    if (value >= max) {
      at = now;
      return;
    }
    final n = now.difference(at).inMicroseconds ~/ refill.inMicroseconds;
    if (n <= 0) return;
    value = min(max, value + n);
    at = value >= max ? now : at.add(refill * n);
  }

  /// The energy at [now].
  int valueAt(DateTime now) {
    final e = Energy(value: value, at: at).._settle(now);
    return e.value;
  }

  /// How long until it is full again; zero when full.
  Duration untilFull(DateTime now) {
    final e = Energy(value: value, at: at).._settle(now);
    if (e.value >= max) return Duration.zero;
    return refill * (max - e.value) - now.difference(e.at);
  }

  /// A question asked: false when there is none left.
  bool spend(DateTime now) {
    _settle(now);
    if (value <= 0) return false;
    value--;
    return true;
  }

  /// Some back, up to [max].
  void give(int n, DateTime now) {
    _settle(now);
    value = min(max, value + n);
    if (value >= max) at = now;
  }

  String encode() => jsonEncode({'v': value, 'at': at.toUtc().toIso8601String()});

  static Energy? decode(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      return Energy(value: (j['v'] as num).toInt().clamp(0, max), at: DateTime.parse(j['at'] as String).toLocal());
    } catch (_) {
      return null;
    }
  }
}
