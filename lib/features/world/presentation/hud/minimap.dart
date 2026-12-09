import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/map_palette.dart';
import '../../../../app/theme/retro_theme.dart';
import '../../../../game_engine/models/fog_of_war.dart';
import '../../../../game_engine/data/mine_catalog.dart';
import '../../../../game_engine/models/game_map.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/models/loot_filter.dart';
import '../../../../game_engine/rules/map_discovery_rules.dart';
import '../../../../game_engine/rules/mine_work_rules.dart';
import '../../../../game_engine/rules/mining_rules.dart';
import '../map/map_themes.dart';
import '../../../../app/design/ds_ui_icon.dart';

/// Un ícono de loot en el minimapa (`Icono` del filtro, loot.md § 6).
class MinimapLoot {
  const MinimapLoot(this.x, this.y, this.icon);
  final double x, y;
  final MapIcon icon;
}

/// Color de cada `MapIconColor` del filtro de loot: lo elige el jugador
/// (arte fijo, no cambia con el tema).
// arte: colores del filtro de loot (loot.md § 6).
Color mapIconColor(MapIconColor c) => switch (c) {
      MapIconColor.blanco => const Color(0xFFFFFFFF),
      MapIconColor.rojo => const Color(0xFFFF4757),
      MapIconColor.verde => const Color(0xFF7BED9F),
      MapIconColor.azul => const Color(0xFF4B7BEC),
      MapIconColor.amarillo => const Color(0xFFFFD166),
      MapIconColor.naranja => const Color(0xFFFF8C28),
      MapIconColor.violeta => const Color(0xFFBE6EFF),
      MapIconColor.celeste => const Color(0xFF48DBFB),
    };

/// Color de un tile en el minimapa (exploration.md § "HUD" y § "Minimapa
/// (v0.3)"). Sigue al tema de interfaz (`MapPalette`; AZUL = el arte del
/// prototipo).
Color minimapTileColor(String ch) => switch (ch) {
      // v0.6: los PdI no se ven en la base (worldgen.md § 11.7).
      Tile.wall ||
      Tile.gate ||
      Tile.cracked ||
      Tile.shortcut =>
        MapPalette.terrain(MapTerrain.wall),
      Tile.tree => MapPalette.terrain(MapTerrain.tree),
      Tile.rock => MapPalette.terrain(MapTerrain.rock),
      Tile.water => MapPalette.terrain(MapTerrain.water),
      Tile.merchant => MapPalette.mark(MapMark.merchant),
      Tile.path => MapPalette.terrain(MapTerrain.path),
      Tile.grass => MapPalette.terrain(MapTerrain.grass),
      Tile.stairsDown || Tile.stairsUp => MapPalette.mark(MapMark.stairs),
      Tile.voidTile => MapPalette.terrain(MapTerrain.voidTile),
      Tile.bridge => MapPalette.terrain(MapTerrain.bridge),
      Tile.lava => MapPalette.terrain(MapTerrain.lava),
      Tile.tombstone => MapPalette.terrain(MapTerrain.tombstone),
      Tile.gear => MapPalette.terrain(MapTerrain.gear),
      // Mine rock, veins and sealed finds read as rock until found
      // (mining_smithing.md § 1.11).
      _ when MineTile.solid.contains(ch) || MineTile.veins.contains(ch) =>
        MapPalette.terrain(MapTerrain.wall),
      _ when Tile.entranceZone(ch) != null =>
        MapPalette.terrain(MapTerrain.grass),
      _ => MapPalette.terrain(MapTerrain.floor),
    };

/// Color del punto de un PdI descubierto (worldgen.md § 11.7); `null` = no
/// se marca (reliquia ya levantada).
Color? poiMinimapColor(MapPoi p, MissionRun m) {
  final used = m.poiUsed.contains(p.id);
  final spent = MapPalette.mark(MapMark.spent);
  Color mk(MapMark k) => MapPalette.mark(k);
  return switch (p.kind) {
    PoiKind.secret => used ? spent : mk(MapMark.secret),
    PoiKind.shrine => used ? spent : mk(MapMark.shrine),
    PoiKind.waystone => used ? mk(MapMark.waystoneUsed) : mk(MapMark.waystone),
    PoiKind.wind => mk(MapMark.wind),
    PoiKind.shortcut => used ? spent : mk(MapMark.shortcut),
    PoiKind.brazier => used ? mk(MapMark.brazierLit) : mk(MapMark.brazier),
    PoiKind.relic => used ? null : mk(MapMark.relic),
    PoiKind.lantern => used ? mk(MapMark.brazierLit) : mk(MapMark.brazier),
    PoiKind.ore => used ? spent : mk(MapMark.relic),
  };
}

/// Los PdI que se marcan en el minimapa y el mapa en grande: solo los
/// descubiertos (`MissionRun.poiSeen`), con su color (worldgen.md § 11.7).
List<(MapPoi, Color)> minimapPois(MapFloor? floor, MissionRun m) => [
      for (final poi in floor?.pois ?? const <MapPoi>[])
        if (m.poiSeen.contains(poi.id))
          if (poiMinimapColor(poi, m) case final c?) (poi, c),
    ];

/// The overworld layer of the minimap / big map (biome_exploration.md
/// § 11): discovery mask, goal marks (always) and optional marks (only
/// where discovered). Pure data built by the HUD.
class OverworldOverlay {
  const OverworldOverlay({
    required this.known,
    required this.cacheKey,
    required this.marks,
    this.entranceOpen,
    this.waystoneActive,
  });

  /// One byte per [MapDiscoveryRules.cell] cell: 1 = known.
  final Uint8List known;

  /// Changes whenever [known] changes (the mask is cached by it; compared
  /// with `==`).
  final Object cacheKey;

  final List<OverworldMark> marks;
  final bool Function(int zone)? entranceOpen;
  final bool Function(int stone)? waystoneActive;

  /// The shared discovery mask (same fog drawing as the dungeons).
  DiscoveryMask get mask => DiscoveryMask(
      known: known,
      cols: MapDiscoveryRules.cols,
      rows: MapDiscoveryRules.rows,
      cacheKey: cacheKey);

  bool knownTile(int tx, int ty) => mask.knownTile(tx, ty);

  /// Colour of an optional mark.
  static Color color(OverworldMarkKind k) => MapPalette.mark(switch (k) {
        OverworldMarkKind.portal => MapMark.goal,
        OverworldMarkKind.echo => MapMark.echo,
        OverworldMarkKind.waystone => MapMark.waystone,
        OverworldMarkKind.shrine => MapMark.shrine,
        OverworldMarkKind.chest => MapMark.chest,
        OverworldMarkKind.mine => MapMark.mine,
        OverworldMarkKind.dock => MapMark.dock,
        OverworldMarkKind.resident => MapMark.resident,
        OverworldMarkKind.rumor => MapMark.rumor,
      });
}

/// A map discovery mask (biome_exploration.md § 11.4 / § 11.8): one byte
/// per [MapDiscoveryRules.cell] cell over a [cols] × [rows] grid, 1 =
/// known. Overworld and dungeons draw their fog from it.
class DiscoveryMask {
  const DiscoveryMask(
      {required this.known,
      required this.cols,
      required this.rows,
      required this.cacheKey});

  final Uint8List known;
  final int cols, rows;

  /// Changes whenever [known] changes (the fog picture is cached by it;
  /// compared with `==`).
  final Object cacheKey;

  bool knownTile(int tx, int ty) {
    if (tx < 0 || ty < 0) return false;
    final cx = tx ~/ MapDiscoveryRules.cell, cy = ty ~/ MapDiscoveryRules.cell;
    if (cx >= cols || cy >= rows) return false;
    return known[cy * cols + cx] != 0;
  }
}

/// The dungeon layer of the minimap / big map (biome_exploration.md
/// § 11.8): discovery mask and the floor goals (always drawn, gold frame).
class DungeonOverlay {
  const DungeonOverlay({required this.mask, required this.goals});
  final DiscoveryMask mask;

  /// Goals of the current floor.
  final List<DungeonGoal> goals;
}

/// Vacío en el minimapa con el tema AZUL (como el fondo fuera del mapa).
const kMinimapVoid = Color(0xFF05060C); // arte: = MapTerrain.voidTile en AZUL

/// `drawMinimap` del prototipo como widget (docs/specs/exploration.md §
/// "HUD"). Colores = arte del prototipo, igual que el mapa.
///
/// v0.8.1: con [view] muestra solo una ventana de `view` tiles (como
/// mucho) centrada en [center] (por defecto, el jugador local) y recortada
/// a los bordes del piso; [cell] es el zoom (px de pantalla por tile).
class Minimap extends StatelessWidget {
  const Minimap({
    super.key,
    required this.map,
    required this.session,
    required this.localId,
    required this.localX,
    required this.localY,
    required this.time,
    this.loot = const [],
    this.bounds,
    this.entranceOpen,
    this.cell = baseCell,
    this.view,
    this.center,
    this.fog,
    this.exit,
    this.overworld,
    this.dungeon,
  });

  /// Dungeon discovery layer (§ 11.8); `null` outside mission floors.
  final DungeonOverlay? dungeon;

  /// Overworld biome layer (biome_exploration.md § 11); `null` elsewhere.
  final OverworldOverlay? overworld;

  /// Salida de la mazmorra (free_movement.md § 2.4), en píxeles del mapa;
  /// se marca como una escalera. `null` = no hay.
  final Offset? exit;

  /// Niebla de una mazmorra oscura (lighting.md § 5.4): sin explorar no
  /// se ve; los enemigos, solo a la vista. `null` o inactiva = sin niebla.
  final FogOfWar? fog;

  /// Rectángulo del atlas a mostrar (el piso actual); `null` = todo.
  final TileRect? bounds;

  /// Si la entrada de la zona está abierta para el jugador local (mapa del
  /// mundo; las cerradas van en gris).
  final bool Function(int zone)? entranceOpen;

  /// Píxeles de pantalla por tile sin zoom (el prototipo usa 1.25 px
  /// virtuales, ×2 para la pantalla).
  static const baseCell = 2.5;

  /// Times the minimap was painted (perf tests).
  static int debugPaintCount = 0;

  /// Factor de los puntos respecto del prototipo.
  static const dotScale = baseCell / 1.25;

  /// Zoom: píxeles de pantalla por tile.
  final double cell;

  /// Ventana en tiles (`null` = el piso entero).
  final Size? view;

  /// Centro de la ventana en tiles (`null` = el jugador local).
  final Offset? center;

  final GameMap map;
  final GameSession session;
  final String localId;
  final double localX, localY;

  /// Reloj de la sesión en segundos (parpadeo del jefe).
  final double time;

  /// Loot del piso con ícono según el filtro del jugador local.
  final List<MinimapLoot> loot;

  /// El rectángulo mostrado del piso (o el mapa).
  TileRect get area => bounds ?? TileRect(0, 0, map.width, map.height);

  /// La ventana visible en tiles: a lo sumo [view], centrada en [center]
  /// (o en el jugador) y sin salirse de [area].
  Rect get visible =>
      viewRect(area, view, center ?? Offset(localX / 16, localY / 16));

  /// Ventana de [view] tiles centrada en [c], recortada a [b] (si [b] es
  /// más chico que la ventana, se ve [b] entero).
  static Rect viewRect(TileRect b, Size? view, Offset c) {
    if (view == null) {
      return Rect.fromLTWH(
          b.x.toDouble(), b.y.toDouble(), b.w.toDouble(), b.h.toDouble());
    }
    final w = math.min(view.width, b.w.toDouble());
    final h = math.min(view.height, b.h.toDouble());
    final x = (c.dx - w / 2).clamp(b.x.toDouble(), b.x + b.w - w);
    final y = (c.dy - h / 2).clamp(b.y.toDouble(), b.y + b.h - h);
    return Rect.fromLTWH(x, y, w, h);
  }

  @override
  Widget build(BuildContext context) {
    final v = visible;
    return SizedBox(
      width: v.width * cell,
      height: v.height * cell,
      child: CustomPaint(
        painter: _MinimapPainter(this, v),
      ),
    );
  }
}

/// La base del minimapa (tiles) se graba una vez por mapa y tema como una
/// imagen de 1 px por tile, que se dibuja escalada sin suavizado (cada tile
/// sigue siendo un bloque nítido): un solo drawImageRect por cuadro en vez
/// de reproducir un rectángulo por tile dentro de un saveLayer.
final _baseCache = Expando<(Object, ui.Image)>('minimapa');

/// Estrella del jefe (dos colores que parpadean) por tamaño: se mide una vez.
/// Máscara de la niebla (1 px por tile) por versión de lo explorado.
final _fogCache = Expando<(int, ui.Picture)>('niebla');

final _bossStar = <(bool, double), TextPainter>{};

/// Discovery fog picture (1 px per cell) by its mask key.
(Object, ui.Picture)? _discoveryFogCache;

class _MinimapPainter extends CustomPainter {
  _MinimapPainter(this.w, this.v) : _sig = _signature(w, v);

  /// What [paint] draws, as one hash (`null` = changes on its own every
  /// frame: dark-dungeon sight or mine workers). The session is mutated in
  /// place, so this is taken when the painter is made, not compared later.
  final int? _sig;

  static int? _signature(Minimap w, Rect v) {
    final map = w.map;
    final s = w.session;
    if (w.fog?.active ?? false) return null;
    if (MiningRules.level(map.place, worldId: s.worldId) case final lvl?
        when lvl.width == map.width) {
      return null;
    }
    final h = <Object?>[
      v,
      w.cell,
      w.localX,
      w.localY,
      identityHashCode(map),
      MapPalette.version,
      s.gateOpen,
      w.exit,
    ];
    final ow = w.overworld, dg = w.dungeon;
    if (ow != null) {
      h.add(ow.cacheKey);
      for (final m in ow.marks) {
        h
          ..add(m.kind)
          ..add(m.x)
          ..add(m.y)
          ..add(m.zone);
        if (m.kind == OverworldMarkKind.waystone) {
          h.add(ow.waystoneActive?.call(m.index ?? -1));
        }
        if (m.goal) h.add(ow.entranceOpen?.call(m.zone ?? -1));
      }
    } else {
      for (final e in map.entrances) {
        h.add(w.entranceOpen?.call(e.zone));
      }
    }
    if (dg != null) {
      h.add(dg.mask.cacheKey);
      for (final g in dg.goals) {
        h
          ..add(g.kind)
          ..add(g.x)
          ..add(g.y);
      }
    }
    if (s.mission case final m?) {
      h
        ..add(m.floor)
        ..add(m.poiUsed.length)
        ..add(m.poiSeen.length);
      var boss = false;
      for (final e in m.enemies) {
        if (e.floor != m.floor || !e.alive) continue;
        if (e.boss) boss = true;
        h
          ..add(e.x)
          ..add(e.y)
          ..add(e.boss)
          ..add(e.elite);
      }
      // The boss star blinks every 300 ms.
      if (boss) h.add((w.time * 1000 / 300).floor() % 2);
      for (final it in m.items) {
        if (it.floor != m.floor) continue;
        h
          ..add(it.kind)
          ..add(it.done)
          ..add(it.x)
          ..add(it.y)
          ..add(it.secret == null || m.poiUsed.contains(it.secret));
      }
    }
    for (final l in w.loot) {
      h
        ..add(l.x)
        ..add(l.y)
        ..add(l.icon.shape)
        ..add(l.icon.color);
    }
    for (final pl in s.playerList) {
      h
        ..add(pl.id)
        ..add(pl.x)
        ..add(pl.y);
    }
    return Object.hashAll(h);
  }

  final Minimap w;

  /// Ventana visible (tiles).
  final Rect v;

  static const _ts = 16.0;

  ui.Image _base(GameMap map) {
    final version = MapPalette.version;
    final cached = _baseCache[map];
    if (cached != null && cached.$1 == version) return cached.$2;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final p = Paint()..isAntiAlias = false;
    final mine = map.theme.startsWith('mina_');
    // In a mine only the ground reachable on foot shows: sealed chambers
    // stay rock until someone digs into them (§ 1.11).
    final open = mine ? _reachable(map) : null;
    for (var y = 0; y < map.height; y++) {
      for (var x = 0; x < map.width; x++) {
        final ch = map.tileAt(x, y);
        p.color = (mine && ch == Tile.ore) ||
                (open != null &&
                    Tile.isWalkable(ch) &&
                    !open.contains(y * map.width + x))
            ? MapPalette.terrain(MapTerrain.wall)
            : minimapTileColor(ch);
        c.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), p);
      }
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(map.width, map.height);
    pic.dispose();
    _baseCache[map] = (version, img);
    return img;
  }

  static Set<int> _reachable(GameMap map) {
    final out = <int>{};
    final todo = [
      ((map.spawn.x / _ts).floor(), (map.spawn.y / _ts).floor())
    ];
    while (todo.isNotEmpty) {
      final (x, y) = todo.removeLast();
      if (x < 0 || y < 0 || x >= map.width || y >= map.height) continue;
      if (!Tile.isWalkable(map.tileAt(x, y)) && out.isNotEmpty) {
        continue;
      }
      if (!out.add(y * map.width + x)) continue;
      todo
        ..add((x + 1, y))
        ..add((x - 1, y))
        ..add((x, y + 1))
        ..add((x, y - 1));
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    Minimap.debugPaintCount++;
    final map = w.map;
    final s = w.session;
    final b = w.area;
    const cell = Minimap.baseCell;
    // Zoom: se dibuja en unidades de 2.5 px por tile y se escala. Los
    // puntos crecen menos que el mapa (raíz del zoom).
    final k = w.cell / cell;
    final dk = math.sqrt(k) / k;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(k);
    canvas.translate(-v.left * cell, -v.top * cell);
    final shown = Rect.fromLTWH(
        v.left * cell, v.top * cell, v.width * cell, v.height * cell);
    // Base al 85 % de opacidad (como la capa de antes), recortada a lo
    // que se ve.
    final base = _base(map);
    canvas.save();
    canvas.clipRect(shown);
    canvas.drawImageRect(
        base,
        Rect.fromLTWH(0, 0, base.width.toDouble(), base.height.toDouble()),
        Rect.fromLTWH(0, 0, map.width * cell, map.height * cell),
        Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false
          ..color = const Color.fromRGBO(0, 0, 0, 0.85));
    final fog = w.fog != null && w.fog!.active ? w.fog : null;
    if (fog != null) {
      canvas.save();
      canvas.scale(cell);
      canvas.drawPicture(_fogMask(fog, map));
      canvas.restore();
    }
    final ow = w.overworld;
    final dg = w.dungeon;
    if ((ow?.mask ?? dg?.mask) case final mask?) {
      canvas.save();
      canvas.scale(cell * MapDiscoveryRules.cell);
      canvas.drawPicture(_discoveryFog(mask));
      canvas.restore();
    }
    canvas.restore();

    // Con niebla: lo no explorado no se marca y los enemigos (no los
    // jefes) solo se ven si están a la vista en este cuadro.
    int tile(double px) => (px / _ts).floor();
    // Dungeon discovery (§ 11.8): only discovered cells show content.
    bool mapped(double px, double py) =>
        dg == null || dg.mask.knownTile(tile(px), tile(py));
    bool known(double px, double py) =>
        mapped(px, py) && (fog == null || fog.explored(tile(px), tile(py)));
    bool inSight(double px, double py) =>
        mapped(px, py) && (fog == null || fog.visible(tile(px), tile(py)));

    final p = Paint()..isAntiAlias = false;
    final x0 = math.max(b.x, v.left.floor());
    final y0 = math.max(b.y, v.top.floor());
    final x1 = math.min(b.x + b.w, v.right.ceil());
    final y1 = math.min(b.y + b.h, v.bottom.ceil());
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        if (map.tileAt(x, y) != Tile.gate) continue;
        if (fog != null && !fog.explored(x, y)) continue;
        if (dg != null && !dg.mask.knownTile(x, y)) continue;
        p.color = s.gateOpen ? MapPalette.good : MapPalette.bad;
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), p);
      }
    }
    void dot(double px, double py, Color c, double s2) {
      final d = s2 * Minimap.dotScale * dk;
      p.color = c;
      canvas.drawRect(
          Rect.fromLTWH(px / _ts * cell - d / 2, py / _ts * cell - d / 2, d, d),
          p);
    }

    // Veins the local player discovered (mining_smithing.md § 1.11).
    if (MiningRules.level(map.place, worldId: s.worldId) case final lvl?
        when lvl.width == map.width) {
      final who = s.players[w.localId]?.profile.name;
      if (who != null) {
        final st = s.town.mine(map.place!);
        p.color = MinePalette.vein(map.theme);
        for (final (x, y, _) in MineWorkRules.knownVeins(lvl, st, who)) {
          canvas.drawRect(
              Rect.fromLTWH(x * cell, y * cell, cell, cell), p);
        }
      }
      // Miners of this level, where they are drawn (§ 1.11). Your own:
      // bigger, with an outline (shape, not only colour).
      for (final m in s.town.mine(map.place!).miners) {
        final pos = MineWorkRules.minerPos(m, w.time);
        final mx = (pos.x + 0.5) * _ts, my = (pos.y + 0.5) * _ts;
        final own = who != null && m.owner == who;
        if (own) dot(mx, my, MapPalette.mark(MapMark.outline), 4);
        dot(mx, my, MapPalette.mark(MapMark.miner), own ? 3 : 2);
      }
    }

    if (ow != null) _overworldMarks(canvas, p, ow, dk, dot);
    // Entradas de zona (mundo): cuadro de 3 tiles del color de la zona.
    for (final e in ow == null ? map.entrances : const <ZoneEntrance>[]) {
      final open = w.entranceOpen?.call(e.zone) ?? true;
      p.color = MapPalette.mark(MapMark.outline);
      canvas.drawRect(
          Rect.fromLTWH((e.tx - 1) * cell - 1, (e.ty - 1) * cell - 1,
              cell * 3 + 2, cell * 3 + 2),
          p);
      p.color = open ? zoneColor(e.zone) : kLockedZoneColor;
      canvas.drawRect(
          Rect.fromLTWH(
              (e.tx - 1) * cell, (e.ty - 1) * cell, cell * 3, cell * 3),
          p);
    }

    final m = s.mission;
    if (m != null) {
      for (final e in m.enemies) {
        if (e.floor != m.floor) continue;
        if (e.alive && !e.boss && inSight(e.x, e.y)) {
          dot(
              e.x,
              e.y,
              MapPalette.mark(e.elite ? MapMark.elite : MapMark.enemy),
              e.elite ? 3 : 2);
        }
      }
      for (final it in m.items) {
        if (it.floor != m.floor) continue;
        // Los objetivos se ven siempre, aunque estén en la niebla.
        final goal = it.kind == MissionItemKind.fragment ||
            it.kind == MissionItemKind.seal;
        if (!goal && !known(it.x, it.y)) continue;
        switch (it.kind) {
          case MissionItemKind.fragment when !it.done:
            dot(it.x, it.y, MapPalette.mark(MapMark.fragment), 3);
          case MissionItemKind.seal:
            dot(it.x, it.y,
                it.done ? MapPalette.good : MapPalette.mark(MapMark.seal), 3);
          case MissionItemKind.chest
              when !it.done &&
                  (it.secret == null || m.poiUsed.contains(it.secret)):
            dot(it.x, it.y, MapPalette.mark(MapMark.chest),
                it.tier == ChestTier.oro ? 4 : 3);
          case MissionItemKind.rift when !it.done:
            dot(it.x, it.y, MapPalette.mark(MapMark.seal), 4);
          default:
            break;
        }
      }
      if (dg != null) _dungeonGoals(canvas, p, dg, dk);
      if (w.exit case final ex?) {
        dot(ex.dx, ex.dy, MapPalette.mark(MapMark.stairs), 3);
      }
      // Puntos de interés descubiertos (worldgen.md § 11.7).
      for (final (poi, c) in minimapPois(map.floor(m.floor), m)) {
        if (!known(poi.center.x, poi.center.y)) continue;
        dot(poi.center.x, poi.center.y, c, 3);
      }
      for (final e in m.enemies) {
        if (!e.boss || !e.alive || e.floor != m.floor) continue;
        final blink = (w.time * 1000 / 300).floor() % 2 == 1;
        // Estrella sprite (ui-reform parte 8); el texto si no cargó.
        final sz = 8 * dk;
        if (blink && DsIconImages.of(DsIcon.star) != null) continue;
        if (DsIconImages.paint(
            canvas,
            DsIcon.star,
            Rect.fromLTWH(e.x / _ts * cell - sz / 2,
                e.y / _ts * cell - sz / 2, sz, sz),
)) {
          continue;
        }
        final tp = _bossStar.putIfAbsent(
            (blink, 8 * dk),
            () => TextPainter(
                  text: TextSpan(
                    text: '★',
                    style: TextStyle(
                      fontFamily: RetroTheme.fontFamily,
                      fontSize: 8 * dk,
                      height: 1,
                      color: MapPalette.mark(
                          blink ? MapMark.boss : MapMark.bossAlt),
                    ),
                  ),
                  textDirection: TextDirection.ltr,
                )..layout());
        tp.paint(
            canvas,
            Offset(e.x / _ts * cell - tp.width / 2,
                e.y / _ts * cell - tp.height / 2));
      }
    }
    for (final l in w.loot) {
      if (!known(l.x, l.y)) continue;
      _lootIcon(canvas, p, l, dk);
    }
    final merchant = map.merchant;
    if (merchant != null) {
      dot(merchant.x, merchant.y - 10, MapPalette.mark(MapMark.merchant), 3);
    }
    for (final pl in s.playerList) {
      final mine = pl.id == w.localId;
      // El jugador, un poco más grande (forma, no solo color).
      dot(mine ? w.localX : pl.x, mine ? w.localY : pl.y,
          MapPalette.mark(mine ? MapMark.me : MapMark.ally), mine ? 3.5 : 3);
    }
    canvas.restore();
  }

  /// Overworld marks: goals as a 3-tile square with a gold frame (always
  /// visible), optional content as small dots where discovered (§ 11.2).
  void _overworldMarks(Canvas canvas, Paint p, OverworldOverlay ow, double dk,
      void Function(double, double, Color, double) dot) {
    for (final m in ow.marks) {
      if (m.goal) continue;
      if (!ow.knownTile(m.x, m.y)) continue;
      if (m.kind == OverworldMarkKind.waystone &&
          !(ow.waystoneActive?.call(m.index ?? -1) ?? true)) {
        dot((m.x + 0.5) * _ts, (m.y + 0.5) * _ts,
            MapPalette.mark(MapMark.spent), 3);
        continue;
      }
      dot((m.x + 0.5) * _ts, (m.y + 0.5) * _ts, OverworldOverlay.color(m.kind),
          3);
    }
    const cell = Minimap.baseCell;
    final f = math.max(1.0, 1.5 * dk);
    for (final m in ow.marks) {
      if (!m.goal) continue;
      final r = Rect.fromLTWH(
          (m.x - 1) * cell, (m.y - 1) * cell, cell * 3, cell * 3);
      p.color = MapPalette.mark(MapMark.outline);
      canvas.drawRect(r.inflate(f * 2), p);
      p.color = MapPalette.mark(MapMark.goal);
      canvas.drawRect(r.inflate(f), p);
      p.color = m.kind == OverworldMarkKind.echo
          ? MapPalette.mark(MapMark.echo)
          : m.kind == OverworldMarkKind.rumor
              ? MapPalette.mark(MapMark.rumor)
              : (ow.entranceOpen?.call(m.zone ?? -1) ?? true)
                  ? zoneColor(m.zone ?? 0)
                  : kLockedZoneColor;
      canvas.drawRect(r, p);
      if (m.kind != OverworldMarkKind.rumor) continue;
      // A "!" in the square.
      final u = r.width / 6;
      p.color = MapPalette.mark(MapMark.outline);
      canvas.drawRect(
          Rect.fromLTWH(r.left + u * 2.5, r.top + u * 0.7, u, u * 2.8), p);
      canvas.drawRect(
          Rect.fromLTWH(r.left + u * 2.5, r.top + u * 4.2, u, u), p);
    }
  }

  /// Dungeon goals (§ 11.8): a 3-tile square with the gold frame of the
  /// overworld goals, always drawn (the way on is never hidden).
  void _dungeonGoals(Canvas canvas, Paint p, DungeonOverlay dg, double dk) {
    const cell = Minimap.baseCell;
    final f = math.max(1.0, 1.5 * dk);
    for (final g in dg.goals) {
      final r = Rect.fromLTWH(
          (g.x - 1) * cell, (g.y - 1) * cell, cell * 3, cell * 3);
      p.color = MapPalette.mark(MapMark.outline);
      canvas.drawRect(r.inflate(f * 2), p);
      p.color = MapPalette.mark(MapMark.goal);
      canvas.drawRect(r.inflate(f), p);
      p.color = MapPalette.mark(
          g.kind == DungeonGoalKind.stairs ? MapMark.stairs : MapMark.boss);
      canvas.drawRect(r, p);
    }
  }

  /// Unknown cells covered with the void colour (1 px per cell), rebuilt
  /// only when the discovery changes (overworld and dungeons).
  ui.Picture _discoveryFog(DiscoveryMask ow) {
    final cached = _discoveryFogCache;
    if (cached != null && cached.$1 == ow.cacheKey) return cached.$2;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final p = Paint()
      ..isAntiAlias = false
      ..color = kMinimapVoid;
    final w = ow.cols, h = ow.rows;
    for (var y = 0; y < h; y++) {
      var x = 0;
      while (x < w) {
        if (ow.known[y * w + x] != 0) {
          x++;
          continue;
        }
        final start = x;
        while (x < w && ow.known[y * w + x] == 0) {
          x++;
        }
        c.drawRect(
            Rect.fromLTWH(
                start.toDouble(), y.toDouble(), (x - start).toDouble(), 1),
            p);
      }
    }
    final pic = rec.endRecording();
    _discoveryFogCache = (ow.cacheKey, pic);
    return pic;
  }

  /// Tiles sin explorar, tapados con el color del vacío (1 px por tile),
  /// en tramos por fila; se rehace solo cuando se descubre algo.
  ui.Picture _fogMask(FogOfWar fog, GameMap map) {
    final cached = _fogCache[fog];
    if (cached != null && cached.$1 == fog.version) return cached.$2;
    cached?.$2.dispose();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final p = Paint()
      ..isAntiAlias = false
      ..color = kMinimapVoid;
    for (var y = 0; y < map.height; y++) {
      var x = 0;
      while (x < map.width) {
        if (fog.explored(x, y)) {
          x++;
          continue;
        }
        final start = x;
        while (x < map.width && !fog.explored(x, y)) {
          x++;
        }
        c.drawRect(
            Rect.fromLTWH(
                start.toDouble(), y.toDouble(), (x - start).toDouble(), 1),
            p);
      }
    }
    final pic = rec.endRecording();
    _fogCache[fog] = (fog.version, pic);
    return pic;
  }

  /// Ícono de 5 px (de pantalla) con contorno negro.
  void _lootIcon(Canvas canvas, Paint p, MinimapLoot l, double dk) {
    const cell = Minimap.baseCell;
    final o = Offset(l.x / _ts * cell, l.y / _ts * cell);
    final r = 3.0 * dk;
    final path = switch (l.icon.shape) {
      MapIconShape.circulo => Path()
        ..addOval(Rect.fromCircle(center: o, radius: r)),
      MapIconShape.cuadrado => Path()
        ..addRect(Rect.fromCircle(center: o, radius: r - 0.5 * dk)),
      MapIconShape.triangulo => Path()
        ..moveTo(o.dx, o.dy - r)
        ..lineTo(o.dx + r, o.dy + r)
        ..lineTo(o.dx - r, o.dy + r)
        ..close(),
      MapIconShape.diamante => Path()
        ..moveTo(o.dx, o.dy - r - 0.5 * dk)
        ..lineTo(o.dx + r, o.dy)
        ..lineTo(o.dx, o.dy + r + 0.5 * dk)
        ..lineTo(o.dx - r, o.dy)
        ..close(),
      MapIconShape.estrella => _star(o, r + dk),
    };
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * dk
          ..color = MapPalette.mark(MapMark.outline));
    p.color = mapIconColor(l.icon.color);
    canvas.drawPath(path, p);
  }

  static Path _star(Offset o, double r) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * 0.45;
      final a = -1.5708 + i * 0.6283;
      final pt = o + Offset(rr * math.cos(a), rr * math.sin(a));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_MinimapPainter old) =>
      _sig == null || old._sig != _sig;
}
