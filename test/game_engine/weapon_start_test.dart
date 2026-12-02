import 'package:echos_del_tiempo/features/characters/domain/account.dart';
import 'package:echos_del_tiempo/game_engine/data/classes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/passive_tree_catalog.dart';
import 'package:echos_del_tiempo/game_engine/rules/inventory_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/passive_tree_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/progression_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/stats_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

/// Choose the starting weapon (docs/specs/weapon_start.md).
void main() {
  final rules = ProgressionRules(
      stats: StatsCalculator(
          classes: kClasses, treeRules: PassiveTreeRules(kPassiveTree)));
  final cat = rules.catalog;
  final chars = CharacterRules(rules);

  test('every class has its starters, all tier 0 and level 1', () {
    const want = {
      'guerrero': {'espada', 'hacha', 'lanza'},
      'maga': {'báculo', 'tomo', 'varita'},
      'paladin': {'espada+escudo', 'maza+escudo', 'martillo+escudo'},
      'tirador': {'arco', 'rifle', 'dagas'},
    };
    for (final MapEntry(:key, :value) in want.entries) {
      final ids = cat.starterIds(key);
      expect(ids.first, cat.classes[key]!.startWeaponId);
      expect({for (final id in ids) cat.weapons[id]!.type}, value, reason: key);
      for (final id in ids) {
        final w = cat.weapons[id]!;
        expect((w.tier, w.level, w.price), (0, 1, 0), reason: id);
        for (final sk in w.skillIds) {
          expect(cat.skills.containsKey(sk), isTrue, reason: '$id $sk');
        }
      }
    }
  });

  test('a new character starts with the chosen weapon, equipped', () {
    final p = chars.starter('Ana', 'guerrero', weaponId: 'hacha_bronce');
    expect(p.items.map((i) => i.baseId), ['hacha_bronce']);
    expect(p.equippedItem?.baseId, 'hacha_bronce');
    expect(rules.startId(p), 'hacha_bronce');
    // Normalizing again does not add the sword.
    expect(rules.normalize(p).items.map((i) => i.baseId), ['hacha_bronce']);
    // The last starter is protected.
    expect(const InventoryRules().isProtected(p, p.items.single.uid), isTrue);
  });

  test('another class weapon or none: the class default', () {
    expect(chars.starter('Ana', 'guerrero', weaponId: 'arco_corto')
        .equippedItem?.baseId, 'espada_bronce');
    expect(chars.starter('Ana', 'maga').equippedItem?.baseId,
        'baculo_aprendiz');
  });

  test('every base weapon is free in the shop', () {
    var p = chars.starter('Ana', 'guerrero');
    for (final id in [...cat.starterIds('maga'), 'hacha_bronce']) {
      p = rules.buyWeapon(p, id) ?? (fail('$id not bought'));
    }
    expect(p.credits, 0);
    expect(rules.buyWeapon(p, 'hacha_bronce'), isNull, reason: 'owned');
  });
}
