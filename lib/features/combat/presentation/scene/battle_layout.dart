import 'dart:math' as math;
import 'dart:ui';

import '../../../../game_engine/models/battle_state.dart';
import '../../domain/turn_order.dart' show isPassiveAdd;
import 'arena/arena_spec.dart';
import 'ult_cinematic.dart';

/// Dibuja el mundo detrás de la batalla (tiles, enemigos lejanos) en
/// coordenadas del mundo. [visible] es el rectángulo del mundo a la
/// vista; [t] el reloj de animación en ms.
typedef WorldPainter = void Function(Canvas canvas, Rect visible, double t);

/// Dónde ocurre la batalla: un escenario temático propio
/// ([BattleArena.stage], docs/specs/battle_presentation.md § "Arenas") o,
/// en tests y herramientas, un punto de un mapa. Lo arma quien hospeda la
/// batalla (la sesión); sin arena la escena usa un fondo liso.
class BattleArena {
  const BattleArena({
    required this.anchorX,
    required this.anchorY,
    required this.side,
    required this.worldWidth,
    required this.worldHeight,
    this.fieldFocusX,
    this.fieldFocusY,
    this.paintWorld,
    this.stage = false,
    this.kind = EncounterKind.normal,
  });

  /// Escenario temático de [ArenaStage]: formación simétrica fija (grupo
  /// a la derecha, enemigos a la izquierda) e independiente del mapa.
  const BattleArena.stage({
    this.kind = EncounterKind.normal,
    this.paintWorld,
  })  : anchorX = ArenaStage.centerX,
        anchorY = ArenaStage.floorY,
        side = 1,
        worldWidth = ArenaStage.width,
        worldHeight = ArenaStage.height,
        fieldFocusX = null,
        fieldFocusY = null,
        stage = true;

  /// Es un escenario (no un punto del mapa).
  final bool stage;

  /// Tipo de encuentro (espaciado y aire del encuadre del escenario).
  final EncounterKind kind;

  /// `(bx, by)`: posición del enemigo del campo.
  final double anchorX, anchorY;

  /// `s`: 1 si el grupo queda a la derecha del enemigo, −1 a la izquierda.
  final int side;

  /// Tamaño del mapa en px (`map.w·TS`, `map.h·TS`).
  final double worldWidth, worldHeight;

  /// Centro de la cámara del campo al empezar (el jugador local): la
  /// cámara se desliza desde ahí hasta la batalla.
  final double? fieldFocusX, fieldFocusY;
  final WorldPainter? paintWorld;

  /// Regla de `startBattle` para el lado: el jugador que tocó está a la
  /// derecha → 1; se invierte si el grupo quedaría fuera del mapa.
  static int sideFor({
    required double enemyX,
    required double? triggerX,
    required double worldWidth,
  }) {
    var s = triggerX != null && triggerX > enemyX ? 1 : -1;
    if (enemyX + s * 86 < 12) s = 1;
    if (enemyX + s * 86 > worldWidth - 12) s = -1;
    return s;
  }
}

/// Cómo se mapea el lienzo virtual a la pantalla. Ver
/// docs/specs/battle_presentation.md § "Geometría".
class SceneGeometry {
  const SceneGeometry({
    required this.scale,
    required this.virtualWidth,
    required this.sceneHeight,
    this.size = const Size(480, 342),
    this.textFactor = 1,
    this.strip = stripHeight,
    this.logExtra = 0,
    this.logMin,
  });

  /// Ancho y alto nominales del prototipo (`VW`, `VH`).
  static const baseWidth = 480;
  static const baseSceneHeight = 288;

  /// Alto de la franja de turnos (`#tl`; 54 px en el prototipo, 74 desde
  /// v0.13.1 con los íconos más grandes).
  static const stripHeight = 74;

  /// Alto chico de la franja (el del prototipo, íconos de 28 / 22). La
  /// franja se adapta entre este y [stripHeight] ([SceneGeometry.adaptive]).
  static const stripSmall = 54;

  /// Alto de la franja de esta geometría ([stripSmall]..[stripHeight]).
  final int strip;

  /// Cuánto de los 20 px extra de la franja grande usa esta (0 = chica,
  /// 1 = grande).
  double get _grow => (strip - stripSmall) / (stripHeight - stripSmall);

  /// Lado del ícono del de turno y de los demás: 28 / 22 con la franja
  /// chica, 46 / 40 con la grande.
  double get bigIcon => (28 + 18 * _grow).floorToDouble();
  double get smallIcon => (22 + 18 * _grow).floorToDouble();

  /// Alto de la banda de íconos (la línea va debajo): `strip − 22`.
  double get iconBand => (strip - 22).toDouble();

  /// Banda del log (16 px al pie de la franja, más [logExtra]).
  double get logTop => (strip - 16).toDouble();

  /// Virtual px added under the strip so the log band fits its text
  /// (v0.49.89: with big text the round label touched the arena and the
  /// turn timer was clipped). The icons keep [strip]'s size.
  final int logExtra;

  /// What the log band needs (screen px at a scale), as given to [fit].
  final double Function(double scale)? logMin;

  /// Alto virtual de la banda del log.
  double get logHeight => (16 + logExtra).toDouble();

  /// Alto virtual de toda la franja: [strip] + [logExtra].
  int get top => strip + logExtra;

  /// Píxeles de pantalla por píxel virtual.
  final double scale;
  final int virtualWidth;

  /// Alto de la escena (sin la franja), ≥ 288.
  final int sceneHeight;

  int get virtualHeight => top + sceneHeight;

  /// Tamaño en pantalla de toda la escena (franja + mundo).
  final Size size;

  /// Alto en pantalla de la franja de turnos (hacia abajo: el píxel que
  /// sobra va al mundo, que es el que fija el zoom de la arena).
  double get stripPx => (top * scale).floorToDouble();

  /// Área del mundo en px de pantalla (debajo de la franja).
  Rect get worldRect => Rect.fromLTWH(
      0, stripPx, size.width, math.max(1.0, size.height - stripPx));

  /// Unidad de las tarjetas de cinemática (ULT, jefe): 1 si la escena va
  /// a menos de ×2, si no 2.
  int get hudUnit => scale < 2 ? 1 : 2;

  /// Factor del texto (ajuste × ventana; `RetroType.factorOf`).
  final double textFactor;

  /// Unidad de las etiquetas de la escena (nombres, vida, estados,
  /// números flotantes, barras): Press Start a 8·u px de pantalla. Crece
  /// con el texto y con la ventana (2 a 1280×720 Normal → 16 px; 3 a
  /// 1920×1080 → 24 px; docs/specs/accessibility.md § 1).
  int get labelUnit =>
      math.max(hudUnit, (2 * textFactor).round()).clamp(1, 6);

  /// [logMin]: screen px the log band needs at a scale (its text line);
  /// the band grows ([logExtra]) until it fits.
  factory SceneGeometry.fit(Size size,
      {double textFactor = 1,
      int strip = stripHeight,
      double Function(double scale)? logMin}) {
    if (size.width <= 0 || size.height <= 0) {
      return SceneGeometry(
          scale: 1,
          virtualWidth: baseWidth,
          sceneHeight: baseSceneHeight,
          strip: strip);
    }
    double scaleFor(int top) =>
        math.min(size.width / baseWidth, size.height / (top + baseSceneHeight));
    var extra = 0;
    var s = scaleFor(strip);
    // A bigger band lowers the scale a little: a few passes converge.
    for (var i = 0; i < 4 && logMin != null; i++) {
      final need = math.max(0, (logMin(s) / s).ceil() - 16);
      if (need <= extra) break;
      extra = need;
      s = scaleFor(strip + extra);
    }
    return SceneGeometry(
      scale: s,
      virtualWidth: math.max(baseWidth, (size.width / s).floor()),
      sceneHeight:
          math.max(baseSceneHeight, (size.height / s).floor() - strip - extra),
      size: size,
      textFactor: textFactor,
      strip: strip,
      logExtra: extra,
      logMin: logMin,
    );
  }

  /// Franja adaptable (battle_presentation.md § "Franja de turnos"): la
  /// más alta entre [stripSmall] y [stripHeight] con la que el encuadre
  /// ([zoomOf], el zoom de la arena con esa geometría) no baja respecto
  /// del que tendría con la franja chica.
  factory SceneGeometry.adaptive(Size size,
      {double textFactor = 1,
      double Function(double scale)? logMin,
      required double Function(SceneGeometry g) zoomOf}) {
    final small = SceneGeometry.fit(size,
        textFactor: textFactor, strip: stripSmall, logMin: logMin);
    final target = zoomOf(small);
    for (var h = stripHeight; h > stripSmall; h -= 2) {
      final g = SceneGeometry.fit(size,
          textFactor: textFactor, strip: h, logMin: logMin);
      if (zoomOf(g) >= target) return g;
    }
    return small;
  }

  /// Punto de pantalla → punto del lienzo virtual.
  Offset toVirtual(Offset screen) => screen / scale;
}

/// Tamaño en px del mundo del sprite de un enemigo (sprite ×
/// `enemyScale` × 1.45 si es élite).
typedef EnemySize = Size Function(Combatant enemy);

/// Posiciones de batalla de cada actor (`startBattle`), sus cajas y el
/// encuadre de la cámara. Coordenadas del mundo; `(x, y)` = pies. Ver
/// docs/specs/battle_presentation.md § "Posiciones" y § "Cámara y
/// encuadre".
class BattleLayout {
  BattleLayout._(
      this.positions, this.boxes, this.side, this.centerX, this.centerY);

  final Map<String, Offset> positions;

  /// Caja de cada actor (px del mundo).
  final Map<String, Rect> boxes;
  final int side;

  /// `(B.cx, B.cy)`.
  final double centerX, centerY;

  static const _offsets = [
    Offset(0, 0),
    Offset(22, -26),
    Offset(22, 26),
    Offset(40, 0),
  ];

  /// Lugar del héroe [i] de un grupo de [n] respecto del ancla del grupo
  /// (x hacia afuera de la pelea, y = pies). Hasta 4: una columna
  /// escalonada (paso 24, impares 14 más afuera). De 5 a 8 (v0.13): dos
  /// columnas de hasta 4 (paso [bigPartyPitch]), la de atrás
  /// [backColumnGap] más afuera y medio paso más abajo, cada una
  /// escalonada 14.
  static Offset partyOffset(int i, int n) {
    if (n <= 4) return Offset((i % 2) * 14.0, (i - (n - 1) / 2) * 24);
    final front = (n + 1) ~/ 2;
    final back = i >= front;
    final row = back ? i - front : i;
    final count = back ? n - front : front;
    return Offset((back ? backColumnGap : 0) + (row % 2) * 14.0,
        (row - (count - 1) / 2) * bigPartyPitch +
            (back ? bigPartyPitch / 2 : 0));
  }

  /// Separación de la segunda columna del grupo (5-8 jugadores).
  static const backColumnGap = 56.0;

  /// Paso vertical de cada columna con 5 o más (v0.13.1: 30, antes 24,
  /// para que los nombres no se pisen).
  static const bigPartyPitch = 30.0;

  /// Invocaciones (cristales): hacia el grupo desde el ancla.
  static const _addOffsets = [
    Offset(30, -22),
    Offset(30, 24),
    Offset(44, 0),
  ];

  /// Márgenes de la caja de la pelea (px del mundo).
  static const marginX = 16.0, marginTop = 6.0, marginBottom = 6.0;

  /// Lugar para las etiquetas de la fila de arriba (en unidades del HUD).
  static const labelRoom = 22;

  /// Zoom máximo del encuadre.
  static const maxZoom = 6;

  /// Sin arena: el enemigo en `(VW/2 − 34, 104)` de una vista de [vw].
  factory BattleLayout.compute(BattleState state, BattleArena? arena,
      {int vw = SceneGeometry.baseWidth, EnemySize? enemySize}) {
    if (arena != null && arena.stage) {
      return BattleLayout._stage(state, arena, enemySize);
    }
    final s = arena?.side ?? 1;
    final bx = arena?.anchorX ?? vw / 2 - 34.0;
    final by = arena?.anchorY ?? 104.0;
    final pos = <String, Offset>{};
    final boxes = <String, Rect>{};
    final n = state.party.length;
    for (var i = 0; i < n; i++) {
      final o = partyOffset(i, n);
      final p = Offset(bx + s * (72 + o.dx), by + o.dy);
      pos[state.party[i].id] = p;
      boxes[state.party[i].id] = Rect.fromLTWH(p.dx - 10, p.dy - 19, 20, 22);
    }
    final bossFirst = state.enemies.isNotEmpty && state.enemies.first.boss;
    var i = 0, k = 0;
    for (final e in state.enemies) {
      final Offset p;
      if (isPassiveAdd(e)) {
        // Cristales de la Sierpe: delante del jefe, entre él y el grupo.
        final o = _addOffsets[math.min(k++, _addOffsets.length - 1)];
        p = Offset(bx + s * o.dx, by + o.dy);
      } else {
        final o = _offsets[math.min(i, _offsets.length - 1)];
        p = Offset(bx - s * (o.dx + (i > 0 && bossFirst ? 18 : 0)), by + o.dy);
        i++;
      }
      pos[e.id] = p;
      final sz = enemySize?.call(e) ??
          (e.elite ? const Size(16 * 1.45, 14 * 1.45) : const Size(16, 14));
      boxes[e.id] = Rect.fromLTWH(
          p.dx - sz.width / 2, p.dy - sz.height, sz.width, sz.height + 4);
    }
    _placeSummons(state, pos, boxes, s);
    return BattleLayout._(pos, boxes, s, bx + s * 34, by);
  }

  /// Invocaciones (summoner.md § 8): delante de su invocador, hacia los
  /// enemigos, en una columna corta (de a 2 por fila).
  static void _placeSummons(BattleState state, Map<String, Offset> pos,
      Map<String, Rect> boxes, int side) {
    final byOwner = <String, int>{};
    for (final c in state.summons) {
      final owner = pos[c.summonOwner];
      if (owner == null) continue;
      // In a duel, the rival's go the other way.
      final dir =
          state.enemies.any((e) => e.id == c.summonOwner) ? -side : side;
      final j = byOwner[c.summonOwner!] = (byOwner[c.summonOwner!] ?? -1) + 1;
      final p = Offset(
          (owner.dx - dir * (20 + (j ~/ 2) * 16 + (j.isOdd ? 8 : 0)))
              .roundToDouble(),
          (owner.dy + (j.isOdd ? 10 : -6)).roundToDouble());
      pos[c.id] = p;
      boxes[c.id] = Rect.fromLTWH(p.dx - 6, p.dy - 14, 12, 15);
    }
  }

  /// Tamaño por defecto de un enemigo sin sprites.
  static Size _defaultSize(Combatant e) =>
      e.elite ? const Size(16 * 1.45, 14 * 1.45) : const Size(16, 14);

  /// Separación vertical entre cajas de una columna de enemigos.
  static const stageRowGap = 4.0;

  /// Separación horizontal entre columnas de enemigos.
  static const stageColGap = 10.0;

  /// Máximo de enemigos por columna.
  static const stageColMax = 3;

  /// Paso vertical mínimo entre enemigos de una columna (el del grupo).
  static const stagePitch = 26.0;

  /// Corrimiento hacia afuera de las filas impares (como el grupo).
  static const stageStagger = 14.0;

  /// Formación del escenario (§ "Arenas" → "Formación"): el grupo en una
  /// columna escalonada a la derecha del centro y los enemigos en
  /// columnas a la izquierda, de adentro hacia afuera: invocaciones
  /// pasivas (cristales), comunes (de a 3 por columna) y el jefe atrás.
  /// Cada columna se apila centrada en la línea de los pies sin que sus
  /// cajas se toquen; al final todo se corre para que la pelea quede
  /// centrada en el escenario.
  factory BattleLayout._stage(
      BattleState state, BattleArena arena, EnemySize? enemySize) {
    final cx = arena.anchorX, by = arena.anchorY;
    final gap = ArenaStage.gapFor(arena.kind);
    final pos = <String, Offset>{};
    final boxes = <String, Rect>{};
    // Centro vertical de las cajas (el de un héroe parado en `by`).
    const mid = -8.5;
    final n = state.party.length;
    for (var i = 0; i < n; i++) {
      final o = partyOffset(i, n);
      final p = Offset(cx + gap + 10 + o.dx, by + o.dy);
      pos[state.party[i].id] = p;
      boxes[state.party[i].id] = Rect.fromLTWH(p.dx - 10, p.dy - 19, 20, 22);
    }
    final adds = <Combatant>[], foes = <Combatant>[], bosses = <Combatant>[];
    for (final e in state.enemies) {
      if (isPassiveAdd(e)) {
        adds.add(e);
      } else if (e.boss) {
        bosses.add(e);
      } else {
        foes.add(e);
      }
    }
    final cols = <List<Combatant>>[
      for (var i = 0; i < adds.length; i += stageColMax)
        adds.sublist(i, math.min(adds.length, i + stageColMax)),
      for (var i = 0; i < foes.length; i += stageColMax)
        foes.sublist(i, math.min(foes.length, i + stageColMax)),
      for (final b in bosses) [b],
    ];
    Size sizeOf(Combatant e) => e.isPlayer
        ? const Size(20, 18)
        : enemySize?.call(e) ?? _defaultSize(e);
    var inner = cx - gap;
    for (final col in cols) {
      final sizes = [for (final e in col) sizeOf(e)];
      final w = sizes.fold<double>(0, (m, z) => math.max(m, z.width));
      final h = sizes.fold<double>(0, (m, z) => math.max(m, z.height));
      // Paso vertical como el del grupo (24) o más si son grandes; las
      // filas impares se corren hacia afuera, espejo del grupo.
      final pitch = math.max(h + 4 + stageRowGap, stagePitch);
      final stagger = col.length > 1 ? stageStagger : 0.0;
      final x = inner - w / 2;
      for (var k = 0; k < col.length; k++) {
        final z = sizes[k];
        final cy = by + mid + (k - (col.length - 1) / 2) * pitch;
        final feet = (cy + z.height / 2 - 2).roundToDouble();
        final p = Offset((x - (k.isOdd ? stagger : 0)).roundToDouble(), feet);
        pos[col[k].id] = p;
        boxes[col[k].id] = Rect.fromLTWH(
            p.dx - z.width / 2, feet - z.height, z.width, z.height + 4);
      }
      inner = x - w / 2 - stagger - stageColGap;
    }
    // Centrar la pelea en el escenario (los dos bandos a la misma
    // distancia del centro de la arena).
    var r = boxes.values.isEmpty
        ? Rect.fromCenter(center: Offset(cx, by), width: 1, height: 1)
        : boxes.values.first;
    for (final b in boxes.values) {
      r = r.expandToInclude(b);
    }
    final shift = (cx - r.center.dx).roundToDouble();
    if (shift != 0) {
      pos.updateAll((_, p) => p.translate(shift, 0));
      boxes.updateAll((_, b) => b.shift(Offset(shift, 0)));
    }
    _placeSummons(state, pos, boxes, 1);
    return BattleLayout._(pos, boxes, 1, cx, by);
  }

  Offset of(String id) => positions[id] ?? Offset(centerX, centerY);

  Rect boxOf(String id) =>
      boxes[id] ?? Rect.fromCenter(center: of(id), width: 16, height: 16);

  /// Unión de las cajas + márgenes (la "caja de la pelea").
  Rect get fightBox {
    if (boxes.isEmpty) {
      return Rect.fromCenter(
          center: Offset(centerX, centerY), width: 160, height: 80);
    }
    var r = boxes.values.first;
    for (final b in boxes.values) {
      r = r.expandToInclude(b);
    }
    return Rect.fromLTRB(r.left - marginX, r.top - marginTop, r.right + marginX,
        r.bottom + marginBottom);
  }

  /// Encuadre base: zoom entero que hace que la pelea llene el área del
  /// mundo de [g], centrado en la pelea y, si hay mapa, llevado hacia
  /// adentro del mapa mientras la pelea siga entera a la vista.
  ///
  /// [zoomOut]: pasos enteros que se aleja del zoom que llena el área
  /// (perilla de Editor → LAYOUT; nunca baja de 1).
  CameraView frame(SceneGeometry g, BattleArena? arena, {int zoomOut = 0}) {
    final area = g.worldRect;
    final room = (labelRoom * g.hudUnit).toDouble();
    var fb = fightBox;
    if (arena != null && arena.stage) {
      final (px, py) = ArenaStage.padFor(arena.kind);
      fb = Rect.fromLTRB(
          fb.left - px, fb.top - py, fb.right + px, fb.bottom + py);
    }
    final fit = math.min(
        area.width / fb.width, math.max(1.0, area.height - room) / fb.height);
    // A negative step (clean recording frame) may pass the usual top.
    final zoom = (fit.floor() - zoomOut)
        .clamp(1, maxZoom + math.max(0, -zoomOut))
        .toDouble();
    final vw = area.width / zoom, vh = area.height / zoom;
    final roomW = room / zoom;
    var cx = fb.center.dx;
    var cy = fb.center.dy - roomW / 2;
    // Rango en el que la pelea (y el lugar de las etiquetas) entra entera.
    final loX = fb.right - vw / 2, hiX = fb.left + vw / 2;
    final loY = fb.bottom - vh / 2, hiY = fb.top - roomW + vh / 2;
    if (arena != null) {
      final mw = arena.worldWidth, mh = arena.worldHeight;
      cx = mw <= vw ? mw / 2 : cx.clamp(vw / 2, mw - vw / 2);
      cy = mh <= vh ? mh / 2 : cy.clamp(vh / 2, mh - vh / 2);
    }
    if (loX <= hiX) cx = cx.clamp(loX, hiX);
    if (loY <= hiY) cy = cy.clamp(loY, hiY);
    return CameraView(Offset(cx, cy), zoom);
  }

  /// Cámara del campo al empezar (centrada en el jugador local), con el
  /// zoom de [base].
  static CameraView fieldView(BattleArena arena, CameraView base) => CameraView(
      Offset(arena.fieldFocusX ?? arena.anchorX,
          arena.fieldFocusY ?? arena.anchorY),
      base.zoom);
}

/// Una vista de cámara aplicada a un área de pantalla: conversión
/// mundo ↔ pantalla.
class SceneViewport {
  SceneViewport(this.area, this.view);

  /// Área del mundo en px de pantalla.
  final Rect area;
  final CameraView view;

  double get zoom => view.zoom;

  /// Esquina superior izquierda de la vista en px del mundo, redondeada
  /// a píxeles enteros del mundo.
  Offset get topLeft => Offset(
      (view.center.dx - area.width / zoom / 2).roundToDouble(),
      (view.center.dy - area.height / zoom / 2).roundToDouble());

  /// Rectángulo del mundo a la vista.
  Rect get visible => topLeft & Size(area.width / zoom, area.height / zoom);

  Offset toScreen(Offset world) => area.topLeft + (world - topLeft) * zoom;

  Offset toWorld(Offset screen) => topLeft + (screen - area.topLeft) / zoom;

  Rect rectToScreen(Rect r) =>
      Rect.fromPoints(toScreen(r.topLeft), toScreen(r.bottomRight));
}
