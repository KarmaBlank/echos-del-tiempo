import 'dart:math' as math;

import '../models/game_map.dart';
import '../data/town_layout.dart';
import '../data/tuning_catalog.dart';
import 'map_generator.dart';
import '../data/home_furniture_catalog.dart';
import 'home_interior_rules.dart';
import 'shop_interior_rules.dart';
import 'trailer_cheats.dart';

/// Colisión y movimiento en el mapa — puerto de `solidT`, `hit`,
/// `moveEnt` y de los helpers de interacción del cliente (`nearSeal`,
/// `nearArm`, `nearCounter`). Ver docs/specs/world.md.
abstract final class WorldRules {
  static const tileSize = MapGenerator.tileSize;

  /// Velocidad del jugador en px/s (`sp2` en `updateMe`); ajuste de
  /// balance `exploration.playerSpeed` (Editor → Balance → Exploración).
  static double get playerSpeed =>
      kTuning[TuningId.exploration]!.d('playerSpeed');

  /// Puntos de la caja del personaje que se prueban contra los tiles.
  static const _probes = [(-5, -3), (5, -3), (-5, 4), (5, 4)];

  /// `solidT`.
  /// [blockVoid]: el vacío cuenta como sólido (enemigos; worldgen.md § 9.3).
  static bool isSolid(GameMap map, int tx, int ty,
      {bool gateOpen = false, bool blockVoid = false}) {
    if (!map.contains(tx, ty)) return true;
    if (map.blocked.contains((tx, ty))) return true;
    final c = map.tileAt(tx, ty);
    return Tile.solidTiles.contains(c) ||
        Tile.entranceZone(c) != null ||
        (blockVoid && c == Tile.voidTile) ||
        (c == Tile.gate && !gateOpen);
  }

  /// Landing safety net (player_shop.md § 6.4): [p] itself if the
  /// character box fits there, else the centre of the nearest tile
  /// (ring by ring) where it fits. Used when entering or leaving a
  /// building so nobody lands stuck inside a tree or a wall.
  static WorldPoint safeLanding(GameMap map, WorldPoint p,
      {bool gateOpen = false, bool blockVoid = false}) {
    bool hit(WorldPoint p) => collides(map, p.x, p.y,
        gateOpen: gateOpen, blockVoid: blockVoid);
    if (!hit(p)) return p;
    final tx = (p.x / tileSize).floor(), ty = (p.y / tileSize).floor();
    final r = math.max(map.width, map.height);
    for (var d = 1; d <= r; d++) {
      WorldPoint? best;
      var bd = double.infinity;
      for (var y = ty - d; y <= ty + d; y++) {
        for (var x = tx - d; x <= tx + d; x++) {
          if ((x - tx).abs() != d && (y - ty).abs() != d) continue;
          final c = WorldPoint(x * tileSize + 8.0, y * tileSize + 8.0);
          if (hit(c)) continue;
          final dd = (c.x - p.x) * (c.x - p.x) + (c.y - p.y) * (c.y - p.y);
          if (dd < bd) (bd, best) = (dd, c);
        }
      }
      if (best != null) return best;
    }
    return p;
  }

  /// How far (tiles) [dropSpot] looks for a reachable tile.
  static const dropSearch = 4;

  /// How far (tiles) around the player and the drop [dropSpot] follows a
  /// detour, so a drop in a wall never walks a whole large map.
  static const dropDetour = 12;

  /// Where a drop meant for ([x], [y]) lands so that a player at [from]
  /// can walk to it (loot.md § 4c): there if its tile can be reached,
  /// else the centre of the nearest reachable tile within [dropSearch]
  /// tiles. With none near (a closed door in between) it stays, unless
  /// it would be inside something solid.
  static WorldPoint dropSpot(
      GameMap map, double x, double y, WorldPoint from,
      {bool gateOpen = false}) {
    bool fits(int tx, int ty) => !collides(
        map, tx * tileSize + 8.0, ty * tileSize + 8.0,
        gateOpen: gateOpen, blockVoid: true);
    final at = WorldPoint(x, y);
    final gx = (x / tileSize).floor(), gy = (y / tileSize).floor();
    final w = map.width;
    final sx = (from.x / tileSize).floor(), sy = (from.y / tileSize).floor();
    WorldPoint? best;
    var bd = double.infinity;
    if (map.contains(sx, sy)) {
      final x0 = math.min(sx, gx) - dropDetour;
      final x1 = math.max(sx, gx) + dropDetour;
      final y0 = math.min(sy, gy) - dropDetour;
      final y1 = math.max(sy, gy) + dropDetour;
      final seen = <int>{sy * w + sx};
      final q = [sy * w + sx];
      for (var i = 0; i < q.length; i++) {
        final tx = q[i] % w, ty = q[i] ~/ w;
        if (fits(tx, ty)) {
          if (tx == gx && ty == gy) return at;
          if ((tx - gx).abs() <= dropSearch && (ty - gy).abs() <= dropSearch) {
            final c = WorldPoint(tx * tileSize + 8.0, ty * tileSize + 8.0);
            final d = distance(c.x, c.y, x, y);
            if (d < bd) (bd, best) = (d, c);
          }
        }
        for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          final nx = tx + dx, ny = ty + dy;
          if (nx < x0 || nx > x1 || ny < y0 || ny > y1) continue;
          if (!map.contains(nx, ny) || seen.contains(ny * w + nx)) continue;
          if (!fits(nx, ny)) continue;
          if (seen.add(ny * w + nx)) q.add(ny * w + nx);
        }
      }
    }
    if (best != null) return best;
    return isSolid(map, gx, gy, gateOpen: gateOpen, blockVoid: true)
        ? safeLanding(map, at, gateOpen: gateOpen, blockVoid: true)
        : at;
  }

  /// El tile ([tx], [ty]) es vacío.
  static bool isVoid(GameMap map, int tx, int ty) =>
      map.contains(tx, ty) && map.tileAt(tx, ty) == Tile.voidTile;

  /// El centro del personaje en (x, y) px está sobre el vacío (se cae).
  static bool overVoid(GameMap map, double x, double y) =>
      isVoid(map, (x / tileSize).floor(), (y / tileSize).floor());

  /// The character box at (x, y) px touches a fence cell
  /// ([GameMap.blocked]; town_editor.md § 5.1). The host checks moves
  /// with it.
  static bool hitsFence(GameMap map, double x, double y) {
    if (map.blocked.isEmpty) return false;
    for (final (ox, oy) in _probes) {
      if (map.blocked.contains((((x + ox) / tileSize).floor(),
          ((y + oy) / tileSize).floor()))) {
        return true;
      }
    }
    return false;
  }

  /// `hit`: la caja del personaje en (x, y) toca algo sólido.
  static bool collides(GameMap map, double x, double y,
      {bool gateOpen = false, bool blockVoid = false}) {
    for (final (ox, oy) in _probes) {
      if (isSolid(map, ((x + ox) / tileSize).floor(),
          ((y + oy) / tileSize).floor(),
          gateOpen: gateOpen, blockVoid: blockVoid)) {
        return true;
      }
    }
    return false;
  }

  /// Direction (radians) of the next step from ([fx], [fy]) towards
  /// ([tx], [ty]) along walkable tiles (4-neighbour BFS from the target,
  /// at most [depth] tiles); `null` if there is no way that short.
  /// Field enemies chase and go home with it (exploration.md, playtest
  /// v0.49.95: a straight line left them stuck behind trees).
  static double? chaseAngle(
      GameMap map, double fx, double fy, double tx, double ty,
      {int depth = 10}) {
    final from = ((fx / 16).floor(), (fy / 16).floor());
    final to = ((tx / 16).floor(), (ty / 16).floor());
    // Same or next tile: straight at it.
    if ((from.$1 - to.$1).abs() + (from.$2 - to.$2).abs() <= 1) {
      return math.atan2(ty - fy, tx - fx);
    }
    bool open((int, int) t) =>
        !isSolid(map, t.$1, t.$2, blockVoid: true);
    // Clear straight line (every half tile): straight at it, as before.
    final len = math.sqrt((tx - fx) * (tx - fx) + (ty - fy) * (ty - fy));
    final n = (len / 8).ceil();
    var clear = true;
    for (var i = 1; i < n && clear; i++) {
      final x = fx + (tx - fx) * i / n, y = fy + (ty - fy) * i / n;
      clear = open(((x / 16).floor(), (y / 16).floor()));
    }
    if (clear) return math.atan2(ty - fy, tx - fx);
    const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];
    final dist = <(int, int), int>{to: 0};
    var frontier = [to];
    for (var d = 1; d <= depth && frontier.isNotEmpty; d++) {
      final next = <(int, int)>[];
      for (final (x, y) in frontier) {
        for (final (dx, dy) in dirs) {
          final n = (x + dx, y + dy);
          if (dist.containsKey(n)) continue;
          // The mover's own tile may be clipped by a solid corner.
          if (n != from && !open(n)) continue;
          dist[n] = d;
          next.add(n);
        }
      }
      if (dist.containsKey(from)) break;
      frontier = next;
    }
    final here = dist[from];
    if (here == null) return null;
    (int, int)? step;
    for (final (dx, dy) in dirs) {
      final n = (from.$1 + dx, from.$2 + dy);
      if (dist[n] == here - 1) {
        step = n;
        break;
      }
    }
    if (step == null) return null;
    return math.atan2(step.$2 * 16 + 8.0 - fy, step.$1 * 16 + 8.0 - fx);
  }

  /// `moveEnt`: mueve primero en X y después en Y, cada eje por separado
  /// (así se desliza contra las paredes). Devuelve la posición nueva.
  static WorldPoint move(GameMap map, double x, double y, double dx, double dy,
      {bool gateOpen = false, bool blockVoid = false}) {
    final nx = x + dx;
    if (!collides(map, nx, y, gateOpen: gateOpen, blockVoid: blockVoid)) x = nx;
    final ny = y + dy;
    if (!collides(map, x, ny, gateOpen: gateOpen, blockVoid: blockVoid)) y = ny;
    return WorldPoint(x, y);
  }

  /// Un paso del jugador local con la entrada del teclado/joystick
  /// (`ix`, `iy` en -1..1; la diagonal se normaliza). Lo usa el cliente
  /// antes de mandar su `MoveAction`.
  static WorldPoint stepPlayer(GameMap map, double x, double y, double ix,
      double iy, double dt,
      {bool gateOpen = false, double speedMult = 1}) {
    final l = math.sqrt(ix * ix + iy * iy);
    if (l == 0) return WorldPoint(x, y);
    final v = playerSpeed * speedMult * dt;
    // Modo tráiler: atravesar todo (trailer_mode.md § 3.2).
    if (TrailerCheats.noclip) {
      return WorldPoint(x + ix / l * v, y + iy / l * v);
    }
    // Already inside something solid (a fence placed on top of the
    // player): walk out freely instead of freezing.
    if (collides(map, x, y, gateOpen: gateOpen)) {
      return WorldPoint(x + ix / l * v, y + iy / l * v);
    }
    return move(map, x, y, ix / l * v, iy / l * v,
        gateOpen: gateOpen);
  }

  static double distance(double ax, double ay, double bx, double by) {
    final dx = ax - bx, dy = ay - by;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Distancia (px) del personaje al borde de un lugar del pueblo para
  /// usarlo con E (town_loop.md § 2.1).
  static const townRange = 12.0;

  /// El lugar del pueblo frente al que está el personaje en (x, y) px, o
  /// `null` (el más cercano si hay dos). Ver `TownLayout`. Con [map], los
  /// lugares se corren con su origen y los muelles y carteles salen de
  /// sus tiles (town_editor.md § 4); sin él, los del pueblo base.
  static TownSpot? townSpot(double x, double y, {GameMap? map}) {
    TownSpot? best;
    var bd = townRange;
    final (ox, oy) = map?.townOrigin ?? (0, 0);
    double rectDist(int tx, int ty, int w, int h) {
      final x0 = tx * tileSize, y0 = ty * tileSize;
      final x1 = x0 + w * tileSize, y1 = y0 + h * tileSize;
      final dx = math.max(math.max(x0 - x, 0.0), x - x1);
      final dy = math.max(math.max(y0 - y, 0.0), y - y1);
      return math.sqrt(dx * dx + dy * dy);
    }

    // Inside the shop (player_shop.md § 6): its counters and the door.
    if (ShopInteriorRules.isShop(map?.place)) {
      if (ShopInteriorRules.nearDoor(x, y)) return TownSpot.shop;
      return ShopInteriorRules.counterNear(x, y,
                  ShopInteriorRules.countOf(map!)) ==
              null
          ? null
          : TownSpot.stall;
    }
    // Inside the player house (player_house.md § 3): beds and the door.
    if (HomeInteriorRules.isHome(map?.place)) {
      if (HomeInteriorRules.nearDoor(x, y)) return TownSpot.home;
      final l = HomeInteriorRules.layoutOfMap(map);
      return switch (furniture(
          HomeInteriorRules.pieceNear(l, x, y)?.id ?? '')?.kind) {
        FurnitureKind.bed => TownSpot.bed,
        FurnitureKind.chest => TownSpot.homeStash,
        FurnitureKind.kitchen => TownSpot.homeKitchen,
        FurnitureKind.rack => TownSpot.homeRack,
        _ => null,
      };
    }
    // Exterior de bioma: sin los lugares del pueblo.
    if (map?.place == null) {
      for (final l in map?.townMarks ?? TownLayout.landmarks) {
        final d = rectDist(l.x + ox, l.y + oy, l.w, l.h);
        if (d < bd) (bd, best) = (d, l.spot);
      }
    }
    // Salida del borde sur: mapa de viaje (overworld_biomes.md § 1).
    if (map != null &&
        isTravelTile(map, (x / tileSize).floor(), (y / tileSize).floor())) {
      return TownSpot.travel;
    }
    if (map == null) {
      for (final (fx, fy) in TownLayout.fishingSpots) {
        final d = rectDist(fx, fy, 1, 1);
        if (d < bd) (bd, best) = (d, TownSpot.fishing);
      }
      final (sx, sy) = TownLayout.baseSign;
      final d = rectDist(sx, sy, 1, 1);
      if (d < bd) (bd, best) = (d, TownSpot.sign);
      return best;
    }
    final cx = (x / tileSize).floor(), cy = (y / tileSize).floor();
    for (var ty = cy - 2; ty <= cy + 2; ty++) {
      for (var tx = cx - 2; tx <= cx + 2; tx++) {
        if (tx < 0 || ty < 0 || tx >= map.width || ty >= map.height) continue;
        final spot = switch (map.tileAt(tx, ty)) {
          Tile.fishing => TownSpot.fishing,
          Tile.sign => TownSpot.sign,
          Tile.forage || Tile.forageUsed => TownSpot.forage,
          Tile.mineEntrance => TownSpot.mine,
          Tile.homeDoor => TownSpot.home,
          Tile.stairsUp when map.lobby => TownSpot.mine,
          Tile.ore || Tile.oreUsed => TownSpot.ore,
          _ => null,
        };
        if (spot == null) continue;
        final d = rectDist(tx, ty, 1, 1);
        if (d < bd) (bd, best) = (d, spot);
      }
    }
    return best;
  }

  /// Whether map tile ([tx], [ty]) is the south exit of a lobby map, where
  /// E opens the travel map: in a biome, its path; in the town, the gap
  /// in the trees (there may be no path).
  static bool isTravelTile(GameMap map, int tx, int ty) {
    if (!map.lobby || ty < map.height - 2 || !map.contains(tx, ty)) {
      return false;
    }
    if (map.place != null) return map.tileAt(tx, ty) == Tile.path;
    return Tile.isWalkable(map.tileAt(tx, ty)) &&
        Tile.isWalkable(map.tileAt(tx, map.height - 1));
  }

  /// Distancia a la que la UI ofrece activar un sello (`nearSeal`). El
  /// host acepta hasta `SessionEngine.sealRange`.
  static const sealPromptRange = 26.0;

  /// Distancia (px, al centro del tile de la entrada) para entrar a una
  /// zona con E (worldgen.md § 7.3).
  static const entranceRange = 28.0;

  /// Distancia (px, al centro del tile) para usar una escalera con E.
  static const stairsRange = 24.0;

  /// La entrada de zona frente a la que está el jugador, o `null`.
  static ZoneEntrance? nearEntrance(GameMap map, double x, double y) {
    for (final e in map.entrances) {
      final c = e.center;
      if (distance(x, y, c.x, c.y) < entranceRange) return e;
    }
    return null;
  }

  /// La escalera del piso actual cerca del jugador, o `null`.
  static StairsKind? nearStairs(GameMap map, double x, double y) {
    final f = map.floorAt(x, y);
    if (f == null) return null;
    final d = f.stairsDown, u = f.stairsUp;
    if (d != null && distance(x, y, d.x, d.y) < stairsRange) {
      return StairsKind.down;
    }
    if (u != null && distance(x, y, u.x, u.y) < stairsRange) {
      return StairsKind.up;
    }
    return null;
  }
}
