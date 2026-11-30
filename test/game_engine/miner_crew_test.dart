import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/mine_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/biome_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mine_work_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Crews (docs/specs/mining_smithing.md § 1.7): limit per player, bag,
/// level changes.
void main() {
  test('contratar en cada nivel: trae su pico y cuesta igual que mejorarlo',
      () {
    for (var level = 0; level < MiningRules.levels; level++) {
      final c = MineWorkRules.hireCost(level);
      expect(c.tier, MiningRules.reqTier(level).clamp(0, kMineTools.last.tier));
      var gold = MiningRules.t.i('minerCost');
      var ingots = 0;
      for (var i = 1; i <= c.tier; i++) {
        gold += MineWorkRules.upgradeCost(i)!.gold;
        ingots += MineWorkRules.upgradeCost(i)!.n;
      }
      expect(c.gold, gold);
      expect(c.ingots.values.fold(0, (a, b) => a + b), ingots);
    }
    expect(MineWorkRules.hireCost(0).ingots, isEmpty);
    expect(MineWorkRules.hireCost(1).ingots, isNotEmpty);
  });

  final step = MiningRules.t.d('minerStepSec');
  final max = MiningRules.t.i('minerMax');
  String at(int l) => MiningRules.placeOf(kBosque, 0, l);
  MineLevel lvl(int l) => MiningRules.level(at(l), worldId: 'w1')!;

  /// Level [l] with every vein already mined, except [keep].
  MineLevelState emptied(int l, {bool station = true, int keep = 0}) {
    final v = [
      for (var y = 0; y < lvl(l).height; y++)
        for (var x = 0; x < lvl(l).width; x++)
          if (MineTile.veins.contains(lvl(l).rows[y][x])) lvl(l).idx(x, y)
    ];
    return MineLevelState(
        station: station, dug: v.take(v.length - keep).toSet());
  }

  MinerState miner(int l, {int id = 1, Map<String, int> bag = const {}}) {
    final (x, y) = MineWorkRules.minerSpawn(lvl(l));
    return MinerState(x, y, id: id, owner: 'Ana', tier: 4, bag: bag);
  }

  test('el minero lleva la bolsa llena a la vagoneta de su nivel', () {
    var st = MineLevelState(station: true, miners: [miner(0)]);
    var carried = 0;
    for (var i = 1; i < 2000 && st.cart.total == 0; i++) {
      carried = st.miners.single.bagTotal;
      st = MineWorkRules.minerStep(lvl(0), st, i * step, () => 0.5);
    }
    expect(carried, greaterThanOrEqualTo(MiningRules.t.i('minerBag')));
    expect(st.cart.total, carried, reason: 'nothing is lost on the way');
    expect(st.miners.single.bag, isEmpty);
    final m = st.miners.single;
    expect(
        (m.x - lvl(0).station.$1).abs() + (m.y - lvl(0).station.$2).abs(),
        lessThanOrEqualTo(MineWorkRules.kMinerDropTiles));
  });

  test('con la vagoneta afuera espera con la bolsa y sigue al volver', () {
    var st = MineLevelState(
        station: true,
        cart: const MineCart(phase: CartPhase.town),
        miners: [miner(0, bag: const {'ore_copper': 50})]);
    for (var i = 1; i < 10; i++) {
      st = MineWorkRules.minerStep(lvl(0), st, i * step, () => 0.5);
    }
    expect(st.miners.single.bagTotal, 50);
    st = st.copyWith(cart: const MineCart());
    st = MineWorkRules.minerStep(lvl(0), st, 20, () => 0.5);
    expect(st.miners.single.bag, isEmpty);
    expect(st.cart.total, 50);
    expect(st.cart.phase, CartPhase.toTown);
    // What lands in a cart rolling back is still there when it arrives.
    final back = MineWorkRules.cartTick(
        const MineCart(phase: CartPhase.back, load: {'ore_copper': 4}), 9999);
    expect((back.phase, back.total), (CartPhase.mine, 4));
  });

  test('sin vetas: vacía, saltea niveles sin estación y vuelve arriba', () {
    var mines = {
      at(0): emptied(0).copyWith(miners: [
        miner(0, bag: const {'ore_copper': 3})
      ]),
      at(1): const MineLevelState(),
      at(2): const MineLevelState(station: true),
    };
    final rest = <int, double>{};
    var now = 0.0;
    void run(int n) {
      for (var i = 0; i < n; i++) {
        now += step;
        mines = MineWorkRules.crewStep(mines, now, () => 0.5,
            worldId: 'w1', rest: rest);
      }
    }

    run(5);
    expect(MineWorkRules.find(mines, 1), (at(2), 0));
    expect(mines[at(0)]!.cart.total, 3, reason: 'left in its own level');
    expect(mines[at(2)]!.cart.total, 0);
    // Nothing left below, veins above again: back to the top.
    mines = {
      at(0): const MineLevelState(station: true),
      at(2): emptied(2).copyWith(miners: [miner(2)]),
    };
    run(5);
    expect(MineWorkRules.find(mines, 1)!.$1, at(0));
    // No work anywhere: it rests, it is never lost, and it goes on.
    mines = {
      at(0): emptied(0).copyWith(miners: [miner(0)])
    };
    run(5);
    expect(rest.keys, [1]);
    mines = {...mines, at(1): const MineLevelState(station: true)};
    run((MiningRules.t.d('minerRestSec') / step).ceil() + 3);
    expect(MineWorkRules.find(mines, 1)!.$1, at(1));
  });

  test('una veta con dueño no hace ir y venir a otro minero', () {
    final busy = emptied(1, keep: 1);
    var mines = {
      at(0): emptied(0).copyWith(miners: [miner(0)]),
      at(1): busy.copyWith(miners: [miner(1, id: 2)]),
    };
    if (MineWorkRules.route(lvl(1), busy, miner(1).x, miner(1).y, tier: 4) ==
        null) {
      fail('the vein kept must be reachable');
    }
    final rest = <int, double>{};
    for (var i = 1; i < 6; i++) {
      mines = MineWorkRules.crewStep(mines, i * step, () => 0.5,
          worldId: 'w1', rest: rest);
    }
    expect(MineWorkRules.find(mines, 1)!.$1, at(0));
    expect(rest.keys, contains(1));
  });

  test('el tiempo de las vetas y vagonetas sigue entre sesiones cortas', () {
    final p = at(0);
    final sec = MiningRules.t.d('regrowSec');
    var town = TownState(mines: {
      p: MineLevelState(
          station: true,
          regrow: {5: sec},
          cart: const MineCart(phase: CartPhase.toTown, t: 0)),
    }, wild: const {'bosque:1': 230, 'bosque:2': 50});
    for (var k = 1; k <= 2; k++) {
      // 100 s played, saved and opened again with the clock at 0.
      town = TownState.fromJson(
          MiningRules.toSave(BiomeRules.toSave(town, 100), 100).toJson());
      town = MiningRules.rebase(BiomeRules.rebase(town, 0), 0);
      expect(town.mines[p]!.regrow[5], sec - 100 * k);
      expect(town.mines[p]!.cart.t, -100.0 * k);
      expect(town.wild, {'bosque:1': 230 - 100 * k});
    }
    // Saved long after it was due: ready at once, never negative.
    town = MiningRules.toSave(town, 99999);
    expect(town.mines[p]!.regrow[5], 0);
  });

  test('sin vetas para su pico dice cuál necesita en la mina', () {
    final m = miner(0).copyWith(tier: 0);
    final mines = {
      at(0): emptied(0).copyWith(miners: [m])
    };
    int? need(MinesState s, [MinerState? who]) =>
        MineWorkRules.pickNeeded(s, at(0), who ?? m, 'w1');
    expect(need(mines), isNull, reason: 'nothing left anywhere open');
    final below = {...mines, at(1): const MineLevelState(station: true)};
    expect(need(below), MiningRules.reqTier(lvl(1).level));
    expect(need({...mines, at(1): const MineLevelState()}), isNull,
        reason: 'no station there');
    expect(need(below, miner(0)), isNull, reason: 'the best pick already');
    // It really stays with its pick and goes on with the one it needs.
    String place(int tier) {
      var s = {
        ...below,
        at(0): emptied(0).copyWith(miners: [m.copyWith(tier: tier)])
      };
      final rest = <int, double>{};
      for (var i = 1; i < 6; i++) {
        s = MineWorkRules.crewStep(s, i * step, () => 0.5,
            worldId: 'w1', rest: rest);
      }
      return MineWorkRules.find(s, 1)!.$1;
    }

    expect(place(0), at(0));
    expect(place(need(below)!), at(1));
  });

  test('cada nivel de pico camina y pica más rápido', () {
    expect(MineWorkRules.stepSec(0), step);
    expect(MineWorkRules.stepSec(4), closeTo(step / 2, 1e-9));
    // Blows and tiles in the same time, alone on the same level.
    int dug(int tier) {
      var st = MineLevelState(
          station: true, miners: [miner(0).copyWith(tier: tier)]);
      for (var i = 1; i <= 900; i++) {
        st = MineWorkRules.minerStep(
            lvl(0), st, i * MineWorkRules.tickSec, () => 0.5);
      }
      return st.dug.length;
    }

    final slow = dug(0), fast = dug(4);
    expect(slow, greaterThan(0));
    expect(fast, greaterThan(slow * 1.5));
  });

  test('con ritmos distintos nadie se pisa ni se traba', () {
    final (x, y) = MineWorkRules.minerSpawn(lvl(0));
    var mines = {at(0): MineLevelState(station: true, miners: [
      for (var i = 0; i < 4; i++)
        MinerState(x, y, id: i + 1, owner: 'Ana', tier: i + 1),
    ])};
    final rest = <int, double>{};
    final moves = <int, int>{};
    for (var i = 1; i <= 3000; i++) {
      final now = i * MineWorkRules.tickSec;
      final before = mines[at(0)]!;
      mines = MineWorkRules.crewStep(mines, now, () => 0.5,
          worldId: 'w1', rest: rest);
      final st = mines[at(0)]!;
      for (final m in st.miners) {
        final o = before.miners.singleWhere((b) => b.id == m.id);
        if ((o.x, o.y) != (m.x, m.y)) {
          moves[m.id] = (moves[m.id] ?? 0) + 1;
        }
      }
      if (i > 100) {
        expect({for (final m in st.miners) (m.x, m.y)}, hasLength(4));
      }
    }
    expect(moves.keys.toSet(), {1, 2, 3, 4});
  });

  test('el golpe apunta al bloque que pica, y solo si pica', () {
    var st = MineLevelState(station: true, miners: [miner(0)]);
    expect(MineWorkRules.digTarget(lvl(0), st, st.miners.single), isNull);
    for (var i = 1; i < 500 && st.miners.single.work == 0; i++) {
      st = MineWorkRules.minerStep(lvl(0), st, i * step, () => 0.5);
    }
    final m = st.miners.single;
    final (tx, ty) = MineWorkRules.digTarget(lvl(0), st, m)!;
    expect((tx - m.x).abs() + (ty - m.y).abs(), 1);
    expect(MineTile.breakable,
        contains(MiningRules.tileAt(lvl(0), st, tx, ty)));
  });

  test('por qué está parado: vetas, reservas, vagoneta', () {
    MinerStatus? of(MineLevelState st, [int id = 1]) =>
        MineWorkRules.statuses(lvl(0), st)[id];
    const fresh = MineLevelState(station: true);
    expect(of(fresh.copyWith(miners: [miner(0)])), MinerStatus.working);
    expect(of(emptied(0).copyWith(miners: [miner(0)])), MinerStatus.noVeins);
    // The only vein is already the first miner's.
    final one =
        emptied(0, keep: 1).copyWith(miners: [miner(0), miner(0, id: 2)]);
    expect((of(one), of(one, 2)), (MinerStatus.working, MinerStatus.noVeins));
    final full = fresh.copyWith(miners: [
      miner(0, bag: {'ore_copper': MiningRules.t.i('minerBag')})
    ]);
    for (final (phase, want) in [
      (CartPhase.mine, MinerStatus.unloading),
      (CartPhase.toTown, MinerStatus.cartAway),
      (CartPhase.town, MinerStatus.cartInTown),
      (CartPhase.back, MinerStatus.cartAway),
    ]) {
      expect(of(full.copyWith(cart: MineCart(phase: phase))), want);
    }
  });

  test('partidas viejas: cada minero recibe un id y nadie se pierde', () {
    final mines = MineWorkRules.withIds({
      at(0): const MineLevelState(
          station: true, miners: [MinerState(1, 1), MinerState(2, 1)]),
      at(1): const MineLevelState(
          station: true, miners: [MinerState(1, 1, id: 5, owner: 'Ana')]),
    });
    final ids = [for (final s in mines.values) for (final m in s.miners) m.id];
    expect(ids.toSet(), {5, 6, 7});
    expect(MineWorkRules.owned(mines, at(0), 'Ana'), 1);
    // Another mine has its own count, and is out of reach to dismiss.
    final other = MiningRules.placeOf(kBosque, 1);
    expect(MineWorkRules.owned(mines, other, 'Ana'), 0);
    expect(MineWorkRules.toFire(mines, other, 'Ana'), isNull);
    final m = miner(0, bag: const {'ore_copper': 2});
    expect(MinerState.fromJson(m.toJson())!.toJson(), m.toJson());
    // Dismissing: own first, never another player's; the bag is kept.
    expect(MineWorkRules.toFire(mines, at(0), 'Ana')!.$2.id, 5);
    expect(MineWorkRules.toFire(mines, at(0), 'Beto')!.$2.owner, '');
    final out = MineWorkRules.fire({
      at(0): MineLevelState(station: true, miners: [m])
    }, 1);
    expect(out[at(0)]!.miners, isEmpty);
    expect(out[at(0)]!.cart.total, 2);
  });

  test('cooperativo: 3 por jugador en cada mina, en salas distintas', () {
    final we = WorldEngine(sessionEngine(zones: true, freeMovement: true));
    final w = we.create(we.engine.create());
    final pay = MineWorkRules.hireCost(1);
    for (final (id, name) in [('p0', 'Ana'), ('p1', 'Beto')]) {
      final p = newProfile(name, 'guerrero');
      we.addPlayer(
          w,
          id,
          p.copyWith(
              level: 40,
              credits: 100000,
              life: p.life.copyWith(ores: {
                for (final e in pay.ingots.entries)
                  e.key: id == 'p0' ? e.value * max : 0,
              })));
    }
    we.setAll(
        w,
        (s) => s
          ..town = s.town.copyWith(mines: {
            for (var l = 0; l < 2; l++)
              at(l): const MineLevelState(station: true),
            MiningRules.placeOf(kBosque, 1): const MineLevelState(station: true)
          }));
    bool go(String id, String to) => we.apply(w, id, TravelAction(to)) != null;
    bool hire(String id) =>
        we.apply(w, id, const MineAction(MineOp.hire)) != null;
    for (final id in ['p0', 'p1']) {
      expect(go(id, kBosque), isTrue);
      expect(go(id, at(0)), isTrue);
    }
    expect(hire('p0'), isTrue);
    expect(go('p0', at(1)), isTrue);
    expect(w.roomOf('p0'), isNot(w.roomOf('p1')));
    // Deeper, it comes with the pick of that level and pays for it.
    final gold = w.rooms[w.roomOf('p0')]!.players['p0']!.profile.credits;
    // The level does not matter: the total of the mine does.
    for (var i = 1; i < max; i++) {
      expect(hire('p0'), isTrue);
      expect(w.town.town.mine(at(1)).miners.last.tier, pay.tier);
    }
    final after = w.rooms[w.roomOf('p0')]!.players['p0']!.profile;
    expect(after.credits, gold - pay.gold * (max - 1));
    for (final e in pay.ingots.entries) {
      expect(after.life.ore(e.key), e.value);
    }
    expect(hire('p0'), isFalse);
    // With the gold but no ingots, the host refuses.
    expect(go('p1', at(1)), isTrue);
    expect(hire('p1'), isFalse);
    expect(go('p1', at(0)), isTrue);
    // The other player has their own limit.
    for (var i = 0; i < max; i++) {
      expect(hire('p1'), isTrue);
    }
    expect(hire('p1'), isFalse);
    for (var i = 0; i < 1200; i++) {
      we.tick(w, 0.1);
    }
    for (final r in w.rooms.values) {
      final ms = [for (final s in r.town.mines.values) ...s.miners];
      expect(ms.map((m) => m.id).toSet().length, 2 * max);
      expect(ms.length, 2 * max, reason: 'no one lost or doubled');
    }
    // Dismissing only takes your own, and frees one place.
    expect(we.apply(w, 'p0', const MineAction(MineOp.fire)), isNotNull);
    expect(MineWorkRules.owned(w.town.town.mines, at(0), 'Ana'), max - 1);
    expect(MineWorkRules.owned(w.town.town.mines, at(0), 'Beto'), max);
    expect(hire('p0'), isTrue);
    expect(hire('p0'), isFalse);
    // Another mine: three more, and the first one keeps its own.
    final other = MiningRules.placeOf(kBosque, 1);
    for (final to in [at(0), kBosque, other]) {
      expect(go('p0', to), isTrue, reason: to);
    }
    for (var i = 0; i < max; i++) {
      expect(hire('p0'), isTrue);
    }
    expect(hire('p0'), isFalse);
    expect(MineWorkRules.owned(w.town.town.mines, other, 'Ana'), max);
    expect(MineWorkRules.owned(w.town.town.mines, at(0), 'Ana'), max);
  });
}
