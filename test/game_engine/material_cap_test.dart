import 'package:echos_del_tiempo/features/characters/data/account_repository.dart';
import 'package:echos_del_tiempo/features/characters/domain/stash.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/fishing_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/item.dart';
import 'package:echos_del_tiempo/game_engine/models/loot.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/rules/fishing_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

class _Store implements StashStore {
  Stash saved = Stash.empty();
  PlayerProfile? profile;

  @override
  Future<Stash> load() async => saved;

  @override
  Future<void> commit(Stash stash, PlayerProfile p) async {
    saved = stash;
    profile = p;
  }
}

/// Materials over 99 go to the stash (docs/specs/loot.md § 14.2).
void main() {
  const esq = CraftMaterial.esquirla;
  const kind = StackKind.esquirla;

  PlayerProfile rich(int n) =>
      newProfile('Ana', 'guerrero').copyWith(materials: {esq: n});

  Map<String, int> sent(SessionPlayer p) => {
        for (final MapEntry(key: id, value: a) in p.stashAcks.entries)
          if (StashAck.isRecover(id))
            id: a.drops.fold(0, (n, d) => n + (d?.count ?? 0)),
      };

  test('vender pescado por Esquirlas: 99 encima y el resto al alijo', () {
    final e = sessionEngine();
    final fish = kFish.values.firstWhere((f) => f.price >= 25).id;
    final p0 = rich(98);
    final p = p0.copyWith(life: p0.life.copyWith(bag: {fish: 40}));
    final sale = FishingRules.sell(p, species: fish, materials: true)!;
    expect(sale.esquirlas, greaterThan(1));
    var s = e.addPlayer(e.create(), 'p0', p)!.state;
    expect(sent(s.players['p0']!), isEmpty);
    s = act(e, s, 'p0', SellFishAction(species: fish, materials: true));
    final me = s.players['p0']!;
    expect(me.profile.material(esq), 99);
    expect(sent(me).values.single, 98 + sale.esquirlas - 99);
    // Sent once, never again.
    for (var i = 0; i < 5; i++) {
      s = e.tick(s, 0.1).state;
    }
    expect(sent(s.players['p0']!).length, 1);
  });

  test('una partida con 1001 no pierde nada al entrar', () {
    final e = sessionEngine();
    expect(e.progression.normalize(rich(1001)).material(esq), 1001);
    for (final n in [1001, 5000]) {
      final me = e.addPlayer(e.create(), 'p0', rich(n))!.state.players['p0']!;
      expect(me.profile.material(esq), 99);
      expect(sent(me).values.single, n - 99);
      for (final a in me.stashAcks.values) {
        expect(a.drops.every((d) => d!.count <= Stash.maxMaterialStack),
            isTrue);
      }
    }
  });

  test('el alijo toma lo que entra y el resto queda sin recoger', () {
    LootDrop d(int n) => LootDrop.stack(kind, n);
    var st = StashRules.store(Stash.empty(), d(500))!;
    var r = StashRules.recover(st, d(902));
    expect(r.stash.cells[r.stash.cellOf(esq)!]!.count, 999);
    expect((r.toBox, r.boxed), (true, 403));
    expect(r.stash.unclaimed.single.count, 403);
    // The full stash adds to the same pile, and reading it back keeps it.
    r = StashRules.recover(r.stash, d(902));
    st = Stash.fromJson(r.stash.toJson());
    expect(st.unclaimed.map((x) => x.count), [999, 306]);
  });

  test('al cambiar de sala nunca se repite el número de una entrega', () {
    final we = WorldEngine(sessionEngine(zones: true, freeMovement: true));
    final w = we.create(we.engine.create());
    we.addPlayer(w, 'p0', rich(0).copyWith(level: 40));
    final seen = <String, int>{};
    for (var i = 0; i < 6; i++) {
      final room = w.rooms[w.roomOf('p0')]!;
      final p = room.players['p0']!;
      p.profile = p.profile.copyWith(materials: {esq: 99 + 10 + i});
      we.tick(w, 0.1);
      final now = sent(w.rooms[w.roomOf('p0')]!.players['p0']!);
      for (final MapEntry(:key, :value) in now.entries) {
        expect(seen[key] ?? value, value, reason: '$key was reused');
      }
      seen.addAll(now);
      expect(seen.length, i + 1);
      expect(
          we.apply(w, 'p0', TravelAction(i.isEven ? kBosque : kPueblo)),
          isNotNull);
    }
    expect(seen.values.fold(0, (a, b) => a + b), 10 + 11 + 12 + 13 + 14 + 15);
  });

  test('el cliente guarda el sobrante en el alijo de la cuenta', () async {
    final stash = _Store();
    final c = SessionController(
      engine: sessionEngine(),
      store: InMemoryProfileStore(rich(1001)),
      stashStore: stash,
      clock: const SessionClock(autoStart: false),
    );
    addTearDown(c.dispose);
    await c.start();
    for (var i = 0; i < 5; i++) {
      c.advance(0.1);
      await pumpEventQueue();
    }
    expect(c.view!.me!.profile.material(esq), 99);
    // Stash and profile are saved together: nothing lost or doubled.
    final saved = stash.saved;
    expect(stash.profile!.material(esq), 99);
    expect(saved.cells[saved.cellOf(esq)!]!.count, 902);
  });
}
