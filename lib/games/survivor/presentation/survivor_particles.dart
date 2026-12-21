import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' hide Element;

import '../engine/survivor_catalog.dart';
import '../engine/survivor_view.dart';

/// Element palettes (§ 10): every effect of an element uses these, so
/// fire always reads as fire, frost as frost, lightning as lightning.
abstract final class FxPalette {
  static const fireCore = Color(0xFFFFF3B0);
  static const fireHot = Color(0xFFFFC93C);
  static const fire = Color(0xFFFF7B29);
  static const fireDeep = Color(0xFFD7263D);
  static const smoke = Color(0xFF4A4458);

  static const frostCore = Color(0xFFFFFFFF);
  static const frost = Color(0xFF9EE7FF);
  static const frostDeep = Color(0xFF3D8BFF);

  static const shockCore = Color(0xFFFFFFFF);
  static const shock = Color(0xFFFFF05C);
  static const shockDeep = Color(0xFF8C7BFF);

  static const echo = Color(0xFF55EFC4);
  static const echoDeep = Color(0xFF1FA2A0);

  // § 13.39: the elements a fusion makes.
  static const waterCore = Color(0xFFD8F6FF);
  static const water = Color(0xFF4FB3FF);
  static const waterDeep = Color(0xFF1C5FD4);

  static const poisonCore = Color(0xFFD9FF8A);
  static const poison = Color(0xFF8BD832);
  static const poisonDeep = Color(0xFF6A3FA0);

  static const holyCore = Color(0xFFFFFDF0);
  static const holy = Color(0xFFFFE9A3);
  static const holyDeep = Color(0xFFE0A93B);
}

/// How a particle looks.
enum PKind { square, flame, smoke, shard, spark, flake, ring }

class Particle {
  Particle(this.kind, this.x, this.y, this.vx, this.vy, this.life, this.size,
      this.c0, this.c1,
      {this.gravity = 0, this.angle = 0, this.spin = 0, this.drag = 0});
  final PKind kind;
  double x, y, vx, vy;
  final double life, size, gravity, drag;
  double angle, spin;
  final Color c0, c1;
  double age = 0;
  double get k => (age / life).clamp(0.0, 1.0);
}

/// Client-side particles (never on the wire). Capped so a crowd on fire
/// never costs more than a few hundred quads.
class SurvivorParticles {
  static const cap = 900;
  final list = <Particle>[];
  final _r = math.Random(7);

  double _rnd(double a, double b) => a + _r.nextDouble() * (b - a);

  /// Over the cap, the oldest go at the next [tick] in one cut: the same
  /// ones a removal per add would drop, without shifting the whole list
  /// for every new particle of a burst. Nothing draws in between.
  void add(Particle p) => list.add(p);

  void tick(double dt) {
    if (list.length > cap) list.removeRange(0, list.length - cap);
    for (final p in list) {
      p.age += dt;
      p.vy += p.gravity * dt;
      if (p.drag > 0) {
        final f = math.pow(1 - p.drag, dt * 60).toDouble();
        p.vx *= f;
        p.vy *= f;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.angle += p.spin * dt;
    }
    list.removeWhere((p) => p.age >= p.life);
  }

  // ---------------------------------------------------------- emitters

  /// A tongue of flame that rises, yellow to red, and leaves smoke.
  void flame(double x, double y, {double power = 1}) {
    add(Particle(PKind.flame, x + _rnd(-3, 3), y, _rnd(-8, 8),
        _rnd(-38, -22) * power, _rnd(0.35, 0.6), _rnd(2.5, 4.5) * power,
        FxPalette.fireHot, FxPalette.fireDeep,
        drag: 0.02));
    if (_r.nextDouble() < 0.25) {
      add(Particle(PKind.smoke, x, y - 6, _rnd(-6, 6), _rnd(-20, -12),
          _rnd(0.6, 0.9), _rnd(2, 4), FxPalette.smoke, FxPalette.smoke));
    }
  }

  void ember(double x, double y) => add(Particle(PKind.square, x, y,
      _rnd(-20, 20), _rnd(-30, 5), _rnd(0.25, 0.5), _rnd(1, 2),
      FxPalette.fireHot, FxPalette.fireDeep,
      gravity: -20));

  void flake(double x, double y) => add(Particle(PKind.flake, x, y,
      _rnd(-10, 10), _rnd(4, 16), _rnd(0.5, 0.9), _rnd(1.5, 2.5),
      FxPalette.frostCore, FxPalette.frost,
      spin: _rnd(-3, 3)));

  void frostShard(double x, double y, double a, double speed) =>
      add(Particle(PKind.shard, x, y, math.cos(a) * speed,
          math.sin(a) * speed, _rnd(0.3, 0.55), _rnd(2.5, 4),
          FxPalette.frostCore, FxPalette.frostDeep,
          angle: a, drag: 0.06, gravity: 60));

  void spark(double x, double y, {double speed = 120}) {
    final a = _rnd(0, math.pi * 2);
    add(Particle(PKind.spark, x, y, math.cos(a) * speed * _rnd(0.4, 1),
        math.sin(a) * speed * _rnd(0.4, 1), _rnd(0.12, 0.28), _rnd(3, 6),
        FxPalette.shockCore, FxPalette.shock,
        angle: a, drag: 0.08));
  }

  void echoMote(double x, double y) => add(Particle(PKind.ring, x, y,
      _rnd(-6, 6), _rnd(-12, -4), _rnd(0.4, 0.7), _rnd(1.5, 3),
      FxPalette.echo, FxPalette.echoDeep));

  /// A drop that flies off and falls (water).
  void drop(double x, double y) => add(Particle(PKind.shard, x, y,
      _rnd(-25, 25), _rnd(-45, -15), _rnd(0.3, 0.5), _rnd(2, 3),
      FxPalette.waterCore, FxPalette.waterDeep,
      angle: math.pi / 2, gravity: 220));

  /// A bubble that rises, wobbling, and pops (poison).
  void bubble(double x, double y) => add(Particle(PKind.ring, x, y,
      _rnd(-5, 5), _rnd(-22, -10), _rnd(0.45, 0.8), _rnd(2, 3.5),
      FxPalette.poisonCore, FxPalette.poisonDeep,
      drag: 0.03));

  /// A mote of light that climbs straight up (holy).
  void halo(double x, double y) => add(Particle(PKind.spark, x, y,
      _rnd(-3, 3), _rnd(-34, -20), _rnd(0.35, 0.6), _rnd(3, 5),
      FxPalette.holyCore, FxPalette.holyDeep,
      angle: -math.pi / 2, drag: 0.02));

  /// A small burst of the element's particles at a point.
  void element(Element e, double x, double y, {int n = 4}) {
    for (var i = 0; i < n; i++) {
      switch (e) {
        case Element.fire:
          i.isEven ? flame(x, y) : ember(x, y);
        case Element.frost:
          i.isEven
              ? frostShard(x, y, _rnd(0, math.pi * 2), _rnd(40, 90))
              : flake(x, y);
        case Element.shock:
          spark(x, y);
        case Element.echo:
          echoMote(x, y);
        case Element.water:
          drop(x, y);
        case Element.poison:
          bubble(x, y);
        case Element.holy:
          halo(x, y);
        case Element.none:
          break;
      }
    }
  }

  /// A fiery explosion: flash, flames, embers and smoke.
  void explosion(double x, double y, double r) {
    final n = (r / 3).clamp(8, 30).round();
    for (var i = 0; i < n; i++) {
      final a = _rnd(0, math.pi * 2), d = _rnd(0, r * 0.6);
      flame(x + math.cos(a) * d, y + math.sin(a) * d, power: 1.4);
      add(Particle(PKind.square, x, y, math.cos(a) * _rnd(60, 180),
          math.sin(a) * _rnd(60, 180), _rnd(0.3, 0.6), _rnd(1.5, 3),
          FxPalette.fireCore, FxPalette.fire,
          drag: 0.06, gravity: 80));
    }
    for (var i = 0; i < n ~/ 2; i++) {
      add(Particle(PKind.smoke, x + _rnd(-r / 3, r / 3), y + _rnd(-r / 3, r / 3),
          _rnd(-10, 10), _rnd(-26, -10), _rnd(0.7, 1.2), _rnd(4, 8),
          FxPalette.smoke, FxPalette.smoke));
    }
  }

  /// Ice bursting out: shards and frost dust.
  void iceBurst(double x, double y, double r) {
    final n = (r / 4).clamp(8, 26).round();
    for (var i = 0; i < n; i++) {
      final a = i * math.pi * 2 / n + _rnd(-0.2, 0.2);
      frostShard(x, y, a, _rnd(r * 1.2, r * 2.4));
    }
    for (var i = 0; i < n ~/ 2; i++) {
      flake(x + _rnd(-r / 2, r / 2), y + _rnd(-r / 2, r / 2));
    }
  }

  /// Lightning crackle: sparks flying out.
  void shockBurst(double x, double y, int n) {
    for (var i = 0; i < n; i++) {
      spark(x, y, speed: 180);
    }
  }

  /// Steam: white puffs rising.
  void steam(double x, double y) {
    for (var i = 0; i < 14; i++) {
      add(Particle(PKind.smoke, x + _rnd(-30, 30), y + _rnd(-20, 20),
          _rnd(-12, 12), _rnd(-40, -18), _rnd(0.7, 1.1), _rnd(5, 9),
          const Color(0xFFF4F8FF), const Color(0xFFB8C8D8)));
    }
  }

  // ------------------------------------------------- per-frame emitters

  double _acc = 0;

  /// Trails of every elemental shot and the aura of every foe with a
  /// status, at ~30 emissions per second.
  void emit(SurvivorView v, double dt, Rect visible) {
    _acc += dt;
    if (_acc < 1 / 30) return;
    final step = _acc;
    _acc = 0;
    for (final s in v.shots) {
      if (!visible.contains(Offset(s.x, s.y))) continue;
      final e = s.el == Element.none ? s.el2 : s.el;
      if (_r.nextDouble() > (s.echo ? 0.35 : 0.8)) continue;
      switch (e) {
        case Element.fire:
          ember(s.x, s.y);
        case Element.frost:
          flake(s.x, s.y);
        case Element.shock:
          if (_r.nextDouble() < 0.6) spark(s.x, s.y, speed: 60);
        case Element.echo:
          echoMote(s.x, s.y);
        case Element.water:
          if (_r.nextDouble() < 0.6) drop(s.x, s.y);
        case Element.poison:
          bubble(s.x, s.y);
        case Element.holy:
          if (_r.nextDouble() < 0.6) halo(s.x, s.y);
        case Element.none:
          break;
      }
    }
    for (final f in v.foes) {
      if (f.status == 0 || !visible.contains(Offset(f.x, f.y))) continue;
      final r = f.radius;
      if (f.status & 1 != 0) {
        final n = f.def.boss ? 3 : 1;
        for (var i = 0; i < n; i++) {
          flame(f.x + _rnd(-r * 0.7, r * 0.7), f.y + _rnd(-r * 0.3, r * 0.5));
        }
      }
      if (f.status & 2 != 0 && _r.nextDouble() < 0.5) {
        flake(f.x + _rnd(-r, r), f.y - r - _rnd(0, 6));
      }
      if (f.status & 4 != 0 && _r.nextDouble() < 0.5) {
        spark(f.x + _rnd(-r, r), f.y + _rnd(-r, r * 0.4), speed: 70);
      }
      if (f.status & 8 != 0 && _r.nextDouble() < 0.3) {
        echoMote(f.x, f.y - r);
      }
      if (f.status & (1 << 13) != 0 && _r.nextDouble() < 0.4) {
        drop(f.x + _rnd(-r, r), f.y - r * 0.5);
      }
      if (f.status & (1 << 14) != 0 && _r.nextDouble() < 0.5) {
        bubble(f.x + _rnd(-r * 0.7, r * 0.7), f.y - _rnd(0, r));
      }
      if (f.status & (1 << 15) != 0 && _r.nextDouble() < 0.35) {
        halo(f.x + _rnd(-r * 0.6, r * 0.6), f.y - r);
      }
    }
    if (step > 0.2) _acc = 0;
  }

  // -------------------------------------------------------------- draw

  final _p = Paint()..isAntiAlias = false;

  void draw(Canvas c) {
    // Paused rooms skip [tick]: keep the cap all the same.
    if (list.length > cap) list.removeRange(0, list.length - cap);
    for (final p in list) {
      final k = p.k;
      final col = Color.lerp(p.c0, p.c1, k)!;
      switch (p.kind) {
        case PKind.square:
          _p.color = col.withValues(alpha: 1 - k * 0.7);
          c.drawRect(
              Rect.fromCenter(
                  center: Offset(p.x, p.y), width: p.size, height: p.size),
              _p);
        case PKind.flame:
          // Teardrop: wide base, pointed top, white-yellow core.
          final s = p.size * (1 - k * 0.6);
          final path = Path()
            ..moveTo(p.x, p.y - s * 2.2)
            ..quadraticBezierTo(p.x + s * 1.1, p.y - s * 0.4, p.x, p.y + s)
            ..quadraticBezierTo(p.x - s * 1.1, p.y - s * 0.4, p.x, p.y - s * 2.2);
          _p.color = col.withValues(alpha: (1 - k) * 0.95);
          c.drawPath(path, _p);
          if (k < 0.45) {
            _p.color = FxPalette.fireCore.withValues(alpha: 0.9 - k);
            c.drawCircle(Offset(p.x, p.y), s * 0.45, _p);
          }
        case PKind.smoke:
          _p.color = col.withValues(alpha: 0.35 * (1 - k));
          c.drawCircle(Offset(p.x, p.y), p.size * (0.6 + k), _p);
        case PKind.shard:
          final s = p.size;
          c.save();
          c.translate(p.x, p.y);
          c.rotate(p.angle);
          final path = Path()
            ..moveTo(s * 1.6, 0)
            ..lineTo(0, s * 0.5)
            ..lineTo(-s * 0.8, 0)
            ..lineTo(0, -s * 0.5)
            ..close();
          _p.color = col.withValues(alpha: 1 - k * 0.8);
          c.drawPath(path, _p);
          _p.color = FxPalette.frostCore.withValues(alpha: 0.9 * (1 - k));
          c.drawRect(Rect.fromLTWH(0, -0.5, s, 1), _p);
          c.restore();
        case PKind.spark:
          final dir = Offset(math.cos(p.angle), math.sin(p.angle));
          final a = Offset(p.x, p.y);
          _p
            ..color = FxPalette.shock.withValues(alpha: 0.5 * (1 - k))
            ..strokeWidth = 2.5;
          c.drawLine(a, a - dir * p.size, _p);
          _p
            ..color = Colors.white.withValues(alpha: 1 - k)
            ..strokeWidth = 1;
          c.drawLine(a, a - dir * p.size, _p);
        case PKind.flake:
          final s = p.size;
          _p
            ..color = col.withValues(alpha: 1 - k)
            ..strokeWidth = 0.8;
          for (var i = 0; i < 3; i++) {
            final a = p.angle + i * math.pi / 3;
            final d = Offset(math.cos(a), math.sin(a)) * s;
            c.drawLine(Offset(p.x, p.y) - d, Offset(p.x, p.y) + d, _p);
          }
        case PKind.ring:
          _p
            ..color = col.withValues(alpha: 0.8 * (1 - k))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1;
          c.drawCircle(Offset(p.x, p.y), p.size * (1 + k * 2), _p);
          _p.style = PaintingStyle.fill;
      }
    }
  }
}
