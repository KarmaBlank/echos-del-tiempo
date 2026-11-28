import 'package:echos_del_tiempo/game_engine/rules/shop_interior_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Roofed places get no sky (day_night_weather.md § 1.4).
void main() {
  test('the shop interior is roofed even on a town-themed lobby map', () {
    final m = ShopInteriorRules.map();
    expect(SkyRules.roofed(m.place, theme: m.theme), isTrue);
    expect(SkyRules.outdoor(m.theme, town: m.lobby), isTrue,
        reason: 'day / night still shows through the windows');
    expect(SkyRules.skyOpen(m.theme, m.place, town: m.lobby), isFalse);
  });

  test('mines and underground exteriors are roofed', () {
    for (final th in SkyRules.undergroundThemes) {
      expect(SkyRules.roofed('any', theme: th), isTrue, reason: th);
      expect(SkyRules.skyOpen(th, 'any', town: true), isFalse, reason: th);
    }
  });

  test('the player house is roofed', () {
    for (final th in SkyRules.indoorThemes) {
      expect(SkyRules.roofed('home', theme: th), isTrue, reason: th);
      expect(SkyRules.skyOpen(th, 'home', town: true), isFalse, reason: th);
    }
  });

  test('the town and open biomes keep their sky', () {
    expect(SkyRules.roofed(null, theme: 'pueblo'), isFalse);
    expect(SkyRules.skyOpen('pueblo', null, town: true), isTrue);
    expect(SkyRules.skyOpen('pueblo', 'bosque', town: true), isTrue);
    expect(SkyRules.skyOpen('pradera', null), isTrue);
  });

  test('dungeon themes never show the sky', () {
    for (final th in ['ruinas', 'cripta', 'abismo', 'cavernas']) {
      expect(SkyRules.skyOpen(th, null), isFalse, reason: th);
    }
  });
}
