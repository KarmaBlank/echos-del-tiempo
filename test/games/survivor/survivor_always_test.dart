import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// "Always pick this" with everything maxed (survivor.md § 13.41).
void main() {
  (SurvivorEngine, SHero) maxed() {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')}, seed: 3);
    final p = e.players['h']!;
    p.weapons.clear();
    for (final w in WeaponKind.values
        .where((w) => !SurvivorCatalog.othersSignature(w, p.mainWeapon, p.def.weapon))
        .take(p.maxWeapons)) {
      p.weapons[w] = SurvivorCatalog.evoLevel;
      p.affinity[w] = Element.fire;
    }
    p.passives.clear();
    for (final k in PassiveKind.values.take(p.maxPassives)) {
      p.passives[k] = SurvivorCatalog.maxLevel;
    }
    p.pendingPicks = 3;
    p.offer = e.debugRollOffer(p);
    expect(p.offer, contains('surge'));
    return (e, p);
  }

  test('takes the offer on screen and every one waiting', () {
    final (e, p) = maxed();
    e.setAlways('h', 'surge');
    expect(p.surge, 3);
    expect(p.pendingPicks, 0);
    expect(p.offer, isEmpty);
    expect(e.waitingPicks, isFalse);
  });

  test('potions fill up first, then damage', () {
    final (e, p) = maxed();
    p.potions = SurvivorCatalog.maxPotions - 1;
    e.setAlways('h', 'potion');
    expect(p.potions, SurvivorCatalog.maxPotions);
    expect(p.surge, 2);
  });

  test('a fusion and a level left still ask', () {
    final (e, p) = maxed();
    p.pendingPicks = 0;
    p.offer = const [];
    e.setAlways('h', 'surge');
    p.weapons[p.weapons.keys.first] = 3;
    p.weapons[p.weapons.keys.elementAt(1)] = 3;
    p.affinity.clear();
    p.fusionReady = true;
    p.pendingPicks = 1;
    p.rerolls = 1;
    e.reroll('h');
    expect(p.offer.first, startsWith('f:'));
    e.pick('h', p.offer.indexOf(SurvivorEngine.fusionLater));
    expect(p.pendingPicks, 1);
    expect(p.surge, 0);
  });

  test('null asks again, junk is ignored, clients see it', () {
    final (e, p) = maxed();
    e.setAlways('h', 'w:blade');
    expect(p.always, isNull);
    e.setAlways('h', 'heal');
    expect(SurvivorView.fromJson(e.toSnapshot()).hero('h')!.always, 'heal');
    e.setAlways('h', null);
    p.pendingPicks = 1;
    p.rerolls = 1;
    e.reroll('h');
    expect(p.pendingPicks, 1);
    expect(p.offer, contains('surge'));
    expect(SurvivorView.fromJson(e.toSnapshot()).hero('h')!.always, isNull);
  });
}
