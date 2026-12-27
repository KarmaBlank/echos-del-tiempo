import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/farming_rules.dart';
import 'package:echos_del_tiempo/game_engine/trailer/scene_spec.dart';
import 'package:echos_del_tiempo/game_engine/trailer/town_presets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = TownState();

  test('small town: two lived-in houses, young crops', () {
    final s = TownPresets.apply(base, SceneTown.small, Season.summer);
    expect(s.houses.length, 2);
    expect(s.residents.values.where((r) => r.invited).length, 2);
    expect(s.farms.single.plots.values.every((p) => p.seed != null), isTrue);
  });

  test('big town keeps the fountain where the small one has it', () {
    final small = TownPresets.apply(base, SceneTown.small, Season.summer);
    final big = TownPresets.apply(base, SceneTown.big, Season.summer);
    expect(TownPresets.fountain(big), TownPresets.fountain(small));
    expect(big.houses.length, 6);
    expect(big.residents.length, greaterThanOrEqualTo(5));
    final kinds = big.builds.map((b) => b.kind).toSet();
    expect(kinds, containsAll([BuildKind.gallinero, BuildKind.establo]));
    for (final b in big.builds) {
      if (b.kind == BuildKind.gallinero || b.kind == BuildKind.establo) {
        expect(b.animals, isNotEmpty);
      }
    }
    // The first two houses are the same as in the small town.
    expect(big.houses.take(2).map((b) => b.parts.first.x),
        small.houses.map((b) => b.parts.first.x));
  });

  test('day town: own house, lamps and a front row to water and pick', () {
    final s = TownPresets.apply(base, SceneTown.day, Season.summer);
    expect(s.builds.where((b) => b.kind == BuildKind.home).length, 1);
    expect(s.decor.where((d) => d.$1 == 'lamp').length, greaterThan(4));
    expect(s.paths, isNotEmpty);
    for (final f in s.farms) {
      final ripe = f.plots.values.where(FarmingRules.ripe).length;
      expect(ripe, f.plots.length ~/ 2);
      expect(f.plots.values.every((p) => p.wet == 0), isTrue);
    }
  });

  test('keep leaves the town untouched', () {
    expect(identical(TownPresets.apply(base, SceneTown.keep, Season.spring), base),
        isTrue);
  });
}
