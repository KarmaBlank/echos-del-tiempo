import '../data/construction_catalog.dart';
import '../data/farming_catalog.dart';
import '../data/town_layout.dart';
import '../models/farm_animal.dart';
import '../models/world_save.dart';
import '../rules/biome_regions.dart';
import '../rules/town_plan.dart';
import '../rules/town_rules.dart';
import 'scene_spec.dart';

/// Staged towns for recording scenes (docs/specs/scene_director.md § 3).
/// Every building goes through [TownRules.place], so a preset is always
/// a town the player could have built. The expansions only grow south
/// and east: the town origin (and so the fountain) stays put, and the
/// small and big towns share the same camera.
abstract final class TownPresets {
  static TownState apply(TownState base, SceneTown kind, Season season) =>
      switch (kind) {
        SceneTown.keep => base,
        SceneTown.small => _small(base, season),
        SceneTown.big => _big(base, season),
      };

  /// The fountain of [s] in map tiles.
  static (int, int) fountain(TownState s) {
    final f = TownPlan.landmarkOf(s, TownSpot.fountain);
    final (ox, oy) = s.origin;
    return (ox + f.x, oy + f.y);
  }

  static TownState _clean(TownState base, Map<TownSide, int> sides) =>
      base.copyWith(
        sides: sides,
        builds: kDefaultBuilds,
        residents: const {},
        lights: const [],
        decor: const [],
        paths: const {},
      );

  static TownState _small(TownState base, Season season) {
    var s = _clean(base, const {});
    final (fx, fy) = fountain(s);
    s = _put(s, kCasaId, fx - 7, fy - 5);
    s = _put(s, kCasaId, fx + 5, fy - 5);
    s = _settle(s, 2, maxLevel: 1);
    return _sow(s, season, grown: false);
  }

  static TownState _big(TownState base, Season season) {
    var s = _clean(base, const {TownSide.este: 2, TownSide.sur: 1});
    final (fx, fy) = fountain(s);
    // Same two houses as the small town, then the rest around them.
    s = _put(s, kCasaId, fx - 7, fy - 5);
    s = _put(s, kCasaId, fx + 5, fy - 5);
    for (final (dx, dy) in const [(-11, 2), (9, 2), (-7, 8), (5, 8)]) {
      s = _put(s, kCasaId, fx + dx, fy + dy);
    }
    s = _put(s, 'huerta', fx + 14, fy - 4);
    s = _put(s, 'gallinero', fx + 14, fy + 3);
    s = _put(s, 'establo', fx + 21, fy + 3);
    s = _settle(s, 6, maxLevel: 3);
    s = _animals(s);
    s = s.copyWith(lights: [
      for (final (dx, dy) in const [(-3, 3), (3, 3), (-3, -3), (3, -3)])
        if (TownRules.lightError(
                s, fx + dx - s.origin.$1, fy + dy - s.origin.$2) ==
            null)
          (fx + dx - s.origin.$1, fy + dy - s.origin.$2),
    ]);
    return _sow(s, season, grown: true);
  }

  /// Places [defId] at the free spot nearest to map tile ([mx], [my]).
  static TownState _put(TownState s, String defId, int mx, int my) {
    for (var r = 0; r <= 12; r++) {
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          if (dx.abs() != r && dy.abs() != r) continue;
          final p = TownRules.place(s, defId, mx + dx, my + dy);
          if (p.town != null) return p.town!;
        }
      }
    }
    return s;
  }

  /// The first [n] neighbours move into the houses, levels 1..[maxLevel].
  static TownState _settle(TownState s, int n, {required int maxLevel}) {
    final npcs = kBiomeNpcs.take(n).toList();
    final houses = s.houses.toList();
    final res = <String, ResidentState>{};
    final builds = [...s.builds];
    for (var i = 0; i < npcs.length && i < houses.length; i++) {
      final lv = 1 + i % maxLevel;
      final id = npcs[i].id;
      res[id] = ResidentState(id, house: lv, rep: 40, invited: true);
      final k = builds.indexWhere((b) => b.id == houses[i].id);
      builds[k] = builds[k].copyWith(resident: id, level: lv);
    }
    return s.copyWith(residents: res, builds: builds);
  }

  static TownState _animals(TownState s) => s.copyWith(builds: [
        for (final b in s.builds)
          switch (b.kind) {
            BuildKind.gallinero => b.copyWith(hay: 8, animals: const [
                FarmAnimal(0, 'gallina', aff: 420),
                FarmAnimal(1, 'gallina', aff: 180),
                FarmAnimal(2, 'pato', aff: 250),
                FarmAnimal(3, 'gallina', aff: 60),
              ]),
            BuildKind.establo => b.copyWith(hay: 8, animals: const [
                FarmAnimal(0, 'vaca', aff: 300),
                FarmAnimal(1, 'cabra', aff: 120),
                FarmAnimal(2, 'oveja', aff: 500),
                FarmAnimal(3, 'vaca', aff: 100),
              ]),
            _ => b,
          },
      ]);

  /// Fills every farm with crops of [season]: ripe on the left half when
  /// [grown], sprouting on the right (so there is something to harvest
  /// and something still growing).
  static TownState _sow(TownState s, Season season, {required bool grown}) {
    final crops = [
      for (final c in kCrops.entries)
        if (c.value.seasons.contains(season)) c.key,
    ];
    if (crops.isEmpty) return s;
    return s.copyWith(builds: [
      for (final b in s.builds)
        b.kind != BuildKind.huerta
            ? b
            : b.copyWith(plots: {
                for (final (x, y) in TownRules.farmTiles(b))
                  '$x,$y': () {
                    final id = crops[(x ~/ 2 + y) % crops.length];
                    final g = kCrops[id]!.growSec;
                    final ripe = grown && x < TownRules.farmTiles(b)
                        .map((t) => t.$1).reduce((a, c) => a > c ? a : c) /
                            2;
                    return FarmPlot(
                        seed: id,
                        grow: ripe ? g * 1.01 : g * 0.2 * (1 + x % 3),
                        wetGrow: ripe ? g : 0,
                        wet: ripe ? 0 : 200);
                  }(),
              }),
    ]);
  }
}
