import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart' hide Element;

import '../../../app/theme/proto_colors.dart';
import '../../../app/theme/retro_theme.dart';
import '../engine/survivor_catalog.dart';
import '../engine/survivor_engine.dart';
import '../engine/survivor_view.dart';
import '../../../features/world/presentation/map/tile_cache.dart';
import 'survivor_particles.dart';
import 'survivor_sprites.dart';

/// Element colours, shared by statuses, shots and combos (§ 10).
const kFire = Color(0xFFFF7B29);
const kFrost = Color(0xFF7FD4FF);
const kShock = Color(0xFFFFE45C);
const kEcho = Color(0xFF55EFC4);
const kWater = FxPalette.water;
const kPoison = FxPalette.poison;
const kHoly = FxPalette.holy;

Color elementColor(Element e) => switch (e) {
      Element.fire => kFire,
      Element.frost => kFrost,
      Element.shock => kShock,
      Element.echo => kEcho,
      Element.water => kWater,
      Element.poison => kPoison,
      Element.holy => kHoly,
      Element.none => Colors.white,
    };

/// Client-side juice (§ 10): every mark becomes a short effect. Lives only
/// on the screen, never on the wire.
class SurvivorFx {
  final _items = <_Fx>[];
  final _zaps = <int, List<Offset>>{};
  double shake = 0;

  /// Seconds before the screen may shake again: rare events only, never
  /// one shake after another (§ 13.27).
  double shakeRest = 0;
  void _shakeOnce(double amount) {
    if (shakeRest > 0) return;
    shake = math.max(shake, amount);
    shakeRest = 2;
  }

  /// Banners the HUD shows: mark kind → seconds left.
  final banners = <int, double>{};

  /// Last combo seen (for the HUD feed): combo index, seconds left.
  int lastCombo = -1;
  double comboShow = 0;

  /// The weapon that just evolved, for its banner (§ 13.27).
  int lastEvolved = -1;

  /// § 13.40: the base weapon of the last fusion.
  int lastFused = -1;

  /// Pings of the party: x, y, player slot, seconds left.
  final pings = <(double, double, int, double)>[];

  /// The last event that started / ended (RunEvent index, -1 none).
  int eventShown = -1;
  double eventBanner = 0;
  bool? eventResult;

  /// Fire, frost, sparks and smoke (survivor_particles.dart).
  final particles = SurvivorParticles();

  /// Afterimages of dashing heroes: heroId, x, y, flip, fire tint, life
  /// left (0..1).
  final ghosts = <(String, double, double, bool, bool, double)>[];
  final _lastGhost = <String, (double, double)>{};

  /// Last places of each flying shot, newest last (§ 13.37): a trail in
  /// its element's color, so two weapons never fly alike.
  final trails = <int, List<Offset>>{};

  static const _flying = {
    ShotKind.bolt, ShotKind.axe, ShotKind.spear, ShotKind.dagger,
    ShotKind.anchor, ShotKind.quarrel, ShotKind.shard, ShotKind.missile,
    ShotKind.wave, ShotKind.pendulum, ShotKind.bomb, ShotKind.lob,
  };

  void _trace(SurvivorView v) {
    final seen = <int>{};
    for (final s in v.shots) {
      if (s.id == 0 || !_flying.contains(s.kind)) continue;
      seen.add(s.id);
      final t = trails.putIfAbsent(s.id, () => []);
      final at = Offset(s.x, s.y);
      if (t.isNotEmpty && (t.last - at).distance < 5) continue;
      t.add(at);
      final keep = s.form == EvoForm.lance ? 10 : 6;
      if (t.length > keep) t.removeRange(0, t.length - keep);
    }
    trails.removeWhere((id, _) => !seen.contains(id));
  }

  /// Element particles for a mark (§ 10): every hit of an element looks
  /// like that element.
  void _particlesFor(int k, double x, double y, double val) {
    final pt = particles;
    switch (k) {
      case MarkKind.slash:
        for (var i = 0; i < 9; i++) {
          final a = val - 0.9 + i * 0.22;
          pt.flame(x + math.cos(a) * 52, y + math.sin(a) * 52);
        }
      case MarkKind.slam || MarkKind.nova || MarkKind.riposte:
        pt.iceBurst(x, y, val);
      case MarkKind.horde:
        pt.element(Element.echo, x, y, n: 18);
      case MarkKind.overclock:
        pt.shockBurst(x, y, 8);
      case MarkKind.potion:
        pt.element(Element.frost, x, y, n: 12);
      case MarkKind.evolve:
        // Evolution (§ 13.27): a golden burst and the new element.
        final w = WeaponKind.values[val.round().clamp(0, WeaponKind.values.length - 1)];
        pt.explosion(x, y, 70);
        pt.element(w.evoElement, x, y, n: 24);
        for (var i = 0; i < 18; i++) {
          pt.spark(x, y, speed: 220);
        }
      case MarkKind.mineBlast:
        pt.explosion(x, y, val);
      case MarkKind.riftBlast:
        pt.explosion(x, y, val * 0.8);
      case MarkKind.zap:
        pt.shockBurst(x, y, 4);
      case MarkKind.spin:
        final e = Element.values[(val ~/ 1000).clamp(0, Element.values.length - 1)];
        final r = val % 1000;
        for (var i = 0; i < 16; i++) {
          final a = i * math.pi / 8;
          pt.element(e, x + math.cos(a) * r * 0.8, y + math.sin(a) * r * 0.8, n: 1);
        }
      case MarkKind.bigCut:
        final e = Element.values[(val ~/ 1000).clamp(0, Element.values.length - 1)];
        pt.element(e, x, y, n: 26);
        for (var i = 0; i < 14; i++) {
          pt.spark(x, y, speed: 260);
        }
      case MarkKind.hop:
        pt.element(Element.values[val.round().clamp(0, Element.values.length - 1)],
            x, y, n: 6);
      case MarkKind.implode:
        pt.element(Element.echo, x, y, n: 14);
      case MarkKind.rail:
        for (var i = 0; i < 16; i++) {
          final d = i * 32.0;
          pt.spark(x + math.cos(val) * d, y + math.sin(val) * d, speed: 70);
        }
      case MarkKind.beamFire || MarkKind.beamFrost || MarkKind.beamShock:
        final e = [Element.fire, Element.frost, Element.shock][k - MarkKind.beamFire];
        for (var i = 1; i < 9; i++) {
          final d = i * 30.0;
          pt.element(e, x + math.cos(val) * d, y + math.sin(val) * d, n: 1);
        }
      case MarkKind.shardPop:
        pt.element(Element.echo, x, y, n: 8);
      case MarkKind.dash:
        for (var i = 0; i < 12; i++) {
          pt.flame(x + math.cos(val) * i * 11, y + math.sin(val) * i * 11,
              power: 1.3);
        }
      case MarkKind.storm:
        pt.explosion(x, y, 50);
        pt.iceBurst(x, y, 60);
        pt.shockBurst(x, y, 16);
      case MarkKind.combo:
        switch (Combo.values[val.round().clamp(0, Combo.values.length - 1)]) {
          case Combo.steam:
            pt.steam(x, y);
          case Combo.overload:
            pt.explosion(x, y, 60);
            pt.shockBurst(x, y, 14);
          case Combo.shatter:
            pt.iceBurst(x, y, 36);
            pt.shockBurst(x, y, 6);
          case Combo.resonance:
            pt.element(Element.echo, x, y, n: 10);
          case Combo.electrocute:
            pt.element(Element.water, x, y, n: 8);
            pt.shockBurst(x, y, 16);
          case Combo.flashFreeze:
            pt.element(Element.water, x, y, n: 6);
            pt.iceBurst(x, y, 44);
          case Combo.toxic:
            pt.element(Element.poison, x, y, n: 14);
            pt.explosion(x, y, 50);
        }
      case MarkKind.death:
        if (val >= 1) pt.explosion(x, y, 70);
    }
  }

  void absorb(SurvivorView v, String localId) {
    _trace(v);
    for (final m in v.marks) {
      final (k, x, y, val) = m;
      _particlesFor(k, x, y, val);
      if (k == MarkKind.ping) {
        pings.removeWhere((p) => p.$3 == val.round());
        pings.add((x, y, val.round(), 5));
      } else if (k == MarkKind.event) {
        eventShown = val.round();
        eventResult = null;
        eventBanner = 4;
      } else if (k == MarkKind.eventWon || k == MarkKind.eventLost) {
        eventShown = val.round();
        eventResult = k == MarkKind.eventWon;
        eventBanner = 3;
      }
      switch (k) {
        case MarkKind.damage:
          if (_items.where((f) => f.kind == k).length < 80) {
            _items.add(_Fx(k, x + (val % 7) - 3, y, val, 0.6));
          }
        case MarkKind.zap:
          final id = val.round();
          final pts = _zaps.putIfAbsent(id, () => []);
          pts.add(Offset(x, y));
          if (pts.length == 1) _items.add(_Fx(k, x, y, val, 0.25));
        case MarkKind.bigCut:
          _items.add(_Fx(k, x, y, val, 0.5));
          _shakeOnce(5);
        case MarkKind.evolve:
          _items.add(_Fx(k, x, y, val, 1.2));
          banners[k] = 3;
          lastEvolved = val.round();
        case MarkKind.fusion:
          // The same burst of light as an evolution, its own banner.
          _items.add(_Fx(MarkKind.evolve, x, y, val, 1.2));
          banners[k] = 3;
          lastFused = val.round();
        case MarkKind.death:
          _items.add(_Fx(k, x, y, val, val >= 1 ? 0.9 : 0.35));
          if (val >= 1) _shakeOnce(7);
        case MarkKind.bossChest || MarkKind.chestOpen:
          _items.add(_Fx(MarkKind.chestOpen, x, y,
              k == MarkKind.bossChest ? 1 : 0, 0.8));
          banners[k] = 2.5;
          if (k == MarkKind.bossChest) _shakeOnce(3);
        case MarkKind.siege || MarkKind.finalBoss || MarkKind.bossSpawn:
          banners[k] = 3;
          if (k == MarkKind.siege) _items.add(_Fx(k, x, y, val, 1.2));
          _shakeOnce(4);
        case MarkKind.combo:
          _items.add(_Fx(k, x, y, val, 0.5));
          lastCombo = val.round().clamp(0, Combo.values.length - 1);
          comboShow = 1.2;
        case MarkKind.riftBlast || MarkKind.mineBlast || MarkKind.slam:
          _items.add(_Fx(k, x, y, val, 0.35));
        default:
          _items.add(_Fx(k, x, y, val, switch (k) {
            MarkKind.slash => 0.18,
            MarkKind.beamFire || MarkKind.beamFrost || MarkKind.beamShock => 0.2,
            MarkKind.aegis => 0.8,
            MarkKind.rewind => 0.6,
            MarkKind.rail => 0.25,
            MarkKind.riposte => 0.35,
            MarkKind.hop => 0.25,
            MarkKind.implode => 0.4,
            MarkKind.spin => 0.3,
            MarkKind.bigCut => 0.5,
            _ => 0.5,
          }));
      }
    }
    for (final h in v.heroes) {
      if (!h.dashing) {
        _lastGhost.remove(h.id);
        continue;
      }
      final last = _lastGhost[h.id];
      if (last != null &&
          (h.x - last.$1).abs() + (h.y - last.$2).abs() < 14) {
        continue;
      }
      _lastGhost[h.id] = (h.x, h.y);
      ghosts.add((h.heroId, h.x, h.y, h.flip,
          h.active == ActiveKind.dash, 1));
    }
  }

  void tick(double dt) {
    particles.tick(dt);
    for (var i = ghosts.length - 1; i >= 0; i--) {
      final g = ghosts[i];
      final life = g.$6 - dt * 3.5;
      if (life <= 0) {
        ghosts.removeAt(i);
      } else {
        ghosts[i] = (g.$1, g.$2, g.$3, g.$4, g.$5, life);
      }
    }
    eventBanner = math.max(0, eventBanner - dt);
    for (var i = pings.length - 1; i >= 0; i--) {
      final p = pings[i];
      if (p.$4 - dt <= 0) {
        pings.removeAt(i);
      } else {
        pings[i] = (p.$1, p.$2, p.$3, p.$4 - dt);
      }
    }
    for (final f in _items) {
      f.t += dt;
    }
    for (final g in _items.where((f) => f.t >= f.life)) {
      if (g.kind == MarkKind.zap) _zaps.remove(g.v.round());
    }
    _items.removeWhere((f) => f.t >= f.life);
    // Calm screen (§ 13.27): only big moments shake, and briefly.
    shake = math.max(0, shake - dt * 40);
    shakeRest = math.max(0, shakeRest - dt);
    comboShow = math.max(0, comboShow - dt);
    banners.updateAll((_, s) => s - dt);
    banners.removeWhere((_, s) => s <= 0);
  }
}

class _Fx {
  _Fx(this.kind, this.x, this.y, this.v, this.life);
  final int kind;
  final double x, y, v, life;
  double t = 0;
}

/// Draws the world of a [SurvivorView] around the local hero.
class SurvivorPainter extends CustomPainter {
  SurvivorPainter(
      {required this.view,
      required this.sprites,
      required this.fx,
      required this.localId,
      required this.clock,
      required this.names,
      required this.tiles,
      this.zoom = baseZoom});

  final SurvivorView view;
  final SurvivorSprites sprites;
  final SurvivorFx fx;
  final String localId;
  final double clock;
  final Map<String, String> names;

  /// The world's tile layer (cached chunks), drawing the run's biome.
  final TileLayerCache tiles;

  /// World pixels per screen pixel, before the UI scale (§ 13.17).
  static const baseZoom = 2.0;

  /// Zoom on the (UI-scaled) canvas: [baseZoom] / UI scale, so the world
  /// looks the same while panels and text grow.
  final double zoom;
  static final _pixel = Paint()..filterQuality = FilterQuality.none;

  @override
  void paint(Canvas canvas, Size size) {
    final me = view.hero(localId) ??
        (view.heroes.isEmpty ? null : view.heroes.first);
    final cx = me?.x ?? 0, cy = me?.y ?? 0;
    final rnd = math.Random((clock * 60).floor());
    final sx = (rnd.nextDouble() - 0.5) * fx.shake;
    final sy = (rnd.nextDouble() - 0.5) * fx.shake;
    canvas.save();
    canvas.translate(size.width / 2 + sx, size.height / 2 + sy);
    canvas.scale(zoom);
    canvas.translate(-cx, -cy);
    final halfW = size.width / 2 / zoom, halfH = size.height / 2 / zoom;
    final viewRect = Rect.fromLTRB(
        cx - halfW - 60, cy - halfH - 60, cx + halfW + 60, cy + halfH + 60);

    canvas.drawRect(viewRect, Paint()..color = const Color(0xFF0B0A14));
    final map = view.layout.map;
    tiles.draw(canvas, map, viewRect,
        theme: map.theme,
        backdrop: false,
        t: clock * 1000,
        gateOpen: false,
        density: 1,
        pulse: 0);
    for (final r in view.rifts) {
      _rift(canvas, r);
    }
    _hazards(canvas);
    for (final g in view.gems) {
      if (!viewRect.contains(Offset(g.$1, g.$2))) continue;
      _icon(canvas, sprites.misc['icon_diamond'], g.$1, g.$2, g.$3 ? 12 : 8,
          tint: g.$3 ? ProtoColors.gold : ProtoColors.mint);
    }
    for (final c in view.chests) {
      _chest(canvas, c.$1, c.$2);
    }
    // Life potions (§ 13.31): a soft red glow so they read from afar.
    for (final (x, y) in view.potions) {
      if (!viewRect.contains(Offset(x, y))) continue;
      final bob = math.sin(clock * 4 + x) * 2;
      canvas.drawCircle(Offset(x, y), 11 + math.sin(clock * 5) * 1.5,
          Paint()..color = ProtoColors.red.withValues(alpha: 0.2));
      _icon(canvas, sprites.misc['pocion'], x, y - 3 + bob, 16);
    }
    _eventObjects(canvas);
    for (final s in view.shots.where((s) =>
        s.kind == ShotKind.mine ||
        s.kind == ShotKind.zone ||
        s.kind == ShotKind.vortex ||
        s.kind == ShotKind.rod ||
        s.kind == ShotKind.turret ||
        s.kind == ShotKind.minion)) {
      _shot(canvas, s);
    }
    for (final e in view.echoes) {
      _hero(canvas, e.$1, e.$2, e.$3, e.$4, opacity: 0.45, echo: true);
    }
    for (final h in view.heroes) {
      _auras(canvas, h);
      _shields(canvas, h);
    }
    for (final g in fx.ghosts) {
      _hero(canvas, g.$1, g.$2, g.$3, g.$4,
          opacity: 0.55 * g.$6, ghost: g.$5 ? kFire : ProtoColors.cream);
    }
    // Foes and heroes drawn back to front.
    final drawables = <(double, void Function())>[
      for (final f in view.foes)
        if (viewRect.contains(Offset(f.x, f.y))) (f.y, () => _foe(canvas, f)),
      for (final h in view.heroes) (h.y, () => _heroState(canvas, h)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final d in drawables) {
      d.$2();
    }
    for (final s in view.shots.where((s) =>
        s.kind != ShotKind.mine &&
        s.kind != ShotKind.zone &&
        s.kind != ShotKind.vortex &&
        s.kind != ShotKind.rod &&
        s.kind != ShotKind.turret &&
        s.kind != ShotKind.minion)) {
      _shot(canvas, s);
    }
    _altarBeam(canvas);
    fx.particles.draw(canvas);
    _effects(canvas);
    _zoneShade(canvas, viewRect);
    _pings(canvas);
    canvas.restore();
    _offscreenArrows(canvas, size, cx, cy, halfW, halfH);
  }

  /// Puddles, ram lanes and boss altars (§ 13.21): everything that hurts
  /// is red or burning, and is shown before it lands.
  void _hazards(Canvas canvas) {
    for (final (x, y, r, life) in view.pools) {
      final c = Offset(x, y);
      final wob = 1 + 0.05 * math.sin(clock * 5 + x);
      canvas.drawOval(Rect.fromCenter(center: c, width: r * 2 * wob, height: r * 1.5),
          Paint()..color = FxPalette.fire.withValues(alpha: 0.18 + 0.22 * life));
      canvas.drawOval(Rect.fromCenter(center: c, width: r * 2 * wob, height: r * 1.5),
          _ring(FxPalette.fireHot, 0.6 * life + 0.2, 1.5));
      if ((clock * 10 + x).floor() % 4 == 0) fx.particles.flame(x, y);
    }
    for (final (x1, y1, x2, y2, w, k) in view.lanes) {
      final a = math.atan2(y2 - y1, x2 - x1);
      final len = math.sqrt((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1));
      canvas.save();
      canvas.translate(x1, y1);
      canvas.rotate(a);
      final rect = Rect.fromLTWH(0, -w / 2, len, w);
      canvas.drawRect(rect, Paint()..color = ProtoColors.red.withValues(alpha: 0.12));
      canvas.drawRect(Rect.fromLTWH(0, -w / 2, len * k, w),
          Paint()..color = ProtoColors.red.withValues(alpha: 0.28));
      canvas.drawRect(rect, _ring(ProtoColors.red, 0.5 + 0.5 * math.sin(clock * 20).abs(), 1.5));
      // Chevrons point where it will go.
      for (var d = 20.0; d < len; d += 40) {
        final path = Path()
          ..moveTo(d - 6, -8)
          ..lineTo(d + 4, 0)
          ..lineTo(d - 6, 8);
        canvas.drawPath(path, _ring(ProtoColors.red, 0.7, 2));
      }
      canvas.restore();
    }
    for (final (x, y, k) in view.bossAltars) {
      final c = Offset(x, y);
      canvas.drawCircle(c, 34, Paint()..color = ProtoColors.purple.withValues(alpha: 0.18));
      canvas.drawCircle(c, 34, _ring(ProtoColors.purple, 0.8, 1.5));
      // Standing on it fills the ring.
      canvas.drawArc(Rect.fromCircle(center: c, radius: 38), -math.pi / 2,
          math.pi * 2 * k, false, _ring(ProtoColors.gold, 1, 3));
      _icon(canvas, sprites.misc['cristal'], x, y - 6 + math.sin(clock * 4 + x) * 2, 22,
          tint: ProtoColors.purple);
    }
  }

  void _rift(Canvas canvas, (double, double, double, double) r) {
    final (x, y, rad, k) = r;
    final c = Offset(x, y);
    canvas.drawCircle(c, rad,
        Paint()..color = ProtoColors.red.withValues(alpha: 0.10 + 0.15 * k));
    canvas.drawCircle(
        c,
        rad,
        _ring(ProtoColors.red, 0.5 + 0.5 * math.sin(clock * 20).abs(), 1.5));
    canvas.drawCircle(
        c, rad * k, Paint()..color = ProtoColors.red.withValues(alpha: 0.35));
  }

  /// Player colours for pings and arrows.
  static const pingColors = [
    Color(0xFF55EFC4), Color(0xFFFFD166), Color(0xFFFF7EB6), Color(0xFF7FD4FF),
    Color(0xFFB388FF), Color(0xFFFF9F43), Color(0xFFA3E635), Color(0xFFFFFFFF),
  ];

  void _eventObjects(Canvas canvas) {
    if (view.cursed case final c?) {
      final k = (clock * 1.2) % 1;
      canvas.drawCircle(Offset(c.$1, c.$2), 14 + k * 26,
          _ring(ProtoColors.purple, 0.8 * (1 - k), 2));
      canvas.drawCircle(Offset(c.$1, c.$2), 18,
          Paint()..color = ProtoColors.purple.withValues(alpha: 0.35));
      _icon(canvas, sprites.misc['chest_gold'] ?? sprites.misc['cofre'], c.$1,
          c.$2 - 4 + math.sin(clock * 5) * 2, 24);
      if ((clock * 8).floor() % 3 == 0) fx.particles.element(Element.echo, c.$1, c.$2, n: 1);
    }
    if (view.altar case final a?) {
      final (x, y, prog) = a;
      final c = Offset(x, y);
      final pulse = 0.5 + 0.5 * math.sin(clock * 4);
      // The area to stand in: a lit floor with a clear edge.
      canvas.drawCircle(c, 80,
          Paint()..color = ProtoColors.holy.withValues(alpha: 0.14 + 0.08 * pulse));
      final k = (clock * 0.8) % 1;
      canvas.drawCircle(c, 80 * k, _ring(ProtoColors.holy, 0.5 * (1 - k), 2));
      canvas.drawCircle(c, 80, _ring(ProtoColors.holy, 0.85, 2));
      canvas.drawArc(Rect.fromCircle(center: c, radius: 80), -math.pi / 2,
          math.pi * 2 * prog, false, _ring(ProtoColors.gold, 1, 5));
      // Stone pedestal.
      canvas.drawRect(Rect.fromCenter(center: Offset(x, y + 6), width: 26, height: 12),
          Paint()..color = const Color(0xFF3A3550));
      canvas.drawRect(Rect.fromCenter(center: Offset(x, y + 1), width: 30, height: 4),
          Paint()..color = const Color(0xFF8C86A8));
      canvas.drawRect(Rect.fromCenter(center: Offset(x, y + 6), width: 26, height: 12),
          _ring(const Color(0xFF1A1420), 1, 1.5));
      // Floating crystal, filled and lit.
      final cy = y - 14 + math.sin(clock * 3) * 2;
      final gem = Path()
        ..moveTo(x, cy - 11)
        ..lineTo(x + 7, cy)
        ..lineTo(x, cy + 11)
        ..lineTo(x - 7, cy)
        ..close();
      canvas.drawCircle(Offset(x, cy), 16,
          Paint()
            ..color = ProtoColors.holy.withValues(alpha: 0.35 + 0.25 * pulse)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawPath(gem, Paint()..color = ProtoColors.holy);
      canvas.drawPath(
          Path()
            ..moveTo(x, cy - 11)
            ..lineTo(x + 7, cy)
            ..lineTo(x, cy)
            ..close(),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.7));
      canvas.drawPath(gem, _ring(const Color(0xFF1A1420), 1, 1.5));
      _text(canvas, '${(prog * 100).round()}%', x, y + 24, 8, ProtoColors.gold);
    }
  }

  /// A column of light over the altar, drawn above the crowd so it's never
  /// lost among foes.
  void _altarBeam(Canvas canvas) {
    final a = view.altar;
    if (a == null) return;
    final (x, y, _) = a;
    final pulse = 0.5 + 0.5 * math.sin(clock * 4);
    final beam = Rect.fromLTWH(x - 9, y - 150, 18, 136);
    canvas.drawRect(
        beam,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              ProtoColors.holy.withValues(alpha: 0.45 + 0.2 * pulse),
              ProtoColors.holy.withValues(alpha: 0),
            ],
          ).createShader(beam));
  }

  /// The closing zone: dark outside, a burning edge.
  void _zoneShade(Canvas canvas, Rect viewRect) {
    final z = view.zone;
    if (z == null) return;
    final c = Offset(z.$1, z.$2);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(viewRect.inflate(200))
      ..addOval(Rect.fromCircle(center: c, radius: z.$3));
    canvas.drawPath(path, Paint()..color = const Color(0x66400018));
    canvas.drawCircle(c, z.$3, _ring(FxPalette.fire, 0.9, 3));
    canvas.drawCircle(c, z.$3 + 4, _ring(FxPalette.fireDeep, 0.5, 6));
  }

  void _pings(Canvas canvas) {
    for (final (x, y, slot, left) in fx.pings) {
      final col = pingColors[slot % pingColors.length];
      final k = (clock * 1.5) % 1;
      canvas.drawCircle(Offset(x, y), 8 + k * 30, _ring(col, 1 - k, 2));
      final bob = math.sin(clock * 6) * 3;
      canvas.drawPath(
          Path()
            ..moveTo(x, y - 6 + bob)
            ..lineTo(x - 7, y - 20 + bob)
            ..lineTo(x + 7, y - 20 + bob)
            ..close(),
          Paint()..color = col.withValues(alpha: math.min(1, left)));
    }
  }

  void _chest(Canvas canvas, double x, double y) {
    final bob = math.sin(clock * 4) * 2;
    canvas.drawCircle(Offset(x, y), 16 + math.sin(clock * 6) * 2,
        Paint()..color = ProtoColors.gold.withValues(alpha: 0.18));
    _icon(canvas, sprites.misc['chest_wood'] ?? sprites.misc['cofre'], x,
        y - 4 + bob, 22);
  }

  // -------------------------------------------------------------- sprites

  void _icon(Canvas canvas, ui.Image? img, double x, double y, double size,
      {Color? tint, double angle = 0, double opacity = 1}) {
    if (img == null) {
      canvas.drawCircle(Offset(x, y), size / 3,
          Paint()..color = (tint ?? Colors.white).withValues(alpha: opacity));
      return;
    }
    canvas.save();
    canvas.translate(x, y);
    if (angle != 0) canvas.rotate(angle);
    final p = Paint()..filterQuality = FilterQuality.none;
    if (opacity < 1) p.color = Color.fromRGBO(255, 255, 255, opacity);
    // Fit inside a [size] square, keeping the drawing's shape.
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final f = size / math.max(iw, ih);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih),
        Rect.fromCenter(center: Offset.zero, width: iw * f, height: ih * f), p);
    canvas.restore();
  }

  /// Draws [img] with its feet at (x, y).
  void _sprite(Canvas canvas, ui.Image img, double x, double y, double scale,
      {bool flip = false, Paint? paint, double bob = 0}) {
    final w = img.width * scale, h = img.height * scale;
    canvas.save();
    canvas.translate(x, y + bob);
    if (flip) canvas.scale(-1, 1);
    canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(-w / 2, -h, w, h),
        paint ?? _pixel);
    canvas.restore();
  }

  void _foe(Canvas canvas, ViewFoe f0) {
    final boss = view.bosses[f0.uid];
    final lift = boss?.height ?? 0;
    final img = sprites.foes[f0.def.id];
    final scale = (sprites.foeScale[f0.def.id] ?? 1) * (f0.elite ? 1.45 : 1);
    final r = f0.radius;
    // The shadow stays on the ground while a boss leaps (§ 13.21).
    final shadowK = 1 - (lift / 120).clamp(0.0, 0.5);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(f0.x, f0.y + r * 0.5),
            width: r * 2 * shadowK,
            height: r * 0.8 * shadowK),
        Paint()..color = const Color(0x55000000));
    final f = lift > 0
        ? ViewFoe(f0.uid, f0.def, f0.x, f0.y - lift, f0.hp, f0.flash, f0.elite, f0.status)
        : f0;
    if (f.elite) {
      // Each trait has its own aura colour (§ 13.21).
      final c = f.hasTrait(EliteTrait.swift)
          ? FxPalette.shock
          : f.hasTrait(EliteTrait.vampire)
              ? ProtoColors.red
              : f.hasTrait(EliteTrait.splitter)
                  ? ProtoColors.mint
                  : ProtoColors.purple;
      canvas.drawCircle(Offset(f.x, f.y), r + 4 + math.sin(clock * 6) * 1.5,
          Paint()..color = c.withValues(alpha: 0.3));
    }
    if (f.shielded) {
      canvas.drawCircle(Offset(f.x, f.y - r * 0.4), r + 7,
          _ring(ProtoColors.holy, 0.7 + 0.3 * math.sin(clock * 8), 2));
    }
    if (boss != null && boss.immune) {
      canvas.drawCircle(Offset(f.x, f.y - r * 0.4), r + 14,
          Paint()..color = ProtoColors.purple.withValues(alpha: 0.18));
      canvas.drawCircle(Offset(f.x, f.y - r * 0.4), r + 14,
          _ring(ProtoColors.purple, 0.9, 2));
    }
    if (boss != null && boss.ward != Element.none) {
      _glow(canvas, f.x, f.y - r * 0.4, boss.ward, r + 18, 0.5);
    }
    if (f.aiming) {
      // A shooter about to spit: a red "!" over its head.
      final y = f.y - r * 2.6 - 6;
      canvas.drawRect(Rect.fromCenter(center: Offset(f.x, y), width: 3, height: 8),
          Paint()..color = ProtoColors.red);
      canvas.drawRect(Rect.fromCenter(center: Offset(f.x, y + 7), width: 3, height: 3),
          Paint()..color = ProtoColors.red);
    }
    final frozen = f.status & 16 != 0;
    final top = f.y + r * 0.6 - (img?.height ?? 16) * scale;
    if (img == null) {
      canvas.drawCircle(Offset(f.x, f.y), r, Paint()..color = ProtoColors.red);
    } else {
      final bob =
          frozen ? 0.0 : math.sin(clock * 8 + f.uid) * (f.def.boss ? 1.5 : 1);
      final paint = Paint()..filterQuality = FilterQuality.none;
      if (f.flash) {
        paint.colorFilter =
            const ColorFilter.mode(Colors.white, BlendMode.srcATop);
      } else if (frozen) {
        paint.colorFilter =
            ColorFilter.mode(kFrost.withValues(alpha: 0.65), BlendMode.srcATop);
      } else if (f.status & 1 != 0) {
        paint.colorFilter = ColorFilter.mode(
            kFire.withValues(alpha: 0.25 + 0.15 * math.sin(clock * 14 + f.uid)),
            BlendMode.srcATop);
      } else if (f.status & 2 != 0) {
        paint.colorFilter =
            ColorFilter.mode(kFrost.withValues(alpha: 0.35), BlendMode.srcATop);
      } else if (f.status & (1 << 14) != 0) {
        // § 13.39: poisoned foes go sickly green, throbbing.
        paint.colorFilter = ColorFilter.mode(
            kPoison.withValues(alpha: 0.28 + 0.1 * math.sin(clock * 6 + f.uid)),
            BlendMode.srcATop);
      } else if (f.status & (1 << 13) != 0) {
        paint.colorFilter =
            ColorFilter.mode(kWater.withValues(alpha: 0.3), BlendMode.srcATop);
      } else if (f.status & (1 << 15) != 0) {
        paint.colorFilter =
            ColorFilter.mode(kHoly.withValues(alpha: 0.3), BlendMode.srcATop);
      }
      // Turn toward where it walks (§ 13.20): the drawing's own side
      // comes from the manifest.
      final walksLeft = f.status & 64 != 0;
      _sprite(canvas, img, f.x, f.y + r * 0.6, scale,
          flip: walksLeft != sprites.foeFacesLeft.contains(f.def.id),
          paint: paint,
          bob: bob);
    }
    _statusFx(canvas, f, top);
    if (f.hp < 1 && !f.def.boss) {
      final w = r * 2;
      canvas.drawRect(Rect.fromLTWH(f.x - w / 2, top - 4, w, 2),
          Paint()..color = const Color(0xAA000000));
      canvas.drawRect(
          Rect.fromLTWH(f.x - w / 2, top - 4, w * f.hp.clamp(0, 1), 2),
          Paint()..color = f.elite ? ProtoColors.purple : ProtoColors.red);
    }
  }

  /// What a status looks like on the foe (§ 10); the particles
  /// (flames, flakes, sparks) come from [SurvivorParticles.emit].
  void _statusFx(Canvas canvas, ViewFoe f, double top) {
    final s = f.status;
    if (s == 0) return;
    final r = f.radius;
    final h = f.y + r * 0.6 - top;
    if (s & 1 != 0) {
      // Heat glow at the feet.
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(f.x, f.y + r * 0.5), width: r * 2.4, height: r),
          Paint()
            ..color = FxPalette.fire
                .withValues(alpha: 0.25 + 0.1 * math.sin(clock * 18 + f.uid)));
    }
    if (s & (1 << 14) != 0) {
      // Poisoned (§ 13.39): a sickly puddle at the feet.
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(f.x, f.y + r * 0.5), width: r * 2.3, height: r * 0.8),
          Paint()
            ..color = FxPalette.poisonDeep
                .withValues(alpha: 0.35 + 0.1 * math.sin(clock * 5 + f.uid)));
    }
    if (s & (1 << 13) != 0) {
      // Soaked: a pool of water that ripples.
      final k = (clock * 1.5 + f.uid * 0.37) % 1;
      final pool = Rect.fromCenter(
          center: Offset(f.x, f.y + r * 0.5), width: r * 2.2, height: r * 0.75);
      canvas.drawOval(pool, Paint()..color = FxPalette.water.withValues(alpha: 0.3));
      canvas.drawOval(
          Rect.fromCenter(
              center: pool.center,
              width: pool.width * (0.4 + 0.6 * k),
              height: pool.height * (0.4 + 0.6 * k)),
          _ring(FxPalette.waterCore, 0.6 * (1 - k), 1));
    }
    if (s & (1 << 15) != 0) {
      // Consecrated: a gold halo over the head.
      final bob = math.sin(clock * 4 + f.uid) * 1.5;
      final halo = Rect.fromCenter(
          center: Offset(f.x, top - 4 + bob), width: r * 1.3, height: r * 0.45);
      canvas.drawOval(halo, _ring(FxPalette.holyDeep, 0.9, 2.5));
      canvas.drawOval(halo, _ring(FxPalette.holyCore, 0.95, 1));
    }
    if (s & 16 != 0) {
      // Frozen solid: a block of ice with lit edges and a crack.
      final box = Rect.fromLTWH(f.x - r * 1.05, top - 1, r * 2.1, h + 2);
      canvas.drawRect(
          box, Paint()..color = FxPalette.frost.withValues(alpha: 0.35));
      canvas.drawRect(box, _ring(FxPalette.frostCore, 0.85, 1));
      canvas.drawLine(box.topLeft + const Offset(2, 2),
          box.topLeft + Offset(r * 0.8, 2), _ring(Colors.white, 0.9, 1));
      canvas.drawLine(box.topLeft + const Offset(2, 2),
          box.topLeft + Offset(2, h * 0.5), _ring(Colors.white, 0.7, 1));
      final crack = Path()
        ..moveTo(box.right - 3, box.top + 3)
        ..lineTo(box.right - r * 0.6, box.top + h * 0.4)
        ..lineTo(box.right - r * 0.3, box.top + h * 0.55);
      canvas.drawPath(crack, _ring(FxPalette.frostDeep, 0.8, 1));
    } else if (s & 2 != 0) {
      // Chilled: frost crust on the ground and a cold rim.
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(f.x, f.y + r * 0.5), width: r * 2.2, height: r * 0.8),
          Paint()..color = FxPalette.frost.withValues(alpha: 0.35));
    }
    if (s & 4 != 0) {
      // Electrified: two jagged arcs that jump every frame.
      final rnd = math.Random((clock * 24).floor() + f.uid);
      for (var k = 0; k < 2; k++) {
        final path = Path();
        var px = f.x + (rnd.nextDouble() - 0.5) * r * 2;
        var py = top + rnd.nextDouble() * h;
        path.moveTo(px, py);
        for (var i = 0; i < 4; i++) {
          px += (rnd.nextDouble() - 0.5) * r;
          py += rnd.nextDouble() * h / 4;
          path.lineTo(px, py);
        }
        canvas.drawPath(path, _ring(FxPalette.shock, 0.45, 3));
        canvas.drawPath(path, _ring(Colors.white, 0.95, 1));
      }
    }
    if (s & 32 != 0) {
      // Treasure runner: golden halo and glints.
      canvas.drawCircle(Offset(f.x, f.y), r + 6 + math.sin(clock * 8) * 2,
          _ring(ProtoColors.gold, 0.9, 2));
      final a = clock * 5 + f.uid;
      canvas.drawCircle(Offset(f.x + math.cos(a) * r, top + math.sin(a) * 4), 1.6,
          Paint()..color = Colors.white);
    }
    if (s & 8 != 0) {
      final k = (clock * 1.5 + f.uid * 0.37) % 1;
      canvas.drawCircle(Offset(f.x, f.y), r + 2 + k * 6,
          _ring(FxPalette.echo, 0.7 * (1 - k), 1));
    }
  }

  void _hero(Canvas canvas, String heroId, double x, double y, bool flip,
      {double opacity = 1,
      bool echo = false,
      bool hurt = false,
      bool downed = false,
      bool invuln = false,
      Color? ghost}) {
    final img = sprites.heroes[heroId];
    canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y + 2), width: 14, height: 5),
        Paint()..color = Color.fromRGBO(0, 0, 0, 0.35 * opacity));
    if (img == null) return;
    final paint = Paint()..filterQuality = FilterQuality.none;
    if (ghost != null) {
      paint.colorFilter = ColorFilter.mode(
          ghost.withValues(alpha: 0.7), BlendMode.srcATop);
      paint.color = Color.fromRGBO(255, 255, 255, opacity);
    } else if (echo) {
      paint.colorFilter = ColorFilter.mode(
          ProtoColors.mint.withValues(alpha: 0.55), BlendMode.srcATop);
      paint.color = Color.fromRGBO(255, 255, 255, opacity);
    } else if (hurt) {
      paint.colorFilter = ColorFilter.mode(
          ProtoColors.red.withValues(alpha: 0.6), BlendMode.srcATop);
    } else if (downed) {
      paint.colorFilter =
          const ColorFilter.mode(Color(0xFF555566), BlendMode.srcATop);
    } else if (invuln) {
      paint.colorFilter = ColorFilter.mode(
          ProtoColors.holy
              .withValues(alpha: 0.3 + 0.3 * math.sin(clock * 20).abs()),
          BlendMode.srcATop);
    }
    if (downed) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.pi / 2);
      _sprite(canvas, img, 0, 6, 1, paint: paint);
      canvas.restore();
      return;
    }
    final bob = echo ? math.sin(clock * 5) * 1.5 : 0.0;
    _sprite(canvas, img, x, y + 4, 1, flip: flip, paint: paint, bob: bob);
  }

  /// Fire shield ring and frenzy glow under the hero.
  void _auras(Canvas canvas, ViewHero h) {
    if (h.downed) return;
    final shield = h.weapons['shield'];
    if (shield != null) {
      final r = (40.0 + 6 * math.min(shield, 5)) *
          (shield >= SurvivorCatalog.evoLevel ? 1.25 : 1);
      canvas.drawCircle(
          Offset(h.x, h.y),
          r,
          Paint()
            ..color = kFire.withValues(alpha: 0.07 + 0.03 * math.sin(clock * 5)));
      canvas.drawCircle(Offset(h.x, h.y), r, _ring(kFire, 0.35, 1));
    }
    if (h.frenzy) {
      canvas.drawCircle(Offset(h.x, h.y), 16 + math.sin(clock * 12) * 2,
          Paint()..color = ProtoColors.red.withValues(alpha: 0.25));
    }
  }

  /// Mirror and Guard shields circling the hero (§ 13.27), same orbit
  /// formula as the host so a sent-back shot meets one.
  void _shields(Canvas canvas, ViewHero h) {
    if (h.downed) return;
    final extra = h.aegis ? 1 : 0;
    final m = h.passives['mirror'] ?? 0, g = h.passives['guard'] ?? 0;
    if (m > 0) {
      for (final (x, y) in SurvivorEngine.shieldSpots(h.x, h.y,
          SurvivorCatalog.shieldCount(m) + extra, SurvivorCatalog.mirrorOrbit, clock, 0)) {
        canvas.drawCircle(Offset(x, y), 8,
            Paint()..color = FxPalette.frostCore.withValues(alpha: 0.25));
        _icon(canvas, sprites.misc['icon_diamond'], x, y, 12, tint: FxPalette.frostCore);
      }
    }
    if (g > 0) {
      for (final (x, y) in SurvivorEngine.shieldSpots(h.x, h.y,
          SurvivorCatalog.shieldCount(g) + extra, SurvivorCatalog.guardOrbit, clock, math.pi / 2)) {
        _icon(canvas, sprites.misc['escudo'], x, y, 14);
      }
    }
  }

  void _heroState(Canvas canvas, ViewHero h) {
    final slot = view.heroes.indexOf(h);
    final color = pingColors[(slot < 0 ? 0 : slot) % pingColors.length];
    if (!h.downed) {
      // Party-colour ring at the feet so each hero is found in the crowd
      // (§ 13.22); the own one is brighter and flashes red when hurt.
      final mine = h.id == localId;
      canvas.drawOval(
          Rect.fromCenter(center: Offset(h.x, h.y + 4), width: 26, height: 10),
          Paint()..color = color.withValues(alpha: mine ? 0.28 : 0.18));
      canvas.drawOval(
          Rect.fromCenter(center: Offset(h.x, h.y + 4), width: 26, height: 10),
          _ring(h.hurt ? ProtoColors.red : color, mine ? 0.95 : 0.6, mine ? 1.6 : 1));
    }
    _hero(canvas, h.heroId, h.x, h.y, h.flip,
        hurt: h.hurt, downed: h.downed, invuln: h.invuln);
    const w = 22.0;
    canvas.drawRect(Rect.fromLTWH(h.x - w / 2 - 1, h.y + 10, w + 2, 4),
        Paint()..color = const Color(0xCC000000));
    final k = (h.hp / h.maxHp).clamp(0.0, 1.0);
    canvas.drawRect(
        Rect.fromLTWH(h.x - w / 2, h.y + 11, w * k, 2),
        Paint()..color = k < 0.3 ? ProtoColors.red : ProtoColors.green);
    if (h.downed) {
      canvas.drawArc(Rect.fromCircle(center: Offset(h.x, h.y), radius: 14),
          -math.pi / 2, math.pi * 2 * h.revive, false, _ring(ProtoColors.gold, 1, 2));
      canvas.drawCircle(Offset(h.x, h.y), SurvivorCatalog.reviveRange,
          _ring(ProtoColors.gold, 0.25 + 0.2 * math.sin(clock * 6), 1));
    }
    if (h.id != localId) {
      _text(canvas, names[h.id] ?? h.id, h.x, h.y - 32, 7, color);
    }
  }

  void _glow(Canvas canvas, double x, double y, Element e, double r, double op) {
    if (e == Element.none) return;
    canvas.drawCircle(Offset(x, y), r,
        Paint()..color = elementColor(e).withValues(alpha: 0.3 * op));
  }

  void _shot(Canvas canvas, ViewShot s) {
    final op = s.echo ? 0.6 : 1.0;
    _trail(canvas, s, op);
    _formUnder(canvas, s, op);
    _glow(canvas, s.x, s.y, s.el, 7, op);
    // An evolved weapon (its second element) is bigger and wears a
    // pulsing halo of that element, so the evolution shows (§ 13.27).
    final evolved = s.el2 != Element.none &&
        s.kind != ShotKind.minion &&
        s.kind != ShotKind.turret;
    // With a form (§ 13.37) the shape speaks: the halo steps back.
    final formed = s.form != null;
    if (evolved) {
      final pulse = 0.5 + 0.5 * math.sin(clock * 8 + s.id);
      _glow(canvas, s.x, s.y, s.el2, (formed ? 8 : 13) + 3 * pulse, op);
      if (!formed) {
        canvas.drawCircle(Offset(s.x, s.y), 11 + 3 * pulse,
            _ring(elementColor(s.el2), 0.7 * op, 1.5));
      }
      canvas.save();
      canvas.translate(s.x, s.y);
      canvas.scale(formed ? 1.2 : 1.35);
      canvas.translate(-s.x, -s.y);
    } else if (s.el2 != Element.none) {
      _glow(canvas, s.x, s.y, s.el2, 10, op * 0.6);
    }
    _shotBody(canvas, s, op);
    if (evolved) canvas.restore();
    _formOver(canvas, s, op);
  }

  /// A fading line behind a flying shot (§ 13.37): its element's color,
  /// the evolution's color at the tip; Lance leaves a long white streak.
  void _trail(Canvas canvas, ViewShot s, double op) {
    final t = fx.trails[s.id];
    if (t == null || t.length < 2) return;
    final col = elementColor(s.el == Element.none ? Element.echo : s.el);
    final tip = s.el2 == Element.none ? col : elementColor(s.el2);
    final lance = s.form == EvoForm.lance;
    final pts = [...t, Offset(s.x, s.y)];
    for (var i = 1; i < pts.length; i++) {
      final k = i / (pts.length - 1);
      final c = Color.lerp(col, tip, k)!;
      canvas.drawLine(pts[i - 1], pts[i],
          _ring(c, 0.55 * k * op, (lance ? 5 : 3) * k + 1)
            ..strokeCap = StrokeCap.round);
      if (lance) {
        canvas.drawLine(pts[i - 1], pts[i],
            _ring(Colors.white, 0.7 * k * op, 1.2));
      }
    }
  }

  /// What a form looks like under its shot (§ 13.37): patches show how
  /// they behave before they do it.
  void _formUnder(Canvas canvas, ViewShot s, double op) {
    final f = s.form;
    if (f == null) return;
    final c = Offset(s.x, s.y);
    final col = elementColor(s.el == Element.none ? Element.echo : s.el);
    final col2 = s.el2 == Element.none ? col : elementColor(s.el2);
    // The same radius the patch itself is drawn with.
    final w = s.weapon >= 0 && s.weapon < WeaponKind.values.length
        ? WeaponKind.values[s.weapon]
        : null;
    final r = switch (s.kind) {
      ShotKind.zone => (w?.spec?.size ?? 60) * 1.1,
      ShotKind.vortex => 110.0,
      ShotKind.rod => 120.0,
      _ => 0.0,
    };
    switch (f) {
      case EvoForm.crater:
        // A glowing pool with bubbles.
        canvas.drawCircle(c, r * 0.8,
            Paint()..color = col.withValues(alpha: 0.14 * op));
        for (var i = 0; i < 5; i++) {
          final a = i * 1.3 + s.id;
          final b = (clock * 1.5 + i * 0.37) % 1;
          canvas.drawCircle(
              c + Offset(math.cos(a), math.sin(a)) * r * 0.5 * (0.3 + i / 6),
              2 + 3 * b,
              _ring(col2, (1 - b) * op, 1.5));
        }
      case EvoForm.follow when r > 0:
        // Chevrons circling: it walks with its hero.
        for (var i = 0; i < 4; i++) {
          final a = clock * 1.6 + i * math.pi / 2;
          final p = c + Offset(math.cos(a), math.sin(a)) * r;
          final d = Offset(-math.sin(a), math.cos(a)) * 5;
          final o = Offset(math.cos(a), math.sin(a)) * 4;
          canvas.drawLine(p - d - o, p, _ring(col2, 0.6 * op, 2));
          canvas.drawLine(p - d + o, p, _ring(col2, 0.6 * op, 2));
        }
      case EvoForm.whirl when r > 0:
        // A spiral turning inward.
        for (var i = 0; i < 3; i++) {
          final a = -clock * 4 + i * 2.1;
          canvas.drawArc(Rect.fromCircle(center: c, radius: r * (0.3 + i * 0.28)),
              a, 1.6, false, _ring(col2, (0.55 - i * 0.15) * op, 2));
        }
      case EvoForm.detonate when r > 0:
        // A ring that blinks faster and faster: it is going to blow.
        final blink = 0.5 + 0.5 * math.sin(clock * 14 + s.id);
        canvas.drawCircle(c, r * 0.5,
            _ring(Color.lerp(col2, Colors.white, blink)!, (0.2 + 0.35 * blink) * op, 2));
        canvas.drawCircle(c, 3 + 2 * blink,
            Paint()..color = Colors.white.withValues(alpha: 0.5 * blink * op));
      default:
        break;
    }
  }

  /// What a form looks like on its shot (§ 13.37).
  void _formOver(Canvas canvas, ViewShot s, double op) {
    final f = s.form;
    if (f == null) return;
    final c = Offset(s.x, s.y);
    final col2 = elementColor(s.el2 == Element.none ? s.el : s.el2);
    switch (f) {
      case EvoForm.split:
        // Three small points ahead: it is going to break in three.
        for (final da in const [-0.6, 0.0, 0.6]) {
          final a = s.angle + da;
          canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * 13, 2,
              Paint()..color = col2.withValues(alpha: op));
        }
      case EvoForm.bounce:
        // Two sparks circling it.
        for (var i = 0; i < 2; i++) {
          final a = clock * 12 + i * math.pi + s.id;
          canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * 11, 2,
              Paint()..color = col2.withValues(alpha: op));
        }
      case EvoForm.cluster
          when s.kind == ShotKind.lob ||
              s.kind == ShotKind.bomb ||
              s.kind == ShotKind.mine:
        // Little bombs riding along.
        for (var i = 0; i < 3; i++) {
          final a = s.angle * 0.5 + i * math.pi * 2 / 3;
          final p = c + Offset(math.cos(a), math.sin(a)) * 10;
          canvas.drawCircle(p, 3, Paint()..color = const Color(0xFF2A2030));
          canvas.drawCircle(p, 3, _ring(col2, op, 1));
        }
      case EvoForm.quake
          when s.kind == ShotKind.lob ||
              s.kind == ShotKind.bomb ||
              s.kind == ShotKind.mine:
        // A heavy rim: it will shake the ground.
        canvas.drawCircle(c, 12, _ring(const Color(0xFFB08A5A), 0.9 * op, 3));
      default:
        break;
    }
  }

  void _shotBody(Canvas canvas, ViewShot s, double op) {
    switch (s.kind) {
      case ShotKind.bolt:
        // An ice spike: pale core, blue edge, pointing where it flies.
        canvas.save();
        canvas.translate(s.x, s.y);
        canvas.rotate(s.angle);
        final spike = Path()
          ..moveTo(7, 0)
          ..lineTo(-1, 3)
          ..lineTo(-5, 0)
          ..lineTo(-1, -3)
          ..close();
        canvas.drawPath(
            spike, Paint()..color = FxPalette.frostDeep.withValues(alpha: op));
        canvas.drawPath(
            Path()
              ..moveTo(6, 0)
              ..lineTo(-1, 1.5)
              ..lineTo(-3, 0)
              ..lineTo(-1, -1.5)
              ..close(),
            Paint()..color = FxPalette.frostCore.withValues(alpha: op));
        canvas.restore();
      case ShotKind.axe:
        _icon(canvas, sprites.misc['hacha'], s.x, s.y, 16,
            angle: s.angle, opacity: op);
      case ShotKind.spear:
        _icon(canvas, sprites.misc['lanza'], s.x, s.y, 18,
            angle: s.angle + math.pi / 4, opacity: op);
      case ShotKind.orb:
        _icon(canvas, sprites.misc['tomo'], s.x, s.y, 14, opacity: op);
      case ShotKind.dagger:
        _icon(canvas, sprites.misc['dagas'], s.x, s.y, 12,
            angle: s.angle + math.pi / 4, opacity: op);
      case ShotKind.anchor:
        _icon(canvas, sprites.misc['ancla'], s.x, s.y, 16,
            angle: s.angle, opacity: op);
      case ShotKind.quarrel:
        _icon(canvas, sprites.misc['esquirla'], s.x, s.y, 10,
            angle: s.angle + math.pi / 4, opacity: op);
      case ShotKind.bomb:
        canvas.drawOval(
            Rect.fromCenter(center: Offset(s.x, s.y + 10), width: 8, height: 3),
            Paint()..color = const Color(0x44000000));
        _icon(canvas, sprites.misc['vida_mine_bomb'], s.x, s.y, 14,
            angle: s.angle, opacity: op);
        final fuse = Offset(s.x + 4, s.y - 6);
        canvas.drawCircle(fuse, 2 + math.sin(clock * 40).abs() * 1.5,
            Paint()..color = FxPalette.fireHot);
      case ShotKind.shard:
        _icon(canvas, sprites.misc['fragmento'], s.x, s.y, 12,
            angle: s.angle + math.pi / 4, opacity: op);
      case ShotKind.rod:
        canvas.drawCircle(Offset(s.x, s.y), 120,
            _ring(FxPalette.shock, 0.12 + 0.08 * math.sin(clock * 10), 1));
        _icon(canvas, sprites.misc['vida_decor_lightning_rod'], s.x, s.y - 8, 18,
            opacity: op);
        if ((clock * 12).floor().isEven) {
          canvas.drawCircle(Offset(s.x, s.y - 16), 3,
              Paint()..color = FxPalette.shockCore);
        }
      case ShotKind.vortex:
        for (var i = 0; i < 3; i++) {
          final a = s.angle * (1 + i * 0.3) + i * 2.1;
          canvas.drawArc(Rect.fromCircle(center: Offset(s.x, s.y), radius: 20.0 + i * 22),
              a, 2.2, false, _ring(i.isEven ? FxPalette.frost : FxPalette.frostCore, 0.6 - i * 0.15, 2));
        }
        canvas.drawCircle(Offset(s.x, s.y), 10,
            Paint()..color = FxPalette.frostDeep.withValues(alpha: 0.4));
        _icon(canvas, sprites.misc['vida_camp_orb'], s.x, s.y, 14, opacity: op);
      case ShotKind.missile || ShotKind.lob || ShotKind.zone:
        // Table-built weapons (§ 13.30) wear their weapon's sprite.
        final w = s.weapon >= 0 && s.weapon < WeaponKind.values.length
            ? WeaponKind.values[s.weapon]
            : null;
        final img = w == null ? null : sprites.misc[w.sprite];
        if (s.kind == ShotKind.zone && s.form == EvoForm.crater) {
          // A Crater pool is drawn whole by its form.
        } else if (s.kind == ShotKind.zone) {
          final r = (w?.spec?.size ?? 60) * 1.1;
          // A patch with a form (§ 13.37) keeps to a faint base: its
          // form's marks say what it does.
          final formed = s.form != null;
          canvas.drawCircle(Offset(s.x, s.y), r,
              Paint()..color = elementColor(s.el).withValues(alpha: (formed ? 0.06 : 0.12) * op));
          canvas.drawCircle(Offset(s.x, s.y), r,
              _ring(elementColor(s.el),
                  (formed ? 0.18 : 0.35) + (formed ? 0.08 : 0.15) * math.sin(clock * 6), 1.5));
          _icon(canvas, img, s.x, s.y, 16, opacity: op);
        } else {
          _icon(canvas, img, s.x, s.y, s.kind == ShotKind.lob ? 16 : 13,
              angle: s.kind == ShotKind.lob ? s.angle : s.angle + math.pi / 4,
              opacity: op);
        }
      case ShotKind.wave:
        // The flying cut of the Wave form (§ 13.37): a crescent of its
        // element, edged with the evolution's.
        final col = elementColor(s.el == Element.none ? Element.echo : s.el);
        final rect = Rect.fromCircle(center: Offset(s.x, s.y), radius: 30);
        canvas.drawArc(rect, s.angle - 1.2, 2.4, false, _ring(col, 0.35 * op, 16));
        canvas.drawArc(rect, s.angle - 1.1, 2.2, false, _ring(col, 0.8 * op, 7));
        canvas.drawArc(rect.inflate(3), s.angle - 0.9, 1.8, false,
            _ring(s.el2 == Element.none ? Colors.white : elementColor(s.el2), op, 2.5));
      case ShotKind.pendulum:
        // An amber weight that swings out from its hero and back.
        _icon(canvas, sprites.misc['vida_rare_amber'], s.x, s.y, 16,
            angle: s.angle, opacity: op);
      case ShotKind.spit:
        // A foe's shot (§ 13.21): a dark core with a red rim, so it reads
        // apart from every hero weapon.
        final c = s.el == Element.none ? const Color(0xFFE0445A) : elementColor(s.el);
        canvas.drawCircle(Offset(s.x, s.y), 7, Paint()..color = c.withValues(alpha: 0.35));
        canvas.drawCircle(Offset(s.x, s.y), 4.5, Paint()..color = const Color(0xFF1A0A14));
        canvas.drawCircle(Offset(s.x, s.y), 4.5, _ring(c, 1, 1.5));
      case ShotKind.minion:
        // A spirit of the necromancer (§ 13.23): a ghostly skeleton tinted
        // by its weapon's element.
        final img = sprites.foes['esqueleto'];
        final tint = s.el == Element.none ? FxPalette.echo : elementColor(s.el);
        canvas.drawOval(
            Rect.fromCenter(center: Offset(s.x, s.y + 5), width: 14, height: 5),
            Paint()..color = tint.withValues(alpha: 0.35));
        if (img != null) {
          _sprite(canvas, img, s.x, s.y + 5, 0.8,
              flip: s.angle.abs() > 1.5,
              bob: math.sin(clock * 9 + s.id) * 1.2,
              paint: Paint()
                ..filterQuality = FilterQuality.none
                ..colorFilter = ColorFilter.mode(
                    tint.withValues(alpha: 0.45), BlendMode.srcATop));
        }
      case ShotKind.turret:
        // The engineer's turret: a stone base with its gear on top.
        canvas.drawOval(
            Rect.fromCenter(center: Offset(s.x, s.y + 4), width: 20, height: 7),
            Paint()..color = const Color(0x66000000));
        canvas.drawRect(Rect.fromCenter(center: Offset(s.x, s.y), width: 14, height: 8),
            Paint()..color = const Color(0xFF4A4458));
        canvas.drawRect(Rect.fromCenter(center: Offset(s.x, s.y), width: 14, height: 8),
            _ring(const Color(0xFF1A1420), 1, 1));
        _icon(canvas, sprites.misc['vida_gear_forja_martillo'], s.x, s.y - 8, 16);
        if (s.el != Element.none) _glow(canvas, s.x, s.y - 8, s.el, 9, 0.6);
      case ShotKind.mine:
        final pulse = 0.5 + 0.5 * math.sin(clock * 8 + s.x);
        canvas.drawCircle(Offset(s.x, s.y), 6 + pulse * 3,
            Paint()..color = kFire.withValues(alpha: 0.2 + 0.2 * pulse));
        _icon(canvas, sprites.misc['cristal'], s.x, s.y, 12, opacity: op);
    }
  }

  // -------------------------------------------------------------- effects

  static Paint _ring(Color c, double alpha, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = c.withValues(alpha: alpha.clamp(0, 1).toDouble());

  void _burst(Canvas canvas, double x, double y, int n, double dist, Color c,
      double k,
      {double size = 2, double spin = 0}) {
    final p = Paint()..color = c.withValues(alpha: (1 - k).clamp(0, 1).toDouble());
    for (var i = 0; i < n; i++) {
      final a = i * math.pi * 2 / n + spin;
      canvas.drawRect(
          Rect.fromCenter(
              center:
                  Offset(x + math.cos(a) * dist * k, y + math.sin(a) * dist * k),
              width: size,
              height: size),
          p);
    }
  }

  void _effects(Canvas canvas) {
    final jitter = math.Random((clock * 30).floor());
    for (final zap in fx._zaps.values) {
      if (zap.length < 2) continue;
      final path = Path()..moveTo(zap.first.dx, zap.first.dy);
      var prev = zap.first;
      for (final p in zap.skip(1)) {
        final mid = Offset((prev.dx + p.dx) / 2 + (jitter.nextDouble() - 0.5) * 10,
            (prev.dy + p.dy) / 2 + (jitter.nextDouble() - 0.5) * 10);
        path
          ..lineTo(mid.dx, mid.dy)
          ..lineTo(p.dx, p.dy);
        prev = p;
      }
      canvas.drawPath(path, _ring(kShock, 0.35, 4));
      canvas.drawPath(path, _ring(Colors.white, 0.9, 1.2));
    }
    for (final f in fx._items) {
      final k = f.t / f.life;
      final c = Offset(f.x, f.y);
      switch (f.kind) {
        case MarkKind.slash:
          canvas.drawArc(Rect.fromCircle(center: c, radius: 50 + 25 * k),
              f.v - 1.0, 2.0, false, _ring(kFire, 0.85 * (1 - k), 6 * (1 - k) + 1));
          canvas.drawArc(Rect.fromCircle(center: c, radius: 44 + 25 * k),
              f.v - 0.8, 1.6, false, _ring(ProtoColors.cream, 0.9 * (1 - k), 2));
        case MarkKind.death:
          final big = f.v >= 1;
          _burst(canvas, f.x, f.y, big ? 18 : (f.v > 0 ? 10 : 6), big ? 70 : 16,
              big ? ProtoColors.gold : ProtoColors.burn, k);
        case MarkKind.damage:
          final dmg = f.v.round();
          _text(
              canvas,
              '$dmg',
              f.x,
              f.y - 14 * k,
              dmg >= 60 ? 8 : (dmg >= 30 ? 6.5 : 5),
              (dmg >= 60 ? ProtoColors.gold : Colors.white)
                  .withValues(alpha: 1 - k * k));
        case MarkKind.slam:
          canvas.drawCircle(c, f.v * (0.4 + 0.6 * k), _ring(kFrost, 1 - k, 4));
          _burst(canvas, f.x, f.y, 12, f.v, Colors.white, k, size: 2.5);
        case MarkKind.chestOpen:
          _icon(
              canvas,
              sprites.misc[f.v >= 1 ? 'chest_gold_open' : 'chest_wood_open'],
              f.x,
              f.y - 4,
              22,
              opacity: (1 - k * k).clamp(0, 1));
          canvas.drawCircle(c, 20 + 60 * k, _ring(ProtoColors.gold, 1 - k, 3));
          _burst(canvas, f.x, f.y, 16, 50, ProtoColors.gold, k, size: 3, spin: k);
        case MarkKind.riftBlast:
          canvas.drawCircle(c, f.v,
              Paint()..color = ProtoColors.red.withValues(alpha: 0.5 * (1 - k)));
          _burst(canvas, f.x, f.y, 14, f.v * 1.2, ProtoColors.burn, k, size: 3);
        case MarkKind.siege:
          canvas.drawCircle(
              c, f.v * (1.2 - 0.2 * k), _ring(ProtoColors.red, 0.6 * (1 - k), 3));
        case MarkKind.combo:
          _combo(canvas, f, k);
        case MarkKind.selfRevive:
          canvas.drawCircle(c, f.v * k, _ring(ProtoColors.holy, 1 - k, 5));
          _burst(canvas, f.x, f.y, 20, f.v, ProtoColors.gold, k, size: 3);
        case MarkKind.beamFire || MarkKind.beamFrost || MarkKind.beamShock:
          final col = [kFire, kFrost, kShock][f.kind - MarkKind.beamFire];
          final end = c + Offset(math.cos(f.v), math.sin(f.v)) * 260;
          canvas.drawLine(c, end, _ring(col, 0.5 * (1 - k), 9 * (1 - k) + 2));
          canvas.drawLine(c, end, _ring(Colors.white, 1 - k, 1.5));
        case MarkKind.mineBlast:
          canvas.drawCircle(c, f.v * (0.5 + 0.5 * k),
              Paint()..color = kFire.withValues(alpha: 0.45 * (1 - k)));
          _burst(canvas, f.x, f.y, 12, f.v, kShock, k, size: 2.5);
        case MarkKind.dash:
          final d = Offset(math.cos(f.v), math.sin(f.v));
          for (var i = 0; i < 6; i++) {
            final o = c + d * (i * 22.0);
            canvas.drawLine(
                o, o + d * 16, _ring(kFire, (1 - k) * (1 - i / 7), 4));
          }
        case MarkKind.spin:
          // Spin (§ 13.37): one blade of light sweeps the whole circle.
          final col = elementColor(Element.values[
              (f.v ~/ 1000).clamp(0, Element.values.length - 1)]);
          final r = f.v % 1000;
          final rect = Rect.fromCircle(center: c, radius: r * (0.75 + 0.2 * k));
          final head = -math.pi / 2 + k * math.pi * 2.2;
          canvas.drawArc(rect, head - 2.6, 2.6, false,
              _ring(col, 0.45 * (1 - k * k), 14 * (1 - k) + 2));
          canvas.drawArc(rect, head - 0.9, 0.9, false,
              _ring(Colors.white, 0.95 * (1 - k), 3));
        case MarkKind.bigCut:
          // Combo's third swing (§ 13.37): a huge cross and a shock ring.
          final col = elementColor(Element.values[
              (f.v ~/ 1000).clamp(0, Element.values.length - 1)]);
          final r = f.v % 1000;
          final grow = math.min(1.0, k * 4);
          for (final a in const [math.pi / 4, -math.pi / 4]) {
            final d = Offset(math.cos(a), math.sin(a)) * r * grow;
            canvas.drawLine(c - d, c + d, _ring(col, 0.6 * (1 - k), 16 * (1 - k) + 3));
            canvas.drawLine(c - d, c + d, _ring(Colors.white, 1 - k, 3));
          }
          canvas.drawCircle(c, r * (0.5 + 0.6 * k), _ring(ProtoColors.gold, 1 - k, 4));
        case MarkKind.implode:
          // The second ring of Implode closes in (§ 13.37).
          canvas.drawCircle(c, f.v * (1 - k), _ring(FxPalette.echo, 1 - k * 0.5, 5));
          canvas.drawCircle(c, f.v * (1 - k) * 0.6,
              _ring(Colors.white, 0.6 * (1 - k), 1.5));
        case MarkKind.hop:
          // A Bounce shot jumps: a small star of its element.
          final col = elementColor(
              Element.values[f.v.round().clamp(0, Element.values.length - 1)]);
          for (var i = 0; i < 4; i++) {
            final a = i * math.pi / 2 + k;
            canvas.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * (6 + 10 * k),
                _ring(col, 1 - k, 2));
          }
        case MarkKind.nova:
          canvas.drawCircle(c, f.v * k, _ring(kFrost, 1 - k, 6));
          canvas.drawCircle(c, f.v * k,
              Paint()..color = kFrost.withValues(alpha: 0.15 * (1 - k)));
          _burst(canvas, f.x, f.y, 16, f.v, Colors.white, k);
        case MarkKind.evolve:
          // Two golden rings opening and a bright core (§ 13.27).
          canvas.drawCircle(c, 20 + 90 * k, _ring(ProtoColors.gold, 1 - k, 4));
          canvas.drawCircle(c, 10 + 55 * k, _ring(ProtoColors.holy, 1 - k, 2));
          canvas.drawCircle(c, 26 * (1 - k),
              Paint()..color = ProtoColors.holy.withValues(alpha: 0.5 * (1 - k)));
        case MarkKind.aegis:
          canvas.drawCircle(
              c, f.v * math.min(1, k * 3), _ring(ProtoColors.gold, 1 - k, 3));
          canvas.drawCircle(c, 18,
              Paint()..color = ProtoColors.holy.withValues(alpha: 0.35 * (1 - k)));
        case MarkKind.roll:
          _burst(canvas, f.x, f.y, 8, 14, ProtoColors.cream, k);
        case MarkKind.frenzy:
          canvas.drawCircle(c, 10 + 30 * k, _ring(ProtoColors.red, 1 - k, 4));
        case MarkKind.rewind:
          for (var i = 0; i < 3; i++) {
            canvas.drawArc(
                Rect.fromCircle(center: c, radius: 8 + i * 6 + 10 * k),
                k * 6 + i,
                3.5,
                false,
                _ring(kEcho, 1 - k, 2));
          }
        case MarkKind.storm:
          for (var i = 0; i < 3; i++) {
            canvas.drawCircle(c, f.v * (k + i * 0.08).clamp(0, 1),
                _ring([kFire, kFrost, kShock][i], 1 - k, 3));
          }
        case MarkKind.rail:
          final d = Offset(math.cos(f.v), math.sin(f.v));
          final rnd = math.Random(f.x.round() ^ f.y.round());
          final path = Path()..moveTo(c.dx, c.dy);
          for (var i = 1; i <= 16; i++) {
            final o = c + d * (i * 32.0) +
                Offset(-d.dy, d.dx) * ((rnd.nextDouble() - 0.5) * 10);
            path.lineTo(o.dx, o.dy);
          }
          canvas.drawPath(path, _ring(FxPalette.shockDeep, 0.5 * (1 - k), 8));
          canvas.drawPath(path, _ring(FxPalette.shock, 0.9 * (1 - k), 3));
          canvas.drawPath(path, _ring(Colors.white, 1 - k, 1));
        case MarkKind.shardPop:
          canvas.drawCircle(c, f.v * k, _ring(FxPalette.echo, 1 - k, 3));
          canvas.drawCircle(c, f.v * 0.5 * k, _ring(Colors.white, 1 - k, 1));
        case MarkKind.riposte:
          canvas.drawCircle(c, f.v * (0.3 + 0.7 * k), _ring(FxPalette.frost, 1 - k, 4));
          canvas.drawCircle(c, f.v * (0.3 + 0.7 * k),
              Paint()..color = FxPalette.frost.withValues(alpha: 0.15 * (1 - k)));
        case MarkKind.snare:
          canvas.drawCircle(c, f.v, _ring(ProtoColors.purple, 0.8 * (1 - k), 2));
          for (var i = 0; i < 10; i++) {
            final a = i * math.pi / 5;
            canvas.drawLine(
                c,
                c + Offset(math.cos(a), math.sin(a)) * f.v * math.min(1, k * 3),
                _ring(ProtoColors.purple, 0.6 * (1 - k), 1));
          }
      }
    }
  }

  void _combo(Canvas canvas, _Fx f, double k) {
    final c = Offset(f.x, f.y);
    switch (Combo.values[f.v.round().clamp(0, Combo.values.length - 1)]) {
      case Combo.steam:
        for (var i = 0; i < 7; i++) {
          final a = i * 0.9;
          canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * 40 * k,
              10 + 8 * k, Paint()..color = Colors.white.withValues(alpha: 0.35 * (1 - k)));
        }
        canvas.drawCircle(c, 70 * k, _ring(kFrost, 1 - k, 3));
      case Combo.overload:
        canvas.drawCircle(
            c, 60 * k, Paint()..color = kFire.withValues(alpha: 0.4 * (1 - k)));
        canvas.drawCircle(c, 60 * k, _ring(kShock, 1 - k, 4));
        _burst(canvas, f.x, f.y, 14, 70, kShock, k, size: 3);
      case Combo.shatter:
        _burst(canvas, f.x, f.y, 10, 30, kFrost, k, size: 4, spin: 0.3);
        _burst(canvas, f.x, f.y, 10, 22, Colors.white, k);
      case Combo.resonance:
        canvas.drawCircle(c, 10 + 26 * k, _ring(kEcho, 1 - k, 3));
        canvas.drawCircle(c, 4 + 18 * k, _ring(Colors.white, 1 - k, 1.5));
      // § 13.39.
      case Combo.electrocute:
        canvas.drawCircle(c, 18 + 22 * k, _ring(kWater, 1 - k, 3));
        _burst(canvas, f.x, f.y, 8, 40, kShock, k, size: 3, spin: 0.6);
        canvas.drawCircle(c, 6 + 6 * k,
            Paint()..color = Colors.white.withValues(alpha: 0.7 * (1 - k)));
      case Combo.flashFreeze:
        canvas.drawCircle(
            c, 34 * k, Paint()..color = kWater.withValues(alpha: 0.3 * (1 - k)));
        _burst(canvas, f.x, f.y, 8, 34, kFrost, k, size: 4, spin: 0.3);
        canvas.drawCircle(c, 34 * k, _ring(Colors.white, 1 - k, 2));
      case Combo.toxic:
        canvas.drawCircle(
            c, 70 * k, Paint()..color = kPoison.withValues(alpha: 0.35 * (1 - k)));
        canvas.drawCircle(c, 70 * k, _ring(FxPalette.poisonDeep, 1 - k, 4));
        _burst(canvas, f.x, f.y, 12, 60, kPoison, k, size: 3);
    }
  }

  /// Off-screen targets as plates on the screen edge (§ 13.22): the
  /// target's icon on a dark plate with its colour, the distance and an
  /// arrow pointing out. Urgent ones (an ally down, a boss) pulse.
  void _offscreenArrows(Canvas canvas, Size size, double cx, double cy,
      double halfW, double halfH) {
    final plates = <_Plate>[
      for (var i = 0; i < view.heroes.length; i++)
        if (view.heroes[i].id != localId)
          _Plate(
              view.heroes[i].x,
              view.heroes[i].y,
              view.heroes[i].downed
                  ? ProtoColors.gold
                  : pingColors[i % pingColors.length],
              sprites.heroes[view.heroes[i].heroId],
              urgent: view.heroes[i].downed,
              round: true),
      for (final f in view.foes)
        if (f.def.boss)
          _Plate(f.x, f.y, ProtoColors.red, sprites.foes[f.def.id], urgent: true)
        else if (f.status & 32 != 0)
          _Plate(f.x, f.y, ProtoColors.gold, sprites.foes[f.def.id]),
      for (final c in view.chests)
        _Plate(c.$1, c.$2, ProtoColors.cream, sprites.misc['chest_wood']),
      if (view.cursed case final c?)
        _Plate(c.$1, c.$2, ProtoColors.purple, sprites.misc['chest_gold']),
      if (view.altar case final a?)
        _Plate(a.$1, a.$2, ProtoColors.holy, sprites.misc['icon_diamond'],
            tint: ProtoColors.holy),
      if (view.zone case final z?) _Plate(z.$1, z.$2, FxPalette.fire, null),
      // Boss altars must be found and broken (§ 13.21).
      for (final a in view.bossAltars)
        _Plate(a.$1, a.$2, ProtoColors.purple, sprites.misc['cristal'],
            urgent: true, tint: ProtoColors.purple),
      // A ping on a potion points at the potion (§ 13.31).
      for (final p in fx.pings)
        _Plate(p.$1, p.$2, pingColors[p.$3 % pingColors.length],
            view.potions.any((q) =>
                    (q.$1 - p.$1).abs() < 40 && (q.$2 - p.$2).abs() < 40)
                ? sprites.misc['pocion']
                : null),
    ];
    for (final p in plates) {
      _plate(canvas, size, cx, cy, halfW, halfH, p);
    }
  }

  void _plate(Canvas canvas, Size size, double cx, double cy, double halfW,
      double halfH, _Plate t) {
    final dx = t.x - cx, dy = t.y - cy;
    if (dx.abs() < halfW && dy.abs() < halfH) return;
    // Screen-pixel size grows with the window like the rest of the HUD.
    final u = (size.height / 720).clamp(1.0, 2.0);
    final w = 50 * u, h = 24 * u, margin = 8 * u;
    final a = math.atan2(dy, dx);
    // Plates keep clear of the HUD: below the party and clock plates,
    // above the weapons and life bar.
    const top = 170.0, bottom = 150.0;
    final cy0 = (top + size.height - bottom) / 2;
    final k = math.min(
        (size.width / 2 - w / 2 - margin) / dx.abs().clamp(1e-3, 1e9),
        ((dy < 0 ? cy0 - top : size.height - bottom - cy0) - h / 2) /
            dy.abs().clamp(1e-3, 1e9));
    final px = size.width / 2 + dx * k, py = cy0 + dy * k;
    final pulse = t.urgent ? 0.5 + 0.5 * math.sin(clock * 7) : 0.0;
    final box = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(px, py), width: w, height: h),
        Radius.circular(4 * u));
    if (t.urgent) {
      canvas.drawRRect(box.inflate(3 * u * pulse),
          Paint()..color = t.color.withValues(alpha: 0.35 * pulse));
    }
    canvas.drawRRect(box, Paint()..color = const Color(0xE0100C18));
    canvas.drawRRect(box, _ring(t.color, 1, 1.5 * u));
    // The arrow sits on the plate's side that faces the target.
    final ax = px + math.cos(a) * (w / 2 + 5 * u),
        ay = py + math.sin(a) * (h / 2 + 5 * u);
    canvas.save();
    canvas.translate(ax, ay);
    canvas.rotate(a);
    canvas.drawPath(
        Path()
          ..moveTo(6 * u, 0)
          ..lineTo(-3 * u, -5 * u)
          ..lineTo(-3 * u, 5 * u)
          ..close(),
        Paint()..color = t.color);
    canvas.restore();
    final ix = px - w / 2 + h / 2;
    if (t.icon case final img?) {
      if (t.round) {
        canvas.drawCircle(Offset(ix, py), h / 2 - 2 * u,
            Paint()..color = t.color.withValues(alpha: 0.25));
      }
      _icon(canvas, img, ix, py, h - 6 * u, tint: t.tint);
    } else {
      canvas.drawCircle(Offset(ix, py), 5 * u, Paint()..color = t.color);
    }
    final m = (math.sqrt(dx * dx + dy * dy) / 16).round();
    _text(canvas, '${m}m', px + h / 2 - 2 * u, py, 8 * u, ProtoColors.cream);
  }

  void _text(Canvas canvas, String s, double x, double y, double size, Color c) {
    // Laid out once per text, size and color (to the 8-bit color the
    // screen shows anyway): a crowd's damage numbers repeat a lot, and a
    // layout per number per frame was a good part of the frame.
    final argb = c.toARGB32();
    final key = '$s|$size|$argb';
    var tp = _texts[key];
    if (tp == null) {
      if (_texts.length >= 1200) {
        for (final t in _texts.values) {
          t.dispose();
        }
        _texts.clear();
      }
      tp = TextPainter(
          text: TextSpan(
              text: s,
              style: RetroType.style(size, color: Color(argb)).copyWith(
                  fontFamily: RetroType.pixelFamily,
                  shadows: const [
                    Shadow(color: Colors.black, offset: Offset(0.6, 0.6))
                  ])),
          textDirection: TextDirection.ltr)
        ..layout();
      _texts[key] = tp;
    }
    tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
  }

  /// Laid-out texts of the world, shared by every frame's painter.
  static final _texts = <String, TextPainter>{};

  @override
  bool shouldRepaint(covariant SurvivorPainter old) => true;
}

/// One off-screen target (§ 13.22).
class _Plate {
  const _Plate(this.x, this.y, this.color, this.icon,
      {this.urgent = false, this.round = false, this.tint});
  final double x, y;
  final Color color;
  final ui.Image? icon;
  final bool urgent, round;
  final Color? tint;
}
