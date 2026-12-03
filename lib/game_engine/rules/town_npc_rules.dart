import '../models/world_save.dart';
import 'map_generator.dart';
import 'town_dressing_rules.dart';
import 'town_plan.dart';

/// What no villager nor helper walks through (overworld_biomes.md
/// § 10.1.1): the placed fences and trees, the yard fences and everything
/// the town dressing stands on the ground. Gates stay open. Pure: the
/// same on every peer.
abstract final class TownNpcRules {
  static final _states = Expando<(String, Set<(int, int)>)>('townNpc');
  static final _byKey = <String, (String, Set<(int, int)>)>{};

  static (String, Set<(int, int)>) _of(TownState s) {
    final hit = _states[s];
    if (hit != null) return hit;
    final d = TownDressingRules.select(s, s.sky.day);
    final key = '${TownPlan.keyOf(s)}|'
        '${s.decor.map((d) => '${d.$1}${d.$2}.${d.$3}').join(',')}|'
        '${s.lights.join()}|${d.tierIndex}|${d.eventKind?.name}';
    if (_byKey.length > 8) _byKey.clear();
    return _states[s] = _byKey[key] ??= (
      key,
      {...MapGenerator.fenceSolids(s), ...dressing(s, d)},
    );
  }

  /// Changes whenever [solids] can.
  static String keyOf(TownState s) => _of(s).$1;

  /// Blocked tiles (base-town coordinates).
  static Set<(int, int)> solids(TownState s) => _of(s).$2;

  /// A key of the town layout behind [solids] (plan, decor, lights,
  /// dressing): equal keys, equal solids.
  static String layoutKey(TownState s) => _of(s).$1;

  /// Tiles under the standing pieces of [d], exactly where they are drawn
  /// (base-town coordinates).
  static Set<(int, int)> dressing(TownState s, TownDressing d) {
    final (ox, oy) = s.origin;
    final l = TownDressingRules.layout(MapGenerator.town(s), d,
        ox: ox, oy: oy, standing: false, avoid: TownDressingRules.taken(s));
    return {
      for (final (x, y) in [
        // Two tiles wide.
        for (final p in [...l.stalls, if (l.centre case final c?) c]) ...[
          p,
          (p.$1 + 1, p.$2),
        ],
      ])
        (x - ox, y - oy),
    };
  }
}
