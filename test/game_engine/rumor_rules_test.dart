import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/mine_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/world_events_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/map_discovery_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/rumor_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_event_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Where rumors point (docs/specs/world_events.md § 3.6.1).
void main() {
  const world = 'w1';
  const caravan =
      ActiveWorldEvent('caravan_relics', biome: kPueblo, start: 10, end: 13);
  final i = kWorldEvents
      .def('caravan_relics')!
      .actions
      .indexWhere((a) => a.kind == EventActionKind.rumor);
  final relic = kWorldEvents.def('caravan_relics')!.actions[i];
  final key = WorldEventsState.doneKey(caravan.uid, i);

  String codeAt(TownState t, RumorFind f) {
    final lvl = MiningRules.level(f.place, worldId: world)!;
    final (x, y) = lvl.xy(f.index);
    return MiningRules.tileAt(lvl, t.mine(f.place), x, y);
  }

  /// [t] with every relic of the biome's mines opened.
  TownState noRelics(TownState t) {
    final lay = biomeLayout(relic.target)!;
    for (var m = 0; m < MiningRules.entrances(lay).length; m++) {
      for (var l = 0; l < MiningRules.levels; l++) {
        final place = MiningRules.placeOf(lay.id, m, l);
        final lvl = MiningRules.level(place, worldId: world);
        if (lvl == null) continue;
        t = t.withMine(
            place,
            t.mine(place).copyWith(opened: {
              for (var k = 0; k < lvl.width * lvl.height; k++)
                if (lvl.rows[k ~/ lvl.width][k % lvl.width] == MineTile.relic) k
            }));
      }
    }
    return t;
  }

  TownState heard(TownState t, RumorFind f) => t.copyWith(
      events: WorldEventsState(
              active: const [caravan], finds: {key: RumorRules.encode(f)})
          .markDone(caravan.uid, i, 'p0'));

  test('reliquia y veta: siempre algo real, y lo mismo para todos', () {
    const town = TownState();
    final (f, t) = RumorRules.pick(town, relic, caravan.uid, world)!;
    expect(codeAt(t, f), MineTile.relic);
    expect(RumorRules.pick(town, relic, caravan.uid, world)!.$1, f);
    expect(RumorRules.decode(RumorRules.encode(f)), f);
    expect(RumorRules.decode('x'), isNull);

    final vein = kWorldEvents
        .def('visitor_chronicler')!
        .actions
        .firstWhere((a) => a.kind == EventActionKind.rumor);
    final (v, tv) = RumorRules.pick(town, vein, 'v@1', world)!;
    expect(MineTile.veins, contains(codeAt(tv, v)));
    expect(MiningRules.parse(v.place)!.$1, kCavernas);
  });

  test('sin reliquias entierra una, que se abre una sola vez', () {
    final empty = noRelics(const TownState());
    final (f, t) = RumorRules.pick(empty, relic, caravan.uid, world)!;
    expect(codeAt(empty, f), isNot(MineTile.relic));
    expect(codeAt(t, f), MineTile.relic);
    final town = heard(t, f);
    expect(RumorRules.finds(town, 'p0', world), [f]);
    // What the host does when it's opened.
    final st = town.mine(f.place);
    final after = town.withMine(
        f.place,
        st.copyWith(
            opened: {...st.opened, f.index},
            grown: {...st.grown}..remove(f.index)));
    expect(codeAt(after, f), isNot(MineTile.relic));
    expect(RumorRules.finds(after, 'p0', world), isEmpty);
  });

  test('solo lo ve quien lo escuchó, y guarda y limpia el lugar', () {
    final (f, t) =
        RumorRules.pick(const TownState(), relic, caravan.uid, world)!;
    final town = heard(t, f);
    expect(RumorRules.finds(town, 'p0', world), [f]);
    expect(RumorRules.finds(town, 'p1', world), isEmpty);
    final back = WorldEventsState.fromJson(town.events.toJson());
    expect(back.finds, town.events.finds);
    expect(back.without(caravan.uid).finds, isEmpty);
    expect(const OverworldMark(OverworldMarkKind.rumor, 0, 0).goal, isTrue,
        reason: 'through fog');
  });

  test('en la mina guía por el pozo o la subida hasta el lugar', () {
    final place = MiningRules.placeOf(kRuinas, 0, 1);
    final f = (place: place, index: 5);
    final top = MiningRules.placeOf(kRuinas, 0, 0);
    final deep = MiningRules.placeOf(kRuinas, 0, 2);
    expect(RumorRules.guide(f, place, world),
        MiningRules.level(place, worldId: world)!.xy(5));
    expect(RumorRules.guide(f, top, world),
        MiningRules.level(top, worldId: world)!.shaft);
    expect(RumorRules.guide(f, deep, world),
        MiningRules.level(deep, worldId: world)!.exit);
    expect(RumorRules.guide(f, kRuinas, world), isNull);
  });

  test('la grieta contada se marca donde está', () {
    const pilgrim =
        ActiveWorldEvent('wanderer_forest', biome: kBosque, start: 10, end: 13);
    const rift =
        ActiveWorldEvent('echo_rift', biome: kCavernas, start: 10, end: 13);
    final r = kWorldEvents
        .def('wanderer_forest')!
        .actions
        .indexWhere((a) => a.kind == EventActionKind.rumor);
    final town = TownState(
        events: const WorldEventsState(active: [pilgrim, rift])
            .markDone(pilgrim.uid, r, 'p0'));
    expect(RumorRules.rifts(town, 'p0', kCavernas),
        [WorldEventRules.spot(town, rift)]);
    expect(RumorRules.rifts(town, 'p1', kCavernas), isEmpty);
    expect(RumorRules.rifts(town, 'p0', kBosque), isEmpty);
  });
}
