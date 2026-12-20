/// How the conquered songs stand in the gallery's racks, ten to a rack. Only what the user changed
/// is kept; a song not placed yet goes into the newest rack, and a full one opens the next.
class Racks {
  static const size = 10;

  /// A new rack can be opened by hand once the newest one holds this many.
  static const nearlyFull = 8;

  /// Taken out of its rack, but still conquered.
  static const storage = -1;

  /// The racks' names; null for one that was never named.
  final List<String?> names;

  /// Song → rack, or [storage].
  final Map<String, int> placed;

  /// Song → the saved line on its sticky note.
  final Map<String, int> notes;

  Racks({List<String?>? names, Map<String, int>? placed, Map<String, int>? notes})
      : names = names ?? [null],
        placed = placed ?? {},
        notes = notes ?? {};

  factory Racks.fromJson(Object? j) {
    if (j is! Map) return Racks();
    Map<String, int> ints(Object? m) => {
          if (m is Map)
            for (final e in m.entries)
              if (e.key is String && e.value is num) e.key as String: (e.value as num).toInt(),
        };
    final names = [for (final n in j['names'] is List ? j['names'] as List : const []) n is String ? n : null];
    return Racks(names: names.isEmpty ? [null] : names, placed: ints(j['placed']), notes: ints(j['notes']));
  }

  Map<String, dynamic> toJson() => {'names': names, 'placed': placed, 'notes': notes};

  String nameOf(int rack) => (rack < names.length ? names[rack] : null) ?? (rack == 0 ? 'My first crate' : 'Crate ${rack + 1}');

  /// The songs of each rack, then those in storage. [conquered] is in the order of conquering.
  ({List<List<String>> racks, List<String> stored}) plan(List<String> conquered) {
    final racks = [for (final _ in names) <String>[]];
    final stored = <String>[];
    final fresh = <String>[];
    for (final id in conquered) {
      final at = placed[id];
      if (at == storage) {
        stored.add(id);
      } else if (at != null && at >= 0 && at < racks.length && racks[at].length < size) {
        racks[at].add(id);
      } else {
        fresh.add(id);
      }
    }
    for (final id in fresh) {
      if (racks.last.length >= size) racks.add([]);
      racks.last.add(id);
    }
    return (racks: racks, stored: stored);
  }

  /// Writes the plan down, so that a change to one song leaves the others where they stand.
  List<List<String>> _settle(List<String> conquered) {
    final p = plan(conquered);
    while (names.length < p.racks.length) {
      names.add(null);
    }
    placed
      ..clear()
      ..addAll({
        for (final (i, ids) in p.racks.indexed)
          for (final id in ids) id: i,
        for (final id in p.stored) id: storage,
      });
    notes.removeWhere((id, _) => !placed.containsKey(id));
    return p.racks;
  }

  /// Opens an empty rack and returns its place.
  int add(List<String> conquered) {
    _settle(conquered);
    names.add(null);
    return names.length - 1;
  }

  void rename(List<String> conquered, int rack, String name) {
    _settle(conquered);
    names[rack] = name.trim().isEmpty ? null : name.trim();
  }

  /// Takes an empty rack away; the last one stays.
  void remove(List<String> conquered, int rack) {
    final racks = _settle(conquered);
    if (names.length < 2 || racks[rack].isNotEmpty) return;
    names.removeAt(rack);
    placed.updateAll((_, at) => at > rack ? at - 1 : at);
  }

  void store(List<String> conquered, String id) {
    _settle(conquered);
    placed[id] = storage;
  }

  /// Back from storage, into the first rack with room. Returns that rack.
  int putBack(List<String> conquered, String id) {
    final racks = _settle(conquered);
    var at = racks.indexWhere((r) => r.length < size);
    if (at < 0) {
      names.add(null);
      at = names.length - 1;
    }
    return placed[id] = at;
  }
}
