import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/fishing_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/trade_events_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/farming_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/trade_event_rules.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Trade events through the host (trade_events.md).
void main() {
  test('tev ops travel on the wire', () {
    for (final op in [CozyOp.tevReel, CozyOp.tevMine, CozyOp.tevBook]) {
      final a = ActionJson.fromJson(
          ActionJson.toJson(CozyAction(op, id: 'gems'))) as CozyAction;
      expect((a.op, a.id), (op, 'gems'));
    }
  });

  test('the host rolls the day once', () {
    final e = sessionEngine(zones: true);
    var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!.state;
    s.town = s.town.copyWith(sky: const SkyState(seed: 3, day: 7));
    s = wait(e, s, 0.1);
    expect(s.town.trade.day, 7);
    // Day 7 is a fair day.
    expect(s.town.trade.of(TradeEventKind.fair), isNotNull);
  });

  test('pests: shared hoe hits in reach, reward for every contributor', () {
    final e = sessionEngine(zones: true);
    var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!.state;
    s = e.addPlayer(s, 'p1', newProfile('Beto', 'guerrero'))!.state;
    final p0 = s.players['p0']!, p1 = s.players['p1']!;
    final tx = (p0.x / 16).floor(), ty = (p0.y / 16).floor();
    p1.x = p0.x + 2000;
    p1.y = p0.y;
    s.town = s.town.copyWith(
        sky: const SkyState(seed: 3, day: 5),
        trade: TradeEventsState(day: 5, active: [
          TradeEvent(
              kind: TradeEventKind.pest,
              day: 5,
              place: '',
              id: '$tx,$ty',
              x: tx,
              y: ty,
              hp: 20,
              maxHp: 20)
        ]));
    // Out of reach: refused (the host keeps the range check).
    expect(e.apply(s, 'p1', const CozyAction(CozyOp.tevClear)), isNull);
    s = act(e, s, 'p0', const CozyAction(CozyOp.tevClear));
    final p = s.players['p0']!.profile;
    expect(
        s.town.trade.of(TradeEventKind.pest)!.hp,
        20 -
            TradeEventRules.pestDamage(FarmingRules.hoeOf(p).rarity.index,
                FarmingRules.level(p)),
        reason: 'the hoe and Farming, not the pick');
    s = wait(e, s, 0.3);
    s.players['p1']!
      ..x = s.players['p0']!.x
      ..y = s.players['p0']!.y;
    s = act(e, s, 'p1', const CozyAction(CozyOp.tevClear));
    expect(s.town.trade.of(TradeEventKind.pest), isNull);
    expect(s.players['p0']!.profile.credits, greaterThanOrEqualTo(150));
    expect(s.players['p1']!.profile.credits, greaterThanOrEqualTo(150));
  });

  test('geode, claims and books', () {
    final e = sessionEngine(zones: true);
    var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!.state;
    final p = s.players['p0']!;
    p.profile = p.profile.copyWith(
        life: p.profile.life.addOres({kGeode: 1}));
    s.town = s.town.copyWith(
        sky: const SkyState(seed: 3, day: 5),
        trade: const TradeEventsState(day: 5, active: [
          TradeEvent(
              kind: TradeEventKind.cross, day: 5, place: '', id: kHybridSeed)
        ]));
    s = act(e, s, 'p0', const CozyAction(CozyOp.tevGeode));
    expect(s.players['p0']!.profile.life.ore(kGeode), 0);
    expect(s.town.trade.geodes, 1);
    s = act(e, s, 'p0', const CozyAction(CozyOp.tevClaim, id: 'cross'));
    expect(s.players['p0']!.profile.life.ore(kHybridSeed), 1);
    expect(e.apply(s, 'p0', const CozyAction(CozyOp.tevClaim, id: 'cross')),
        isNull);
    final q = s.players['p0']!;
    q.profile = q.profile.copyWith(
        life: q.profile.life.copyWith(
            trophies: {...q.profile.life.trophies, ...kTradeBooks['gems']!}));
    final before = q.profile.credits;
    s = act(e, s, 'p0', const CozyAction(CozyOp.tevBook, id: 'gems'));
    expect(s.players['p0']!.profile.credits, before + 5000);
    expect(e.apply(s, 'p0', const CozyAction(CozyOp.tevBook, id: 'gems')),
        isNull);
  });

  test('legend needs the raft', () {
    final e = sessionEngine(zones: true);
    var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!.state;
    s = act(e, s, 'p0', const TravelAction(kBosque));
    s.town = s.town.copyWith(
        trade: const TradeEventsState(day: 5, active: [
      TradeEvent(
          kind: TradeEventKind.legend,
          day: 5,
          place: kBosque,
          id: 'leg_bosque_raiz',
          hp: 900,
          maxHp: 900)
    ]));
    final p = s.players['p0']!;
    expect(
        e.apply(s, 'p0', const CozyAction(CozyOp.tevReel)), isNull,
        reason: 'on foot at ${p.x},${p.y}');
  });

  test('fair day: normal sales at the trader pay ×fairSellMult', () {
    int sale(bool fair) {
      final e = sessionEngine(zones: true);
      var s =
          e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!.state;
      final p = s.players['p0']!;
      final fish = kFish.values
          .firstWhere((f) => f.price >= 40 && f.rarity != FishRarity.legendario);
      p.profile = p.profile.copyWith(
          credits: 0, life: p.profile.life.addFish(fish.id, 4));
      s.town = s.town.copyWith(
          sky: const SkyState(seed: 3, day: 5),
          trade: TradeEventsState(day: 5, active: [
            if (fair)
              const TradeEvent(kind: TradeEventKind.fair, day: 5, place: '')
          ]));
      s = act(e, s, 'p0', SellFishAction(species: fish.id));
      return s.players['p0']!.profile.credits;
    }

    final normal = sale(false), fair = sale(true);
    expect(normal, greaterThan(0));
    expect(fair, (normal * TradeEventRules.t.d('fairSellMult')).round());
  });
}
