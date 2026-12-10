import '../data/town_layout.dart';
import '../models/game_map.dart' show Tile;
import '../models/world_save.dart';
import 'animal_rules.dart' show AnimalRules;
import 'cart_station_rules.dart';

/// El plano del pueblo de un mundo (town_editor.md § 4): los tiles que
/// salen de `TownState` (ampliaciones por lado, construcciones, caminos
/// pintados por los jugadores). Puro y determinista: el mismo estado da el mismo mapa
/// en el anfitrión y en cada cliente.
class TownPlan {
  TownPlan._(this.width, this.height, this.ox, this.oy, this.tiles,
      this.unreached, this.hand);

  final int width, height;

  /// Origen del pueblo base dentro del mapa.
  final int ox, oy;
  final List<List<String>> tiles;

  /// Places, buildings and the way out ([exitId]) one can't walk to from
  /// the plaza, also over grass (§ 4.1). Fences don't count.
  final Set<String> unreached;

  /// Hand-drawn path tiles that show (map coordinates → material id,
  /// town_editor.md § 4.6); the ones under a building are hidden.
  final Map<(int, int), String> hand;

  /// Id of the south exit in [unreached].
  static const exitId = '@exit';

  /// Material of the path on map tile ([x], [y]), or `null`.
  String? materialAt(int x, int y) => hand[(x, y)];

  String at(int x, int y) =>
      x < 0 || y < 0 || x >= width || y >= height ? Tile.tree : tiles[y][x];

  static int widthOf(TownState s) =>
      TownLayout.width +
      kTownStrip * (s.side(TownSide.este) + s.side(TownSide.oeste));
  static int heightOf(TownState s) =>
      TownLayout.height +
      kTownStrip * (s.side(TownSide.norte) + s.side(TownSide.sur));

  /// Los lugares del pueblo en su posición de este mundo (coordenadas del
  /// pueblo base; town_editor.md § 3.3): los movidos donde los dejó el
  /// dueño, el resto en su lugar de siempre. Mismo orden que
  /// `TownLayout.landmarks` (la prioridad de las etiquetas).
  ///
  /// La ARMERÍA y el TALLER DE OFICIOS (v0.32.3, `TownLayout.lateSpots`)
  /// llegaron después: en un pueblo guardado antes, si su lugar de
  /// siempre ya está ocupado (una construcción, un faro, otro lugar
  /// movido), sin marca propia van al hueco libre más cercano
  /// (town_editor.md § 3.3).
  ///
  /// Memorizado (exploration.md § "Rendimiento"): con un lugar tardío
  /// tapado, ubicarlo recorre todo el pueblo, y esto se pide decenas de
  /// veces por cuadro (carteles, cofres, pescadores, avisos). Por
  /// instancia de [TownState] (es inmutable) y, si llega otra con el
  /// mismo plano (cambió una parcela o un cofre), por su clave.
  static List<TownLandmark> landmarksOf(TownState s) {
    final hit = _landmarks[s];
    if (hit != null) return hit;
    final key = _layoutKey(s);
    final byKey = _landmarksByKey[key];
    if (byKey != null) return _landmarks[s] = byKey;
    if (_landmarksByKey.length > 16) _landmarksByKey.clear();
    return _landmarks[s] = _landmarksByKey[key] = _computeLandmarks(s);
  }

  /// A copy of [s] whose places are [places], to try them out.
  static TownState withPlaces(TownState s, List<TownLandmark> places) {
    final probe = s.copyWith();
    _landmarks[probe] = places;
    return probe;
  }

  static final _landmarks = Expando<List<TownLandmark>>('lugares');
  static final _landmarksByKey = <String, List<TownLandmark>>{};
  static final _reserved = Expando<List<TownRect>>('reservado');

  /// Lo que mueve los lugares: lados, marcas, construcciones y faros.
  static String _layoutKey(TownState s) => [
        for (final v in TownSide.values) s.side(v),
        for (final e in s.marks.entries) '${e.key}:${e.value.$1}.${e.value.$2}',
        for (final b in s.builds)
          '${b.id}:${b.kind.name}:${b.parts.map((p) => p.toJson().join('.')).join('/')}',
        for (final (x, y) in s.lights) 'f$x.$y',
        if (s.ending != null) 'end',
        // Until its station is settled, what it must not cover.
        if (!CartStationRules.settled(s)) ...[
          for (final d in s.decor) 'd${d.$1}${d.$2}.${d.$3}',
          for (final (x, y) in s.paths.keys) 'p$x.$y',
        ],
      ].join(',');

  static List<TownLandmark> _computeLandmarks(TownState s) {
    var raw = _rawLandmarks(s);
    for (final spot in TownLayout.lateSpots) {
      final i = raw.indexWhere((l) => l.spot == spot);
      final def = raw[i];
      if (s.marks.containsKey(def.id)) continue;
      if (!_blocked(s, raw, def.x, def.y, def)) continue;
      final (x, y) = _freeSpot(s, raw, def);
      raw = [...raw]..[i] = def.at(x, y);
    }
    // The heroes statue (ending.md § 3): its mark, or north of the
    // fountain (the nearest free place if that one is taken).
    if (s.ending != null && !s.marks.containsKey(TownLayout.heroStatue.id)) {
      final f = raw.firstWhere((l) => l.spot == TownSpot.fountain);
      final def = TownLayout.heroStatue.at(f.x - 1, f.y - 3);
      final i = raw.indexWhere((l) => l.spot == TownSpot.heroes);
      final (x, y) =
          _blocked(s, raw, def.x, def.y, def) ? _freeSpot(s, raw, def) : (def.x, def.y);
      raw = [...raw]..[i] = def.at(x, y);
    }
    // Everything else stays where it was with the old 2 × 1 station; the
    // 4 × 3 one fits in around it (mining_smithing.md § 1.8).
    final station = CartStationRules.station(s, raw);
    return [
      for (final l in raw) l.spot == TownSpot.carts ? station : l,
    ];
  }

  /// The places by mark, with the old 2 × 1 cart station.
  static List<TownLandmark> _rawLandmarks(TownState s) => [
        for (final l in [
          ...TownLayout.landmarks,
          if (s.ending != null) TownLayout.heroStatue,
        ])
          if (s.marks[l.id] case (final x, final y))
            _old(l).at(x, y)
          else
            _old(l),
      ];

  static TownLandmark _old(TownLandmark l) =>
      l.spot == TownSpot.carts ? TownLayout.oldCarts : l;

  /// ¿El lugar [l] con su esquina en ([x], [y]) pisa algo de [s]?
  static bool _blocked(
      TownState s, List<TownLandmark> raw, int x, int y, TownLandmark l) {
    final r = TownRect(x, y, l.w, l.h);
    final (ox, oy) = s.origin;
    if (x + ox < 2 ||
        y + oy < 2 ||
        r.right + ox > widthOf(s) - 2 ||
        r.bottom + oy > heightOf(s) - 2) {
      return true;
    }
    for (final o in raw) {
      if (o.spot == l.spot) continue;
      if (TownRect(o.x, o.y, o.w, o.h).inflate(1).overlaps(r)) return true;
    }
    for (final p in _lanes(s, raw)) {
      if (p.overlaps(r)) return true;
    }
    for (final b in s.builds) {
      if (b.parts.any((p) => p.inflate(2).overlaps(r))) return true;
    }
    for (final (tx, ty) in [...TownLayout.trees, ...s.lights]) {
      if (r.contains(tx, ty)) return true;
    }
    return false;
  }

  /// El hueco libre más cercano a la posición de siempre de [l] (o esa
  /// misma si no hay ninguno).
  static (int, int) _freeSpot(
      TownState s, List<TownLandmark> raw, TownLandmark l) {
    final (ox, oy) = s.origin;
    (int, int)? best;
    var bd = 1 << 30;
    for (var y = 2 - oy; y + l.h + oy <= heightOf(s) - 2; y++) {
      for (var x = 2 - ox; x + l.w + ox <= widthOf(s) - 2; x++) {
        final d = (x - l.x).abs() + (y - l.y).abs();
        if (d >= bd || _blocked(s, raw, x, y, l)) continue;
        (bd, best) = (d, (x, y));
      }
    }
    return best ?? (l.x, l.y);
  }

  /// Tiles (base-town coordinates) where no solid decor may go
  /// (town_editor.md § 4.5): for every place, the whole row right in
  /// front of it (its door side, south) and the tile below the middle of
  /// that row (the exit landing and the party spread around it).
  static Set<(int, int)> doorClearance(TownState s) {
    return {for (final l in landmarksOf(s)) ...frontOf(l)};
  }

  /// The tiles of [doorClearance] for the place [l] alone.
  static Set<(int, int)> frontOf(TownLandmark l) => {
        for (var x = l.x - 1; x <= l.x + l.w; x++) (x, l.y + l.h),
        (l.x + l.w ~/ 2, l.y + l.h + 1),
        if (l.w.isEven) (l.x + l.w ~/ 2 - 1, l.y + l.h + 1),
      };

  /// El lugar [spot] en este mundo.
  static TownLandmark landmarkOf(TownState s, TownSpot spot) =>
      landmarksOf(s).firstWhere((l) => l.spot == spot);

  /// ¿Algún lugar quedó fuera de su posición de siempre?
  static bool rearranged(TownState s) {
    for (final l in TownLayout.landmarks.map(_old)) {
      final m = s.marks[l.id];
      if (m != null && m != (l.x, l.y)) return true;
    }
    return false;
  }

  /// Where the town used to lay its fixed paths (none is drawn or
  /// reserved any more). Only so signs, chests, loose trees and late
  /// places stay where every saved town already has them.
  static List<TownRect> _lanes(TownState s, List<TownLandmark> marks) {
    final south = heightOf(s) - s.origin.$2;
    if (!rearranged(s)) {
      return [
        const TownRect(3, 5, 28, 1),
        TownRect(16, 5, 2, south - 5),
        const TownRect(14, 8, 6, 6),
        const TownRect(11, 16, 16, 1),
      ];
    }
    final f = marks.firstWhere((l) => l.spot == TownSpot.fountain);
    return [
      TownRect(f.x - 2, f.y - 2, 6, 6),
      TownRect(f.x, f.y + 4, 2, south > f.y + 4 ? south - f.y - 4 : 0),
    ];
  }

  /// The old lanes of [s]: still where people pass the most.
  static List<TownRect> lanes(TownState s) => _lanes(s, _rawLandmarks(s));

  /// Places, with one tile around, and the old lanes: where signs and
  /// chests don't go.
  static List<TownRect> signKeepOut(TownState s) => _keepOut[s] ??=
      List.unmodifiable([
        for (final l in landmarksOf(s))
          TownRect(l.x, l.y, l.w, l.h).inflate(1),
        ..._lanes(s, _rawLandmarks(s)),
      ]);
  static final _keepOut = Expando<List<TownRect>>('signKeepOut');

  /// The south exit (base-town coordinates): the gap in the trees below
  /// the fountain and the tile to walk out through.
  static TownRect exitOf(TownState s) {
    final f = landmarkOf(s, TownSpot.fountain);
    return TownRect(f.x, heightOf(s) - s.origin.$2 - 3, 2, 3);
  }

  /// Always clear (base-town coordinates): the square around the
  /// fountain, where everyone appears (south of it) and the exit.
  static List<TownRect> plaza(TownState s) {
    final f = landmarkOf(s, TownSpot.fountain);
    return [
      TownRect(f.x - 2, f.y - 2, 6, 6),
      TownRect(f.x, f.y + 4, 2, 2),
      exitOf(s),
    ];
  }

  /// Lugares (con un tile de margen), la plaza y la salida: ahí no se
  /// construye.
  static List<TownRect> reserved(TownState s) => _reserved[s] ??=
      List.unmodifiable([
        for (final l in landmarksOf(s))
          TownRect(l.x, l.y, l.w, l.h).inflate(1),
        ...plaza(s),
      ]);

  /// El cartel de [b]: el primer lugar de `signSpots` fuera de
  /// [signKeepOut] y de las construcciones (si ninguno, el primero).
  static (int, int) signOf(TownState s, TownBuild b) {
    // Asked for every build many times per step (chests look at every
    // sign): once per town state and build (v0.49.69, big farm towns).
    final m = _signMemo[s] ??= Map<TownBuild, (int, int)>.identity();
    return m[b] ??= _signOf(s, b);
  }

  static final _signMemo = Expando<Map<TownBuild, (int, int)>>();

  static (int, int) _signOf(TownState s, TownBuild b) {
    final res = signKeepOut(s);
    for (final (x, y) in b.signSpots) {
      final r = TownRect(x, y, 1, 1);
      if (res.any((o) => o.overlaps(r))) continue;
      if (s.builds.any((o) => o.contains(x, y))) continue;
      return (x, y);
    }
    return b.signSpots.first;
  }

  static final _cache = <String, TownPlan>{};

  /// Lo que cambia el plano (no las parcelas ni los peces).
  static String keyOf(TownState s) => [
        for (final v in TownSide.values) s.side(v),
        for (final l in landmarksOf(s)) '${l.id}:${l.x}.${l.y}.${l.w}',
        for (final b in s.builds)
          '${b.id}:${b.kind.name}:${b.parts.map((p) => p.toJson().join('.')).join('/')}',
        for (final e in s.paths.entries) 'p${e.key.$1}.${e.key.$2}${e.value}',
        for (final (x, y) in TownLayout.trees)
          if (s.cleared.contains((x, y))) 'c$x.$y',
      ].join(',');

  static TownPlan of(TownState s) {
    final key = keyOf(s);
    final hit = _cache[key];
    if (hit != null) return hit;
    if (_cache.length > 16) _cache.clear();
    return _cache[key] = _build(s);
  }

  static int _hash(int x, int y) {
    var h = x * 374761393 + y * 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    return (h ^ (h >> 16)) & 0x7fffffff;
  }

  static TownPlan _build(TownState s) {
    final w = widthOf(s), h = heightOf(s);
    final (ox, oy) = s.origin;
    final t = [
      for (var y = 0; y < h; y++)
        [
          for (var x = 0; x < w; x++)
            x <= 1 || y == 0 || x >= w - 2 || y == h - 1
                ? Tile.tree
                : Tile.grass,
        ],
    ];
    void put(TownRect r, String c) {
      for (var y = r.y; y < r.bottom; y++) {
        for (var x = r.x; x < r.right; x++) {
          final mx = x + ox, my = y + oy;
          if (mx >= 0 && my >= 0 && mx < w && my < h) t[my][mx] = c;
        }
      }
    }

    // Trees never on a door, its front or the exit landing (§ 4.5):
    // derived every load, so old saves are fixed too.
    final clear = doorClearance(s);
    final lanes = _lanes(s, _rawLandmarks(s));
    for (final (x, y) in TownLayout.trees) {
      // Cleared by the players (cozy_life.md § 3.2). Only its tile goes:
      // whatever is placed by itself still counts every tree.
      if (s.cleared.contains((x, y)) || clear.contains((x, y))) continue;
      if (lanes.any((l) => l.contains(x, y))) continue;
      t[y + oy][x + ox] = Tile.tree;
    }
    put(exitOf(s), Tile.grass);
    // Construcciones: huertas de tierra; lagos de agua con orilla
    // orgánica (esquinas de pasto y, si se fusionaron, mordiscos).
    for (final b in s.builds) {
      if (b.kind.ranch) {
        // Coop / barn (animals.md § 3): solid house, walkable fenced yard.
        for (final p in b.parts) {
          put(p, Tile.grass);
        }
        put(AnimalRules.houseOf(b), Tile.house);
        continue;
      }
      final water = b.kind == BuildKind.lago;
      for (final p in b.parts) {
        put(
            p,
            water
                ? Tile.water
                : b.kind.house
                    ? Tile.house
                    : Tile.soil);
      }
      if (b.kind == BuildKind.home) {
        // Player house (player_house.md § 1): its door, bottom middle.
        final r = b.bounds;
        put(TownRect(r.x + r.w ~/ 2, r.bottom - 1, 1, 1), Tile.homeDoor);
      }
      if (!water) continue;
      bool inLake(int x, int y) => b.contains(x, y);
      bool edge(int x, int y) =>
          !inLake(x - 1, y) || !inLake(x + 1, y) ||
          !inLake(x, y - 1) || !inLake(x, y + 1);
      final bites = <(int, int)>[];
      for (final p in b.parts) {
        for (final (cx, cy, dx, dy) in [
          (p.x, p.y, 1, 1),
          (p.right - 1, p.y, -1, 1),
          (p.x, p.bottom - 1, 1, -1),
          (p.right - 1, p.bottom - 1, -1, -1),
        ]) {
          final outX = !inLake(cx - dx, cy), outY = !inLake(cx, cy - dy);
          if (outX && outY) {
            bites.add((cx, cy));
            if (b.parts.length > 1 && _hash(cx, cy) % 2 == 0) {
              bites.add((cx + dx, cy));
              bites.add((cx, cy + dy));
            }
          }
        }
      }
      for (final (x, y) in bites) {
        if (edge(x, y)) put(TownRect(x, y, 1, 1), Tile.grass);
      }
      // Muelles: en la orilla de cada parte (town_editor.md § 4.3).
      for (final p in b.parts) {
        for (final (x, y) in [
          (p.right - 1, p.y + 1),
          (p.right - 1, p.bottom - 2),
          (p.x + 3, p.y),
        ]) {
          final mx = x + ox, my = y + oy;
          if (mx < 0 || my < 0 || mx >= w || my >= h) continue;
          if (t[my][mx] != Tile.water || !edge(x, y)) continue;
          put(TownRect(x, y, 1, 1), Tile.fishing);
        }
      }
    }
    for (final b in s.builds) {
      final (sx, sy) = signOf(s, b);
      put(TownRect(sx, sy, 1, 1), Tile.sign);
    }
    final marks = landmarksOf(s);
    for (final l in marks) {
      put(TownRect(l.x, l.y, l.w, l.h), l.tile);
    }
    // Painted paths (§ 4.6) on bare grass, the only paths there are. One
    // under something is hidden.
    final hand = <(int, int), String>{};
    for (final e in s.paths.entries) {
      final mx = e.key.$1 + ox, my = e.key.$2 + oy;
      if (mx < 0 || my < 0 || mx >= w || my >= h) continue;
      if (t[my][mx] != Tile.grass) continue;
      t[my][mx] = Tile.path;
      hand[(mx, my)] = e.value;
    }
    final plan = TownPlan._(w, h, ox, oy, t, <String>{}, hand);
    final walk = plan.walkable(s);
    bool near(TownRect bb, bool Function(int, int) inside) {
      // A house or place opens south: if that tile is open, it is the one
      // to reach; otherwise any tile at its side.
      for (var y = bb.y - 1; y <= bb.bottom; y++) {
        for (var x = bb.x - 1; x <= bb.right; x++) {
          if (inside(x, y)) continue;
          if (!walk.contains((x, y))) continue;
          if (inside(x - 1, y) ||
              inside(x + 1, y) ||
              inside(x, y - 1) ||
              inside(x, y + 1)) {
            return true;
          }
        }
      }
      return false;
    }

    bool reaches(TownRect bb, bool Function(int, int) inside, bool door) {
      if (door) {
        final (dx, dy) = doorOf(bb);
        if (Tile.isWalkable(plan.at(dx + ox, dy + oy))) {
          return walk.contains((dx, dy));
        }
      }
      return near(bb, inside);
    }

    for (final l in marks) {
      final r = TownRect(l.x, l.y, l.w, l.h);
      if (!reaches(r, r.contains, l.spot != TownSpot.fountain)) {
        plan.unreached.add(l.id);
      }
    }
    for (final b in s.builds) {
      if (!reaches(b.bounds, b.contains, b.kind.house)) {
        plan.unreached.add(b.id);
      }
    }
    final out = exitOf(s);
    if (!walk.contains((out.x, out.bottom - 1))) plan.unreached.add(exitId);
    return plan;
  }

  /// Base-town tiles one can walk to from where players appear, over
  /// anything that is not solid nor in [blocked]. Every coop / barn counts
  /// as closed, so this never depends on where the gates are.
  Set<(int, int)> walkable(TownState s, [Set<(int, int)> blocked = const {}]) {
    final ranches = [
      for (final b in s.builds)
        if (b.kind.ranch) b,
    ];
    bool open((int, int) c) {
      final mx = c.$1 + ox, my = c.$2 + oy;
      return mx >= 0 &&
          my >= 0 &&
          mx < width &&
          my < height &&
          Tile.isWalkable(tiles[my][mx]) &&
          !blocked.contains(c) &&
          !ranches.any((b) => b.contains(c.$1, c.$2));
    }

    final f = landmarkOf(s, TownSpot.fountain);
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

  /// The tile right below the middle of [r]'s south side (base-town
  /// coordinates): where a house or a place opens (§ 4.5).
  static (int, int) doorOf(TownRect r) => (r.x + r.w ~/ 2, r.bottom);
}
