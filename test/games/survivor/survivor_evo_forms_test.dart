import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// Evolution forms (docs/specs/survivor.md § 13.37).
void main() {
  /// A hero carrying only [w], evolved into [form], with a wall of tough
  /// foes ahead; [watch] sees every shot and mark of every step.
  void run(WeaponKind w, EvoForm form,
      void Function(SurvivorEngine e, List<int> marks) watch,
      {double seconds = 4}) {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 5);
    final p = e.players['h']!;
    p.weapons
      ..clear()
      ..[w] = SurvivorCatalog.evoLevel;
    p.evoAxis[w] = form.name;
    var uid = 900;
    for (var i = 0; i < 10; i++) {
      e.foes.add(SFoe(uid++, 0, p.x + 70 + 28 * (i % 5), p.y - 50 + 25 * (i ~/ 5), 1e6));
    }
    final marks = <int>[];
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      e.foes.removeWhere((f) => f.uid < 900);
      p.hp = p.maxHp;
      e.step(1 / 30);
      marks.addAll(e.marks.map((m) => m.$1));
      watch(e, marks);
    }
  }

  test('every weapon with a family offers its three forms; the rest keep the axes', () {
    for (final w in WeaponKind.values) {
      final c = w.evoChoices;
      expect(c, hasLength(3), reason: w.name);
      if (w.family == WeaponFamily.none) {
        expect(c, ['dmg', 'spd', 'area'], reason: w.name);
      } else {
        expect(c.map((n) => EvoForm.byName(n)!.family).toSet(), {w.family},
            reason: w.name);
      }
    }
    expect(WeaponKind.kunai.family, WeaponFamily.missile);
    expect(WeaponKind.bomb.family, WeaponFamily.lob);
    expect(WeaponKind.hammer.family, WeaponFamily.pulse);
    expect(WeaponKind.whip.family, WeaponFamily.slash);
    expect(WeaponKind.minions.family, WeaponFamily.none);
  });

  test('Split breaks a shot in three on its first hit', () {
    var children = 0;
    run(WeaponKind.kunai, EvoForm.split, (e, _) {
      children = e.shots.where((s) => s.form == null && s.kind == ShotKind.missile).length;
    }, seconds: 2);
    expect(children, greaterThan(0));
  });

  test('Lance goes through everything', () {
    var seen = false;
    run(WeaponKind.kunai, EvoForm.lance, (e, _) {
      for (final s in e.shots) {
        if (s.form == EvoForm.lance) {
          expect(s.pierce, greaterThanOrEqualTo(990));
          seen = true;
        }
      }
    }, seconds: 2);
    expect(seen, isTrue);
  });

  test('Bounce jumps to another foe and shows the jump', () {
    var jumped = 0;
    late List<int> all;
    run(WeaponKind.staff, EvoForm.bounce, (e, m) {
      all = m;
      for (final s in e.shots) {
        if (s.bounces > jumped) jumped = s.bounces;
      }
    });
    expect(jumped, greaterThan(0));
    expect(all, contains(MarkKind.hop));
  });

  test('Crater leaves a burning patch where the lob bursts', () {
    var patch = false;
    run(WeaponKind.emberpick, EvoForm.crater, (e, _) {
      patch |= e.shots.any((s) => s.kind == ShotKind.zone && s.form == EvoForm.crater);
    });
    expect(patch, isTrue);
  });

  test('Cluster scatters small bombs', () {
    var small = false;
    run(WeaponKind.emberpick, EvoForm.cluster, (e, _) {
      small |= e.shots.any((s) => s.kind == ShotKind.lob && s.form == null);
    });
    expect(small, isTrue);
  });

  test('Quake shakes the ground a second time', () {
    late List<int> all;
    run(WeaponKind.bomb, EvoForm.quake, (e, m) => all = m);
    expect(all, contains(MarkKind.slam));
  });

  test('Escort walks the patch with its hero', () {
    var moved = false;
    run(WeaponKind.grimoire, EvoForm.follow, (e, _) {
      final p = e.players['h']!;
      for (final s in e.shots.where((s) => s.kind == ShotKind.zone && s.age > 1)) {
        moved |= (s.x - p.x - s.vx).abs() + (s.y - p.y - s.vy).abs() < 30;
      }
    });
    expect(moved, isTrue);
  });

  test('Detonate blows the patch up when it ends', () {
    late List<int> all;
    run(WeaponKind.grimoire, EvoForm.detonate, (e, m) => all = m, seconds: 6);
    expect(all, contains(MarkKind.mineBlast));
  });

  test('Implode sends a second ring that closes in', () {
    late List<int> all;
    run(WeaponKind.hammer, EvoForm.implode, (e, m) => all = m);
    expect(all, contains(MarkKind.implode));
  });

  test('Wave throws the cut forward', () {
    var flew = false;
    run(WeaponKind.blade, EvoForm.wave, (e, _) {
      flew |= e.shots.any((s) => s.kind == ShotKind.wave);
    }, seconds: 2);
    expect(flew, isTrue);
  });

  test('Combo makes every third swing huge', () {
    late SurvivorEngine eng;
    late List<int> all;
    run(WeaponKind.blade, EvoForm.combo, (e, m) {
      eng = e;
      all = m;
    });
    expect(eng.players['h']!.swings[WeaponKind.blade], greaterThanOrEqualTo(3));
    expect(all, contains(MarkKind.bigCut));
  });

  test('the form reaches the clients with each shot', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 5);
    final p = e.players['h']!;
    p.weapons
      ..clear()
      ..[WeaponKind.kunai] = SurvivorCatalog.evoLevel;
    p.evoAxis[WeaponKind.kunai] = 'bounce';
    e.foes.add(SFoe(900, 0, p.x + 300, p.y, 1e6));
    ViewShot? got;
    for (var i = 0; i < 60 && got == null; i++) {
      e.step(1 / 30);
      final v = SurvivorView.fromJson(e.toSnapshot());
      got = v.shots.where((s) => s.form != null).firstOrNull;
    }
    expect(got?.form, EvoForm.bounce);
    expect(got?.weapon, WeaponKind.kunai.index);
  });
}
