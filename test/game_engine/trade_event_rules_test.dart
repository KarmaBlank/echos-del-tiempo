import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/smithing_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/trade_events_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/farm_plot.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/trade_event_rules.dart';
import 'package:flutter_test/flutter_test.dart';

TradeRollContext ctx(int seed, int day) => TradeRollContext(
    seed: seed,
    day: day,
    players: 3,
    fishLevel: 30,
    smithLevel: 30,
    raftLakes: const {kBosque: (10, 10), kAbismo: (4, 4)},
    lakes: const {kBosque: (10, 10)},
    weather: (_) => Weather.lluvia,
    vein: ('mine:bosque:0', kBosque, 5, 6),
    readyPlots: const ['1,1'],
    hasCrops: true,
    animals: const ['gallina']);

void main() {
  group('catalog', () {
    test('three legendaries per biome, all materials registered', () {
      for (final b in [kBosque, kRuinas, kCavernas, kGrieta, kAbismo]) {
        expect(legendsOf(b), hasLength(3), reason: b);
      }
      for (final m in [kGemChrono, kGeode, kGeodeCore, kHybridSeed]) {
        expect(kSmithMaterials, contains(m));
      }
    });
  });

  group('rollDay', () {
    test('deterministic and rolls once per day', () {
      final a = TradeEventRules.rollDay(const TradeEventsState(), ctx(7, 3));
      final b = TradeEventRules.rollDay(const TradeEventsState(), ctx(7, 3));
      expect(a.toJson(), b.toJson());
      expect(identical(TradeEventRules.rollDay(a, ctx(7, 3)), a), isTrue);
    });

    test('rates over many days are near the tuning', () {
      var legend = 0, vein = 0, fair = 0;
      const days = 4000;
      for (var d = 1; d <= days; d++) {
        final s = TradeEventRules.rollDay(const TradeEventsState(), ctx(11, d));
        if (s.of(TradeEventKind.legend) != null) legend++;
        if (s.of(TradeEventKind.vein) != null) vein++;
        if (s.of(TradeEventKind.fair) != null) fair++;
      }
      // Rain: every biome in the context has a rain legendary.
      expect(legend / days, closeTo(0.06, 0.02));
      expect(vein / days, closeTo(0.07, 0.02));
      expect(fair, days ~/ 7);
    });

    test('level gate keeps the big events away', () {
      const c = TradeRollContext(
          seed: 1,
          day: 1,
          raftLakes: {kBosque: (1, 1)},
          vein: ('mine:bosque:0', kBosque, 1, 1));
      for (var d = 1; d < 500; d++) {
        final s = TradeEventRules.rollDay(
            const TradeEventsState(),
            TradeRollContext(
                seed: c.seed, day: d, raftLakes: c.raftLakes, vein: c.vein));
        expect(s.of(TradeEventKind.legend), isNull);
        expect(s.of(TradeEventKind.vein), isNull);
      }
    });

    test('legend matches weather and vein HP scales with players', () {
      for (var d = 1; d < 3000; d++) {
        final s = TradeEventRules.rollDay(const TradeEventsState(), ctx(5, d));
        final l = s.of(TradeEventKind.legend);
        if (l != null) {
          expect(kTradeLegends[l.id]!.weathers, contains(Weather.lluvia));
        }
        final v = s.of(TradeEventKind.vein);
        if (v != null) expect(v.maxHp, 500 * 1 * 2);
      }
    });
  });

  group('legend', () {
    const e = TradeEvent(
        kind: TradeEventKind.legend,
        day: 1,
        place: kBosque,
        id: 'leg_bosque_lluvia',
        hp: 900,
        maxHp: 900);

    test('helpers raise the damage up to the cap', () {
      expect(TradeEventRules.reelDamage(30, 0), 210);
      expect(TradeEventRules.reelDamage(30, 2), 315);
      expect(TradeEventRules.reelDamage(30, 9),
          TradeEventRules.reelDamage(30, 4));
    });

    test('caught after enough rounds, rewards split', () {
      var cur = e;
      var caught = false;
      var rounds = 0;
      while (!caught) {
        (cur, caught) = TradeEventRules.reel(cur, 'Ana', 30, ['Beto']);
        rounds++;
      }
      expect(rounds, 4);
      final r = TradeEventRules.legendRewards(cur, 'Ana');
      expect(r['Ana'], (2500, 600));
      expect(r['Beto'], (1000, 240));
    });

    test('three slips and it escapes; slips heal', () {
      var (cur, _) = TradeEventRules.reel(e, 'Ana', 30, const []);
      final hp = cur.hp;
      var esc = false;
      (cur, esc) = TradeEventRules.slip(cur);
      expect(cur.hp, hp + 135);
      expect(esc, isFalse);
      (cur, esc) = TradeEventRules.slip(cur);
      (cur, esc) = TradeEventRules.slip(cur);
      expect(esc, isTrue);
    });

    test('window', () {
      const w = TradeEvent(
          kind: TradeEventKind.legend,
          day: 1,
          place: kAbismo,
          id: 'leg_abismo_reloj');
      expect(TradeEventRules.legendBites(w, 0.5), isTrue);
      expect(TradeEventRules.legendBites(w, 0.2), isFalse);
    });
  });

  group('vein', () {
    const v = TradeEvent(
        kind: TradeEventKind.vein,
        day: 2,
        place: 'mine:bosque:0',
        id: kBosque,
        hp: 900,
        maxHp: 900);

    test('phases are crossed once each', () {
      var (cur, ph) = TradeEventRules.hit(v, 'Ana', 200);
      expect(ph, 0);
      (cur, ph) = TradeEventRules.hit(cur, 'Beto', 200);
      expect(cur.phase, 1);
      expect(ph, 1);
      (cur, ph) = TradeEventRules.hit(cur, 'Ana', 1000);
      expect(cur.hp, 0);
      expect(ph, 1);
      expect(cur.contrib, {'Ana': 700, 'Beto': 200});
    });

    test('split by largest remainder keeps every piece', () {
      final s = TradeEventRules.split({'a': 70, 'b': 20, 'c': 10}, 7);
      expect(s.values.fold<int>(0, (x, y) => x + y), 7);
      expect(s['c'], 1);
      expect(TradeEventRules.split({'a': 99, 'b': 1}, 3), {'a': 3});
    });

    test('loot', () {
      final (cur, _) = TradeEventRules.hit(v, 'Ana', 900);
      final l = TradeEventRules.veinLoot(cur, 3);
      expect(l['Ana']!.$1['rare_amber'], 6);
      expect(l['Ana']!.$1[kGemChrono], 4);
      expect(l['Ana']!.$2, 400);
    });
  });

  test('geode table is deterministic and covers its outcomes', () {
    final seen = <String>{};
    for (var n = 0; n < 200; n++) {
      seen.addAll(TradeEventRules.openGeode(9, n, kBosque).keys);
    }
    expect(seen, {kGemChrono, 'rare_amber', kGeodeCore});
    expect(TradeEventRules.openGeode(9, 4, kBosque),
        TradeEventRules.openGeode(9, 4, kBosque));
  });

  test('shoal twin only near the spot', () {
    const st = TradeEventsState(active: [
      TradeEvent(kind: TradeEventKind.shoal, day: 1, place: kBosque, x: 5, y: 5)
    ]);
    expect(TradeEventRules.shoalTwin(st, kBosque, 6, 6), 0.3);
    expect(TradeEventRules.shoalTwin(st, kBosque, 20, 6), 0);
    expect(TradeEventRules.shoalTwin(st, kRuinas, 5, 5), 0);
  });

  test('weather fish', () {
    expect(TradeEventRules.weatherFish(kBosque, Weather.despejado), isNull);
    expect(TradeEventRules.weatherFish(kBosque, Weather.lluvia), 'trucha_musgo');
    expect(TradeEventRules.weatherFish(kBosque, Weather.tormenta), 'lucio_runico');
  });

  test('contest keeps the best, only on fair days', () {
    const fair = TradeEventsState(
        active: [TradeEvent(kind: TradeEventKind.fair, day: 7, place: '')]);
    var s = TradeEventRules.contest(fair, 'fish', 'Ana', 50);
    s = TradeEventRules.contest(s, 'fish', 'Beto', 40);
    expect(s.contests['fish'], ('Ana', 50));
    expect(TradeEventRules.contest(const TradeEventsState(), 'fish', 'A', 9)
        .contests, isEmpty);
  });

  test('orders and books', () {
    final o = TradeEventRules.orders(1, 7, kRuinas);
    expect(o, hasLength(3));
    expect(o.first.credits, (800 * 2 * 1.25).round());
    final all = {...kTradeBooks['gems']!};
    expect(TradeEventRules.canClaimBook(all, 'gems'), isTrue);
    expect(TradeEventRules.canClaimBook({...all, 'book:gems'}, 'gems'),
        isFalse);
  });

  test('state and trophies survive JSON', () {
    final s = TradeEventRules.rollDay(const TradeEventsState(), ctx(7, 14));
    final town = const TownState().copyWith(trade: s);
    final back = TownState.fromJson(town.toJson());
    expect(back.trade.toJson(), s.toJson());
    final life = LifeSkills().addTrophy('trophy:leg_abismo_fin');
    expect(LifeSkills.fromJson(life.toJson()).trophies,
        {'trophy:leg_abismo_fin'});
  });

  test('pests scale with the farm tool and Farming, and spoil nearby plots',
      () {
    expect(TradeEventRules.pestDamage(0, 0), 10);
    expect(TradeEventRules.pestDamage(2, 10),
        30 + TradeEventRules.t.i('veinHitPerLevel') * 10);
    const e = TradeEvent(
        kind: TradeEventKind.pest, day: 1, place: '', id: '5,5', x: 5, y: 5);
    expect(TradeEventRules.pestPlots(e, ['4,4', '5,6', '7,5', '6,6']),
        ['4,4', '5,6', '6,6']);
  });

  test('the pest lands on a growing plot', () {
    for (var seed = 0; seed < 400; seed++) {
      final st = TradeEventRules.rollDay(
          const TradeEventsState(),
          TradeRollContext(
              seed: seed, day: 3, hasCrops: true, cropPlots: const ['9,4']));
      final p = st.of(TradeEventKind.pest);
      if (p == null) continue;
      expect((p.id, p.x, p.y), ('9,4', 9, 4));
      return;
    }
    fail('no pest rolled');
  });

  test('a spoiled plot keeps its blight in the save', () {
    const pl = FarmPlot(seed: 'x', blight: 0.25);
    expect(FarmPlot.fromJson(pl.toJson()).blight, 0.25);
    expect(const FarmPlot().toJson().containsKey('bl'), isFalse);
  });
}
