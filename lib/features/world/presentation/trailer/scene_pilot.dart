import 'dart:math' as math;

import '../../../../game_engine/rules/world_rules.dart';
import '../../../../game_engine/trailer/scene_spec.dart';
import '../session_controller.dart';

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
    _clock += dt;
    if (_pause > 0) {
      _pause -= dt;
      return _coast(dt);
    }
    if (finished) return _coast(dt);
    final s = spec.script[_step];
    return switch (s.kind) {
      StepKind.walk => _walk(s.tiles, dt, onArrive: _next),
      StepKind.wait => _wait(s, dt),
      StepKind.face => _face(s.arg ?? 'down'),
      StepKind.farm => _repeat(s, () {
          if (s.arg case final h?) {
            c.selectFarmHand(FarmHand.values.byName(h));
          }
          return c.farmWork();
        }, every: 0.55),
      StepKind.harvest => _harvest(s, dt),
      StepKind.pet => _once(c.interact),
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
  (double, double) _harvest(SceneStep s, double dt) {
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
    _phase = _Phase.go;
    _stuckFor = 0;
    _last = null;
    if (pause) _pause = 0.2 + _rng.nextDouble() * 0.4;
  }
}

enum _Phase { go, act }
