import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/rules/biome_regions.dart';
import 'package:echos_del_tiempo/game_engine/rules/first_dungeon_guide_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

void main() {
  test('guía de la primera mazmorra: avanza con dónde estás', () {
    final p = newProfile('Ana', 'guerrero');
    expect(p.unlockedZone, 1);
    FirstDungeonStep? at(GuideWhere w) => FirstDungeonGuide.step(p, w);
    expect(at(const GuideWhere()), FirstDungeonStep.fountain);
    expect(at(const GuideWhere(travelOpen: true)), FirstDungeonStep.travel);
    expect(at(const GuideWhere(place: kBosque)), FirstDungeonStep.enter);
    final m = FirstDungeonGuide.zone.missionId!;
    expect(at(GuideWhere(missionId: m, floor: 0, floors: 2)),
        FirstDungeonStep.stairs);
    expect(at(GuideWhere(missionId: m, floor: 1, floors: 2)),
        FirstDungeonStep.boss);
  });

  test('termina al vencer al Rey Limo; los personajes viejos no la ven', () {
    final p = newProfile('Ana', 'guerrero').copyWith(unlockedZone: 2);
    expect(FirstDungeonGuide.done(p), isTrue);
    expect(FirstDungeonGuide.step(p, const GuideWhere()), isNull);
  });

  test('la entrada de Pradera Esmeralda está en el Bosque', () {
    expect(biomeLayout(kBosque)!.entrances.map((e) => e.$1),
        contains(FirstDungeonGuide.zone.index));
  });
}
