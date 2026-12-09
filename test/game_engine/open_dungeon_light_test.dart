import 'package:echos_del_tiempo/game_engine/data/light_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/rules/light_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Open-air dungeons at night (lighting.md § 3.3.1, § 5.1.1, § 5.5).
void main() {
  GameMap map(String theme, {bool lobby = false}) {
    final rows = [
      for (var y = 0; y < 40; y++)
        [
          for (var x = 0; x < 40; x++)
            x % 6 == 0 || y == 0 || y == 39 ? Tile.tree : Tile.floor
        ].join(),
    ];
    return GameMap(
        width: 40,
        height: 40,
        rows: rows,
        theme: theme,
        lobby: lobby,
        spawn: const WorldPoint(24, 24));
  }

  test('path glows sit on walkable tiles next to a tree, deterministic', () {
    final m = map('pradera');
    final a = LightRules.pathGlows(m, 0, 0, 40, 40);
    expect(a, isNotEmpty);
    for (final (x, y) in a) {
      expect(Tile.isWalkable(m.tileAt(x, y)), isTrue);
      final edge = [(1, 0), (-1, 0), (0, 1), (0, -1)]
          .any((d) => !Tile.isWalkable(m.tileAt(x + d.$1, y + d.$2)));
      expect(edge, isTrue);
    }
    expect(LightRules.pathGlows(m, 0, 0, 40, 40), a);
    expect(LightRules.pathGlowEmitters(m, 0, 0, 40, 40).length, a.length);
  });

  test('no path glows in caves, towns or biomes', () {
    expect(LightRules.pathGlows(map('cavernas'), 0, 0, 40, 40), isEmpty);
    expect(LightRules.pathGlows(map('pradera', lobby: true), 0, 0, 40, 40),
        isEmpty);
  });

  test('open dungeon night ambient has a floor and rain only tints', () {
    const dusk = (0.85, 0.66, 0.56), night = (0.16, 0.2, 0.4);
    final clear = LightRules.openDungeonAmbient(1, dusk: dusk, night: night);
    final rain = LightRules.openDungeonAmbient(1,
        overcast: 1, dusk: dusk, night: night);
    expect(clear.$1, greaterThanOrEqualTo(kOpenDungeonMinAmbient));
    expect(rain.$2, greaterThanOrEqualTo(kOpenDungeonMinAmbient));
    expect(rain.$3, greaterThanOrEqualTo(clear.$3 * (1 - kOpenDungeonOvercast)));
    final plain = LightRules.ambient(1, overcast: 1, dusk: dusk, night: night);
    expect(rain.$1, greaterThan(plain.$1));
  });

  test('unlit lanterns glow faintly so they can be found', () {
    expect(kTileLights[Tile.lantern], LightId.farolApagado);
    expect(kLightDefs[LightId.farolApagado]!.radius,
        lessThan(kLightDefs[LightId.farol]!.radius));
  });
}
