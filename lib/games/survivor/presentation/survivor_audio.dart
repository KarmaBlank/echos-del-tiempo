import 'dart:async';
import '../../../core/audio/music/tracks/vigil_zones.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../../../core/audio/audio_settings.dart';
import '../../../core/settings/window_mode.dart';

import '../../../core/audio/music/music_catalog.dart';
import '../../../core/audio/music/music_service.dart';
import '../../../core/audio/sfx_catalog.dart';
import '../../../core/audio/sfx_service.dart';
import '../engine/survivor_engine.dart';
import '../engine/survivor_view.dart';

/// Music and sound of a run (survivor.md § 13.11, § 13.22).
///
/// One piece of its own, Vigil's ocarina theme, in three layers that
/// grow with the night: calm at the start, the horde from minute 3 or
/// while a run event or siege is on, the boss layer while a boss is
/// alive. The final boss keeps the boss layer; winning plays the dawn.
class SurvivorAudio {
  SurvivorAudio({required this.music, required this.sfx, Directory? dir})
      : _dir = dir {
    settings = AudioSettingsController(
        store: dir == null
            ? InMemoryAudioSettingsStore()
            : JsonFileAudioSettingsStore.inDirectory(dir.path),
        music: music,
        sfx: sfx);
    settings.addListener((v) => current = v);
    settings.load();
    _loadDisplay();
  }

  final MusicService music;
  final SfxService sfx;
  final Directory? _dir;

  /// Volumes and mute (`audio.json` in the save folder).
  late final AudioSettingsController settings;

  /// The volumes as they stand now.
  AudioSettings current = const AudioSettings();

  /// Fullscreen (`display.json` in the save folder).
  bool fullscreen = false;
  static const _window = WindowMode();

  File? get _displayFile =>
      _dir == null ? null : File('${_dir.path}${Platform.pathSeparator}display.json');

  Future<void> _loadDisplay() async {
    try {
      final f = _displayFile;
      if (f == null || !f.existsSync()) return;
      final j = jsonDecode(await f.readAsString());
      if (j is Map && j['fullscreen'] == true) await setFullscreen(true);
    } catch (_) {}
  }

  Future<void> setFullscreen(bool on) async {
    fullscreen = on;
    await _window.setFullscreen(on);
    try {
      final f = _displayFile;
      if (f == null) return;
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode({'fullscreen': on}));
    } catch (_) {}
  }

  final _rng = math.Random();
  final _last = <String, double>{};
  double _clock = 0;
  int _lastLevel = 0;
  String? _bed;
  bool _ended = false;

  /// The layer for this moment of the run.
  /// The map's synthwave (music.md § 9): its theme, tighter while a
  /// boss is out, and tightest for the last one.
  int? _preloaded;

  static String layerFor(SurvivorView v) {
    final map = v.mapDef;
    final layer = v.foes.any((f) => f.def.id == map.finalBoss)
        ? VigilLayer.last
        : v.foes.any((f) => f.def.boss)
            ? VigilLayer.boss
            : VigilLayer.run;
    return vigilSongId(map.id, layer);
  }

  void title() {
    _ended = false;
    music.playTrack(Music.vigilMenu);
  }

  void stop() => music.playTrack(null);

  /// Called every frame of a run with the newest view.
  void update(SurvivorView v, String localId, double dt) {
    _clock += dt;
    music.bedHeld = v.pausedBy != null || v.pickWait > 0;
    if (v.status != RunStatus.running) {
      if (!_ended) {
        _ended = true;
        music.playTrack(null, fade: 0.6);
        music.playJingle(
            v.status == RunStatus.victory ? Music.vigilDawn : Music.defeat);
      }
      return;
    }
    _ended = false;
    if (_preloaded != v.map) {
      // The boss layers are ready before the first boss (music.md § 9).
      _preloaded = v.map;
      unawaited(music.preload([
        for (final l in VigilLayer.values) vigilSongId(v.mapDef.id, l)
      ]));
    }
    final want = layerFor(v);
    if (want != _bed) {
      _bed = want;
      music.playTrack(want);
    }
    if (v.level > _lastLevel) {
      if (_lastLevel > 0) _play(Sfx.levelUp, gap: 0.3);
      _lastLevel = v.level;
    }
    final me = v.hero(localId);
    if (me != null && me.hurt) _play(Sfx.hurt, gap: 0.35, vol: 0.6);
    for (final (k, _, _, _) in v.marks) {
      final id = _markSound(k);
      if (id != null) _play(id.$1, gap: id.$2, vol: id.$3);
    }
  }

  /// Sound, minimum gap between two of the same (s) and volume.
  static (String, double, double)? _markSound(int k) => switch (k) {
        MarkKind.slash => (Sfx.swingBlade, 0.12, 0.45),
        MarkKind.death => (Sfx.koEnemy, 0.09, 0.35),
        MarkKind.bossChest || MarkKind.chestOpen => (Sfx.lootBeam, 0.5, 1),
        MarkKind.zap => (Sfx.impactBolt, 0.1, 0.5),
        MarkKind.slam || MarkKind.nova || MarkKind.riposte =>
          (Sfx.impactIce, 0.15, 0.7),
        MarkKind.riftBlast || MarkKind.mineBlast => (Sfx.impactFire, 0.12, 0.6),
        MarkKind.siege => (Sfx.enemyUltWarn, 1, 1),
        MarkKind.combo => (Sfx.breakShatter, 0.15, 0.7),
        MarkKind.selfRevive => (Sfx.revive, 0.5, 1),
        MarkKind.beamFire => (Sfx.impactFire, 0.2, 0.5),
        MarkKind.beamFrost => (Sfx.impactIce, 0.2, 0.5),
        MarkKind.beamShock => (Sfx.impactBolt, 0.2, 0.5),
        MarkKind.finalBoss || MarkKind.bossSpawn => (Sfx.bossIntro, 1, 1),
        MarkKind.dash || MarkKind.roll => (Sfx.frenzyWhoosh, 0.2, 0.8),
        MarkKind.aegis => (Sfx.shieldUp, 0.3, 0.9),
        MarkKind.frenzy => (Sfx.flare, 0.3, 0.9),
        MarkKind.rewind => (Sfx.echoSummon, 0.3, 0.9),
        MarkKind.storm => (Sfx.phaseShift, 0.3, 0.9),
        MarkKind.snare => (Sfx.webCast, 0.3, 0.8),
        MarkKind.rail => (Sfx.shotRifle, 0.15, 0.6),
        MarkKind.shardPop => (Sfx.impactArcane, 0.12, 0.45),
        MarkKind.event => (Sfx.bell, 1, 1),
        MarkKind.eventWon => (Sfx.achUnlock, 1, 1),
        MarkKind.eventLost => (Sfx.weaken, 1, 0.8),
        MarkKind.ping => (Sfx.mark, 0.25, 0.9),
        MarkKind.horde => (Sfx.echoSummon, 0.3, 0.9),
        MarkKind.bossPhase => (Sfx.immune, 0.5, 0.8),
        MarkKind.altarBreak => (Sfx.clang, 0.5, 1),
        MarkKind.overclock => (Sfx.phaseShift, 0.3, 0.9),
        MarkKind.potion => (Sfx.potion, 0.2, 1),
        MarkKind.evolve => (Sfx.achUnlock, 0.5, 1),
        _ => null,
      };

  /// Plays [id] unless it sounded less than [gap] s ago, with a small
  /// random pitch so a hundred kills don't sound the same.
  void _play(String id, {double gap = 0.1, double vol = 1}) {
    final last = _last[id];
    if (last != null && _clock - last < gap) return;
    _last[id] = _clock;
    const pitches = [0.92, 1.0, 1.08];
    sfx.play(tunedSfx(id,
        vol: vol, pitch: pitches[_rng.nextInt(pitches.length)]));
  }
}
