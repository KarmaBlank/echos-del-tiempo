import 'dart:async';
import 'dart:io';

import 'package:flutter/scheduler.dart';

import '../../../../app/feature_flags.dart';
import '../../../../core/trailer/clean_frame.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/rules/world_rules.dart';
import '../../../../game_engine/rules/world_zoom_rules.dart';
import '../../../../game_engine/trailer/scene_spec.dart';
import '../map/map_game.dart';
import '../session_controller.dart';
import 'menu_pilot.dart';
import 'scene_pilot.dart';

/// Loads the scene named by `ECHOES_SCENE` once the world is up and
/// hands the player to the pilot (docs/specs/scene_director.md § 2, 5).
/// Trailer build only.
abstract final class SceneRunner {
  static bool _started = false;
  static bool _seen = false;
  static SceneSpec? _spec;

  /// The zoom level of the loaded scene, over the player's setting.
  static int? get zoom => _spec?.zoom?.round();

  static bool _autoStarted = false;

  /// True once per run when a scene is loaded: the title screen then
  /// starts the game on its own.
  static bool takeAutoStart() {
    if (_autoStarted ||
        !FeatureFlags.instance.trailerMode ||
        _path == null) {
      return false;
    }
    return _autoStarted = true;
  }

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
    if (spec.place == ScenePlace.mine) {
      for (var i = 0; i < 40 && !c.inMine; i++) {
        c.trailerGoMine();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      _log('in mine: ${c.inMine} (${c.place})');
      await Future<void>.delayed(const Duration(milliseconds: 1000));
    }
    if (spec.place == ScenePlace.boss) {
      // Allies join in the town, as the party does (solo_party.md § 3.1).
      _log('companions: ${c.trailerSceneCompanions(spec.party)}');
      // The real way in: propose the zone mission, ready up, arrive.
      for (var i = 0; i < 60 && c.view?.mode != SessionMode.field; i++) {
        c.trailerStartBossMission(spec.boss ?? '');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
    c.trailerStageScene(spec);
    for (final (y, r) in c.trailerMineRows.indexed) {
      _log('row ${y.toString().padLeft(2)} $r');
    }
    if (spec.place == ScenePlace.mine && spec.helpers > 0) {
      _log('helpers hired: ${c.trailerHireMiners(spec.helpers)}');
    }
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
    if (spec.place == ScenePlace.town) {
      // Solid tiles around the fountain ('#'), to plan clear walks.
      final m = c.map;
      for (var y = -10; y <= 10; y++) {
        final row = StringBuffer('${y.toString().padLeft(3)} ');
        for (var x = -16; x <= 16; x++) {
          row.write(x == 0 && y == 0
              ? 'O'
              : WorldRules.isSolid(m, origin.$1 + x, origin.$2 + y)
                  ? '#'
                  : '.');
        }
        _log('town $row');
      }
    }
    ScenePilot.log = _log;
    ScenePilot.active = ScenePilot(c, spec, origin: origin);
    if (spec.place == ScenePlace.boss) {
      c.local
        ..fx = 1
        ..fy = 0
        ..dir = 1;
      c.trailerSpawnBoss(spec.boss ?? 'reyLimo');
      if (spec.menu) {
        CleanFrame.menu.value = true;
        MenuPilot(_log, ult: spec.ult == -1).start();
      } else {
        c.trailerAutoBattle(true);
      }
      // The recorder starts once the battle is on, after its entrance
      // banner (§ 4): the ready file comes from the watch.
      _watchBoss(c, path, spec.ult);
      return;
    }
    _ready(path);
  }

  /// The recorder starts on this file (§ 5).
  static void _ready(String path) {
    _log('ready');
    File('$path.ready').writeAsStringSync(DateTime.now().toIso8601String());
  }

  static Timer? _watch;

  /// The ULT is ready when the boss drops under a third, so the final
  /// blow is the ULT cinematic (§ 4).
  static void _watchBoss(SessionController c, String path, int? ultBy) {
    _watch?.cancel();
    var ult = false, ended = 0.0, inBattle = 0.0, ready = false;
    _watch = Timer.periodic(const Duration(milliseconds: 100), (t) {
      final battle = c.view?.mode == SessionMode.battle;
      if (battle) inBattle += 0.1;
      if (!ready && inBattle >= 1.6) {
        ready = true;
        _ready(path);
      }
      if (battle && !ult && c.trailerBossHp > 0.4) c.trailerCapBossHp(0.4);
      // The ULT lands late in the clip, as its high point.
      if (!ult && battle && inBattle > 21) {
        ult = true;
        // Low enough that the ULT is the final blow.
        c.trailerCapBossHp(0.06, all: true);
        _log('ult: ${c.trailerFullUlt(companion: ultBy)}');
      }
      // The final blow landed: the body falls, then the recorder stops on
      // this file, before any summary (§ 5).
      if (c.trailerBattleWon || (inBattle > 0 && !battle)) ended += 0.1;
      // Off the battle screen the summary is next: stop right away.
      if (ended >= 1.8 || (inBattle > 0 && !battle)) {
        t.cancel();
        if (!ready) _ready(path);
        _log('done');
        File('$path.done').writeAsStringSync('done');
      }
    });
  }
}
