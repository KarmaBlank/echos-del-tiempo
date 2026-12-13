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

/// Music and sound of a run (survivor.md § 13.11), with the main game's
/// synthesized pieces and effects.
///
/// Music never loops one piece for long: each map has a rotation of the
/// world's pieces (its biome theme, its dungeon variant, the battle
/// themes, the overworld) that changes every [rotateSeconds] and at
/// every run event. A boss alive plays the biome's boss arrangement; the
/// final boss, the final theme.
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

  static const rotateSeconds = 75.0;

  /// Biome zone of each map (forest, ruins, caverns, rift, abyss).
  static const _zones = [2, 3, 4, 7, 9];

  final _rng = math.Random();
  final _last = <String, double>{};
  double _clock = 0, _sinceSwap = 0;
  int _slot = 0, _lastEvent = -1, _lastLevel = 0;
  String? _bed;
  bool _ended = false;

  List<String> _rotation(int map) {
    final z = _zones[map.clamp(0, _zones.length - 1)];
    final next = _zones[(map + 1) % _zones.length];
    return [
      Music.zone(z),
      Music.battles[1],
      Music.dungeon(z),
      Music.overworld,
      Music.battles[2],
      Music.zone(next),
      Music.battles[0],
    ];
  }

  void title() {
    _ended = false;
    music.playTrack(Music.title);
  }

  void stop() => music.playTrack(null);

  /// Called every frame of a run with the newest view.
  void update(SurvivorView v, String localId, double dt) {
    _clock += dt;
    _sinceSwap += dt;
    music.bedHeld = v.pausedBy != null || v.pickWait > 0;
    if (v.status != RunStatus.running) {
      if (!_ended) {
        _ended = true;
        music.playTrack(null, fade: 0.6);
        music.playJingle(
            v.status == RunStatus.victory ? Music.victory : Music.defeat);
      }
      return;
    }
    _ended = false;
    final rot = _rotation(v.map);
    if (v.event != _lastEvent) {
      if (v.event >= 0) _swap(rot);
      _lastEvent = v.event;
    }
    if (_sinceSwap > rotateSeconds) _swap(rot);
    final boss = v.foes.where((f) => f.def.boss).firstOrNull;
    final z = _zones[v.map.clamp(0, _zones.length - 1)];
    final want = boss == null
        ? rot[_slot % rot.length]
        : v.finalSpawned
            ? Music.bossFinal
            : Music.zoneBoss(z);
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

  void _swap(List<String> rot) {
    _sinceSwap = 0;
    _slot = (_slot + 1 + _rng.nextInt(2)) % rot.length;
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
