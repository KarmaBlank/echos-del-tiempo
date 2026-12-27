import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/audio/music/music_service.dart';
import 'package:echos_del_tiempo/core/audio/sfx_service.dart';
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/core/i18n/strings.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/data/survivor_save.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_achievements.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_audio.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_painter.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_screens.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_sprites.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Element;

// Gameplay clips for the announcement (1920x1080, 60 fps): the real game
// screen, played by a pilot that steers like a person on a keyboard
// (eight directions, reaction time, no wall bumping). Video frames go
// to ffmpeg; the sounds and music the game asked for are logged with
// their time and mixed afterwards (tool/shots/vigil_clips_mix.py).
//
// Run: OUT=<dir> FFMPEG=<ffmpeg.exe> CLIPS=a,b flutter test tool/shots/vigil_clips_test.dart

final _out = Platform.environment['OUT'] ?? 'build/clips';
final _ffmpeg = Platform.environment['FFMPEG'] ?? 'ffmpeg';
final _only = (Platform.environment['CLIPS'] ?? '')
    .split(',')
    .where((s) => s.isNotEmpty)
    .toSet();

double _clock = 0;

class _RecSfx implements SfxPlayer {
  final events = <(double, Uint8List, double)>[];
  @override
  Future<void> play(Uint8List wav, {double volume = 1}) async =>
      events.add((_clock, wav, volume));
}

class _RecMusic implements MusicPlayer {
  final events = <Map<String, Object>>[];
  @override
  Future<void> play(int deck, MusicSource source,
          {required bool loop, required double volume}) async =>
      events.add({
        't': _clock,
        'e': 'play',
        'd': deck,
        'id': source.id,
        'loop': loop,
        'v': volume,
      });
  @override
  Future<void> setVolume(int deck, double volume) async =>
      events.add({'t': _clock, 'e': 'vol', 'd': deck, 'v': volume});
  @override
  Future<void> stop(int deck) async =>
      events.add({'t': _clock, 'e': 'stop', 'd': deck});
  @override
  Future<void> preload(MusicSource source) async {}
}

/// Steers one hero like a person on a keyboard.
class _Pilot {
  _Pilot(this.id, int seed)
      : rng = math.Random(seed),
        spin = seed.isEven ? 1 : -1;
  final String id;
  final math.Random rng;

  /// Which way it circles around the crowd (a hand habit).
  final int spin;
  double next = 0, pickAt = -1, activeAt = -1, stillUntil = 0, placeAt = 0;
  double dx = 0, dy = 0;
  double? ax, ay;
  double aimX = 1, aimY = 0;

  static const _dirs = [
    (1.0, 0.0), (0.7071, 0.7071), (0.0, 1.0), (-0.7071, 0.7071),
    (-1.0, 0.0), (-0.7071, -0.7071), (0.0, -1.0), (0.7071, -0.7071),
  ];

  /// Decides and returns the keys to hold (x, y in -1, 0, 1).
  (double, double) steer(SurvivorEngine e, double t) {
    final p = e.players[id];
    if (p == null || p.downed) return (0, 0);
    ax ??= e.layout.startX;
    ay ??= e.layout.startY;
    if (t < next) return (dx, dy);
    next = t + 0.12 + rng.nextDouble() * 0.16;
    // Danger: the crowd pushes, bosses more.
    var px = 0.0, py = 0.0, crowd = 0, close = 0;
    for (final f in e.foes) {
      final fx = p.x - f.x, fy = p.y - f.y;
      final d = math.sqrt(fx * fx + fy * fy);
      if (d > 260) continue;
      crowd++;
      if (d < 90) close++;
      final w = (f.def.boss ? 4.0 : 1.0) / math.max(30, d);
      px += fx / math.max(1, d) * w;
      py += fy / math.max(1, d) * w;
    }
    final danger = math.sqrt(px * px + py * py);
    // The Mage stands still to channel when it is calm enough.
    if (p.trait == HeroTrait.affinity && close < 3 && t >= stillUntil &&
        rng.nextDouble() < 0.25) {
      stillUntil = t + 0.8 + rng.nextDouble() * 1.2;
    }
    if (t < stillUntil && close < 4) {
      dx = 0;
      dy = 0;
      return (0, 0);
    }
    var gx = 0.0, gy = 0.0;
    if (danger > 0) {
      final ux = px / danger, uy = py / danger;
      // Away, and around (kiting in circles).
      gx = ux * 0.75 - uy * spin * 0.85;
      gy = uy * 0.75 + ux * spin * 0.85;
    }
    // Gems and potions when it is not too hot.
    (double, double)? want;
    var best = 1e18;
    if (p.hp < p.maxHp * 0.55) {
      for (final (x, y) in e.potions) {
        final d = (x - p.x) * (x - p.x) + (y - p.y) * (y - p.y);
        if (d < best && d < 500 * 500) {
          best = d;
          want = (x, y);
        }
      }
    }
    if (want == null && close < 3) {
      for (final (x, y, _) in e.gems) {
        final d = (x - p.x) * (x - p.x) + (y - p.y) * (y - p.y);
        if (d < best && d < 280 * 280) {
          best = d;
          want = (x, y);
        }
      }
    }
    if (want != null) {
      final wx = want.$1 - p.x, wy = want.$2 - p.y;
      final d = math.max(1.0, math.sqrt(wx * wx + wy * wy));
      gx += wx / d * (danger > 0.02 ? 0.6 : 1.2);
      gy += wy / d * (danger > 0.02 ? 0.6 : 1.2);
    }
    // Don't wander off: a lazy pull back to the middle, and the edges
    // of the map push (a player keeps room around).
    final hx = ax! - p.x, hy = ay! - p.y;
    final hd = math.sqrt(hx * hx + hy * hy);
    if (hd > 380) {
      gx += hx / hd * math.min(1.2, 0.5 + (hd - 380) / 400);
      gy += hy / hd * math.min(1.2, 0.5 + (hd - 380) / 400);
    }
    const edge = 560.0;
    final w = e.layout.width, h = e.layout.height;
    if (p.x < edge) gx += (edge - p.x) / edge * 1.6;
    if (p.x > w - edge) gx -= (p.x - (w - edge)) / edge * 1.6;
    if (p.y < edge) gy += (edge - p.y) / edge * 1.6;
    if (p.y > h - edge) gy -= (p.y - (h - edge)) / edge * 1.6;
    if (gx.abs() + gy.abs() < 0.05) {
      // Nothing around: stroll.
      final a = t * 0.4 * spin + id.hashCode;
      gx = math.cos(a);
      gy = math.sin(a);
    }
    // Eight directions, preferring the one held (no jitter), never into
    // a wall.
    final ga = math.atan2(gy, gx);
    var k = ((ga / (math.pi / 4)).round() % 8 + 8) % 8;
    final held = _dirs.indexWhere((d) => d.$1 == dx && d.$2 == dy);
    if (held >= 0) {
      final diff = ((k - held) % 8 + 8) % 8;
      if ((diff == 1 || diff == 7) && rng.nextDouble() < 0.5) k = held;
    }
    for (final off in const [0, 1, -1, 2, -2, 3, -3]) {
      final c = ((k + off * spin) % 8 + 8) % 8;
      final (cx, cy) = _dirs[c];
      if (!e.layout.blocked(p.x + cx * 34, p.y + cy * 34, 9) &&
          !e.layout.blocked(p.x + cx * 16, p.y + cy * 16, 9)) {
        k = c;
        break;
      }
    }
    final (kx, ky) = _dirs[k];
    dx = kx.abs() < 0.1 ? 0 : kx.sign;
    dy = ky.abs() < 0.1 ? 0 : ky.sign;
    // The mouse: toward the thickest part of the crowd, moved by hand.
    if (crowd > 0) {
      var cx = 0.0, cy = 0.0;
      for (final f in e.foes) {
        final fx = f.x - p.x, fy = f.y - p.y;
        if (fx * fx + fy * fy < 320 * 320) {
          cx += fx;
          cy += fy;
        }
      }
      final cd = math.sqrt(cx * cx + cy * cy);
      if (cd > 0) {
        aimX = aimX * 0.4 + cx / cd * 0.6;
        aimY = aimY * 0.4 + cy / cd * 0.6;
      }
    }
    return (dx, dy);
  }

  /// A card after a human pause: an upgrade of what it has first.
  int? choose(SHero p, double t) {
    if (p.pendingPicks <= 0 || p.offer.isEmpty) {
      pickAt = -1;
      return null;
    }
    if (pickAt < 0) pickAt = t + 0.9 + rng.nextDouble() * 0.9;
    if (t < pickAt) return null;
    pickAt = -1;
    var best = 0, score = -1.0;
    for (var i = 0; i < p.offer.length; i++) {
      final o = p.offer[i];
      var s = rng.nextDouble();
      if (o.startsWith('e:')) s += 5;
      if (o.startsWith('w:')) {
        final w = WeaponKind.byName(o.substring(2));
        s += (w != null && p.weapons.containsKey(w)) ? 3 : 2;
      }
      if (o.startsWith('p:')) s += 1.5;
      if (s > score) {
        score = s;
        best = i;
      }
    }
    return best;
  }

  /// The ability when it is crowded or hurting, a beat late.
  bool wantsActive(SHero p, SurvivorEngine e, double t) {
    if (p.activeCd > 0 || p.downed) return false;
    var close = 0;
    for (final f in e.foes) {
      if ((f.x - p.x).abs() < 140 && (f.y - p.y).abs() < 140) close++;
    }
    final want = close >= 14 || p.hp < p.maxHp * 0.35 ||
        e.foes.any((f) => f.def.boss &&
            (f.x - p.x).abs() < 200 && (f.y - p.y).abs() < 200);
    if (!want) {
      activeAt = -1;
      return false;
    }
    if (activeAt < 0) activeAt = t + 0.25 + rng.nextDouble() * 0.3;
    if (t < activeAt) return false;
    activeAt = -1;
    return true;
  }

  /// Trapper / Engineer: a click onto the crowd every so often.
  (double, double)? place(SHero p, SurvivorEngine e, double t) {
    if (p.charges <= 0 || t < placeAt) return null;
    placeAt = t + 0.6 + rng.nextDouble() * 0.8;
    SFoe? target;
    var best = 1e18;
    for (final f in e.foes) {
      final d = (f.x - p.x) * (f.x - p.x) + (f.y - p.y) * (f.y - p.y);
      if (d < best && d < 300 * 300 && d > 60 * 60) {
        best = d;
        target = f;
      }
    }
    if (target == null) return null;
    return (
      target.x - p.x + (rng.nextDouble() - 0.5) * 30,
      target.y - p.y + (rng.nextDouble() - 0.5) * 30
    );
  }
}

extension on HeroTrait {
  bool get usesMouse =>
      this == HeroTrait.volley ||
      this == HeroTrait.trapper ||
      this == HeroTrait.engineering;
}

class _Clip {
  const _Clip(this.name, this.map, this.heroes,
      {required this.from,
      this.seconds = 12,
      this.untilEnd = false,
      this.tier = 2,
      this.atPick = false,
      this.full = false});

  /// A maxed save (the last map and the win need it).
  final bool full;

  /// Starts two seconds before the first level-up after [from].
  final bool atPick;
  final int tier;
  final String name;
  final int map;
  final List<String> heroes;

  /// Run second where filming starts (played up to there off camera).
  final double from;
  final double seconds;
  int get seed => 7 + name.length;

  /// Films on to the end screen (victory), up to [seconds].
  final bool untilEnd;
}

const _clips = [
  _Clip('horda_guerrero', 0, ['guerrero'], from: 420),
  _Clip('coop4_bosque', 0, ['guerrero', 'maga', 'paladin', 'tirador'], from: 300),
  _Clip('nivel_maga', 1, ['maga'], from: 84, seconds: 9, tier: 0, atPick: true),
  _Clip('jefe_ruinas', 1, ['paladin', 'maga_elementalista', 'tirador_trampero'],
      from: 236, seconds: 14),
  _Clip('nigromante_horda', 3, ['maga_nigromante'], from: 240, seconds: 10, tier: 0),
  _Clip('elementalista_cavernas', 2, ['maga_elementalista', 'guerrero_berserker'],
      from: 330, seconds: 10),
  _Clip('trampero_minas', 3, ['tirador_trampero'], from: 200, seconds: 10),
  _Clip('cronomante_ecos', 2, ['maga_cronomante'], from: 200, seconds: 10, tier: 0),
  _Clip('jefe_final_abismo',
      4, ['guerrero', 'maga', 'paladin', 'tirador_francotirador'],
      from: 597, seconds: 15, tier: 0, full: true),
  _Clip('victoria', 0, ['paladin', 'maga_cronomante', 'guerrero', 'tirador'],
      from: 600, seconds: 45, untilEnd: true, tier: 0, full: true),
  // One hero each, its own rule at work (§ 13.33-13.34).
  _Clip('berserker_sangre', 1, ['guerrero_berserker'], from: 260, seconds: 10),
  _Clip('paladin_juramento', 0, ['paladin', 'maga', 'tirador'],
      from: 280, seconds: 10),
  _Clip('tirador_punteria', 1, ['tirador'], from: 230, seconds: 10, tier: 1),
  _Clip('ingeniera_torretas', 2, ['tirador_francotirador'],
      from: 260, seconds: 10),
];

const _names = ['Karmona', 'Lune', 'Bram', 'Tiko'];

/// A seasoned save: every hero, the Altar full and each tree bought.
SurvivorSave _veteran({bool full = false}) {
  final s = SurvivorSave(
      essence: 1 << 40,
      heroes: {for (final h in SurvivorCatalog.heroes) h.id},
      mastery: {
        for (final h in SurvivorCatalog.heroes)
          h.id: SurvivorCatalog.masteryTotal(SurvivorCatalog.maxMastery)
      });
  // A good player, not a maxed one: the hordes still press.
  for (final p in MetaPerk.values) {
    s.perks[p.name] = full ? p.maxLevel : (p.maxLevel * 0.5).ceil();
  }
  for (final h in SurvivorCatalog.heroes) {
    for (var pass = 0; pass < (full ? 6 : 2); pass++) {
      for (final n in TreeNode.values) {
        s.buyNode(h.id, n);
      }
    }
  }
  return s;
}

Map<String, int> _metaFor(SurvivorSave s, String hero) {
  s.heroId = hero;
  return s.runMeta();
}

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(rootBundle.load(f));
  }
  await l.load();
}

/// Language of the HUD: `CLIP_LANG=en` for the English posts.
final _lang = LocaleId.values.firstWhere(
    (l) => l.tag == (Platform.environment['CLIP_LANG'] ?? 'es-AR'),
    orElse: () => LocaleId.source);

final _zoom = int.parse(Platform.environment['CLIP_ZOOM'] ?? '1');

void main() {
  testWidgets('vigil clips', (tester) async {
    late SurvivorDeps base;
    late StringTables tables;
    late SurvivorSprites sprites;
    await tester.runAsync(() async {
      await _font('PressStart2P', ['assets/fonts/PressStart2P-Regular.ttf']);
      await _font('VT323', ['assets/fonts/VT323-Regular.ttf']);
      await _font('AtkinsonHyperlegible',
          ['assets/fonts/AtkinsonHyperlegible-Regular.ttf']);
      tables = await StringTables.load(rootBundle.loadString);
      final catalog = await SpriteCatalog.load();
      sprites = await SurvivorSprites.load(catalog);
    });
    final key = GlobalKey();
    Directory(_out).createSync(recursive: true);

    for (final clip in _clips) {
      if (_only.isNotEmpty && !_only.contains(clip.name)) continue;
      final dir = Directory('$_out/${clip.name}')..createSync(recursive: true);
      final save = _veteran(full: clip.full);
      // The victory clip keeps the trophies to win (the end screen shows
      // them); the rest have them all, so every weapon is in.
      if (clip.name != 'victoria') {
        save.done.addAll([for (final a in Achievements.all) a.id]);
      }
      save.heroId = clip.heroes.first;
      final saveDir = Directory('${dir.path}/save')..createSync(recursive: true);
      File('${saveDir.path}/vigil_save.json')
          .writeAsStringSync(jsonEncode(save.toJson()));
      final sfx = _RecSfx();
      final music = _RecMusic();
      base = SurvivorDeps(
          strings: CatalogStrings(tables, _lang),
          sprites: sprites,
          store: SurvivorSaveStore(saveDir),
          transport: null,
          audio: SurvivorAudio(
              music: MusicService(player: music, autoTick: false),
              sfx: SfxService(player: sfx)));
      final host = SurvivorHost(
          LocalPlayer(
              name: _names[0],
              heroId: clip.heroes.first,
              meta: _metaFor(save, clip.heroes.first)),
          seed: clip.seed)
        ..mapIndex = clip.map
        ..tier = clip.tier;
      for (var i = 1; i < clip.heroes.length; i++) {
        host.seats.add(LobbySeat('p$i', _names[i], clip.heroes[i],
            _metaFor(save, clip.heroes[i])));
      }
      host.start();
      final eng = host.engine!;
      final pilots = {
        for (final (i, id) in eng.players.keys.indexed) id: _Pilot(id, clip.seed * 31 + i),
      };

      // While filming, the local hero aims and places with a real mouse
      // (its cursor shows on screen, § 13.36): the click goes through
      // the game screen, not straight to the engine.
      var filming = false;
      (double, double)? pending;

      void drive(String id, double t, {required bool local}) {
        final pilot = pilots[id]!;
        final p = eng.players[id]!;
        final (x, y) = pilot.steer(eng, t);
        if (!local) eng.setInput(id, x, y);
        final c = pilot.choose(p, t);
        if (c != null) eng.pick(id, c);
        if (pilot.wantsActive(p, eng, t)) eng.useActive(id);
        if (p.placesBy(WeaponKind.mine) || p.placesBy(WeaponKind.turret)) {
          if (local && filming) {
            if (pending == null) {
              final at = pilot.place(p, eng, t);
              if (at != null) pending = (p.x + at.$1, p.y + at.$2);
            }
          } else {
            final at = pilot.place(p, eng, t);
            if (at != null) eng.place(id, at.$1, at.$2);
          }
        }
        if (p.trait == HeroTrait.volley && !(local && filming)) {
          eng.setAim(id, pilot.aimX, pilot.aimY);
        }
      }

      // Off camera, played by the same pilots up to the clip.
      var t = 0.0;
      bool lastBossUp() {
        final fb = eng.mapDef.finalBoss;
        return eng.foes.any((f) => f.def.id == fb && f.hp > f.maxHp * 0.35);
      }

      bool farFromPick() =>
          clip.atPick && eng.xp < eng.xpToNext * 0.82;

      while ((eng.time < clip.from ||
              (clip.untilEnd && lastBossUp()) ||
              farFromPick()) &&
          eng.status == RunStatus.running) {
        t += 1 / 60;
        for (final id in eng.players.keys) {
          drive(id, t, local: false);
          final p = eng.players[id]!;
          // The local hero still steers by "keys" here.
          if (id == SurvivorHost.hostId) eng.setInput(id, pilots[id]!.dx, pilots[id]!.dy);
          if (p.downed && p.revives > 0) eng.useActive(id);
        }
        eng.step(1 / 60);
        if (t > 3000) break;
      }
      // ignore: avoid_print
      print('${clip.name}: off camera to ${eng.time.toStringAsFixed(1)} s, '
          'status ${eng.status.name}, foes ${eng.foes.length}');

      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              builder: (c, child) {
                final sz = MediaQuery.sizeOf(c);
                final k = survivorUiScale(sz);
                return FittedBox(
                    fit: BoxFit.fill,
                    child: SizedBox(
                        width: sz.width / k, height: sz.height / k, child: child));
              },
              home: SurvivorGameScreen(deps: base, session: host))));

      final ff = await tester.runAsync(() => Process.start(_ffmpeg, [
            '-y', '-loglevel', 'error',
            '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '1920x1080', '-r', '60',
            '-i', '-',
            // CLIP_ZOOM=2: the middle of the frame, twice as big, pixel-crisp
            // (the hero large for vertical cuts). The game has no camera zoom.
            if (_zoom > 1) ...[
              '-vf',
              'crop=iw/$_zoom:ih/$_zoom,scale=1920:1080:flags=neighbor',
            ],
            '-c:v', 'libx264', '-preset', 'medium', '-crf', '16',
            '-pix_fmt', 'yuv420p', '${dir.path}/video.mp4',
          ]));
      final held = <LogicalKeyboardKey>{};
      // World px -> screen px: the game's zoom times the window scale.
      const screen = Size(1920, 1080);
      final k = survivorUiScale(screen);
      final w2s = SurvivorPainter.baseZoom /
          survivorUiScale(Size(screen.width / k, screen.height / k)) *
          k;
      final dbgm = int.parse(Platform.environment['DBGM'] ?? '2');
      final mouseOn = dbgm > 0 && eng.players[SurvivorHost.hostId]!.trait.usesMouse;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      var mx = 1240.0, my = 420.0;
      if (mouseOn) await mouse.addPointer(location: Offset(mx, my));
      final idle = math.Random(clip.seed);
      var drift = (0.0, 0.0);
      Future<void> hand() async {
        final me = eng.players[SurvivorHost.hostId]!;
        double tx, ty;
        final at = pending;
        if (at != null) {
          tx = 960 + (at.$1 - me.x) * w2s;
          ty = 540 + (at.$2 - me.y) * w2s;
        } else if (me.trait == HeroTrait.volley) {
          final pilot = pilots[SurvivorHost.hostId]!;
          tx = 960 + pilot.aimX * 220;
          ty = 540 + pilot.aimY * 220;
        } else {
          if (idle.nextDouble() < 0.02) {
            drift = (idle.nextDouble() * 500 - 250, idle.nextDouble() * 300 - 150);
          }
          tx = 960 + drift.$1;
          ty = 540 + drift.$2;
        }
        // A hand eases toward the spot, never teleports.
        final dx = tx - mx, dy = ty - my;
        final d = math.sqrt(dx * dx + dy * dy);
        final step = math.min(d, math.max(6, d * 0.22));
        if (d > 0.01) {
          mx += dx / d * step;
          my += dy / d * step;
        }
        await mouse.moveTo(Offset(mx, my));
        if (at != null && d < 10) {
          await mouse.down(Offset(mx, my));
          await mouse.up();
          pending = null;
        }
      }

      Future<void> keys(double x, double y) async {
        final want = <LogicalKeyboardKey>{
          if (x > 0) LogicalKeyboardKey.keyD,
          if (x < 0) LogicalKeyboardKey.keyA,
          if (y > 0) LogicalKeyboardKey.keyS,
          if (y < 0) LogicalKeyboardKey.keyW,
        };
        for (final k in held.difference(want).toList()) {
          await tester.sendKeyUpEvent(k);
          held.remove(k);
        }
        for (final k in want.difference(held).toList()) {
          await tester.sendKeyDownEvent(k);
          held.add(k);
        }
      }

      // A short warm-up so the music is already playing.
      final frames = (clip.seconds * 60).round();
      const warm = 90;
      final musicSvc = base.audio!.music;
      var endFrames = -1;
      _clock = 0;
      var recStart = -1.0;
      final path = <List<double>>[];
      filming = true;
      for (var i = 0; i < warm + frames; i++) {
        t += 1 / 60;
        if (mouseOn && dbgm > 1) await hand();
        for (final id in eng.players.keys) {
          final local = id == SurvivorHost.hostId;
          drive(id, t, local: local);
          if (local) await keys(pilots[id]!.dx, pilots[id]!.dy);
          final p = eng.players[id]!;
          if (p.downed && p.revives > 0) eng.useActive(id);
        }
        musicSvc.tick(1 / 60);
        await tester.pump(const Duration(microseconds: 16667));
        _clock += 1 / 60;
        if (i < warm) continue;
        if (recStart < 0) recStart = _clock;
        final me = eng.players[SurvivorHost.hostId]!;
        path.add([me.x, me.y, pilots[SurvivorHost.hostId]!.dx, pilots[SurvivorHost.hostId]!.dy]);
        await tester.runAsync(() async {
          final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final img = await b.toImage(pixelRatio: 1);
          final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
          img.dispose();
          ff!.stdin.add(data!.buffer.asUint8List());
          if (i % 30 == 0) await ff.stdin.flush();
        });
        if (clip.untilEnd) {
          if (eng.status != RunStatus.running && endFrames < 0) endFrames = 0;
          if (endFrames >= 0 && ++endFrames > 8 * 60) break;
        }
      }
      await keys(0, 0);
      if (mouseOn) await mouse.removePointer();
      await tester.runAsync(() async {
        await ff!.stdin.close();
        await ff.exitCode;
      });

      // The sound log: sfx bytes by content, music events, the window.
      final wavs = <String, int>{};
      final sfxLog = <Map<String, Object>>[];
      for (final (at, wav, vol) in sfx.events) {
        final h = wavs.putIfAbsent(base64.encode(wav.sublist(0, math.min(64, wav.length))) + wav.length.toString(), () {
          final n = wavs.length;
          File('${dir.path}/sfx_$n.wav').writeAsBytesSync(wav);
          return n;
        });
        sfxLog.add({'t': at, 'f': 'sfx_$h.wav', 'v': vol});
      }
      File('${dir.path}/audio.json').writeAsStringSync(jsonEncode({
        'start': recStart,
        'end': _clock,
        'sfx': sfxLog,
        'music': music.events,
        'path': path,
      }));
      // ignore: avoid_print
      print('${clip.name}: filmed to ${eng.time.toStringAsFixed(1)} s, '
          'status ${eng.status.name}, ${sfx.events.length} sounds');
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 90)));
}
