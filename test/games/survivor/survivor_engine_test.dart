import 'dart:math' as math;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:echos_del_tiempo/games/survivor/data/survivor_save.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_achievements.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_view.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs [seconds] of simulation at 60 fps; with [autoPick] every
/// level-up is taken at once (the run waits for picks, § 13.7).
void run(SurvivorEngine e, double seconds,
    {void Function()? each, bool autoPick = true}) {
  final frames = (seconds * 60).round();
  for (var i = 0; i < frames; i++) {
    each?.call();
    if (autoPick) {
      for (final p in e.players.values) {
        while (p.pendingPicks > 0 && p.offer.isNotEmpty) {
          e.pick(p.id, 0);
        }
      }
    }
    e.step(1 / 60);
  }
}

void main() {
  test('every sprite id exists in the manifest (no new art)', () {
    final manifest = File('assets/sprites/sprite_manifest.yaml')
        .readAsStringSync();
    for (final h in SurvivorCatalog.heroes) {
      expect(manifest, contains('\n  ${h.id}:'), reason: h.id);
    }
    for (final f in SurvivorCatalog.foes) {
      expect(manifest, contains('\n  ${f.id}:'), reason: f.id);
    }
    for (final w in WeaponKind.values) {
      expect(manifest, contains('\n  ${w.sprite}:'), reason: w.sprite);
    }
    for (final p in PassiveKind.values) {
      expect(manifest, contains('\n  ${p.sprite}:'), reason: p.sprite);
    }
    for (final p in MetaPerk.values) {
      expect(manifest, contains('\n  ${p.sprite}:'), reason: p.sprite);
    }
  });

  test('a standing hero kills foes, levels up and gets an offer', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    run(e, 40, each: () => e.setInput('h', 0.3, 0), autoPick: false);
    expect(e.players['h']!.kills, greaterThan(5));
    expect(e.level, greaterThan(1));
    final p = e.players['h']!;
    expect(p.pendingPicks + p.weapons.length + p.passives.length,
        greaterThan(1));
    if (p.pendingPicks > 0) {
      expect(p.offer, isNotEmpty);
      final before = p.pendingPicks;
      e.pick('h', 0);
      expect(p.pendingPicks, before - 1);
    }
  });

  test('every weapon fires and hurts', () {
    for (final w in WeaponKind.values) {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('maga')});
      e.players['h']!.weapons
        ..clear()
        ..[w] = 5;
      run(e, 30, each: () => e.setInput('h', 0, 0.2));
      expect(e.players['h']!.kills, greaterThan(0), reason: w.name);
    }
  });

  test('a fallen hero is revived by standing next to it', () {
    final e = SurvivorEngine(heroes: {
      'h': const PlayerSetup('paladin'),
      'p1': const PlayerSetup('maga'),
    });
    final a = e.players['h']!, b = e.players['p1']!;
    b
      ..hp = 0
      ..downed = true;
    a
      ..x = b.x
      ..y = b.y;
    run(e, SurvivorCatalog.reviveSeconds + 0.5);
    expect(b.downed, isFalse);
    expect(b.hp, greaterThan(0));
  });

  test('all heroes down = defeat; killing the final boss = victory', () {
    final lose = SurvivorEngine(heroes: {'h': const PlayerSetup('maga')});
    lose.players['h']!
      ..hp = 0
      ..downed = true;
    lose.step(0.016);
    expect(lose.status, RunStatus.defeat);

    final win = SurvivorEngine(heroes: {'h': const PlayerSetup('maga')});
    win.time = SurvivorCatalog.runSeconds - 0.01;
    win.players['h']!.hp = 1e9;
    win.step(0.05);
    expect(win.finalSpawned, isTrue);
    expect(win.status, RunStatus.running, reason: 'dawn alone does not win');
    final boss =
        win.foes.firstWhere((f) => f.def.id == win.mapDef.finalBoss);
    boss
      ..hp = 0
      ..lastHit = 'h';
    win.step(0.016);
    expect(win.status, RunStatus.victory);
  });

  test('bosses come on schedule and leave a chest for everyone', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    e.time = 119.99;
    e.players['h']!.hp = 1e9;
    e.step(0.05);
    final boss = e.foes.firstWhere((f) => f.def.boss);
    expect(boss.def.id, e.mapDef.bosses[120]);
    boss.hp = 0;
    final before = e.players['h']!.pendingPicks;
    e.step(0.016);
    expect(e.bossesKilled, 1);
    expect(e.players['h']!.pendingPicks, before + 1);
  });

  test('two elements on one foe make a combo', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('maga')});
    final p = e.players['h']!;
    p.weapons
      ..clear()
      ..[WeaponKind.prism] = 5;
    e.foes.add(SFoe(999, SurvivorCatalog.foeIndex('golemMagma'), p.x + 60,
        p.y, 1e6));
    run(e, 4, each: () => p.hp = 1e9);
    expect(e.combos, greaterThan(0));
  });

  test('an evolved weapon never sets off combos with itself '
      'and its fusion never holds a boss', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    final p = e.players['h']!;
    p.weapons
      ..clear()
      ..[WeaponKind.daggers] = SurvivorCatalog.evoLevel;
    final boss = SFoe(999, SurvivorCatalog.foeIndex('reyLimo'), p.x + 50,
        p.y, 1e6);
    e.foes
      ..clear()
      ..add(boss);
    var frozenTime = 0.0;
    run(e, 6, each: () {
      p.hp = 1e9;
      e.foes.removeWhere((f) => f != boss);
      if (boss.frozen > 0) frozenTime += 1 / 60;
    });
    expect(e.combos, 0);
    // § 13.23: shock + frost fuse into Crystal, which may freeze, but a
    // boss shakes it off fast.
    expect(frozenTime, lessThan(2));
  });

  test('a boss is never held frozen for long', () {
    final e = SurvivorEngine(heroes: {
      'h': const PlayerSetup('maga'),
      'p1': const PlayerSetup('maga'),
    });
    final a = e.players['h']!, b = e.players['p1']!;
    a.weapons
      ..clear()
      ..[WeaponKind.prism] = SurvivorCatalog.evoLevel;
    b.weapons
      ..clear()
      ..[WeaponKind.daggers] = SurvivorCatalog.evoLevel;
    b.x = a.x;
    b.y = a.y;
    final boss = SFoe(999, SurvivorCatalog.foeIndex('reyLimo'), a.x + 50,
        a.y, 1e6);
    e.foes
      ..clear()
      ..add(boss);
    var frozenTime = 0.0;
    run(e, 10, each: () {
      a.hp = b.hp = 1e9;
      e.foes.removeWhere((f) => f != boss);
      if (boss.frozen > 0) frozenTime += 1 / 60;
    });
    // Two players' elements still combo, but the boss keeps moving.
    expect(e.combos, greaterThan(0));
    expect(e.combos, lessThanOrEqualTo(10 * 2 + 1));
    expect(frozenTime, lessThan(3));
  });

  test('a maxed weapon with its partner passive maxed offers an evolution', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    final p = e.players['h']!;
    p.weapons[WeaponKind.blade] = SurvivorCatalog.maxWeaponLevel;
    p.passives[WeaponKind.blade.partner] = SurvivorCatalog.maxLevel;
    p.pendingPicks = 1;
    e.reroll('h'); // no rerolls: nothing changes
    p.offer = const [];
    e.players['h']!.pendingPicks = 0;
    // Level up by gems.
    e.gems.add((p.x, p.y, 999));
    e.step(0.016);
    // § 13.23: first the weapon picks its element, then its axis.
    expect(p.offer, contains('a:blade:frost'));
    e.pick('h', p.offer.indexOf('a:blade:frost'));
    expect(p.affinity[WeaponKind.blade], Element.frost);
    if (p.offer.isEmpty || p.pendingPicks == 0) {
      p.pendingPicks = 1;
      p.offer = const [];
      e.gems.add((p.x, p.y, 999));
      e.step(0.016);
    }
    // § 13.37: a cutting weapon offers the three cutting forms.
    expect(p.offer, [
      'e:blade:spin',
      'e:blade:wave',
      'e:blade:combo',
      SurvivorEngine.evolveLater,
    ]);
    e.pick('h', p.offer.indexOf('e:blade:wave'));
    expect(p.weapons[WeaponKind.blade], SurvivorCatalog.evoLevel);
    expect(p.evoAxis[WeaponKind.blade], 'wave');
    expect(p.formOf(WeaponKind.blade), EvoForm.wave);
  });

  test('life steal is a fifth affinity that keeps the element and heals', () {
    double after(bool steal) {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 3);
      final p = e.players['h']!;
      p.weapons[WeaponKind.blade] = SurvivorCatalog.affinityLevel;
      p.pendingPicks = 1;
      p.offer = const [];
      e.gems.add((p.x, p.y, 999));
      e.step(0.016);
      expect(p.offer, hasLength(5));
      expect(p.offer.last, 'a:blade:leech');
      e.pick('h', steal ? 4 : 0);
      p.pendingPicks = 0;
      p.offer = const [];
      if (steal) {
        expect(p.leech, contains(WeaponKind.blade));
        expect(p.affinity, isNot(contains(WeaponKind.blade)));
        expect(SurvivorView.fromJson(e.toSnapshot()).hero('h')!.leeches('blade'), isTrue);
      }
      final f = SFoe(900, 0, p.x + 40, p.y, 1e6);
      e.foes
        ..clear()
        ..add(f);
      p.hp = p.maxHp / 2;
      for (var i = 0; i < 180; i++) {
        p.inX = 1;
        f.x = p.x + 40;
        f.y = p.y;
        e.step(1 / 60);
      }
      return p.hp;
    }

    final plain = after(false), steal = after(true);
    expect(steal, greaterThan(plain));
  });

  group('affinity ranks (§ 13.26)', () {
    test('grow with the weapon level and with weapons sharing them', () {
      expect(SurvivorCatalog.affinityRank(4, 1), 0);
      expect(SurvivorCatalog.affinityRank(5, 1), 1);
      expect(SurvivorCatalog.affinityRank(8, 1), 4);
      expect(SurvivorCatalog.affinityRank(SurvivorCatalog.evoLevel, 1), 5);
      expect(SurvivorCatalog.affinityRank(5, 2), 2);
      expect(SurvivorCatalog.affinityRank(SurvivorCatalog.evoLevel, 3),
          SurvivorCatalog.maxRank);
      expect(SurvivorCatalog.leechPct(5), greaterThan(SurvivorCatalog.leechPct(1)));
      expect(SurvivorCatalog.leechCapPct(5),
          greaterThan(SurvivorCatalog.leechCapPct(1)));

      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons
        ..clear()
        ..[WeaponKind.blade] = 7
        ..[WeaponKind.wand] = 5;
      p.affinity[WeaponKind.blade] = Element.frost;
      expect(p.rank(WeaponKind.blade), 3);
      p.affinity[WeaponKind.wand] = Element.frost;
      expect(p.rank(WeaponKind.blade), 4);
      expect(p.rank(WeaponKind.wand), 2);
      final view = SurvivorView.fromJson(e.toSnapshot()).hero('h')!;
      expect(view.rank('blade'), 4);
      expect(view.rank('blade', level: 8), 5);
    });

    test('a ranked fire burns harder and ranked frost freezes and bites', () {
      double burnLeft(int level, Element el) {
        final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 5);
        final p = e.players['h']!;
        p.weapons
          ..clear()
          ..[WeaponKind.blade] = level;
        p.affinity[WeaponKind.blade] = el;
        final f = SFoe(901, 0, p.x + 2000, p.y + 2000, 1e6);
        e.foes
          ..clear()
          ..add(f);
        for (var i = 0; i < 30; i++) {
          e.debugRankedHit(f, 100, 'h', p.rank(WeaponKind.blade), el: el);
        }
        final before = f.hp;
        e.debugStatus(1);
        expect(f.has(el), isTrue);
        if (el == Element.frost && level >= SurvivorCatalog.evoLevel) {
          expect(f.frozen, greaterThan(0));
        }
        return before - f.hp;
      }

      expect(burnLeft(8, Element.fire), greaterThan(burnLeft(5, Element.fire)));
      expect(burnLeft(SurvivorCatalog.evoLevel, Element.frost),
          greaterThan(burnLeft(5, Element.frost)));
    });
  });

  group('shields, swaps and the skill tree (§ 13.27)', () {
    test('Mirror sends a foe shot back and Guard shoves without hurting', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons.clear();
      p.passives[PassiveKind.mirror] = 1;
      p.passives[PassiveKind.guard] = 1;
      e.foes.clear();
      final (sx, sy) = SurvivorEngine.shieldSpots(
          p.x, p.y, 1, SurvivorCatalog.mirrorOrbit, e.time, 0)[0];
      e.foeShots.add(SShot(ShotKind.spit, '', sx, sy, 50, 0,
          damage: 10, life: 3, radius: 6));
      final hp = p.hp;
      e.step(1 / 60);
      expect(e.foeShots.where((s) => s.life > 0), isEmpty);
      expect(e.shots.any((s) => s.owner == 'h' && s.kind == ShotKind.spit), isTrue);
      expect(p.hp, hp);
      final (gx, gy) = SurvivorEngine.shieldSpots(
          p.x, p.y, 1, SurvivorCatalog.guardOrbit, e.time, math.pi / 2)[0];
      final f = SFoe(950, 0, gx, gy, 500);
      e.foes.add(f);
      e.step(1 / 60);
      expect(f.hp, 500);
      expect(f.kx * f.kx + f.ky * f.ky, greaterThan(0));
    });

    test('full slots offer a swap; it goes out, the new one comes in at half', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 9);
      final p = e.players['h']!;
      p.weapons.clear();
      final kit = WeaponKind.values.where((w) => !w.signature).take(5).toList();
      for (final w in kit) {
        p.weapons[w] = 6;
      }
      final inn = WeaponKind.values
          .firstWhere((w) => !w.signature && !p.weapons.containsKey(w));
      p.pendingPicks = 1;
      p.offer = ['x:w:${inn.name}'];
      e.pick('h', 0);
      expect(p.pendingPicks, 1);
      expect(p.offer.last, 'back');
      expect(p.offer, hasLength(6));
      e.pick('h', 5);
      expect(p.offer, ['x:w:${inn.name}']);
      e.pick('h', 0);
      e.pick('h', 0);
      expect(p.weapons.containsKey(kit.first), isFalse);
      expect(p.weapons[inn], 3);
      expect(p.pendingPicks, 0);
    });

    test('the tree: own weapon starts higher, ability swaps, trait steps', () {
      final e = SurvivorEngine(heroes: {
        'h': const PlayerSetup('paladin', meta: {
          't:drill': 1,
          't:altA': 1,
          'act:dash': 1,
          't:traitI': 1,
          't:traitII': 1,
        }),
        'o': const PlayerSetup('paladin'),
      });
      final p = e.players['h']!, o = e.players['o']!;
      expect(p.weapons[p.def.weapon], 2);
      expect(p.active, ActiveKind.dash);
      expect(o.active, ActiveKind.aegis);
      expect(p.maxHp, closeTo(o.maxHp * 1.2, 0.01));
      final view = SurvivorView.fromJson(e.toSnapshot()).hero('h')!;
      expect(view.active, ActiveKind.dash);
    });

    test('the save keeps the tree and the equipped ability', () {
      final s = SurvivorSave(
          essence: 5000, heroes: {'maga'}, mastery: {'maga': 1 << 20});
      expect(s.buyNode('maga', TreeNode.altB), isFalse);
      expect(s.buyNode('maga', TreeNode.altA), isTrue);
      // § 13.31: the minor node between the rows opens the next one.
      expect(s.buyNode('maga', TreeNode.altB), isFalse);
      expect(s.buyNode('maga', TreeNode.focus), isTrue);
      expect(s.buyNode('maga', TreeNode.altB), isTrue);
      s.actives['maga'] = ActiveKind.storm.name;
      s.heroId = 'maga';
      final back = SurvivorSave.fromJson(
          jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect(back.hasNode('maga', TreeNode.altA), isTrue);
      expect(back.activeOf('maga'), ActiveKind.storm);
      expect(back.runMeta()['act:storm'], 1);
      expect(parseMeta(back.runMeta())['t:altA'], 1);
    });
  });

  group('heroes of their own (§ 13.33)', () {
    const kind = 0;
    test('mastery grows with runs and opens the higher rows', () {
      final s = SurvivorSave(essence: 1 << 30);
      expect(s.masteryLevel('guerrero'), 0);
      s.buyNode('guerrero', TreeNode.edge);
      expect(s.canBuyNode('guerrero', TreeNode.sharpen), isFalse);
      s.recordRun(kills: 900, seconds: 900, bosses: 2, victory: true);
      expect(s.masteryLevel('guerrero'), greaterThanOrEqualTo(1));
      expect(s.canBuyNode('guerrero', TreeNode.sharpen), isTrue);
      expect(s.canBuyNode('guerrero', TreeNode.capstone), isFalse);
      // An old save keeps what it bought within reach.
      final old = SurvivorSave.fromJson({
        'tree': {'guerrero': ['edge', 'sharpen', 'drill', 'tempo', 'heavy']},
      });
      expect(old.masteryLevel('guerrero'), TreeNode.heavy.needMastery);
      final back = SurvivorSave.fromJson(
          jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect(back.masteryXp('guerrero'), s.masteryXp('guerrero'));
    });

    test('Streak: kills in a row hit harder; a blow breaks it', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons.clear();
      for (var i = 0; i < 10; i++) {
        e.foes.add(SFoe(900 + i, kind, p.x + 400, p.y, 0)..lastHit = 'h');
      }
      e.step(1 / 60);
      e.step(1 / 60);
      expect(p.streak, 10);
      expect(p.stepMul, closeTo(1.2, 1e-6));
      e.debugHurt('h', 5);
      expect(p.streak, 0);
    });

    test('Channel: still builds power, moving spends it', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('maga')});
      final p = e.players['h']!;
      run(e, 5, each: () => p.hp = 1e9);
      expect(p.channel, 1);
      expect(p.stepMul, closeTo(2, 1e-6));
      e.setInput('h', 1, 0);
      run(e, 1, each: () => p.hp = 1e9);
      expect(p.channel, lessThan(0.5));
    });

    test('Oath: foes near the Paladin go for it; allies near take less', () {
      final e = SurvivorEngine(heroes: {
        'pal': const PlayerSetup('paladin'),
        'ally': const PlayerSetup('guerrero'),
        'far': const PlayerSetup('guerrero'),
      });
      final pal = e.players['pal']!, ally = e.players['ally']!,
          far = e.players['far']!;
      ally
        ..x = pal.x + 60
        ..y = pal.y;
      far
        ..x = pal.x + 2000
        ..y = pal.y;
      final f = SFoe(901, kind, ally.x + 20, ally.y, 1e6)..frozen = 0;
      e.foes.add(f);
      e.step(1 / 60);
      // It faced the Paladin, not the ally right next to it.
      expect(f.fx, lessThan(0));
      final a0 = ally.hp, f0 = far.hp;
      e.debugHurt('ally', 40);
      e.debugHurt('far', 40);
      expect(a0 - ally.hp, lessThan((f0 - far.hp) * 0.9));
    });

    test('Marksman: picks its weapon and aims it with the mouse', () {
      final s = SurvivorSave(heroes: {'tirador'})
        ..heroId = 'tirador'
        ..stats[Stat.combos] = 99999;
      s.startWeapon['tirador'] = 'rifle';
      final meta = parseMeta(s.runMeta());
      expect(meta['sw:rifle'], 1);
      final e = SurvivorEngine(heroes: {'h': PlayerSetup('tirador', meta: meta)});
      final p = e.players['h']!;
      expect(p.weapons.keys, [WeaponKind.rifle]);
      expect(p.mainWeapon, WeaponKind.rifle);
      // A foe to the right, the mouse pointing left: the left one is hit.
      final right = SFoe(901, kind, p.x + 120, p.y, 1e6)..frozen = 99;
      final left = SFoe(902, kind, p.x - 300, p.y, 1e6)..frozen = 99;
      e.foes.addAll([right, left]);
      e.setAim('h', -1, 0);
      run(e, 3, each: () => p.hp = 1e9);
      expect(left.hp, lessThan(1e6));
      expect(right.hp, 1e6);
    });
  });

  group('heroes of their own, part 2 (§ 13.34)', () {
    const kind = 0;
    test('Blood: life drains without kills, never below 1; a kill stops it', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero_berserker')});
      final p = e.players['h']!..weapons.clear();
      final full = p.maxHp;
      p.hp = full;
      for (var i = 0; i < 60 * 4; i++) {
        e.foes.clear();
        e.step(1 / 60);
      }
      expect(p.hp, lessThan(full));
      p.hp = 1;
      for (var i = 0; i < 60; i++) {
        e.foes.clear();
        e.step(1 / 60);
      }
      expect(p.hp, greaterThanOrEqualTo(1));
      e.foes.add(SFoe(901, kind, p.x + 400, p.y, 0)..lastHit = 'h');
      e.step(1 / 60);
      e.step(1 / 60);
      expect(p.bloodIdle, lessThan(0.1));
    });

    test('Reaction: combos bring the ability closer and leave a field', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('maga_elementalista')});
      final p = e.players['h']!..activeCd = 10;
      final f = SFoe(901, kind, p.x + 300, p.y, 1e6)..frozen = 99;
      final near = SFoe(902, kind, p.x + 330, p.y, 1e6)..frozen = 99;
      e.foes.addAll([f, near]);
      e.debugCombo(f, Element.fire, Element.frost, p);
      expect(p.activeCd, lessThanOrEqualTo(9));
      final before = near.hp;
      for (var i = 0; i < 90; i++) {
        p.hp = 1e9;
        e.step(1 / 60);
      }
      expect(near.hp, lessThan(before));
    });

    test('Trapper and Engineer keep their mines and turrets for a click', () {
      final e = SurvivorEngine(heroes: {
        't': const PlayerSetup('tirador_trampero'),
        'g': const PlayerSetup('tirador_francotirador'),
      });
      final t = e.players['t']!, g = e.players['g']!;
      run(e, 12, each: () {
        t.hp = g.hp = 1e9;
      });
      expect(e.shots.where((s) => s.kind == ShotKind.mine && s.owner == 't'), isEmpty);
      expect(e.pets.where((m) => m.owner == 'g' && m.turret), isEmpty);
      expect(t.charges, SurvivorCatalog.chargeCap);
      expect(g.charges, SurvivorCatalog.chargeCap);
      e.place('t', 2000, 0);
      final m = e.shots.lastWhere((s) => s.kind == ShotKind.mine && s.owner == 't');
      expect(m.x - t.x, closeTo(SurvivorCatalog.placeReach, 40));
      e.place('g', 0, -100);
      final tur = e.pets.lastWhere((m) => m.owner == 'g' && m.turret);
      expect(tur.y - g.y, closeTo(-100, 20));
      expect(t.charges, SurvivorCatalog.chargeCap - 1);
    });

    test("no hero is ever offered another hero's own weapon (§ 13.35)", () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      for (var i = 0; i < 400; i++) {
        for (final w in p.offer) {
          final k = WeaponKind.byName(w.split(':').last);
          if (k == null) continue;
          expect(k == WeaponKind.blade || !SurvivorCatalog.signatureWeapons.contains(k),
              isTrue, reason: w);
        }
        p.offer = e.debugRollOffer(p);
      }
    });

    test('Souls: kills feed the minions; the horde spends them', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('maga_nigromante')});
      final p = e.players['h']!..weapons.clear();
      for (var i = 0; i < 12; i++) {
        e.foes.add(SFoe(900 + i, kind, p.x + 400, p.y, 0)..lastHit = 'h');
      }
      e.step(1 / 60);
      e.step(1 / 60);
      expect(p.souls, 12);
      p.activeCd = 0;
      e.useActive('h');
      expect(p.souls, 0);
      expect(p.hordeSouls, 12);
    });
  });

  group('online feel, potions and a bigger tree (§ 13.31)', () {
    test('second chance: up on SPACE, or on its own when all are down', () {
      final e = SurvivorEngine(heroes: {
        'a': const PlayerSetup('guerrero', meta: {'revival': 2}),
        'b': const PlayerSetup('guerrero'),
      });
      final a = e.players['a']!, b = e.players['b']!;
      e.debugHurt('a', 1e6);
      expect(a.downed, isTrue);
      expect(a.revives, 2);
      e.useActive('a');
      expect(a.downed, isFalse);
      expect(a.hp, closeTo(a.maxHp * 0.5, 1e-6));
      expect(a.revives, 1);
      // Everyone down: the one left uses it alone, the run goes on.
      a.invuln = 0;
      e.debugHurt('a', 1e6);
      e.debugHurt('b', 1e6);
      e.step(1 / 60);
      expect(a.downed, isFalse);
      expect(a.revives, 0);
      expect(e.status, RunStatus.running);
      a.invuln = 0;
      e.debugHurt('a', 1e6);
      e.step(1 / 60);
      expect(e.status, RunStatus.defeat);
      expect(b.downed, isTrue);
    });

    test('bosses travel in every snapshot, however far', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      final boss = SurvivorCatalog.foeIndex('reyLimo');
      e.foes.add(SFoe(7777, boss, p.x + 3000, p.y + 3000, 1000));
      e.foes.add(SFoe(7778, 0, p.x + 3000, p.y + 3000, 10));
      final v = SurvivorView.fromJson(
          jsonDecode(jsonEncode(e.toSnapshot(viewX: p.x, viewY: p.y)))
              as Map<String, Object?>);
      expect(v.foes.map((f) => f.uid), contains(7777));
      expect(v.foes.map((f) => f.uid), isNot(contains(7778)));
    });

    test('potions show up, heal whoever needs one, wait for the full', () {
      final e = SurvivorEngine(
          heroes: {'a': const PlayerSetup('guerrero'), 'b': const PlayerSetup('guerrero')});
      final a = e.players['a']!, b = e.players['b']!;
      run(e, SurvivorCatalog.potionEvery / 2 + 1, each: () {
        a.hp = a.maxHp;
        b.hp = b.maxHp;
        e.foes.clear();
      });
      expect(e.potions, isNotEmpty);
      final (x, y) = e.potions.first;
      // Full life walks over it.
      a
        ..x = x
        ..y = y;
      e.step(1 / 60);
      expect(e.potions, contains((x, y)));
      // Hurt, it drinks it; the other one doesn't heal.
      a.hp = a.maxHp * 0.3;
      b.hp = b.maxHp * 0.3;
      e.step(1 / 60);
      expect(e.potions, isNot(contains((x, y))));
      expect(a.hp, greaterThan(a.maxHp * 0.6));
      expect(b.hp, lessThan(b.maxHp * 0.35));
      final v = SurvivorView.fromJson(
          jsonDecode(jsonEncode(e.toSnapshot())) as Map<String, Object?>);
      expect(v.potions.length, e.potions.length);
    });

    test('minor nodes rank up to five, cost more, travel and save', () {
      final s = SurvivorSave(essence: 1 << 30, mastery: {'guerrero': 1 << 20});
      expect(s.canBuyNode('guerrero', TreeNode.sharpen), isFalse);
      s.buyNode('guerrero', TreeNode.edge);
      var spent = s.essence;
      for (var i = 0; i < 6; i++) {
        s.buyNode('guerrero', TreeNode.sharpen);
      }
      spent -= s.essence;
      expect(s.nodeRank('guerrero', TreeNode.sharpen), 5);
      expect(spent, TreeNode.minorCosts[0] * (1 + 2 + 3 + 4 + 5));
      // The next row opens with the minor node below it.
      expect(s.nodeOpen('guerrero', TreeNode.drill), isTrue);
      expect(s.runMeta()['t:sharpen'], 5);
      final back = SurvivorSave.fromJson(
          jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect(back.nodeRank('guerrero', TreeNode.sharpen), 5);
      expect(parseMeta({'t:sharpen': 5})['t:sharpen'], 5);
      // And it hits harder.
      final e = SurvivorEngine(heroes: {
        'h': const PlayerSetup('guerrero', meta: {'t:vigor': 4}),
      });
      final plain = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      expect(e.players['h']!.maxHp,
          closeTo(plain.players['h']!.maxHp * 1.2, 1e-6));
    });
  });

  group('a deeper tree and a bigger Altar (§ 13.28)', () {
    test('choice rows: both can be bought, one is on', () {
      final s = SurvivorSave(
          essence: 100000, heroes: {'maga'}, mastery: {'maga': 1 << 20})
        ..heroId = 'maga';
      expect(s.buyNode('maga', TreeNode.heavy), isFalse);
      expect(s.buyNode('maga', TreeNode.edge), isTrue);
      expect(s.buyNode('maga', TreeNode.sharpen), isTrue);
      expect(s.buyNode('maga', TreeNode.drill), isTrue);
      expect(s.buyNode('maga', TreeNode.tempo), isTrue);
      expect(s.buyNode('maga', TreeNode.heavy), isTrue);
      expect(s.buyNode('maga', TreeNode.swift), isTrue);
      expect(s.nodeOn('maga', TreeNode.swift), isTrue);
      expect(s.nodeOn('maga', TreeNode.heavy), isFalse);
      expect(s.runMeta().containsKey('t:heavy'), isFalse);
      s.pickNode('maga', TreeNode.heavy);
      expect(s.runMeta()['t:heavy'], 1);
      expect(s.runMeta().containsKey('t:swift'), isFalse);
      // The minor node after it opens with either option, and then the
      // next row (§ 13.31).
      expect(s.canBuyNode('maga', TreeNode.signature), isFalse);
      expect(s.buyNode('maga', TreeNode.fury), isTrue);
      expect(s.canBuyNode('maga', TreeNode.signature), isTrue);
      expect(TreeNode.signature.cost, greaterThan(TreeNode.heavy.cost));
      final back = SurvivorSave.fromJson(
          jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
      expect(back.nodeOn('maga', TreeNode.heavy), isTrue);
      expect(back.nodeOn('maga', TreeNode.swift), isFalse);
    });

    test('heavy blow strikes slower, glass and stone trade life', () {
      final e = SurvivorEngine(heroes: {
        'h': const PlayerSetup('guerrero', meta: {'t:heavy': 1, 't:glass': 1}),
        'o': const PlayerSetup('guerrero', meta: {'t:stone': 1}),
        'n': const PlayerSetup('guerrero'),
      });
      e.step(0.016);
      final h = e.players['h']!, o = e.players['o']!, n = e.players['n']!;
      final w = n.def.weapon;
      expect(h.cooldowns[w]!, closeTo(n.cooldowns[w]! * 1.3, 0.03));
      expect(h.maxHp, closeTo(n.maxHp * 0.75, 0.01));
      expect(h.might, closeTo(n.might * 1.35, 0.01));
      expect(o.maxHp, closeTo(n.maxHp * 1.4, 0.01));
      expect(o.speed, lessThan(n.speed));
    });

    test('double charge stores a second use', () {
      final e = SurvivorEngine(heroes: {
        'h': const PlayerSetup('guerrero', meta: {'t:twice': 1}),
      });
      final p = e.players['h']!;
      e.step(0.016);
      expect(p.spare, isTrue);
      p.activeCd = 0;
      e.useActive('h');
      expect(p.activeCd, greaterThan(0));
      expect(p.spare, isTrue);
      e.useActive('h');
      expect(p.spare, isFalse);
      final cd = p.activeCd;
      e.useActive('h');
      expect(p.activeCd, cd);
    });

    test('barrier blocks a blow, then waits', () {
      final e = SurvivorEngine(heroes: {
        'h': const PlayerSetup('guerrero', meta: {'barrier': 3}),
      });
      final p = e.players['h']!;
      final hp = p.hp;
      e.debugHurt('h', 30);
      expect(p.hp, hp);
      p.invuln = 0;
      e.debugHurt('h', 30);
      expect(p.hp, lessThan(hp));
      expect(p.barrierCd, closeTo(15, 0.01));
    });

    test('insight shows a fourth card; head start opens with picks', () {
      final e = SurvivorEngine(heroes: {
        'h': const PlayerSetup('guerrero', meta: {'insight': 1, 'headstart': 2}),
      });
      final p = e.players['h']!;
      expect(p.pendingPicks, 2);
      expect(p.offer.length, 4);
    });

    test('soloist: +15% per empty slot, weapons still offered, pass', () {
      final e = SurvivorEngine(heroes: {
        'h': const PlayerSetup('guerrero', meta: {'t:lone': 1, 'arsenal': 1}),
      });
      final p = e.players['h']!;
      expect(p.weapons.length, 1);
      final empty = p.maxWeapons - 1;
      expect(SurvivorEngine.loneBonus(p),
          closeTo(SurvivorCatalog.loneEach * empty, 1e-9));
      // Weapons do show up; taking one costs 15%.
      var saw = false;
      for (var i = 0; i < 30 && !saw; i++) {
        p.offer = const [];
        p.pendingPicks = 1;
        e.gems.add((p.x, p.y, 999));
        e.step(1 / 60);
        saw = p.offer.any((o) => o.startsWith('w:') && o != 'w:${p.def.weapon.name}');
        p.pendingPicks = 0;
      }
      expect(saw, isTrue);
      p.weapons[WeaponKind.rifle] = 1;
      expect(SurvivorEngine.loneBonus(p),
          closeTo(SurvivorCatalog.loneEach * (empty - 1), 1e-9));
      // Passing takes nothing and spends the pick.
      p.weapons.remove(WeaponKind.rifle);
      p.pendingPicks = 1;
      p.offer = ['w:${p.def.weapon.name}', 'p:might', 'p:armor'];
      final before = Map.of(p.weapons);
      e.pick('h', SurvivorEngine.passIndex);
      expect(p.pendingPicks, 0);
      expect(p.weapons, before);
      // Affinity choices can't be passed.
      expect(SurvivorEngine.canPass(['a:blade:fire', 'a:blade:frost']), isFalse);
    });

    test('ten Altar perks in each subtab', () {
      for (var t = 0; t < 3; t++) {
        expect(MetaPerk.values.where((p) => p.tab == t).length, 10);
      }
    });
  });

  group('everything maxed (§ 13.24)', () {
    SurvivorEngine maxed() {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons.clear();
      for (final w in WeaponKind.values.where((w) => !w.signature).take(5)) {
        p.weapons[w] = SurvivorCatalog.evoLevel;
      }
      for (final k in PassiveKind.values.take(4)) {
        p.passives[k] = SurvivorCatalog.maxLevel;
      }
      return e;
    }

    test('no evolution while the partner passive is not maxed', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons[WeaponKind.blade] = SurvivorCatalog.maxWeaponLevel;
      p.affinity[WeaponKind.blade] = Element.fire;
      p.passives[WeaponKind.blade.partner] = SurvivorCatalog.maxLevel - 1;
      p.pendingPicks = 1;
      e.gems.add((p.x, p.y, 999));
      e.step(0.016);
      expect(p.offer.where((o) => o.startsWith('e:')), isEmpty);
    });

    test('offers a potion to keep, overflow damage or a heal', () {
      final e = maxed();
      final p = e.players['h']!;
      e.gems.add((p.x, p.y, 999));
      e.step(0.016);
      expect(p.offer.take(3), ['potion', 'surge', 'heal']);
      // § 13.27: full slots still show something to swap in.
      expect(p.offer.skip(3).every((o) => o.startsWith('x:')), isTrue);
      final before = p.might;
      e.pick('h', 1);
      expect(p.surge, 1);
      expect(p.might, closeTo(before * (1 + SurvivorCatalog.surgeStep), 1e-9));
    });

    test('a kept potion waits for Q and heals then', () {
      final e = maxed();
      final p = e.players['h']!;
      for (var i = 0; i < SurvivorCatalog.maxPotions; i++) {
        p.pendingPicks = 1;
        p.offer = const ['potion', 'surge', 'heal'];
        e.pick('h', 0);
      }
      expect(p.potions, SurvivorCatalog.maxPotions);
      // Full of potions: it is not offered any more.
      p.pendingPicks = 0;
      p.offer = const [];
      e.gems.add((p.x, p.y, 999));
      e.step(0.016);
      expect(p.offer.take(2), ['surge', 'heal']);
      p.hp = p.maxHp;
      e.drinkPotion('h'); // full life: kept
      expect(p.potions, SurvivorCatalog.maxPotions);
      p.hp = p.maxHp * 0.2;
      e.drinkPotion('h');
      expect(p.potions, SurvivorCatalog.maxPotions - 1);
      expect(p.hp, closeTo(p.maxHp * (0.2 + SurvivorCatalog.potionHeal), 1e-6));
      expect(SurvivorView.fromJson(e.toSnapshot()).hero('h')!.potions,
          SurvivorCatalog.maxPotions - 1);
    });
  });

  group('phase 2: challenge (§ 13.21)', () {
    SFoe lone(SurvivorEngine e, String id, double dx, {bool elite = false}) {
      final p = e.players.values.first;
      final f = SFoe(900, SurvivorCatalog.foeIndex(id), p.x + dx, p.y, 1e6,
          elite: elite);
      if (f.def.boss) f.brain = BossBrain(SurvivorCatalog.bossKit(f.def.id));
      e.foes
        ..clear()
        ..add(f);
      return f;
    }

    test('every foe has a role and every boss a kit', () {
      final roles = {for (final f in SurvivorCatalog.foes) if (!f.boss) f.role};
      expect(roles, containsAll(FoeRole.values));
      for (final f in SurvivorCatalog.foes.where((f) => f.boss)) {
        expect(SurvivorCatalog.bossKits, contains(f.id), reason: f.id);
      }
    });

    test('a shooter warns, then spits a shot that hurts heroes', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons.clear();
      final f = lone(e, 'esqueleto', 200);
      var aimed = false, spat = false;
      for (var i = 0; i < 60 * 6; i++) {
        e.foes.removeWhere((x) => !identical(x, f));
        e.step(1 / 60);
        aimed |= f.aim > 0;
        spat |= e.foeShots.isNotEmpty;
      }
      expect(aimed, isTrue);
      expect(spat, isTrue);
      expect(p.hp, lessThan(p.maxHp));
    });

    test('an armored foe takes less from the front than from behind', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final f = lone(e, 'caballeroCaido', 100);
      f.fx = -1;
      f.fy = 0;
      final hp0 = f.hp;
      e.step(0); // nothing
      // Blow from the hero side (moving +x into a foe looking -x).
      e.debugHit(f, 100, 'h', 1, 0);
      final front = hp0 - f.hp;
      final hp1 = f.hp;
      e.debugHit(f, 100, 'h', -1, 0);
      final back = hp1 - f.hp;
      expect(back, greaterThan(front * 3));
    });

    test('boss altars make it immune until a hero breaks them', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons.clear();
      final b = lone(e, 'centinela', 300);
      e.bossAltars.add(SBossAltar(b.uid, p.x, p.y));
      final hp0 = b.hp;
      e.debugHit(b, 500, 'h', 1, 0);
      expect(b.hp, hp0);
      final snap = e.toSnapshot();
      final v = SurvivorView.fromJson(snap);
      expect(v.bossAltars, hasLength(1));
      expect(v.bosses[b.uid]?.immune, isTrue);
      for (var i = 0; i < 60 * 3; i++) {
        p.hp = p.maxHp;
        e.step(1 / 60);
      }
      expect(e.bossAltars, isEmpty);
      e.debugHit(b, 500, 'h', 1, 0);
      expect(b.hp, lessThan(hp0));
    });

    test('a boss runs all its attacks and the screen gets them', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, tier: 2);
      final p = e.players['h']!;
      p.weapons.clear();
      final b = lone(e, 'reyLimo', 150);
      final seen = <BossMove>{};
      var pooled = false, leapt = false;
      for (var i = 0; i < 60 * 60; i++) {
        p.hp = p.maxHp;
        e.step(1 / 60);
        if (b.brain!.move case final m?) seen.add(m);
        pooled |= e.pools.isNotEmpty;
        leapt |= b.brain!.height > 0;
      }
      expect(seen, containsAll(SurvivorCatalog.bossKit('reyLimo').moves));
      expect(pooled && leapt, isTrue);
    });

    test('weakness hurts more and resistance less', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final b = lone(e, 'reyLimo', 300);
      final kit = SurvivorCatalog.bossKit('reyLimo');
      var hp = b.hp;
      e.debugHit(b, 100, 'h', 0, 0, el: kit.weak);
      final weak = hp - b.hp;
      hp = b.hp;
      e.debugHit(b, 100, 'h', 0, 0, el: kit.resist);
      final resist = hp - b.hp;
      expect(weak, greaterThan(resist * 1.5));
    });
  });

  group('phase 3: variety (§ 13.23)', () {
    test('offers respect five weapons, four passives and banishes', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      for (final w in [
        WeaponKind.tome,
        WeaponKind.staff,
        WeaponKind.axe,
        WeaponKind.spear
      ]) {
        p.weapons[w] = 1;
      }
      for (final k in [
        PassiveKind.vitality,
        PassiveKind.agility,
        PassiveKind.might,
        PassiveKind.spirit
      ]) {
        p.passives[k] = 1;
      }
      p.banished.add('w:blade');
      for (var i = 0; i < 200; i++) {
        p.pendingPicks = 1;
        p.offer = const [];
        e.reroll('h');
        p.rerolls = 5;
        e.reroll('h');
        for (final o in p.offer) {
          final parts = o.split(':');
          if (o.startsWith('w:')) {
            expect(p.weapons.containsKey(WeaponKind.byName(parts[1])), isTrue,
                reason: o);
          }
          if (o.startsWith('p:')) {
            expect(p.passives.containsKey(PassiveKind.byName(parts[1])), isTrue,
                reason: o);
          }
          expect(o, isNot('w:blade'));
          expect(o, isNot('w:minions'));
        }
      }
      p.pendingPicks = 1;
      p.offer = const ['w:staff', 'w:axe', 'p:might'];
      e.banish('h', 0);
      expect(p.banished, contains('w:staff'));
      expect(p.offer, isNot(contains('w:staff')));
      expect(p.banishes, SurvivorCatalog.banishes - 1);
    });

    test('signature weapons never show up for other heroes', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      for (var i = 0; i < 300; i++) {
        p.pendingPicks = 1;
        p.rerolls = 1;
        e.reroll('h');
        expect(p.offer, isNot(contains('w:minions')));
        expect(p.offer, isNot(contains('w:turret')));
      }
    });

    test('the necromancer fights only with minions; the engineer plants turrets',
        () {
      for (final (hero, turret) in [
        ('maga_nigromante', false),
        ('tirador_francotirador', true)
      ]) {
        final e = SurvivorEngine(heroes: {'h': PlayerSetup(hero)});
        run(e, 30, each: () {
          e.setInput('h', 0.3, 0.1);
          // The engineer places them by hand (§ 13.34).
          e.place('h', 40, 0);
        });
        final pets = e.pets.where((m) => m.owner == 'h').toList();
        expect(pets, isNotEmpty, reason: hero);
        expect(pets.every((m) => m.turret == turret), isTrue, reason: hero);
        expect(e.players['h']!.kills, greaterThan(0), reason: hero);
        final snap = e.toSnapshot();
        final kinds = [
          for (final r in (snap['pr'] as List)) (r as List).first
        ];
        expect(
            kinds,
            contains(
                (turret ? ShotKind.turret : ShotKind.minion).index),
            reason: hero);
      }
    });

    test('conditional passives switch on', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.passives[PassiveKind.adrenaline] = 1;
      p.passives[PassiveKind.lastStand] = 1;
      final calm = p.speed;
      e.useActive('h');
      expect(p.adrenaline, greaterThan(0));
      p.hp = p.maxHp * 0.3;
      expect(p.lastStand, isTrue);
      expect(p.speed, greaterThan(calm));
    });

    test('every fusion has a name', () {
      const els = [Element.fire, Element.frost, Element.shock, Element.echo];
      final ids = {for (final a in els) for (final b in els) fusionId(a, b)};
      expect(ids, hasLength(10));
    });
  });

  test('every active ability runs and starts its cooldown', () {
    for (final h in SurvivorCatalog.heroes) {
      final e = SurvivorEngine(heroes: {'h': PlayerSetup(h.id)});
      run(e, 5, each: () => e.setInput('h', 1, 0));
      e.useActive('h');
      expect(e.players['h']!.activeCd, h.active.cooldown, reason: h.id);
      run(e, 1);
    }
  });

  test('frost nova freezes the foes around the hero', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('maga')});
    run(e, 15, each: () => e.players['h']!.hp = 1e9);
    final p = e.players['h']!;
    final near = e.foes.where((f) =>
        (f.x - p.x).abs() < 80 && (f.y - p.y).abs() < 80 && !f.def.boss);
    e.useActive('h');
    expect(near.where((f) => f.hp > 0).every((f) => f.frozen > 0), isTrue);
  });

  test('altar: arsenal adds a weapon, revival saves you once', () {
    final e = SurvivorEngine(heroes: {
      'h': const PlayerSetup('guerrero', meta: {'arsenal': 1, 'revival': 1}),
    });
    final p = e.players['h']!;
    expect(p.weapons, hasLength(2));
    expect(p.revives, 1);
    p.hp = 0.01;
    e.foes.add(SFoe(999, 0, p.x, p.y, 10));
    run(e, 1);
    expect(p.downed, isFalse);
    expect(p.revives, 0);
  });

  test('the level is a biome of the world: open start, solid tiles block', () {
    for (var m = 0; m < SurvivorCatalog.maps.length; m++) {
      final e = SurvivorEngine(
          heroes: {'h': const PlayerSetup('guerrero')}, seed: 99, map: m);
      expect(e.layout.openShare, greaterThan(0.4), reason: '$m');
      final p = e.players['h']!;
      expect(e.layout.blocked(p.x, p.y, 7), isFalse, reason: '$m');
      // Walk a long way in one direction: never ends inside a wall.
      run(e, 6, each: () {
        p.hp = 1e9;
        e.setInput('h', 1, 0.3);
      });
      expect(e.layout.blocked(p.x, p.y, 6), isFalse, reason: '$m');
    }
  });

  test('foes walk around ridges and ponds to reach the hero', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 5);
    final p = e.players['h']!..weapons.clear();
    final l = e.layout;
    // A foe on the far side of the nearest solid tile from the hero.
    double? fx, fy;
    for (var r = 40.0; r < 600 && fx == null; r += 16) {
      for (var a = 0.0; a < 6.28; a += 0.2) {
        final x = p.x + math.cos(a) * r, y = p.y + math.sin(a) * r;
        final bx = p.x + math.cos(a) * (r + 40), by = p.y + math.sin(a) * (r + 40);
        if (l.blocked(x, y, 4) && !l.blocked(bx, by, 6) &&
            l.stepsOn(l.reach, bx, by) >= 0) {
          fx = bx;
          fy = by;
          break;
        }
      }
    }
    expect(fx, isNotNull);
    final f = SFoe(990, SurvivorCatalog.foeIndex('slime'), fx!, fy!, 1e6);
    e.foes
      ..clear()
      ..add(f);
    var reached = false;
    run(e, 25, each: () {
      p.hp = 1e9;
      e.foes.removeWhere((o) => !identical(o, f));
      final dx = f.x - p.x, dy = f.y - p.y;
      if (dx * dx + dy * dy < 30 * 30) reached = true;
    });
    expect(reached, isTrue);
  });

  test('every run event starts on schedule and resolves', () {
    final seen = <int>{};
    for (var seed = 1; seed < 6; seed++) {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: seed);
      e.time = SurvivorCatalog.eventTimes.first - 0.1;
      run(e, 1, each: () => e.players['h']!.hp = 1e9);
      expect(e.event, greaterThanOrEqualTo(0), reason: 'seed $seed');
      seen.add(e.event);
      run(e, 50, each: () => e.players['h']!.hp = 1e9);
      expect(e.event, -1, reason: 'seed $seed ended');
    }
    expect(seen.length, greaterThan(1));
  });

  test('killing the treasure runner ends its event without freezing', () {
    SurvivorEngine? e;
    for (var seed = 1; seed < 80 && e == null; seed++) {
      final t = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: seed);
      t.time = SurvivorCatalog.eventTimes.first - 0.1;
      run(t, 1, each: () => t.players['h']!.hp = 1e9);
      if (t.event == RunEvent.runner) e = t;
    }
    expect(e, isNotNull);
    final g = e!;
    final runners = g.foes.where((f) => f.runner).toList();
    expect(runners, hasLength(1));
    // A second runner around (the screenshot had two) and the first one dies.
    final extra = SFoe(9999, runners.first.kind, runners.first.x + 40,
        runners.first.y, 50, elite: true)
      ..runner = true;
    g.foes.add(extra);
    final chests = g.chests.length;
    runners.first.hp = 0;
    run(g, 0.2, each: () => g.players['h']!.hp = 1e9);
    expect(g.event, -1);
    expect(g.eventsWon, 1);
    expect(g.foes.where((f) => f.runner), isEmpty);
    expect(g.chests.length, chests + 1);
    run(g, 2, each: () => g.players['h']!.hp = 1e9);
  });

  test('altar blesses, cursed chest pays three, pings reach the snapshot', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    final p = e.players['h']!..weapons.clear();
    e.event = RunEvent.altar;
    e.eventLeft = 45;
    e.altar = (p.x, p.y, 0.99);
    run(e, 0.5, each: () => p.hp = 1e9);
    expect(p.blessing, greaterThan(40));
    final before = p.pendingPicks;
    e.event = RunEvent.cursed;
    e.eventLeft = 40;
    e.cursed = (p.x, p.y);
    e.step(1 / 60);
    expect(p.pendingPicks, before + 3);
    e.ping('h', 100, 200);
    final v = SurvivorView.fromJson(e.toSnapshot());
    expect(v.marks.any((m) => m.$1 == MarkKind.ping), isTrue);
  });

  test('shots keep one id across snapshots so clients can glide them', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('tirador')}, seed: 5);
    run(e, 4, each: () => e.players['h']!.hp = 1e9);
    var a = SurvivorView.fromJson(e.toSnapshot());
    for (var i = 0; i < 300 && a.shots.length < 2; i++) {
      e.step(1 / 60);
      a = SurvivorView.fromJson(e.toSnapshot());
    }
    e.step(1 / 60);
    final b = SurvivorView.fromJson(e.toSnapshot());
    expect(a.shots, isNotEmpty);
    final ids = a.shots.map((s) => s.id).toSet();
    expect(ids.contains(0), isFalse);
    expect(ids, hasLength(a.shots.length));
    expect(b.shots.where((s) => ids.contains(s.id)), isNotEmpty);
  });

  test('locked weapons are never offered nor given by the arsenal', () {
    final locked = Achievements.lockedWeapons;
    final e = SurvivorEngine(heroes: {
      'h': PlayerSetup('guerrero', meta: const {'arsenal': 1}, locked: locked)
    });
    final p = e.players['h']!;
    for (final w in p.weapons.keys) {
      expect(locked.contains(w.name), isFalse);
    }
    for (var i = 0; i < 200; i++) {
      p.pendingPicks = 1;
      p.offer = const [];
      p.rerolls = 9;
      e.reroll('h');
      for (final o in e.players['h']!.offer) {
        if (o.startsWith('w:')) expect(locked.contains(o.substring(2)), isFalse);
      }
    }
  });

  test('vigil levels make foes tougher and pay more essence', () {
    final a = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 3);
    final b = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 3, tier: 3);
    run(a, 3, each: () => a.players['h']!.hp = 1e9);
    run(b, 3, each: () => b.players['h']!.hp = 1e9);
    final ha = a.foes.map((f) => f.maxHp / f.def.hp).reduce(math.max);
    final hb = b.foes.map((f) => f.maxHp / f.def.hp).reduce(math.max);
    expect(hb, greaterThan(ha * 2));
    expect(b.toSnapshot()['tr'], 3);
    final s0 = SurvivorSave(), s3 = SurvivorSave();
    final g0 = s0.recordRun(kills: 100, seconds: 300, bosses: 2, victory: false);
    final g3 = s3.recordRun(kills: 100, seconds: 300, bosses: 2, victory: false, tier: 3);
    expect(g3, greaterThan(g0 * 1.8));
  });

  test('achievements unlock weapons, heroes, essence and vigil levels', () {
    final s = SurvivorSave(essence: 5000);
    expect(s.lockedWeapons, contains('vortex'));
    expect(s.canUnlock('tirador_trampero'), isFalse);
    expect(s.maxTierOpen(0), 0);
    s.recordRun(kills: 1600, seconds: 600, bosses: 8, victory: true, map: 0,
        level: 31, combos: 160, revives: 3, events: 5, evolutions: 3);
    // One win opens the first six weapons and Adrenaline; more wins
    // open the rest (§ 13.23). The § 13.29 weapons ask for more.
    expect(s.lockedWeapons, {
      'spark', 'lastStand', 'hourglass', 'whip', 'scythe', 'pendulum',
      for (final w in WeaponKind.values)
        if (w.spec != null) w.name,
    });
    expect(s.lastAchieved.map((a) => a.id), containsAll(['dawn', 'slayer', 'massacre', 'ascendant', 'forger']));
    expect(s.canUnlock('maga_cronomante'), isTrue);
    expect(s.canUnlock('tirador_trampero'), isFalse);
    expect(s.maxTierOpen(0), 1);
    s.recordRun(kills: 10, seconds: 600, bosses: 0, victory: true, map: 0, tier: 1);
    s.recordRun(kills: 10, seconds: 600, bosses: 0, victory: true, map: 0, tier: 2);
    expect(s.maxTierOpen(0), 3);
    expect(s.canUnlock('tirador_trampero'), isTrue);
    final back = SurvivorSave.fromJson(s.toJson());
    expect(back.done, s.done);
    expect(back.maxTierOpen(0), 3);
    expect(back.stat(Stat.kills), s.stat(Stat.kills));
  });

  test('level-ups stop the run until every hero picked', () {
    final e = SurvivorEngine(heroes: {
      'h': const PlayerSetup('guerrero'),
      'p1': const PlayerSetup('maga'),
    });
    run(e, 1);
    final t = e.time;
    e.gems.add((e.players['h']!.x, e.players['h']!.y, 999));
    e.step(1 / 60);
    expect(e.waitingPicks, isTrue);
    final frozen = e.time;
    run(e, 2, autoPick: false);
    expect(e.time, frozen, reason: 'nobody picked yet');
    e.pick('h', 0);
    while (e.players['h']!.pendingPicks > 0) {
      e.pick('h', 0);
    }
    run(e, 1, autoPick: false);
    expect(e.time, frozen, reason: 'p1 still picking');
    while (e.players['p1']!.pendingPicks > 0) {
      e.pick('p1', 0);
    }
    run(e, 1, autoPick: false);
    expect(e.time, greaterThan(frozen));
    expect(t, lessThan(frozen));
  });

  test('a slow picker cannot hold the room forever', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    e.players['h']!.pendingPicks = 1;
    e.players['h']!.offer = const ['heal'];
    run(e, SurvivorEngine.pickTimeout + 1, autoPick: false);
    expect(e.players['h']!.pendingPicks, 0);
    expect(e.time, greaterThan(0));
  });

  test('anyone pauses the whole room and anyone resumes', () {
    final e = SurvivorEngine(heroes: {
      'h': const PlayerSetup('guerrero'),
      'p1': const PlayerSetup('maga'),
    });
    run(e, 1);
    e.setPaused('p1', true);
    final t = e.time;
    run(e, 2);
    expect(e.time, t);
    expect(e.toSnapshot()['pz'], 'p1');
    e.setPaused('h', false);
    run(e, 1);
    expect(e.time, greaterThan(t));
  });

  test('the new weapons have their own mechanics', () {
    // Vortex drags foes together.
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    final p = e.players['h']!;
    p.weapons
      ..clear()
      ..[WeaponKind.vortex] = 3;
    final kind = SurvivorCatalog.foeIndex('golemMagma');
    final a = SFoe(900, kind, p.x + 80, p.y, 1e6);
    final b = SFoe(901, kind, p.x + 80, p.y + 60, 1e6);
    e.foes.addAll([a, b]);
    run(e, 1.5, each: () {
      p.hp = 1e9;
      for (final f in e.foes) {
        f.frozen = 1; // hold still: only the vortex moves them
      }
    });
    expect((a.y - b.y).abs(), lessThan(60));
    // The riposte answers a hit.
    final r = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    final q = r.players['h']!;
    q.weapons
      ..clear()
      ..[WeaponKind.riposte] = 1;
    final foe = SFoe(902, kind, q.x + 20, q.y, 1e6);
    r.foes.add(foe);
    r.step(1 / 60);
    expect(foe.hp, lessThan(1e6));
  });

  group('weapons that work with the others (§ 13.29)', () {
    final kind = SurvivorCatalog.foeIndex('golemMagma');
    (SurvivorEngine, SHero) solo(WeaponKind w) {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      p.weapons
        ..clear()
        ..[w] = 3;
      return (e, p);
    }

    test('the hourglass leaves sand: foes in it take +20%', () {
      final (e, p) = solo(WeaponKind.hourglass);
      final f = SFoe(900, kind, p.x + 60, p.y, 1e6);
      final g = SFoe(901, kind, p.x + 900, p.y, 1e6);
      e.foes.addAll([f, g]);
      e.step(1 / 60);
      expect(f.sand, greaterThan(0));
      expect(g.sand, 0);
      f.status.clear();
      g.status.clear();
      final hf = f.hp, hg = g.hp;
      e.debugHit(f, 100, 'h', 1, 0);
      e.debugHit(g, 100, 'h', 1, 0);
      expect(hf - f.hp, closeTo((hg - g.hp) * 1.2, 1));
    });

    test('the whip lashes both sides and pulls foes in', () {
      final (e, p) = solo(WeaponKind.whip);
      final r = SFoe(900, kind, p.x + 90, p.y, 1e6);
      final l = SFoe(901, kind, p.x - 90, p.y, 1e6);
      final up = SFoe(902, kind, p.x, p.y - 90, 1e6);
      e.foes.addAll([r, l, up]);
      e.step(1 / 60);
      expect(r.hp, lessThan(1e6));
      expect(l.hp, lessThan(1e6));
      expect(up.hp, 1e6);
      expect(r.kx, lessThan(0));
      expect(l.kx, greaterThan(0));
    });

    test('the scythe hits foes with a status harder', () {
      final (e, p) = solo(WeaponKind.scythe);
      final a = SFoe(900, kind, p.x + 40, p.y, 1e6);
      final b = SFoe(901, kind, p.x - 40, p.y, 1e6)
        ..status[Element.fire] = 5;
      e.foes.addAll([a, b]);
      e.step(1 / 60);
      final da = 1e6 - a.hp, db = 1e6 - b.hp;
      expect(da, greaterThan(0));
      expect(db, greaterThan(da * 1.2));
    });

    test('the pendulum swings out and comes back', () {
      final (e, p) = solo(WeaponKind.pendulum);
      e.step(1 / 60);
      final s = e.shots.firstWhere((s) => s.kind == ShotKind.pendulum);
      run(e, 0.55, each: () => p.hp = 1e9);
      final far = math.sqrt(math.pow(s.x - p.x, 2) + math.pow(s.y - p.y, 2));
      expect(far, greaterThan(80));
      run(e, 0.5, each: () => p.hp = 1e9);
      final back = math.sqrt(math.pow(s.x - p.x, 2) + math.pow(s.y - p.y, 2));
      expect(back, lessThan(far / 2));
    });

    test('fifty weapons; every table-built one hurts, evolved too', () {
      expect(WeaponKind.values, hasLength(50));
      for (final w in WeaponKind.values.where((w) => w.spec != null)) {
        for (final lv in [1, SurvivorCatalog.evoLevel]) {
          final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
          final p = e.players['h']!;
          p.weapons
            ..clear()
            ..[w] = lv;
          final f = SFoe(900, kind, p.x + 50, p.y, 1e6);
          e.foes.add(f);
          run(e, 4, each: () {
            p.hp = 1e9;
            f
              ..x = p.x + 50
              ..y = p.y
              ..frozen = 1;
          });
          expect(f.hp, lessThan(1e6), reason: '${w.name} lv $lv');
          expect(Achievements.forWeapon(w.name), isNotNull, reason: w.name);
        }
      }
    });

    test('table synergies: sand, healing and the element they want', () {
      // Dawn sand leaves sand on what it hurts.
      var (e, p) = solo(WeaponKind.dawnsand);
      final f = SFoe(900, kind, p.x + 40, p.y, 1e6)..frozen = 9;
      e.foes.add(f);
      run(e, 1, each: () => p.hp = 1e9);
      expect(f.sand, greaterThan(0));
      // The living tome heals its hero on every hit.
      (e, p) = solo(WeaponKind.lifetome);
      e.foes.add(SFoe(900, kind, p.x + 30, p.y, 1e6)..frozen = 9);
      p.hp = 10;
      e.step(1 / 60);
      expect(p.hp, greaterThan(10));
      // The war hammer hits frozen foes 35% harder.
      (e, p) = solo(WeaponKind.warhammer);
      final a = SFoe(901, kind, p.x + 30, p.y, 1e6);
      final b = SFoe(902, kind, p.x - 30, p.y, 1e6)
        ..status[Element.frost] = 9;
      e.foes.addAll([a, b]);
      e.step(1 / 60);
      expect(1e6 - b.hp, greaterThan((1e6 - a.hp) * 1.3));
    });

    test('minions keep close; Legion doubles them and half shoot', () {
      var (e, p) = solo(WeaponKind.minions);
      // A foe far away: they don't leave their hero for it.
      e.foes.add(SFoe(900, kind, p.x + 400, p.y, 1e6)..frozen = 99);
      run(e, 3, each: () => p.hp = 1e9);
      for (final m in e.pets) {
        expect((m.x - p.x).abs() + (m.y - p.y).abs(), lessThan(120));
      }
      final normal = e.pets.length;
      (e, p) = solo(WeaponKind.minions);
      p.weapons[WeaponKind.minions] = SurvivorCatalog.evoLevel;
      e.foes.add(SFoe(901, kind, p.x + 130, p.y, 1e6)..frozen = 99);
      run(e, 3, each: () => p.hp = 1e9);
      expect(e.pets.length, greaterThan(normal));
      expect(e.foes.first.hp, lessThan(1e6));
    });

    test('a carried weapon\'s partner always shows up in time', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      final partner = p.def.weapon.partner;
      var dry = 0, worst = 0;
      for (var i = 0; i < 120; i++) {
        p.offer = const [];
        p.pendingPicks = 1;
        e.gems.add((p.x, p.y, 999));
        e.step(1 / 60);
        // Never take it, to see how long it can stay away.
        if (p.offer.isEmpty) {
          p.pendingPicks = 0;
          continue;
        }
        if (p.offer.any((o) => o.endsWith(':${partner.name}'))) {
          dry = 0;
        } else {
          worst = math.max(worst, ++dry);
        }
        p.pendingPicks = 0;
      }
      expect(worst, lessThan(SurvivorCatalog.partnerPity));
    });

    test('fifty weapons do not drown the upgrades', () {
      final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
      final p = e.players['h']!;
      var fresh = 0, all = 0;
      for (var i = 0; i < 200; i++) {
        p.offer = const [];
        p.pendingPicks = 1;
        e.gems.add((p.x, p.y, 999));
        e.step(1 / 60);
        all += p.offer.length;
        fresh += p.offer
            .where((o) => o.startsWith('w:') && o != 'w:${p.def.weapon.name}')
            .length;
        p.pendingPicks = 0;
      }
      // Without the shared weight they would be most of the cards.
      expect(fresh, lessThan(all * 0.4));
    });

    test('each new weapon is an achievement reward', () {
      for (final w in ['hourglass', 'whip', 'scythe', 'pendulum']) {
        expect(Achievements.forWeapon(w), isNotNull);
      }
    });
  });

  test('only the Chronomancer leaves echoes, and they fire (§ 13.33)', () {
    final other = SurvivorEngine(heroes: {'h': const PlayerSetup('tirador')});
    run(other, 30, each: () {
      other.players['h']!.hp = 1e9;
      other.setInput('h', other.time % 4 < 2 ? 1 : -1, 0);
    });
    expect(other.echoes, isEmpty);
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('maga_cronomante')});
    void keepAlive() => e.players['h']!.hp = 1e9;
    run(e, e.players['h']!.echoPeriod + 1, each: () {
      keepAlive();
      e.setInput('h', e.time % 4 < 2 ? 1 : -1, 0);
    });
    expect(e.echoes, hasLength(1));
    // Its tome's orbs circle the echo too.
    run(e, 2, each: keepAlive);
    expect(e.shots.any((x) => x.owner == e.echoes.first.tag), isTrue);
  });

  test('meta perks make the hero stronger', () {
    final base = SHero('h', 'guerrero', 0, 0);
    final meta = SHero('h', 'guerrero', 0, 0,
        meta: {'might': 5, 'vitality': 5, 'agility': 99});
    expect(meta.maxHp, base.maxHp + 100);
    expect(meta.might, closeTo(base.might * 1.5, 0.001));
    // Levels above the cap are clamped.
    expect(meta.speed, closeTo(base.speed * 1.25, 0.001));
  });

  test('snapshot round-trips through JSON into a view', () {
    final e = SurvivorEngine(heroes: {
      'h': const PlayerSetup('guerrero'),
      'p1': const PlayerSetup('tirador'),
    });
    run(e, 20);
    final v = SurvivorView.fromJson(
        jsonDecode(jsonEncode(e.toSnapshot())) as Map<String, Object?>);
    expect(v.heroes, hasLength(2));
    expect(v.foes.length, e.foes.length);
    expect(v.time, closeTo(e.time, 0.1));
    expect(v.hero('p1')!.heroId, 'tirador');
    expect(v.map, e.map);
    expect(v.layout.openShare, greaterThan(0.4));
  });

  test('save: buying perks spends essence; runs add essence', () {
    final s = SurvivorSave();
    expect(s.buy(MetaPerk.might), isFalse);
    final gain =
        s.recordRun(kills: 300, seconds: 600, bosses: 2, victory: true);
    expect(gain, greaterThan(200));
    expect(s.buy(MetaPerk.might), isTrue);
    expect(s.perk(MetaPerk.might), 1);
    final again = SurvivorSave.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
    expect(again.perk(MetaPerk.might), 1);
    expect(again.essence, s.essence);
  });

  test('save: a short lost run still pays toward something (§ 9)', () {
    final s = SurvivorSave();
    expect(s.owns('guerrero'), isTrue);
    expect(s.owns('maga'), isFalse);
    // Dying at 2 minutes with ~100 kills buys the first perk level.
    s.recordRun(kills: 100, seconds: 120, bosses: 0, victory: false);
    expect(s.canBuy(MetaPerk.might), isTrue);
    s.essence = 1000;
    expect(s.unlock('maga'), isTrue);
    expect(s.heroId, 'maga');
    final again = SurvivorSave.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
    expect(again.owns('maga'), isTrue);
    expect(again.heroId, 'maga');
  });

  test('save: beating a map opens the next one', () {
    final s = SurvivorSave();
    expect(s.mapOpen(0), isTrue);
    expect(s.mapOpen(1), isFalse);
    s.recordRun(kills: 10, seconds: 100, bosses: 0, victory: false);
    expect(s.mapOpen(1), isFalse);
    final gain = s.recordRun(
        kills: 500, seconds: 620, bosses: 5, victory: true, map: 0);
    expect(gain, greaterThan(400));
    expect(s.mapOpen(1), isTrue);
    expect(s.mapOpen(2), isFalse);
    final again = SurvivorSave.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>);
    expect(again.mapOpen(1), isTrue);
  });

  group('room over an in-memory transport', () {
    test('a client joins, the host starts and both see the run', () async {
      final hub = _Hub();
      final host = SurvivorHost(
          const LocalPlayer(name: 'Ana', heroId: 'guerrero'),
          transport: hub.transport());
      await host.open();
      final client = SurvivorClient(
          const LocalPlayer(name: 'Beto', heroId: 'maga'), hub.transport());
      await client.join(host.roomCode!);
      await pumpEventQueue();
      expect(client.localId, 'p1');
      expect(host.seats.map((s) => s.heroId), ['guerrero', 'maga']);
      expect(client.seats, hasLength(2));

      host.start();
      for (var i = 0; i < 30; i++) {
        client.setInput(1, 0);
        client.update(1 / 60);
        await pumpEventQueue();
        host.update(1 / 60);
        await pumpEventQueue();
      }
      client.update(1 / 60);
      expect(client.phase, SessionPhase.playing);
      expect(client.view, isNotNull);
      expect(client.view!.heroes, hasLength(2));
      // The client's input moved its hero on the host.
      expect(host.engine!.players['p1']!.x, greaterThan(5));
      await client.leave();
      await host.leave();
    });

    test('after a run the room lives on: back to the lobby and again',
        () async {
      final hub = _Hub();
      final host = SurvivorHost(
          const LocalPlayer(name: 'Ana', heroId: 'guerrero'),
          transport: hub.transport());
      await host.open();
      final client = SurvivorClient(
          const LocalPlayer(name: 'Beto', heroId: 'maga'), hub.transport());
      await client.join(host.roomCode!);
      await pumpEventQueue();
      Future<void> frames(int n) async {
        for (var i = 0; i < n; i++) {
          client.update(1 / 60);
          host.update(1 / 60);
          await pumpEventQueue();
        }
      }

      host.start();
      await frames(10);
      expect(client.view, isNotNull);
      // A running run can't be left for the lobby.
      host.backToLobby();
      expect(host.phase, SessionPhase.playing);
      host.engine!.status = RunStatus.defeat;
      await frames(5);
      client.refreshMe(const {}, const {'vortex'});
      host.backToLobby();
      await frames(2);
      expect(host.phase, SessionPhase.lobby);
      expect(client.phase, SessionPhase.lobby);
      expect(client.view, isNull);
      expect(host.seats[1].locked, {'vortex'});
      client.chooseHero('paladin');
      await frames(2);
      expect(host.seats[1].heroId, 'paladin');
      host.start();
      await frames(10);
      expect(client.phase, SessionPhase.playing);
      expect(client.view!.status, RunStatus.running);
      await client.leave();
      await host.leave();
    });

    test('a player of another game is rejected', () async {
      final hub = _Hub();
      final host = SurvivorHost(
          const LocalPlayer(name: 'Ana', heroId: 'guerrero'),
          transport: hub.transport());
      await host.open();
      final link = await hub.transport().join(host.roomCode!);
      final got = <String>[];
      link.incoming.listen(got.add);
      link.send(jsonEncode({'t': 'hello', 'g': 'mundo', 'v': 1}));
      await pumpEventQueue();
      expect(got.single, contains('wrong_game'));
      expect(host.seats, hasLength(1));
      await host.leave();
    });
  });
}

/// In-memory rooms: each `join` pairs two [_MemLink]s.
class _Hub {
  final _rooms = <String, void Function(PeerLink)>{};
  SurvivorTransport transport() => _MemTransport(this);
}

class _MemTransport implements SurvivorTransport {
  _MemTransport(this.hub);
  final _Hub hub;
  @override
  Future<String> open(void Function(PeerLink link) onPeer) async {
    final code = 'R${hub._rooms.length + 1000}';
    hub._rooms[code] = onPeer;
    return code;
  }

  @override
  Future<PeerLink> join(String code) async {
    final onPeer = hub._rooms[code];
    if (onPeer == null) throw StateError('no room');
    final a = _MemLink(), b = _MemLink();
    a.other = b;
    b.other = a;
    onPeer(a);
    return b;
  }

  @override
  Future<void> close() async {}
}

class _MemLink implements PeerLink {
  late _MemLink other;
  final _in = StreamController<String>();
  @override
  Stream<String> get incoming => _in.stream;
  @override
  void send(String text) {
    if (!other._in.isClosed) other._in.add(text);
  }

  @override
  Future<void> close() async {
    if (!_in.isClosed) unawaited(_in.close());
    if (!other._in.isClosed) unawaited(other._in.close());
  }
}
