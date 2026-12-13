import 'dart:math' as math;
import 'dart:typed_data';

import '../../../game_engine/data/biomes_catalog.dart' show kBiomeBases;
import '../../../game_engine/models/game_map.dart';
import 'survivor_catalog.dart';

/// The level of a run (§ 13.3): wide open ground in the look of a world
/// biome (its theme draws the tiles), with short mountain ridges that
/// never close a ring, small groves spread apart and a few ponds. Built
/// from the run's seed alone, so the host and every client build the
/// very same map without sending it. Foes walk around it all by a flow
/// field ([flow]); only bosses ignore it.
class SurvivorLayout {
  SurvivorLayout._(this.map, this.startX, this.startY);

  static const ts = 16.0;
  static const tilesW = 140, tilesH = 104;

  /// The tiles, drawn by the world's own tile painter.
  final GameMap map;

  /// Where the heroes appear: open ground near the middle.
  final double startX, startY;

  double get width => map.width * ts;
  double get height => map.height * ts;

  static final _cache = <(int, int), SurvivorLayout>{};

  /// Same [seed] and [mapIndex] = same layout (cached).
  static SurvivorLayout of(int seed, int mapIndex) {
    final hit = _cache[(seed, mapIndex)];
    if (hit != null) return hit;
    if (_cache.length > 8) _cache.clear();
    return _cache[(seed, mapIndex)] = _generate(seed, mapIndex);
  }

  /// Biome id of a map (`bosque`, `ruinas`…).
  static String biomeOf(MapDef m) => m.biome.replaceAll('_ext', '');

  static SurvivorLayout _generate(int seed, int mapIndex) {
    final def = SurvivorCatalog
        .maps[mapIndex.clamp(0, SurvivorCatalog.maps.length - 1)];
    final theme = kBiomeBases[biomeOf(def)]?.theme ?? def.biome;
    final rng = math.Random(seed * 31 + mapIndex * 7919);
    const w = tilesW, h = tilesH;
    final g = List.generate(h, (_) => List.filled(w, Tile.grass));
    const cx = w ~/ 2, cy = h ~/ 2;
    bool inside(int x, int y) => x >= 2 && y >= 2 && x < w - 2 && y < h - 2;
    bool nearStart(int x, int y, int r) =>
        (x - cx) * (x - cx) + (y - cy) * (y - cy) < r * r;
    bool free(int x, int y) => inside(x, y) && g[y][x] == Tile.grass;

    // A frame of trees bounds the world.
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final edge = math.min(math.min(x, y), math.min(w - 1 - x, h - 1 - y));
        if (edge < 2 || (edge == 2 && rng.nextDouble() < 0.5)) {
          g[y][x] = Tile.tree;
        }
      }
    }
    // Ponds: small ellipses.
    for (var i = 0, n = 3 + rng.nextInt(3); i < n; i++) {
      final px = 8 + rng.nextInt(w - 16), py = 8 + rng.nextInt(h - 16);
      if (nearStart(px, py, 20)) continue;
      final rx = 3 + rng.nextInt(4), ry = 2 + rng.nextInt(3);
      for (var y = py - ry; y <= py + ry; y++) {
        for (var x = px - rx; x <= px + rx; x++) {
          final dx = (x - px) / rx, dy = (y - py) / ry;
          if (dx * dx + dy * dy <= 1 && free(x, y)) g[y][x] = Tile.water;
        }
      }
    }
    // Ridges: short open lines of mountains, gently bending; never a ring.
    for (var i = 0, n = 9 + rng.nextInt(5); i < n; i++) {
      var x = 6 + rng.nextInt(w - 12), y = 6 + rng.nextInt(h - 12);
      if (nearStart(x, y, 18)) continue;
      var a = rng.nextDouble() * math.pi * 2;
      final len = 7 + rng.nextInt(10);
      final thick = 1 + rng.nextInt(2);
      var fx = x.toDouble(), fy = y.toDouble();
      for (var k = 0; k < len; k++) {
        a += (rng.nextDouble() - 0.5) * 0.5;
        fx += math.cos(a);
        fy += math.sin(a);
        x = fx.round();
        y = fy.round();
        for (var oy = 0; oy < thick; oy++) {
          for (var ox = 0; ox < thick; ox++) {
            if (free(x + ox, y + oy) && !nearStart(x + ox, y + oy, 14)) {
              g[y + oy][x + ox] = Tile.rock;
            }
          }
        }
      }
    }
    // Groves: a few trees spread out, with room to walk between them.
    for (var i = 0, n = 22 + rng.nextInt(8); i < n; i++) {
      final gx = 5 + rng.nextInt(w - 10), gy = 5 + rng.nextInt(h - 10);
      if (nearStart(gx, gy, 14)) continue;
      for (var k = 0, m = 3 + rng.nextInt(6); k < m; k++) {
        final x = gx + rng.nextInt(7) - 3, y = gy + rng.nextInt(7) - 3;
        if (!free(x, y)) continue;
        // Never two trees side by side: always a gap to pass.
        var crowded = false;
        for (var oy = -1; oy <= 1 && !crowded; oy++) {
          for (var ox = -1; ox <= 1; ox++) {
            if ((ox != 0 || oy != 0) && g[y + oy][x + ox] == Tile.tree) {
              crowded = true;
              break;
            }
          }
        }
        if (!crowded) g[y][x] = Tile.tree;
      }
    }
    // Paths and bare ground for variety (walkable).
    for (var i = 0; i < 3; i++) {
      var x = 3 + rng.nextInt(w - 6), y = rng.nextBool() ? 3 : h - 4;
      final down = y < h / 2;
      while (y > 2 && y < h - 3) {
        if (g[y][x] == Tile.grass) g[y][x] = Tile.path;
        y += down ? 1 : -1;
        if (rng.nextDouble() < 0.35) x = (x + rng.nextInt(3) - 1).clamp(3, w - 4);
      }
    }
    for (var i = 0; i < 40; i++) {
      final px = rng.nextInt(w), py = rng.nextInt(h);
      for (var k = 0; k < 6; k++) {
        final x = px + rng.nextInt(3) - 1, y = py + rng.nextInt(3) - 1;
        if (free(x, y)) g[y][x] = Tile.floor;
      }
    }
    final map = GameMap(
      width: w,
      height: h,
      rows: [for (final r in g) r.join()],
      theme: theme,
      spawn: const WorldPoint(cx * ts, cy * ts),
      lobby: true,
    );
    return SurvivorLayout._(map, (cx + 0.5) * ts, (cy + 0.5) * ts);
  }

  /// Solid per tile (`y * width + x`).
  /// Steps from the start: open ground with -1 is a closed pocket,
  /// where no foe is born.
  late final Int32List reach = flow([(startX, startY)]);

  late final Uint8List _solid = () {
    final s = Uint8List(map.width * map.height);
    for (var y = 0; y < map.height; y++) {
      for (var x = 0; x < map.width; x++) {
        final edge = x < 1 || y < 1 || x >= map.width - 1 || y >= map.height - 1;
        if (edge || !Tile.isWalkable(map.tileAt(x, y))) s[y * map.width + x] = 1;
      }
    }
    return s;
  }();

  /// Steps (8 directions) from every open tile to the nearest of
  /// [sources] (px); -1 = unreachable. Foes follow it downhill.
  Int32List flow(List<(double, double)> sources) {
    final w = map.width, h = map.height;
    final d = Int32List(w * h)..fillRange(0, w * h, -1);
    final q = Int32List(w * h);
    var head = 0, tail = 0;
    for (final (x, y) in sources) {
      final tx = (x / ts).floor().clamp(0, w - 1);
      final ty = (y / ts).floor().clamp(0, h - 1);
      final i = ty * w + tx;
      if (d[i] == 0) continue;
      d[i] = 0;
      q[tail++] = i;
    }
    while (head < tail) {
      final i = q[head++];
      final x = i % w, y = i ~/ w;
      for (var oy = -1; oy <= 1; oy++) {
        for (var ox = -1; ox <= 1; ox++) {
          if (ox == 0 && oy == 0) continue;
          final nx = x + ox, ny = y + oy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final n = ny * w + nx;
          if (d[n] >= 0 || _solid[n] == 1) continue;
          // No cutting corners between two solid tiles.
          if (ox != 0 && oy != 0 &&
              (_solid[y * w + nx] == 1 || _solid[ny * w + x] == 1)) {
            continue;
          }
          d[n] = d[i] + 1;
          q[tail++] = n;
        }
      }
    }
    return d;
  }

  /// Where a foe at [x], [y] should head next on field [d]: the centre
  /// of the best neighbour tile; `null` = already in a source tile or
  /// off the field (go straight).
  (double, double)? next(Int32List d, double x, double y) {
    final w = map.width, h = map.height;
    final tx = (x / ts).floor(), ty = (y / ts).floor();
    if (tx < 0 || ty < 0 || tx >= w || ty >= h) return null;
    final here = d[ty * w + tx];
    if (here <= 1) return null;
    var best = here, bx = -1, by = -1;
    for (var oy = -1; oy <= 1; oy++) {
      for (var ox = -1; ox <= 1; ox++) {
        final nx = tx + ox, ny = ty + oy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        final v = d[ny * w + nx];
        if (v < 0 || v >= best) continue;
        if (ox != 0 && oy != 0 &&
            (_solid[ty * w + nx] == 1 || _solid[ny * w + tx] == 1)) {
          continue;
        }
        best = v;
        bx = nx;
        by = ny;
      }
    }
    if (bx < 0) return null;
    return ((bx + 0.5) * ts, (by + 0.5) * ts);
  }

  /// Distance in steps on [d] of the tile at [x], [y] (-1 = can't reach).
  int stepsOn(Int32List d, double x, double y) {
    final tx = (x / ts).floor(), ty = (y / ts).floor();
    if (tx < 0 || ty < 0 || tx >= map.width || ty >= map.height) return -1;
    return d[ty * map.width + tx];
  }

  bool _solidTile(int tx, int ty) {
    if (tx < 1 || ty < 1 || tx >= map.width - 1 || ty >= map.height - 1) {
      return true;
    }
    return _solid[ty * map.width + tx] == 1;
  }

  /// Whether tile-space point [x], [y] (px) is open ground.
  bool open(double x, double y) =>
      !_solidTile((x / ts).floor(), (y / ts).floor());

  /// [x], [y] kept inside the map and moved out of every solid tile a
  /// body of radius [r] overlaps (slides along walls).
  (double, double) pushOut(double x, double y, double r) {
    x = x.clamp(ts + r, width - ts - r);
    y = y.clamp(ts + r, height - ts - r);
    final tx0 = ((x - r) / ts).floor(), tx1 = ((x + r) / ts).floor();
    final ty0 = ((y - r) / ts).floor(), ty1 = ((y + r) / ts).floor();
    for (var ty = ty0; ty <= ty1; ty++) {
      for (var tx = tx0; tx <= tx1; tx++) {
        if (!_solidTile(tx, ty)) continue;
        final nx = x.clamp(tx * ts, (tx + 1) * ts);
        final ny = y.clamp(ty * ts, (ty + 1) * ts);
        final dx = x - nx, dy = y - ny;
        final d2 = dx * dx + dy * dy;
        if (d2 >= r * r) continue;
        if (d2 < 0.0001) {
          // Centre inside the tile: out by the nearest side.
          final left = x - tx * ts, right = (tx + 1) * ts - x;
          final top = y - ty * ts, bottom = (ty + 1) * ts - y;
          final m = [left, right, top, bottom].reduce(math.min);
          if (m == left) {
            x = tx * ts - r;
          } else if (m == right) {
            x = (tx + 1) * ts + r;
          } else if (m == top) {
            y = ty * ts - r;
          } else {
            y = (ty + 1) * ts + r;
          }
          continue;
        }
        final d = math.sqrt(d2);
        x = nx + dx / d * r;
        y = ny + dy / d * r;
      }
    }
    return (x, y);
  }

  /// A body of radius [r] at [x], [y] would touch a solid tile.
  bool blocked(double x, double y, double r) {
    final tx0 = ((x - r) / ts).floor(), tx1 = ((x + r) / ts).floor();
    final ty0 = ((y - r) / ts).floor(), ty1 = ((y + r) / ts).floor();
    for (var ty = ty0; ty <= ty1; ty++) {
      for (var tx = tx0; tx <= tx1; tx++) {
        if (_solidTile(tx, ty)) return true;
      }
    }
    return false;
  }

  /// Share of walkable tiles (tests and tuning).
  double get openShare {
    var open = 0;
    for (var y = 0; y < map.height; y++) {
      for (var x = 0; x < map.width; x++) {
        if (!_solidTile(x, y)) open++;
      }
    }
    return open / (map.width * map.height);
  }
}
