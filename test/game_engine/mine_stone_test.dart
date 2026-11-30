import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/mine_stone_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Waystones inside the mines (mining_smithing.md § 1.1.1).
void main() {
  final top = MiningRules.placeOf(kBosque, 0);
  final below = MiningRules.placeOf(kBosque, 0, 1);

  void stand(GameSession s, String id, int stone) {
    final at = MineStoneRules.arrival(s.place, stone, worldId: s.worldId)!;
    s.players[id]!
      ..x = at.x
      ..y = at.y;
  }

  test('todos los niveles: piedras libres, alcanzables y sin tapar nada', () {
    for (final world in [null, 'w1', 'otro', 'mundo-9']) {
      for (final biome in kBiomeBases.keys) {
        for (var l = 0; l < MiningRules.levels; l++) {
          final place = MiningRules.placeOf(biome, 0, l);
          final lvl = MiningRules.level(place, worldId: world)!;
          final why = '$world $place';
          expect(lvl.shaft == null, lvl.shaftStone == null, reason: why);
          final used = {
            lvl.exit,
            lvl.spawn,
            lvl.station,
            if (lvl.shaft case final s?) s,
            if (lvl.npc case final n?) (n.$2, n.$3),
          };
          for (final stone in [l * 2, l * 2 + 1]) {
            final at = MineStoneRules.tileOf(lvl, stone);
            if (at == null) continue;
            expect(lvl.at(at.$1, at.$2), Tile.waystone, reason: why);
            expect(used, isNot(contains(at)), reason: why);
            final a = MineStoneRules.arrival(place, stone, worldId: world)!;
            expect(
                Tile.isWalkable(lvl.at((a.x / 16).floor(), (a.y / 16).floor())),
                isTrue,
                reason: '$why $stone');
            expect(MineStoneRules.near(place, a.x, a.y, worldId: world), stone,
                reason: why);
          }
        }
      }
    }
  });

  test('lo guardado de antes no tapa las piedras', () {
    final lvl = MiningRules.level(top)!;
    for (final at in [lvl.entryStone, lvl.shaftStone!]) {
      final i = lvl.idx(at.$1, at.$2);
      for (final st in [
        MineLevelState(dug: {i}),
        MineLevelState(dug: {i}, torches: {i}),
        MineLevelState(torches: {i}),
        MineLevelState(grown: {i: Tile.ore}),
      ]) {
        expect(MiningRules.tileAt(lvl, st, at.$1, at.$2), Tile.waystone);
        expect(MiningRules.canTorch(lvl, st, at.$1, at.$2), isFalse);
      }
    }
  });

  test('viaja por la red, y el viaje normal no cambia', () {
    final back = ActionJson.fromJson(
        ActionJson.toJson(TravelAction(below, stone: 3))) as TravelAction;
    expect((back.place, back.stone), (below, 3));
    expect(ActionJson.toJson(TravelAction(below)).containsKey('st'), isFalse);
  });

  (WorldEngine, SessionWorld) free() {
    final we = WorldEngine(sessionEngine(zones: true, freeMovement: true));
    final w = we.create(we.engine.create());
    we.addPlayer(w, 'p0', newProfile('Ana', 'guerrero').copyWith(level: 40));
    we.addPlayer(w, 'p1', newProfile('Beto', 'mago').copyWith(level: 40));
    for (final id in ['p0', 'p1']) {
      for (final to in [kBosque, top]) {
        expect(we.apply(w, id, TravelAction(to)), isNotNull, reason: to);
      }
    }
    return (we, w);
  }

  test('salas separadas: cada uno activa las suyas y viaja solo', () {
    final (we, w) = free();
    GameSession room(String id) => w.rooms[w.roomOf(id)]!;
    TownState town() => room('p0').town;

    stand(room('p0'), 'p0', 0);
    // Not active yet, and one out of reach cannot be activated.
    expect(we.apply(w, 'p0', TravelAction(below, stone: 2)), isNull);
    expect(we.apply(w, 'p0', const WaystoneAction(1)), isNull);
    expect(we.apply(w, 'p0', const WaystoneAction(0)), isNotNull);
    expect(MineStoneRules.isActive(town(), 'Ana', top, 0), isTrue);
    expect(MineStoneRules.isActive(town(), 'Beto', top, 0), isFalse);

    // The destination has to be active too.
    expect(we.apply(w, 'p0', TravelAction(below, stone: 2)), isNull);
    expect(we.apply(w, 'p0', TravelAction(below)), isNotNull);
    stand(room('p0'), 'p0', 3);
    final deepShaft = room('p0').players['p0']!;
    expect(
        MineStoneRules.near(below, deepShaft.x, deepShaft.y,
            worldId: room('p0').worldId),
        3);
    expect(we.apply(w, 'p0', const WaystoneAction(3)), isNotNull);

    // Back to the top one, beside it; Beto never moved.
    expect(we.apply(w, 'p0', TravelAction(below, stone: 0)), isNull,
        reason: 'the place and the stone have to match');
    expect(we.apply(w, 'p0', TravelAction(top, stone: 0)), isNotNull);
    expect(w.roomOf('p0'), top);
    expect(w.roomOf('p1'), top);
    final p = room('p0').players['p0']!;
    final a = MineStoneRules.arrival(top, 0, worldId: room('p0').worldId)!;
    expect((p.x, p.y), (a.x, a.y));

    // Beto has none, and far from any stone nobody travels.
    stand(room('p1'), 'p1', 0);
    expect(we.apply(w, 'p1', TravelAction(below, stone: 3)), isNull);
    p
      ..x = a.x + 100
      ..y = a.y + 32;
    expect(we.apply(w, 'p0', TravelAction(below, stone: 3)), isNull);
  });

  test('sala única: mismo nivel y otro nivel, revisado por el anfitrión', () {
    final e = sessionEngine(zones: true);
    var s = e.addPlayer(
        e.create(), 'p0', newProfile('Ana', 'guerrero').copyWith(level: 40))!.state;
    for (final to in [kBosque, top]) {
      s = e.apply(s, 'p0', TravelAction(to))!.state;
    }
    stand(s, 'p0', 0);
    s = e.apply(s, 'p0', const WaystoneAction(0))!.state;
    expect(e.apply(s, 'p0', const WaystoneAction(0, to: 1)), isNull);
    stand(s, 'p0', 1);
    s = e.apply(s, 'p0', const WaystoneAction(1))!.state;
    // Same level.
    s = e.apply(s, 'p0', const WaystoneAction(1, to: 0))!.state;
    final a = MineStoneRules.arrival(top, 0, worldId: s.worldId)!;
    expect((s.players['p0']!.x, s.players['p0']!.y), (a.x, a.y));
    // Another level.
    expect(e.apply(s, 'p0', TravelAction(below, stone: 2)), isNull);
    s.town = MineStoneRules.activate(s.town, 'Ana', below, 2);
    s = e.apply(s, 'p0', TravelAction(below, stone: 2))!.state;
    expect(s.place, below);
    final b = MineStoneRules.arrival(below, 2, worldId: s.worldId)!;
    expect((s.players['p0']!.x, s.players['p0']!.y), (b.x, b.y));
    // Never to another mine.
    final other = MiningRules.placeOf(
        kBiomeBases.keys.firstWhere((b) => b != kBosque), 0);
    s.town = MineStoneRules.activate(s.town, 'Ana', other, 0);
    expect(e.apply(s, 'p0', TravelAction(other, stone: 0)), isNull);
  });
}
