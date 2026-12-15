import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';

import '../../../../app/feature_flags.dart';
import '../../../../core/trailer/clean_frame.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/rules/world_zoom_rules.dart';
import '../../../../game_engine/trailer/scene_spec.dart';
import '../map/map_game.dart';
import '../session_controller.dart';
import 'scene_pilot.dart';

/// Loads the scene named by `ECHOES_SCENE` once the world is up and
/// hands the player to the pilot (docs/specs/scene_director.md § 2, 5).
/// Trailer build only.
abstract final class SceneRunner {
  static bool _started = false;
  static bool _seen = false;
  static SceneSpec? _spec;

  static String? get _path => Platform.environment['ECHOES_SCENE'];

  /// Called on each world frame; starts the scene the first time the
  /// local player stands in town.
  static void poll(SessionController c, MapGame game) {
    if (_started || !FeatureFlags.instance.trailerMode) return;
    final path = _path;
    if (path != null && !_seen) {
      _seen = true;
      _log('waiting for the world (mode ${c.view?.mode})');
    }
    if (path == null || c.view?.mode != SessionMode.lobby) return;
    _started = true;
    _log('world up, starting');
    SchedulerBinding.instance.addPostFrameCallback((_) => _safeRun(c, game));
  }

  /// F10: play the scene again from its first step.
  static void restart(SessionController c, MapGame game) {
    if (_spec == null) return;
    _safeRun(c, game);
  }

  static Future<void> _safeRun(SessionController c, MapGame game) async {
    try {
      await _run(c, game);
    } catch (e, st) {
      _log('error: $e\n$st');
    }
  }

  /// Progress and errors next to the scene file (`<scene>.log`), so the
  /// recorder can say why a scene never got ready.
  static void _log(String line) {
    final path = _path;
    if (path == null) return;
    File('$path.log').writeAsStringSync(
        '${DateTime.now().toIso8601String()} $line\n',
        mode: FileMode.append);
  }

  static Future<void> _run(SessionController c, MapGame game) async {
    final path = _path!;
    final spec = _spec = SceneSpec.parse(await File(path).readAsString());
    ScenePilot.active = null;
    CleanFrame.on.value = true;
    if (spec.place == ScenePlace.mine && !c.inMine) {
      c.trailerGoMine();
      for (var i = 0; i < 100 && !c.inMine; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    if (spec.place == ScenePlace.boss) {
      // The real way in: propose the zone mission, ready up, arrive.
      for (var i = 0; i < 60 && c.view?.mode != SessionMode.field; i++) {
        c.trailerStartBossMission(spec.boss ?? '');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
    c.trailerStageScene(spec);
    if (spec.zoom case final z?) {
      game.worldZoomLevel = WorldZoomRules.clampLevel(z.round());
    }
    if (c.trailerSceneStart(spec) case (final x, final y)) {
      c.trailerTeleportTile(x, y);
    }
    // Let the camera settle on the new spot before anything moves.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final origin = spec.place == ScenePlace.town
        ? c.trailerSceneStart(SceneSpec(id: spec.id, start: (0, 0)))!
        : (0, 0);
    ScenePilot.active = ScenePilot(c, spec, origin: origin);
    if (spec.place == ScenePlace.boss) {
      c.local
        ..fx = 1
        ..fy = 0
        ..dir = 1;
      c.trailerSpawnBoss(spec.boss ?? 'reyLimo');
      c.trailerAutoBattle(true);
      _watchBoss(c);
    }
    // The recorder starts on this file (§ 5).
    _log('ready');
    File('$path.ready').writeAsStringSync(DateTime.now().toIso8601String());
  }

  static Timer? _watch;

  /// The ULT is ready when the boss drops under a third, so the final
  /// blow is the ULT cinematic (§ 4).
  static void _watchBoss(SessionController c) {
    _watch?.cancel();
    var ult = false;
    _watch = Timer.periodic(const Duration(milliseconds: 200), (t) {
      if (!ult && c.view?.mode == SessionMode.battle && c.trailerBossHp < 0.34) {
        ult = true;
        c.trailerFullUlt();
      }
    });
  }
}
