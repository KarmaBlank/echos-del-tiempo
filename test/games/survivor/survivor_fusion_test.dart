import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// New elements and weapon fusion (docs/specs/survivor.md § 13.39-13.40).
void main() {
  SurvivorEngine engine() =>
      SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 3);

  SHero armed(SurvivorEngine e, Map<WeaponKind, int> w) {
    final p = e.players['h']!;
    p.weapons
      ..clear()
      ..addAll(w);
    return p;
  }

  group('element mix', () {
    test('the table of § 13.40', () {
      (Element, Element) mix(Element a, Element b) =>
          SurvivorCatalog.fusedElements(a, b);
      expect(mix(Element.fire, Element.frost), (Element.water, Element.none));
      expect(mix(Element.frost, Element.fire), (Element.water, Element.none));
      expect(mix(Element.echo, Element.fire), (Element.poison, Element.none));
      expect(mix(Element.shock, Element.echo), (Element.holy, Element.none));
      expect(mix(Element.fire, Element.shock), (Element.fire, Element.shock));
      expect(mix(Element.frost, Element.frost), (Element.frost, Element.frost));
      expect(mix(Element.none, Element.echo), (Element.echo, Element.none));
    });

    test('every pair of weapons has one fixed recipe, base first', () {
      for (final a in WeaponKind.values) {
        for (final b in WeaponKind.values) {
          if (a == b) continue;
          expect(SurvivorCatalog.fusionPair(a, b), SurvivorCatalog.fusionPair(b, a));
          expect(SurvivorCatalog.fusionPair(a, b).$1.index,
              lessThan(SurvivorCatalog.fusionPair(a, b).$2.index));
        }
      }
    });
  });

  group('fusion', () {
    test('every two minutes one waits, and the next level-up offers it', () {
      final e = engine();
      final p = armed(e, {WeaponKind.blade: 3, WeaponKind.staff: 2});
      e.step(1 / 30);
      expect(p.fusionReady, isFalse);
      e.time = SurvivorCatalog.fusionEvery + 1;
      p.hp = p.maxHp;
      e.step(1 / 30);
      expect(p.fusionReady, isTrue);
      final offer = e.debugRollOffer(p);
      expect(offer, ['f:blade:staff', SurvivorEngine.fusionLater]);
    });

    test('fusing frees a slot, keeps the higher level and mixes the elements', () {
      final e = engine();
      final p = armed(e, {WeaponKind.staff: 4, WeaponKind.blade: 2});
      p.fusionReady = true;
      e.fuse(p, WeaponKind.staff, WeaponKind.blade);
      expect(p.weapons, {WeaponKind.blade: 4});
      expect(p.fused, {WeaponKind.blade: WeaponKind.staff});
      // Blade is fire, staff frost: water.
      expect(p.fusedEl[WeaponKind.blade], (Element.water, Element.none));
      expect(p.fusions, 1);
      expect(p.fusionReady, isFalse);
      expect(e.debugRollOffer(p), isNot(contains('w:staff')));
    });

    test('evolved, low and signature weapons never fuse', () {
      final e = engine();
      final p = armed(e, {
        WeaponKind.blade: SurvivorCatalog.evoLevel,
        WeaponKind.staff: 1,
        WeaponKind.minions: 4,
        WeaponKind.axe: 3,
      });
      expect(SurvivorEngine.fusionPairs(p), isEmpty);
    });

    test('later keeps it waiting and gives the normal offer', () {
      final e = engine();
      final p = armed(e, {WeaponKind.blade: 3, WeaponKind.staff: 2});
      p.fusionReady = true;
      p.pendingPicks = 1;
      p.offer = e.debugRollOffer(p);
      e.pick('h', p.offer.indexOf(SurvivorEngine.fusionLater));
      expect(p.fusionReady, isTrue);
      expect(p.pendingPicks, 1);
      expect(p.offer.any((o) => o.startsWith('f:')), isFalse);
    });

    test('the partner fires inside the fused weapon', () {
      final e = engine();
      final p = armed(e, {WeaponKind.blade: 3, WeaponKind.crossbow: 3});
      e.fuse(p, WeaponKind.blade, WeaponKind.crossbow);
      for (var i = 0; i < 6; i++) {
        e.foes.add(SFoe(900 + i, 0, p.x + 60 + 10 * i, p.y, 1e6));
      }
      var bolts = 0;
      for (var t = 0.0; t < 4; t += 1 / 30) {
        p.hp = p.maxHp;
        e.step(1 / 30);
        bolts = e.shots.where((s) => s.owner == 'h' && s.el != Element.none).length;
        if (bolts > 0) break;
      }
      expect(bolts, greaterThan(0));
      expect(p.riderCd.containsKey(WeaponKind.crossbow), isTrue);
    });

    test('comes before evolutions, which would use the weapons up', () {
      final e = engine();
      final p = armed(e, {
        for (final w in [WeaponKind.blade, WeaponKind.axe, WeaponKind.hammer])
          w: SurvivorCatalog.maxWeaponLevel,
      });
      for (final w in p.weapons.keys) {
        p.passives[w.partner] = SurvivorCatalog.maxLevel;
      }
      p.fusionReady = true;
      // The affinities first: they decide the mix.
      expect(e.debugRollOffer(p).first, startsWith('a:'));
      expect(SurvivorView.fromJson(e.toSnapshot()).hero('h')!.fusionReady, isFalse);
      for (final w in p.weapons.keys) {
        p.affinity[w] = w.element;
      }
      expect(SurvivorView.fromJson(e.toSnapshot()).hero('h')!.fusionReady, isTrue);
      expect(e.debugRollOffer(p).first, startsWith('f:'));
      // Put off, the evolution comes at once.
      p.fusionLater = true;
      expect(e.debugRollOffer(p).first, startsWith('e:'));
    });

    test('an evolution put off waits for the next fusion, then comes back', () {
      final e = engine();
      final p = armed(e, {WeaponKind.blade: SurvivorCatalog.maxWeaponLevel, WeaponKind.staff: 4});
      p.passives[WeaponKind.blade.partner] = SurvivorCatalog.maxLevel;
      p.affinity[WeaponKind.blade] = Element.fire;
      p.pendingPicks = 1;
      p.offer = e.debugRollOffer(p);
      expect(p.offer.last, SurvivorEngine.evolveLater);
      e.pick('h', p.offer.length - 1);
      // The level-up isn't spent: it gives its normal offer.
      expect(p.pendingPicks, 1);
      expect(p.offer.any((o) => o.startsWith('e:')), isFalse);
      expect(p.weapons[WeaponKind.blade], SurvivorCatalog.maxWeaponLevel);
      expect(SurvivorView.fromJson(e.toSnapshot()).hero('h')!.evoLater, ['blade']);
      p.pendingPicks = 0;
      p.offer = const [];
      e.time = SurvivorCatalog.fusionEvery + 1;
      e.step(1 / 30);
      expect(e.debugRollOffer(p).first, 'f:blade:staff');
      p.fusionLater = true;
      expect(e.debugRollOffer(p).first, startsWith('e:blade'));
    });

    test('a put off evolution comes back with no fusions left', () {
      final e = engine();
      final p = armed(e, {WeaponKind.blade: SurvivorCatalog.maxWeaponLevel});
      p.passives[WeaponKind.blade.partner] = SurvivorCatalog.maxLevel;
      p.affinity[WeaponKind.blade] = Element.fire;
      p.fusions = p.maxWeapons;
      p.evoLater.add(WeaponKind.blade);
      e.time = SurvivorCatalog.fusionEvery + 1;
      e.step(1 / 30);
      expect(e.debugRollOffer(p).first, startsWith('e:blade'));
    });

    test('the HUD announces a fusion only when the next level-up offers it', () {
      final e = engine();
      final p = armed(e, {WeaponKind.blade: 3, WeaponKind.staff: 2});
      bool ready() => SurvivorView.fromJson(e.toSnapshot()).hero('h')!.fusionReady;
      p.fusionReady = true;
      expect(ready(), isTrue);
      p.fusionLater = true;
      expect(ready(), isFalse);
      p.fusionLater = false;
      p.weapons.updateAll((_, __) => SurvivorCatalog.evoLevel);
      expect(ready(), isFalse);
    });

    test('the snapshot carries fusions to the clients', () {
      final e = engine();
      final p = armed(e, {WeaponKind.blade: 3, WeaponKind.spear: 2});
      e.fuse(p, WeaponKind.blade, WeaponKind.spear);
      final v = SurvivorView.fromJson(e.toSnapshot());
      final h = v.hero('h')!;
      expect(h.fused[WeaponKind.blade]?.$1, WeaponKind.spear);
      // Fire + echo: poison.
      expect(h.fusedElements(WeaponKind.spear), (Element.poison, Element.none));
      expect(h.fusions, 1);
    });
  });

  group('new elements', () {
    SFoe foe(SurvivorEngine e) {
      final f = SFoe(901, 0, 100, 100, 5000);
      e.foes.add(f);
      return f;
    }

    test('poison stacks up to five and hurts over time', () {
      final e = engine();
      final f = foe(e);
      for (var i = 0; i < 8; i++) {
        e.debugHit(f, 1, 'h', 0, 0, el: Element.poison);
      }
      expect(f.poison, SurvivorCatalog.poisonCap);
      final hp = f.hp;
      e.debugStatus(1);
      expect(f.hp, lessThan(hp - 9));
    });

    test('water and fire just live together', () {
      final e = engine();
      final f = foe(e);
      e.debugHit(f, 1, 'h', 0, 0, el: Element.water);
      e.debugHit(f, 1, 'x', 0, 0, el: Element.fire);
      expect(f.has(Element.water), isTrue);
      expect(f.has(Element.fire), isTrue);
    });

    test('water and frost freeze at once', () {
      final e = engine();
      final f = foe(e);
      e.debugHit(f, 1, 'h', 0, 0, el: Element.water);
      e.debugHit(f, 1, 'x', 0, 0, el: Element.frost);
      expect(f.frozen, greaterThan(1));
      expect(e.marks.any((m) =>
          m.$1 == MarkKind.combo && m.$4 == Combo.flashFreeze.index), isTrue);
    });

    test('poison and fire blow up harder with more stacks', () {
      double blast(int stacks) {
        final e = engine();
        final f = foe(e);
        final g = SFoe(902, 0, 110, 100, 5000);
        e.foes.add(g);
        for (var i = 0; i < stacks; i++) {
          e.debugHit(f, 0.01, 'h', 0, 0, el: Element.poison);
        }
        final hp = g.hp;
        e.debugHit(f, 0.01, 'x', 0, 0, el: Element.fire);
        e.step(0);
        return hp - g.hp;
      }

      expect(blast(5), greaterThan(blast(1)));
    });

    test('a holy foe that falls heals the heroes around it', () {
      final e = engine();
      final p = e.players['h']!;
      final f = SFoe(903, 0, p.x + 20, p.y, 10);
      e.foes.add(f);
      p.hp = p.maxHp - 10;
      final before = p.hp;
      e.debugHit(f, 1, 'h', 0, 0, el: Element.holy);
      e.debugHit(f, 100, 'h', 0, 0);
      expect(p.hp, greaterThan(before));
    });
  });
}
