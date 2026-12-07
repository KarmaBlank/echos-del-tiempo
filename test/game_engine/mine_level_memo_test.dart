import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/tuning_catalog.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Early access audit: MiningRules.level is memoized per place; a new
/// tuning object (balance patch) still regenerates the level.
void main() {
  test('same place returns the cached level; a new tuning rebuilds', () {
    final place = MiningRules.placeOf(kBosque, 0, 0);
    expect(MiningRules.isMine(place), isTrue);
    final a = MiningRules.level(place, worldId: 'w1')!;
    expect(identical(MiningRules.level(place, worldId: 'w1'), a), isTrue);
    expect(MiningRules.level('no_mine'), isNull);
    expect(MiningRules.level('no_mine'), isNull);
    final old = kTuning[TuningId.smithing]!;
    addTearDown(() => kTuning[TuningId.smithing] = old);
    kTuning[TuningId.smithing] = TuningDef(old.name, {...old.values});
    final b = MiningRules.level(place, worldId: 'w1')!;
    expect(b.width, a.width);
  });
}
