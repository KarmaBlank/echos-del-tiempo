import '../data/town_layout.dart';
import '../models/game_map.dart' show Tile;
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
      id == 'fence' || (id != null && TreeRules.treeBiome(id) != null);

  /// Solid decorations (base-town coordinates): fences and town trees.
  static Set<(int, int)> decorSolids(TownState s) => {
        for (final d in s.decor)
          if (solidDecor(d.$1)) (d.$2, d.$3),
      };

  /// Base-town tiles one can walk to from the plaza, over anything that
  /// is not solid. Every coop / barn counts as closed, so this never
  /// depends on where the gates are.
  static Set<(int, int)> reach(TownState s) {
    final plan = TownPlan.of(s);
    final solid = decorSolids(s);
    final ranches = [
      for (final b in s.builds)
        if (b.kind.ranch) b,
    ];
    bool open((int, int) c) {
      final mx = c.$1 + plan.ox, my = c.$2 + plan.oy;
      return mx >= 0 &&
          my >= 0 &&
          mx < plan.width &&
          my < plan.height &&
          Tile.isWalkable(plan.at(mx, my)) &&
          !solid.contains(c) &&
          !ranches.any((b) => b.contains(c.$1, c.$2));
    }

    final f = TownPlan.landmarkOf(s, TownSpot.fountain);
    final out = <(int, int)>{};
    final stack = [(f.x, f.y + 4), (f.x + 1, f.y + 4)];
    while (stack.isNotEmpty) {
      final c = stack.removeLast();
      if (out.contains(c) || !open(c)) continue;
      out.add(c);
      final (x, y) = c;
      stack.addAll([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]);
    }
    return out;
  }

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
    final walk = reach(s);
    // Walkable, but a gate onto it would look covered.
    final busy = {
      ...s.lights,
      for (final d in s.decor)
        if (d.$1 != 'fence_gate' && d.$1 != 'stone_path') (d.$2, d.$3),
      for (final b in s.builds)
        if (!b.kind.house) TownRules.chestOf(s, b),
    };
    return _gates[s] = _byKey[key] = {
      for (final b in s.builds)
        if (b.kind.ranch) b.id: _pick(b, walk, busy),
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
