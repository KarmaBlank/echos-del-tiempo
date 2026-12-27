import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../../game_engine/models/game_map.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/rules/fishing_minigame.dart';
import '../../../../game_engine/rules/world_rules.dart';
import '../../../../game_engine/trailer/scene_spec.dart';
import '../session_controller.dart';
import '../session_view.dart';

/// Plays a scene script (docs/specs/scene_director.md § 6): replaces the
/// keyboard input of `MapGame` while it runs. Walking keeps a smoothed
/// heading (curves at the corners, never a teleport); actions keep the
/// game's own rhythm with short human pauses between them.
class ScenePilot {
  ScenePilot(this.c, this.spec, {(int, int) origin = (0, 0)})
      : _origin = origin,
        _rng = math.Random(spec.id.hashCode);

  /// The pilot driving the local player now, if any.
  static ScenePilot? active;

  /// Where the pilot reports its steps (the scene log).
  static void Function(String line)? log;

  String get _where {
    final (px, py) = c.trailerPos;
    return 'tile (${(px / _ts).floor() - _origin.$1}, '
        '${(py / _ts).floor() - _origin.$2})';
  }

  final SessionController c;
  final SceneSpec spec;

  /// Added to every script tile (the fountain in town scenes, § 3).
  final (int, int) _origin;

  /// The recorder is rolling (§ 5): the script waits for it.
  bool rolling = true;
  final math.Random _rng;

  int _step = 0;
  int _wp = 0;
  int _done = 0;
  double _clock = 0;
  double _pause = 0;
  double _stuckFor = 0;
  (double, double) _heading = (0, 0);
  (double, double)? _last;
  _Phase _phase = _Phase.go;
  (int, int)? _harvestAt;

  bool get finished => _step >= spec.script.length;

  static const _ts = WorldRules.tileSize;

  /// Input for this frame (-1..1 each axis).
  (double, double) tick(double dt) {
    if (!rolling) return (0, 0);
    _clock += dt;
    if (_pause > 0) {
      _pause -= dt;
      return _coast(dt);
    }
    if (finished) return _coast(dt);
    final s = spec.script[_step];
    return switch (s.kind) {
      StepKind.walk => _walk(s.tiles, dt, onArrive: _next),
      StepKind.go => _go(s.tiles, dt),
      StepKind.wait => _wait(s, dt),
      StepKind.face => _face(s.arg ?? 'down'),
      StepKind.farm => _repeat(s, () {
          if (s.arg case final h?) {
            c.selectFarmHand(FarmHand.values.byName(h));
          }
          return c.farmWork();
        }, every: 0.55),
      StepKind.harvest => _harvest(s, dt),
      StepKind.water => _harvest(s, dt, hand: FarmHand.can),
      StepKind.fish => _fish(dt),
      StepKind.paint => _paint(s),
      StepKind.open => _once(() => c.openPanel(WorldPanel.values.byName(s.arg!))),
      StepKind.press => _press(s.arg!),
      StepKind.hunt => _hunt(dt),
      StepKind.pet => _pet(s, dt),
      StepKind.dig => _repeat(s, () {
          c.selectMineHand(MineHand.pick);
          return c.mineSwing();
        }, every: 0.0),
      StepKind.bomb => _bomb(dt),
      StepKind.slash => _once(() => c.slash()),
      StepKind.loop => _loop(),
    };
  }

  // ---- steps ----

  (double, double) _walk(List<(int, int)> tiles, double dt,
      {required void Function() onArrive}) {
    if (_wp >= tiles.length) {
      _wp = 0;
      onArrive();
      return _coast(dt);
    }
    final (tx, ty) = tiles[_wp];
    final gx = (tx + _origin.$1) * _ts + _ts / 2;
    final gy = (ty + _origin.$2) * _ts + _ts / 2;
    final (px, py) = c.trailerPos;
    final dx = gx - px, dy = gy - py;
    final d = math.sqrt(dx * dx + dy * dy);
    final last = _wp == tiles.length - 1;
    // Corners are cut a little (looks steered, not snapped to tiles).
    if (d < (last ? _ts * 0.18 : _ts * 0.6)) {
      _wp++;
      _stuckFor = 0;
      _last = null;
      return _steer(dx / math.max(d, 1), dy / math.max(d, 1), dt);
    }
    // Stuck behind something (no real progress to the tile for 1.2 s,
    // even sliding along a wall): skip that tile.
    final best = _last?.$1 ?? double.infinity;
    if (d < best - 2) {
      _last = (d, 0);
      _stuckFor = 0;
    } else {
      _stuckFor += dt;
    }
    if (_stuckFor > 1.2) {
      log?.call('stuck at $_where, skipping ($tx, $ty)');
      _wp++;
      _stuckFor = 0;
      _last = null;
    }
    return _steer(dx / d, dy / d, dt);
  }

  (double, double) _steer(double x, double y, double dt) {
    final k = 1 - math.pow(1 - 0.2, dt * 60).toDouble();
    var (hx, hy) = _heading;
    hx += (x - hx) * k;
    hy += (y - hy) * k;
    _heading = (hx, hy);
    final l = math.sqrt(hx * hx + hy * hy);
    return l < 0.05 ? (0, 0) : (hx / l, hy / l);
  }

  (double, double) _coast(double dt) {
    _heading = (0, 0);
    return (0, 0);
  }

  (double, double) _wait(SceneStep s, double dt) {
    if (_phase == _Phase.go) {
      _clock = 0;
      _phase = _Phase.act;
    }
    if (_clock >= s.seconds) _next(pause: false);
    return (0, 0);
  }

  (double, double) _face(String side) {
    _look(side);
    _next(pause: false);
    return (0, 0);
  }

  void _look(String side) {
    final (fx, fy) = switch (side) {
      'up' => (0, -1),
      'left' => (-1, 0),
      'right' => (1, 0),
      _ => (0, 1),
    };
    c.local
      ..fx = fx
      ..fy = fy;
    if (fx != 0) c.local.dir = fx;
  }

  /// [act] [SceneStep.n] times, at most every [every] s; an action the
  /// game refuses for 2 s ends the step (nothing left to do there).
  (double, double) _repeat(SceneStep s, bool Function() act,
      {required double every}) {
    if (_phase == _Phase.go) {
      _phase = _Phase.act;
      _clock = every;
      _done = 0;
    }
    if (_clock >= every + _rng.nextDouble() * 0.15) {
      if (act()) {
        _done++;
        _clock = 0;
      } else if (_clock > 2) {
        log?.call('${s.kind.name}: $_done/${s.n}, refused');
        _next();
        return (0, 0);
      }
    }
    if (_done >= s.n) {
      log?.call('${s.kind.name}: $_done/${s.n}');
      _next();
    }
    return (0, 0);
  }

  (double, double) _once(void Function() act) {
    act();
    _next();
    return (0, 0);
  }

  /// Walks below each ripe plot, looks up and harvests it.
  (double, double) _harvest(SceneStep s, double dt, {FarmHand? hand}) {
    if (_done >= s.tiles.length) {
      _next();
      return (0, 0);
    }
    final (tx, ty) = s.tiles[_done];
    if (_phase == _Phase.go) {
      _harvestAt = (tx, ty + 1);
      final out = _walk([_harvestAt!], dt, onArrive: () {
        _phase = _Phase.act;
        _clock = 0;
      });
      return out;
    }
    _look('up');
    if (hand != null && c.farmHand != hand) c.selectFarmHand(hand);
    if (_clock > 0.25) {
      final ok = c.farmWork();
      log?.call('harvest ($tx, $ty) from $_where: $ok');
      _done++;
      _phase = _Phase.go;
      _pause = 0.15 + _rng.nextDouble() * 0.3;
    }
    return (0, 0);
  }

  /// Bomb in front, then two tiles back the other way.
  (double, double) _bomb(double dt) {
    if (_phase == _Phase.go) {
      c.selectMineHand(MineHand.bomb);
      c.mineUse();
      c.selectMineHand(MineHand.pick);
      final (px, py) = c.trailerPos;
      final tx = (px / _ts).floor() - _origin.$1;
      final ty = (py / _ts).floor() - _origin.$2;
      _harvestAt = (tx - c.local.fx * 2, ty - c.local.fy * 2);
      _phase = _Phase.act;
    }
    return _walk([_harvestAt!], dt, onArrive: () {
      _next();
      _pause = 1.2;
    });
  }

  /// Walks to each tile around whatever is in the way (§ 6).
  (double, double) _go(List<(int, int)> tiles, double dt) {
    final route = _route ??= () {
      final out = <(int, int)>[];
      final (px, py) = c.trailerPos;
      var at = ((px / _ts).floor(), (py / _ts).floor());
      for (final (x, y) in tiles) {
        final to = (x + _origin.$1, y + _origin.$2);
        final leg = path(c.map, at, to);
        if (leg == null) {
          log?.call('no way to ($x, $y)');
          continue;
        }
        out.addAll(leg);
        at = to;
      }
      return [for (final (x, y) in out) (x - _origin.$1, y - _origin.$2)];
    }();
    return _walk(route, dt, onArrive: _next);
  }

  /// Shortest walk from [a] to [b] as the few corners a person would
  /// steer by (straight legs with clear floor on both sides).
  static List<(int, int)>? path(GameMap m, (int, int) a, (int, int) b) {
    bool open(int x, int y) =>
        !WorldRules.isSolid(m, x, y, blockVoid: true);
    final from = <(int, int), (int, int)>{a: a};
    final queue = Queue<(int, int)>()..add(a);
    while (queue.isNotEmpty && !from.containsKey(b)) {
      final (x, y) = queue.removeFirst();
      for (final (dx, dy) in const [
        (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1), //
      ]) {
        final n = (x + dx, y + dy);
        if (from.containsKey(n) || !open(n.$1, n.$2)) continue;
        if (dx != 0 && dy != 0 && (!open(x + dx, y) || !open(x, y + dy))) {
          continue;
        }
        from[n] = (x, y);
        queue.add(n);
      }
    }
    if (!from.containsKey(b)) return null;
    final full = [b];
    while (full.last != a) {
      full.add(from[full.last]!);
    }
    final tiles = full.reversed.toList();
    bool clear((int, int) p, (int, int) q) {
      final dx = (q.$1 - p.$1) * _ts, dy = (q.$2 - p.$2) * _ts;
      final n = (math.sqrt(dx * dx + dy * dy) / 3).ceil();
      for (var i = 0; i <= n; i++) {
        final x = (p.$1 + 0.5) * _ts + dx * i / math.max(n, 1);
        final y = (p.$2 + 0.5) * _ts + dy * i / math.max(n, 1);
        for (final (ox, oy) in const [(-3, -3), (3, -3), (-3, 3), (3, 3)]) {
          if (WorldRules.collides(m, x + ox, y + oy, blockVoid: true)) {
            return false;
          }
        }
      }
      return true;
    }

    final out = <(int, int)>[];
    var i = 0;
    while (i < tiles.length - 1) {
      var j = math.min(tiles.length - 1, i + 14);
      while (j > i + 1 && !clear(tiles[i], tiles[j])) {
        j--;
      }
      out.add(tiles[j]);
      i = j;
    }
    return out;
  }

  List<(int, int)>? _route;

  /// Rod out, a cast, the bite and the fight, with a person's reaction
  /// times; a miss casts again. Ends 1.6 s after the catch (§ 6).
  (double, double) _fish(double dt) {
    final f = c.mapFishing;
    if (f == null) {
      if (_phase == _Phase.go) {
        _phase = _Phase.act;
        log?.call('fishing from $_where: ${c.startFishing()}');
        _clock = 0;
      } else if (_clock > 2) {
        log?.call('fish: no rod out');
        _next();
      }
      return (0, 0);
    }
    if (f.phase != _fishPhase) {
      _fishPhase = f.phase;
      _clock = 0;
      log?.call('fish: ${f.phase.name}');
    }
    final g = f.game;
    void hold(bool on) {
      if (on == _held) return;
      _held = on;
      on ? c.fishPress() : c.fishRelease();
    }

    switch (f.phase) {
      case FishPhase.idle || FishPhase.lost:
        if (_clock > 0.45) hold(true);
      case FishPhase.charging:
        _held = true;
        if (_clock > 0.7) hold(false);
      case FishPhase.bite:
        if (_clock > 0.32) hold(true);
      case FishPhase.hooking:
        if (_clock > 0.1) hold(false);
      case FishPhase.reel:
        // Thumb on the button: aims the zone's middle a little ahead.
        final mid = g.zonePos + g.zoneSize / 2 + g.zoneVel * 0.22;
        if (mid < g.fishPos - 0.02) hold(true);
        if (mid > g.fishPos + 0.02) hold(false);
      case FishPhase.won:
        hold(false);
        if (_clock > 1.6) {
          c.stopFishing();
          _next();
        }
      default:
        break;
    }
    return (0, 0);
  }

  FishPhase? _fishPhase;
  bool _held = false;

  /// Paints the path tile by tile along the script's corners with the
  /// town editor's brush, then leaves the editor (§ 6).
  (double, double) _paint(SceneStep s) {
    if (_phase == _Phase.go) {
      if (_clock < 0.3) return (0, 0);
      _phase = _Phase.act;
      final ok = c.enterTownEdit();
      c.setEditMode(TownEditMode.paths);
      c.setPathMaterial(s.arg ?? 'stone');
      log?.call('paint: editor $ok');
      _route = [
        s.tiles.first,
        for (var i = 1; i < s.tiles.length; i++)
          ..._line(s.tiles[i - 1], s.tiles[i]),
      ];
      _clock = -0.35;
      final (hx, hy) = _route!.first;
      c.editHover(hx + _origin.$1, hy + _origin.$2);
      return (0, 0);
    }
    if (_done >= _route!.length) {
      if (_clock > 0.5) {
        c.exitTownEdit();
        _next();
      }
      return (0, 0);
    }
    if (_clock > 0.13 + _hand) {
      final (x, y) = _route![_done];
      final tx = x + _origin.$1, ty = y + _origin.$2;
      c.editHover(tx, ty);
      final why = c.pathBrushError(tx, ty);
      final ok = c.pathBrush(tx, ty);
      if (!ok) log?.call('paint ($x, $y) refused: $why');
      _done++;
      _clock = 0;
      _hand = _rng.nextDouble() * 0.07;
    }
    return (0, 0);
  }

  double _hand = 0;

  static Iterable<(int, int)> _line((int, int) a, (int, int) b) sync* {
    final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
    final n = math.max(dx.abs(), dy.abs());
    for (var i = 1; i <= n; i++) {
      yield (a.$1 + (dx * i / n).round(), a.$2 + (dy * i / n).round());
    }
  }

  /// Taps the widget with that key (or showing `text:` that label), as a
  /// finger: no pointer on screen (§ 6).
  (double, double) _press(String key) {
    if (_phase == _Phase.go) {
      _phase = _Phase.act;
      _clock = 0;
      final e = _find(key);
      if (e != null) {
        Scrollable.ensureVisible(e,
            alignment: 0.5, duration: const Duration(milliseconds: 180));
      }
    }
    if (_clock < 0.45) return (0, 0);
    final box = _find(key)?.renderObject;
    if (box is RenderBox && box.attached && box.hasSize) {
      final at = box.localToGlobal(box.size.center(Offset.zero));
      final g = GestureBinding.instance;
      final id = 9000 + _step;
      g.handlePointerEvent(PointerDownEvent(pointer: id, position: at));
      Timer(const Duration(milliseconds: 90), () {
        g.handlePointerEvent(PointerUpEvent(pointer: id, position: at));
      });
      log?.call('press $key at ${at.dx.round()}, ${at.dy.round()}');
    } else {
      final seen = <String>[];
      _visit((e) {
        final k = e.widget.key;
        if (k is ValueKey<String>) seen.add(k.value);
        return false;
      });
      log?.call('press $key: not on screen; keys: ${seen.join(' ')}');
    }
    _next();
    return (0, 0);
  }

  static Element? _find(String key) => _visit((e) {
        final w = e.widget;
        if (key.startsWith('text:')) {
          final t = key.substring(5).toLowerCase();
          return w is RichText && w.text.toPlainText().toLowerCase() == t;
        }
        return w.key == ValueKey<String>(key);
      });

  static Element? _visit(bool Function(Element) test) {
    Element? hit;
    void go(Element e) {
      if (hit != null) return;
      if (test(e)) {
        hit = e;
        return;
      }
      e.visitChildElements(go);
    }

    WidgetsBinding.instance.rootElement?.visitChildElements(go);
    return hit;
  }

  /// Walks up to the closest animal and pets it, [SceneStep.n] of them.
  (double, double) _pet(SceneStep s, double dt) {
    final a = _done < s.n ? c.trailerAnimal(skip: _petted) : null;
    if (a == null || _tries > 3) {
      _next();
      return (0, 0);
    }
    final (id, uid, ax, ay) = a;
    final (px, py) = c.trailerPos;
    final dx = ax - px, dy = ay - py;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < 20) {
      _look(dx.abs() > dy.abs()
          ? (dx > 0 ? 'right' : 'left')
          : (dy > 0 ? 'down' : 'up'));
      if (_clock > 0.7) {
        final ok = c.petAnimal(id, uid);
        log?.call('pet $id/$uid: $ok');
        if (ok) _done++;
        _tries++;
        _petted.add(Object.hash(id, uid));
        _pause = 1.0;
        _clock = 0;
      }
      return _coast(dt);
    }
    final at = ((px / _ts).floor(), (py / _ts).floor());
    final r = path(c.map, at, ((ax / _ts).floor(), (ay / _ts).floor()));
    if (r == null || r.isEmpty) return _steer(dx / d, dy / d, dt);
    final gx = (r.first.$1 + 0.5) * _ts - px, gy = (r.first.$2 + 0.5) * _ts - py;
    final l = math.max(1.0, math.sqrt(gx * gx + gy * gy));
    return _steer(gx / l, gy / l, dt);
  }

  final _petted = <int>{};
  int _tries = 0;

  /// Walks to the nearest common group and strikes first (§ 6).
  (double, double) _hunt(double dt) {
    c.trailerNoBlessing();
    if (c.view?.mode != SessionMode.field) {
      if (c.view?.mode == SessionMode.battle) _next(pause: false);
      return (0, 0);
    }
    final (px, py) = c.trailerPos;
    final at = ((px / _ts).floor(), (py / _ts).floor());
    final hit = target(c, at);
    if (hit == null) {
      log?.call('hunt: nobody to reach');
      _next();
      return (0, 0);
    }
    final (e, route) = hit;
    final dx = e.x - px, dy = e.y - py;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d < 25) {
      _look(dx.abs() > dy.abs()
          ? (dx > 0 ? 'right' : 'left')
          : (dy > 0 ? 'down' : 'up'));
      if (_clock > 0.5) {
        log?.call('hunt: slash ${e.group} ${c.slash()}');
        _clock = 0;
      }
      return _coast(dt);
    }
    if (route.isEmpty) return _steer(dx / d, dy / d, dt);
    final (tx, ty) = route.first;
    final gx = (tx + 0.5) * _ts - px, gy = (ty + 0.5) * _ts - py;
    final l = math.max(1.0, math.sqrt(gx * gx + gy * gy));
    return _steer(gx / l, gy / l, dt);
  }

  /// The closest reachable common group and the way there.
  static (FieldEnemy, List<(int, int)>)? target(
      SessionController c, (int, int) at,
      {int min = 0}) {
    (FieldEnemy, List<(int, int)>)? best;
    var bl = double.infinity;
    for (final e in c.trailerFoes) {
      final r = path(c.map, at, ((e.x / _ts).floor(), (e.y / _ts).floor()));
      if (r == null) continue;
      var len = 0.0;
      var p = at;
      for (final q in r) {
        len += math.sqrt(math.pow(q.$1 - p.$1, 2) + math.pow(q.$2 - p.$2, 2));
        p = q;
      }
      if (len >= min && len < bl) (bl, best) = (len, (e, r));
    }
    return best;
  }

  (double, double) _loop() {
    _step = 0;
    _phase = _Phase.go;
    return (0, 0);
  }

  void _next({bool pause = true}) {
    final done = _step < spec.script.length ? spec.script[_step].kind.name : '-';
    log?.call('step $_step $done done at $_where');
    _step++;
    _wp = 0;
    _done = 0;
    _tries = 0;
    _phase = _Phase.go;
    _stuckFor = 0;
    _last = null;
    _route = null;
    _clock = 0;
    if (pause) _pause = 0.2 + _rng.nextDouble() * 0.4;
  }
}

enum _Phase { go, act }
