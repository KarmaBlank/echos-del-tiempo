// Nothing generated may close the way into a place (biome_regions.md):
// on the final map, with every bush in place, each dungeon entrance,
// eco portal, mine, waystone and event spot is reached on foot.
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:flutter_test/flutter_test.dart';

const _n4 = [(1, 0), (-1, 0), (0, 1), (0, -1)];

void main() {
  test('bushes and portals never block a way in', () {
    final bad = <String>[];
    addTearDown(() => BiomeRegions.bind(0));
    for (var seed = 1; seed <= 30; seed++) {
      BiomeRegions.bind(seed);
      for (final b in kBiomeBases.values) {
        final lay = biomeLayout(b.id)!;
        final rows = lay.rows(const {});
        final w = rows.first.length, h = rows.length;
        final s = (
          (lay.spawn.x / 16).floor(),
          (lay.spawn.y / 16).floor(),
        );
        Set<(int, int)> flood(bool Function(int, int) walk) {
          final out = {s};
          final q = [s];
          for (var k = 0; k < q.length; k++) {
            for (final (dx, dy) in _n4) {
              final n = (q[k].$1 + dx, q[k].$2 + dy);
              if (n.$1 < 0 || n.$2 < 0 || n.$1 >= w || n.$2 >= h) continue;
              if (walk(n.$1, n.$2) && out.add(n)) q.add(n);
            }
          }
          return out;
        }

        final seen = flood((x, y) => Tile.isWalkable(rows[y][x]));
        // The same map without its bushes: what they alone close off.
        final open = flood((x, y) =>
            Tile.isWalkable(rows[y][x]) || rows[y][x] == Tile.forage);
        final cut = [
          for (final p in open)
            if (!seen.contains(p) && rows[p.$2][p.$1] != Tile.forage) p
        ];
        if (cut.isNotEmpty) {
          bad.add('${b.id}/$seed bushes close ${cut.length} tiles, '
              'first ${cut.first}');
        }
        // No bush crowds a door (biome_regions.md § 2.5).
        for (final (x, y) in [
          for (final (_, x, y) in lay.entrances) (x, y),
          for (final (_, x, y) in lay.ecoPortals) (x, y),
          ...lay.mines,
        ]) {
          for (final f in lay.forage) {
            if ((f.x - x).abs() <= BiomeLayout.doorClearX &&
                f.y >= y &&
                f.y <= y + BiomeLayout.doorClearY) {
              bad.add('${b.id}/$seed bush (${f.x}, ${f.y}) at door ($x, $y)');
            }
          }
        }
        // A door is used from the tile below it.
        void below(String what, int x, int y) {
          if (!seen.contains((x, y + 1))) {
            bad.add('${b.id}/$seed $what ($x, $y) below="'
                '${y + 1 < h ? rows[y + 1][x] : '-'}"');
          }
        }

        void near(String what, int x, int y) {
          if (!seen.contains((x, y)) &&
              !_n4.any((d) => seen.contains((x + d.$1, y + d.$2)))) {
            bad.add('${b.id}/$seed $what ($x, $y)');
          }
        }

        for (final (z, x, y) in lay.entrances) {
          below('entrance $z', x, y);
        }
        for (final (z, x, y) in lay.ecoPortals) {
          near('portal $z', x, y);
          below('portal $z', x, y);
        }
        for (final (x, y) in lay.mines) {
          near('mine', x, y);
        }
        for (final p in lay.waystones) {
          near('waystone', p.x, p.y);
        }
        for (final (x, y) in [...lay.eventSpots, ...lay.exploreSpots]) {
          near('event', x, y);
        }
      }
    }
    expect(bad, isEmpty, reason: '${bad.length}\n${bad.take(40).join('\n')}');
  });
}
