import '../data/cozy_catalog.dart' show kFarmDecos;
import '../models/world_save.dart';
import 'animal_rules.dart';
import 'town_plan.dart';
import 'town_rules.dart';
import 'tree_rules.dart';

/// Where one can walk to in the town, and the gate of each coop / barn
/// that follows from it (animals.md § 3.1). Pure: only looks at
/// [TownState], so every peer picks the same gates.
abstract final class TownAccess {
  static final _gates = Expando<Map<String, (int, int)?>>('gates');
  static final _byKey = <String, Map<String, (int, int)?>>{};

  static bool solidDecor(String? id) =>
      id == 'fence' ||
      (kFarmDecos[id]?.town ?? false) ||
      (id != null && TreeRules.treeBiome(id) != null);

  /// Solid decorations (base-town coordinates): fences, town trees and
  /// the pieces of a grown town.
  static Set<(int, int)> decorSolids(TownState s) => {
        for (final d in s.decor)
          if (solidDecor(d.$1)) (d.$2, d.$3),
      };

  /// Base-town tiles one can walk to from the plaza, over anything that
  /// is not solid, fences and town trees included.
  static Set<(int, int)> reach(TownState s) =>
      TownPlan.of(s).walkable(s, decorSolids(s));

  /// The gate of every coop / barn of [s] (`null`: closed in on every
  /// side).
  static Map<String, (int, int)?> gates(TownState s) {
    if (!s.builds.any((b) => b.kind.ranch)) return const {};
    final hit = _gates[s];
    if (hit != null) return hit;
    final key = '${TownPlan.keyOf(s)}|'
        '${s.decor.map((d) => '${d.$1}${d.$2}.${d.$3}').join(',')}|'
        '${s.lights.join()}';
    final known = _byKey[key];
    if (known != null) return _gates[s] = known;
    if (_byKey.length > 16) _byKey.clear();
    // As if every loose tree still stood: clearing one never moves a gate
    // (cozy_life.md § 3.2), unless that corral had none.
    final walk = reach(s);
    final before =
        s.cleared.isEmpty ? walk : reach(s.copyWith(cleared: const {}));
    // Walkable, but a gate onto it would look covered.
    final busy = {
      ...s.lights,
      for (final d in s.decor)
        if (d.$1 != 'fence_gate') (d.$2, d.$3),
      for (final b in s.builds)
        if (!b.kind.house) TownRules.chestOf(s, b),
    };
    return _gates[s] = _byKey[key] = {
      for (final b in s.builds)
        if (b.kind.ranch)
          b.id: _pick(b, before, busy) ?? _pick(b, walk, busy),
    };
  }

  static (int, int)? _pick(
      TownBuild b, Set<(int, int)> walk, Set<(int, int)> busy) {
    final spots = AnimalRules.gateSpots(b);
    for (final covered in [false, true]) {
      for (final (at, out) in spots) {
        if (walk.contains(out) && (covered || !busy.contains(out))) return at;
      }
    }
    return null;
  }

  /// The gate of [b] in [s]; one that is closed in keeps the usual one.
  static (int, int) gateOf(TownState s, TownBuild b) =>
      gates(s)[b.id] ?? AnimalRules.usualGate(b);

  /// Solid fence tiles of [b] (base-town coordinates).
  static Set<(int, int)> fenceTiles(TownState s, TownBuild b) =>
      AnimalRules.fenceTiles(b, gateOf(s, b));

  /// Why going from [s] to [next] is refused: something can no longer be
  /// walked to (what already couldn't doesn't count, unless it is [id]).
  static String? cutsOff(TownState s, TownState next, String id) {
    final now = TownPlan.of(next).unreached;
    if (now.isEmpty) return null;
    final before = TownPlan.of(s).unreached;
    return now.any((u) => u == id || !before.contains(u))
        ? 'Así no se puede llegar a algo del pueblo'
        : null;
  }

  /// Why going from [s] to [next] is refused: a coop / barn would end up
  /// with no way in (one that already had none doesn't count, unless it
  /// is [id], the one being placed or moved).
  static String? closesGate(TownState s, TownState next, [String? id]) {
    final before = gates(s);
    for (final e in gates(next).entries) {
      if (e.value != null) continue;
      if (e.key == id) return 'Ahí no se puede entrar al corral';
      if (before[e.key] != null) return 'Deja un corral sin entrada';
    }
    return null;
  }
}
