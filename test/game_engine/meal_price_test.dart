// Selling meals (docs/specs/farming.md § 19.4): fair, never free gold.
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/smithing_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/rules/animal_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/cooking_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/farming_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/fishing_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/life_give_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/life_tree_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/meal_price_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/stall_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

PlayerProfile _with(Map<String, int> meals, {PlayerProfile? base}) {
  final p = base ?? newProfile('Ana', 'guerrero');
  return p.copyWith(
      life: p.life.copyWith(farm: p.life.farm.copyWith(meals: meals)));
}

void main() {
  /// What the farm shop pays for the loose ingredients.
  int loose(PlayerProfile p, MealDef m, CropQuality q, Season s) {
    var v = 0;
    m.crops.forEach(
        (id, n) => v += FarmingRules.unitPrice(p, kCrops[id]!, q, s) * n);
    m.fish.forEach((id, n) => v += FishingRules.salePrice(id) * n);
    m.goods.forEach(
        (id, n) => v += AnimalRules.unitPrice(animalGoodsKey(id, q)) * n);
    return v;
  }

  test('every recipe, quality and season: ingredients + 15 %, once', () {
    final p = newProfile('Ana', 'guerrero');
    for (final m in kMeals.values) {
      for (final q in CropQuality.values) {
        // Eggs and milk have no legendary quality: can't be cooked.
        if (m.goods.isNotEmpty && q == CropQuality.legendario) {
          expect(MealPriceRules.ref(m, q), 0);
          expect(MealPriceRules.unit(p, m, q, Season.spring), 0);
          continue;
        }
        for (final s in Season.values) {
          final v = loose(p, m, q, s);
          final price = MealPriceRules.unit(p, m, q, s);
          expect(price, (v * 1.15 + 1e-9).floor(), reason: '${m.id} $q $s');
          expect(price, lessThanOrEqualTo(v * 1.15 + 1e-6));
          expect(price, greaterThanOrEqualTo(v), reason: '${m.id} $q $s');
        }
        // The stall's reference ignores season and tree.
        final cell = 'meal:${mealKey(m.id, q)}';
        expect(StallRules.refPrice(cell), MealPriceRules.ref(m, q));
        expect(StallRules.refPrice(cell), greaterThan(0));
        for (final s in Season.values) {
          expect(StallRules.demand(cell, s), 1);
        }
      }
    }
  });

  test('no ingredient is for sale: cooking never turns gold into more gold',
      () {
    for (final m in kMeals.values) {
      for (final id in {...m.crops.keys, ...m.fish.keys, ...m.goods.keys}) {
        expect(kSmithMaterials.containsKey(id), isFalse);
        expect(kFertilizers.containsKey(id), isFalse);
        expect(kMeals.containsKey(id), isFalse);
      }
    }
  });

  test('the farm tree bonus counts once, on each crop', () {
    final base = newProfile('Ana', 'guerrero');
    final p = base.copyWith(
        life: base.life.copyWith(
            farm: base.life.farm.copyWith(tree: [
      for (final n in kLifeTrees[LifeSkillKind.cultivo]!)
        if (n.effects.containsKey(LifeFx.sell)) n.id
    ])));
    expect(LifeTreeRules.farm(p, LifeFx.sell), greaterThan(0));
    for (final m in kMeals.values) {
      for (final q in CropQuality.values) {
        if (m.goods.isNotEmpty && q == CropQuality.legendario) continue;
        for (final s in Season.values) {
          final v = loose(p, m, q, s);
          final price = MealPriceRules.unit(p, m, q, s);
          expect(price, inInclusiveRange(v, v * 1.15 + 1e-6),
              reason: '${m.id} $q $s');
        }
      }
    }
  });

  test('sells only the amount asked, and only what there is', () {
    final key = mealKey('sopa_nabo', CropQuality.raro);
    final p = _with({key: 3});
    const s = Season.autumn;
    final unit =
        MealPriceRules.unit(p, kMeals['sopa_nabo']!, CropQuality.raro, s);
    final r = MealPriceRules.sell(p, key, 2, s)!;
    expect(r.gold, unit * 2);
    expect(r.profile.credits, p.credits + unit * 2);
    expect(r.profile.life.farm.mealCount(key), 1);
    for (final n in [-1, 0, 4]) {
      expect(MealPriceRules.sell(p, key, n, s), isNull);
    }
    expect(MealPriceRules.sell(p, 'nada@0', 1, s), isNull);
    // SELL ALL never takes meals.
    expect(FarmingRules.sell(p), isNull);
  });

  test('the host sells in town only and never twice', () {
    final key = mealKey('pan_dorado', CropQuality.normal);
    final e = sessionEngine(zones: true);
    var s = e.addPlayer(e.create(), 'p0', _with({key: 2}))!.state;
    final gold = s.players['p0']!.profile.credits;
    final sell = FarmShopAction(FarmShopOp.sellMeal, id: key, n: 2);
    s.place = kBosque;
    expect(e.apply(s, 'p0', sell), isNull);
    s.place = null;
    s = e.apply(s, 'p0', sell)!.state;
    expect(s.players['p0']!.profile.credits, greaterThan(gold));
    expect(e.apply(s, 'p0', sell), isNull);
  });

  test('stall: the meal leaves the bag, sells and comes back', () {
    final key = mealKey('flan_leche', CropQuality.epico);
    final cell = 'meal:$key';
    final p = _with({key: 2});
    final price = StallRules.refPrice(cell);
    final on = StallRules.list(p, cell, 2, price)!;
    expect(on.life.farm.mealCount(key), 0);
    expect(MealPriceRules.sell(on, key, 1, Season.spring), isNull);
    final buyer = newProfile('Beto', 'guerrero').copyWith(credits: price);
    final (o, b) = StallRules.buy(on, buyer, cell, 1,
        buyerName: 'Beto', day: 1)!;
    expect(o.credits, p.credits + price);
    expect(b.credits, 0);
    expect(b.life.farm.mealCount(key), 1);
    expect(StallRules.unlist(o, cell)!.life.farm.mealCount(key), 1);
    expect(StallRules.listBlock(p, cell, 1, StallRules.maxPrice(cell) + 1),
        StallBlock.price);
    // Not a material: the give action refuses it.
    expect(LifeGiveRules.block(p, buyer, cell, 1), LifeGiveBlock.unknown);
  });
}
