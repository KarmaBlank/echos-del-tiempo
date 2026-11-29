import 'dart:math' as math;

import '../data/fishing_catalog.dart';
import '../models/player_profile.dart';
import 'animal_rules.dart';
import 'cooking_rules.dart';
import 'farming_rules.dart';
import 'fishing_rules.dart';

/// What a cooked meal is worth (docs/specs/farming.md § 19.4): its
/// ingredients at their quality, × `mealSellMult`. The quality and every
/// bonus count once, on each ingredient. Pure; the host sells with it.
abstract final class MealPriceRules {
  static double get mult => math.max(0, FarmingRules.t.d('mealSellMult'));

  static int _total(MealDef m, CropQuality q,
      {required int Function(CropDef c) crop,
      required int Function(String id) fish}) {
    var v = 0;
    for (final MapEntry(:key, value: n) in m.crops.entries) {
      if (kCrops[key] case final c?) v += crop(c) * n;
    }
    for (final MapEntry(:key, value: n) in m.fish.entries) {
      v += fish(key) * n;
    }
    for (final MapEntry(:key, value: n) in m.goods.entries) {
      // No such product at this quality: not a real meal, never sold.
      final price = AnimalRules.unitPrice(animalGoodsKey(key, q));
      if (price < 1) return 0;
      v += price * n;
    }
    return (v * mult + 1e-9).floor();
  }

  /// Price without anyone's bonuses (the stall's reference).
  static int ref(MealDef m, CropQuality q) => _total(m, q,
      crop: (c) =>
          (c.price * FarmingRules.t.d('qualityMult${q.key}')).round(),
      fish: (id) => kFish[id]?.price ?? 0);

  /// What the farm shop pays [p] for one, in [season].
  static int unit(PlayerProfile p, MealDef m, CropQuality q, Season season) =>
      _total(m, q,
          crop: (c) => FarmingRules.unitPrice(p, c, q, season),
          fish: FishingRules.salePrice);

  /// Sells [n] of the meal bag key [key]; `null` if [p] lacks them.
  static ({PlayerProfile profile, int gold})? sell(
      PlayerProfile p, String key, int n, Season season) {
    final pm = parseMealKey(key);
    final f = p.life.farm;
    if (pm == null || n < 1 || f.mealCount(key) < n) return null;
    final price = unit(p, pm.$1, pm.$2, season);
    if (price < 1) return null;
    final meals = {...f.meals};
    final left = f.mealCount(key) - n;
    if (left == 0) {
      meals.remove(key);
    } else {
      meals[key] = left;
    }
    return (
      profile: p.copyWith(
          credits: p.credits + price * n,
          life: p.life.copyWith(farm: f.copyWith(meals: meals))),
      gold: price * n,
    );
  }
}
