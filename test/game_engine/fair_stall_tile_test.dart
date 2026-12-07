import 'package:echos_del_tiempo/game_engine/data/town_layout.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/cozy_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_plan.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/trade_event_rules.dart';
import 'package:flutter_test/flutter_test.dart';

GameMap open(int n) => GameMap(
    width: n,
    height: n,
    rows: List.filled(n, '.' * n),
    theme: 'pueblo',
    spawn: const WorldPoint(0, 0));

/// Candidate tiles (map coordinates) in order: left, right, below.
List<(int, int)> candidates(TownState t) {
  final l = TownPlan.landmarkOf(t, TownSpot.trader);
  final (ox, oy) = t.origin;
  final x = l.x + ox, y = l.y + oy;
  return [(x - 2, y + l.h - 1), (x + l.w + 1, y + l.h - 1), (x, y + l.h + 1)];
}

bool free(TownState t, (int, int) p) =>
    TownRules.buildAt(t, p.$1, p.$2) == null &&
    TownRules.landmarkAt(t, p.$1, p.$2) == null &&
    CozyRules.decorAt(t, p.$1, p.$2) == null;

void main() {
  const town = TownState();
  final map = open(200);

  test('returns the first free candidate, never an occupied tile', () {
    final at = TradeEventRules.fairStallTile(town, map);
    final c = candidates(town);
    expect(at, isNotNull);
    expect(c, contains(at));
    expect(free(town, at!), isTrue);
    for (final p in c.take(c.indexOf(at))) {
      expect(free(town, p), isFalse);
    }
  });

  test('a decoration on the tile moves the stall to the next candidate', () {
    final first = TradeEventRules.fairStallTile(town, map)!;
    final (ox, oy) = town.origin;
    final t2 = town.copyWith(
        decor: [...town.decor, ('banco', first.$1 - ox, first.$2 - oy)]);
    final at = TradeEventRules.fairStallTile(t2, map);
    expect(at, isNot(first));
    if (at != null) expect(free(t2, at), isTrue);
  });

  test('non-walkable or blocked tiles are skipped; none free => null', () {
    final c = candidates(town);
    final blocked = GameMap(
        width: 200,
        height: 200,
        rows: List.filled(200, '.' * 200),
        theme: 'pueblo',
        spawn: const WorldPoint(0, 0),
        blocked: c.toSet());
    expect(TradeEventRules.fairStallTile(town, blocked), isNull);
    final walls = GameMap(
        width: 200,
        height: 200,
        rows: List.filled(200, '#' * 200),
        theme: 'pueblo',
        spawn: const WorldPoint(0, 0));
    expect(Tile.isWalkable('#'), isFalse);
    expect(TradeEventRules.fairStallTile(town, walls), isNull);
  });
}
