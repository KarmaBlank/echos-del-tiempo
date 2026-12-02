// The Coliseum over the real protocol (docs/specs/tournament.md § 6, § 8
// and § 10): the same controllers the UI uses, talking JSON in memory.
import 'dart:async';
import 'dart:convert';

import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/ascension_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/ascension.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/bestiary.dart';
import 'package:echos_del_tiempo/game_engine/models/duel.dart';
import 'package:echos_del_tiempo/game_engine/models/duel_key.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/tournament.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game_engine/session_test_helpers.dart';
import '../helpers/build_templates_fixture.dart';

final _keys = {for (final c in ['a', 'b', 'c']) c: c * 32};

/// A disk that only writes when the test says so.
class _SlowStore implements ProfileStore {
  final inner = InMemoryProfileStore();
  Completer<void>? gate;

  @override
  Future<PlayerProfile?> load() => inner.load();

  @override
  Future<void> save(PlayerProfile p) async {
    if (gate case final g?) await g.future;
    await inner.save(p);
  }
}

PlayerProfile _fighter(String name, String cls) {
  final asc = kAscensions.values.firstWhere((a) => a.classId == cls);
  return newProfile(name, cls)
      .copyWith(level: 30, ascension: AscensionProgress(id: asc.id));
}

void main() {
  setUpAll(installBuildTemplates);

  late LoopbackHub hub;
  late List<SessionController> all;
  late List<TownState> saved;
  late InMemoryBestiaryStore bestiary;
  late SessionController host;

  Future<SessionController> open(TownState town) async {
    final net = LoopbackNetSession(hub);
    final p = _fighter('Host', 'guerrero');
    await net.connect(SessionConfig(profile: p));
    final c = SessionController(
      engine: sessionEngine(freeMovement: true),
      store: InMemoryProfileStore(p),
      bestiaryStore: bestiary,
      duelKeyStore: InMemoryDuelKeyStore(_keys['a']),
      clock: const SessionClock(autoStart: false),
      net: net,
      world: WorldSave(
          id: 'w',
          name: 'W',
          label: WorldLabel.cooperativo,
          created: DateTime.utc(2026, 11, 1),
          town: town),
      onWorldTown: (_, t) => saved.add(t),
    );
    all.add(c);
    await c.start();
    return c;
  }

  Future<SessionController> join(String name, String cls, String key,
      [ProfileStore? store]) async {
    final net = LoopbackNetSession(hub);
    final p = await store?.load() ?? _fighter(name, cls);
    await net.connect(SessionConfig(
        profile: p, roomCode: host.net!.roomCode, duelKey: _keys[key]));
    final c = SessionController(
      engine: sessionEngine(freeMovement: true),
      store: store ?? InMemoryProfileStore(p),
      duelKeyStore: InMemoryDuelKeyStore(_keys[key]),
      clock: const SessionClock(autoStart: false),
      net: net,
    );
    all.add(c);
    await c.start();
    return c;
  }

  /// [seconds] of game for everyone.
  Future<void> run([double seconds = 0.1]) async {
    for (var t = 0.0; t < seconds - 1e-9; t += 0.1) {
      for (final c in all) {
        if (c.mounted && c != host) c.advance(0.1);
      }
      await pumpEventQueue(times: 5);
      if (host.mounted) host.advance(0.1);
      await pumpEventQueue(times: 5);
    }
  }

  Future<void> until(bool Function() done, {double max = 90}) async {
    for (var t = 0.0; t < max; t += 0.1) {
      if (done()) return;
      await run();
    }
    fail('never happened');
  }

  setUp(() {
    hub = LoopbackHub();
    all = [];
    saved = [];
    bestiary = InMemoryBestiaryStore();
  });

  tearDown(() async {
    for (final c in all) {
      if (c.mounted) c.dispose();
    }
    await pumpEventQueue();
  });

  SessionBattle? duel(SessionController c) =>
      c.session?.battle?.duel == null ? null : c.session!.battle;

  /// Host and Ana sign up for a test tournament and play until they are
  /// in their first duel (whoever has it), always giving up before.
  Future<SessionController> startTest(SessionController ana) async {
    expect(host.tourneyAct(const TourneyTestAction()), isTrue);
    await run(0.5);
    final id = ana.town.tournamentTest!.id;
    host.tourneyAct(TourneySignupAction(id));
    ana.tourneyAct(TourneySignupAction(id));
    await run(0.5);
    expect(host.town.tournamentTest!.entrants, hasLength(2));
    expect(ana.town.tournamentTest!.byPlayer(ana.localId)!.name, 'Ana');
    expect(host.tourneyAct(TourneyStartAction(id)), isTrue);
    await until(() {
      for (final c in [host, ana]) {
        final s = c.runningTourney?.state;
        final me = s?.byPlayer(c.localId);
        if (s != null && me != null && !me.ready && !s.live) {
          final p = s.bracket!.pair(s.bracket!.current!)!;
          if (p.$1 == me.id || p.$2 == me.id) {
            c.tourneyAct(TourneyReadyAction(s.id, true));
          }
        }
      }
      return host.town.tournamentTest!.live;
    });
    await run(0.5);
    return duel(host) != null ? host : ana;
  }

  test('a duel over the network: watching, coming back, pause and no keys',
      () async {
    host = await open(const TownState(sky: SkyState(day: 5, seed: 3)));
    final ana = await join('Ana', 'maga', 'b');
    final bea = await join('Bea', 'tirador', 'c');
    await run(0.5);
    final fighter = await startTest(ana);
    // Nobody gets the keys.
    for (final c in [ana, bea]) {
      final town = jsonEncode(c.town.farmJson());
      for (final k in _keys.values) {
        expect(town, isNot(contains(k)));
        expect(jsonEncode(c.session!.playerList
            .map((p) => p.profile.toJson())
            .toList()), isNot(contains(k)));
      }
      for (final e in c.town.tournamentTest!.entrants) {
        expect(e.key, isEmpty);
      }
    }
    // Invited to watch, and the arena is only a room of its own.
    expect(bea.runningTourney!.state.live, isTrue);
    expect(bea.runningTourney!.test, isTrue);
    expect(duel(bea), isNull);
    expect(bea.session!.away.map((a) => a.placeId), contains('arena'));
    final fight = bea.runningTourney!.state.fight!;
    bea.enterArena(fight);
    await until(() => duel(bea) != null, max: 3);
    expect(bea.view!.duelFighter, isNull);
    expect(bea.view!.myTurn, isFalse);
    expect(duel(bea)!.state.party, hasLength(1));

    final f = fighter.view!.duelFighter!;
    await until(() => fighter.view!.myTurn);
    // A spectator can't play or give up for anyone.
    bea.battleCommand(const AttackCommand());
    bea.surrenderDuel(fight);
    await run(0.3);
    expect(duel(host.session?.battle?.duel == null ? bea : host)!.state.duel!
        .fighters[f]!.actions, 0);
    expect(fighter.view!.myTurn, isTrue);

    // The player sees its fighter on the party side.
    expect(fighter.view!.shownBattle!.party.first.id, f);

    // Paused: nothing moves.
    host.pauseGroup(true);
    await run(0.5);
    final left = duel(bea)!.turnTime;
    await run(3);
    expect(duel(bea)!.turnTime, closeTo(left, 0.01));
    host.pauseGroup(false);
    await run(0.5);

    expect(fighter.battleCommand(const AttackCommand()), isTrue);
    await until(
        () => duel(bea)!.state.duel!.fighters[f]!.actions == 1,
        max: 5);
    bea.leaveArena();
    await until(() => duel(bea) == null, max: 3);
    expect(bea.session!.place, isNull);

    // Giving up: the result is saved, with no prizes in a test.
    fighter.surrenderDuel(fight);
    await until(() => !host.town.tournamentTest!.live, max: 5);
    await until(() => duel(fighter) == null, max: 20);
    expect(host.town.tourneyPrizes, isEmpty);
    expect(await bestiary.load(), isEmptyBestiary);
    expect(saved, isNotEmpty);
    expect(saved.last.tournamentTest, isNotNull);
  });

  test('a client that drops comes back to its fighter with its key', () async {
    host = await open(const TownState(sky: SkyState(day: 5, seed: 3)));
    var ana = await join('Ana', 'maga', 'b');
    final bea = await join('Bea', 'tirador', 'c');
    await run(0.5);
    // The host leaves the tournament: only Ana fights.
    expect(host.tourneyAct(const TourneyTestAction()), isTrue);
    await run(0.3);
    final id = host.town.tournamentTest!.id;
    ana.tourneyAct(TourneySignupAction(id));
    await run(0.3);
    ana.tourneyAct(TourneyStartAction(id));
    await until(() {
      final s = ana.runningTourney?.state;
      final me = s?.byPlayer(ana.localId);
      if (s != null && me != null && !me.ready && !s.live) {
        final p = s.bracket!.pair(s.bracket!.current!)!;
        if (p.$1 == me.id || p.$2 == me.id) {
          ana.tourneyAct(TourneyReadyAction(id, true));
        }
      }
      return duel(ana) != null;
    });
    final f = ana.view!.duelFighter!;
    final fight = duel(ana)!.duel!.fight;
    bea.enterArena(fight);
    await until(() => ana.view!.myTurn && duel(bea) != null);
    final old = ana.localId;
    ana.dispose();
    await ana.net!.disconnect();
    await until(() => duel(bea)!.duel!.paused, max: 5);
    final away = duel(bea)!.duel!.seats[f]!.away;
    ana = await join('Ana', 'maga', 'b');
    await until(() => duel(ana) != null && ana.view!.myTurn, max: 10);
    expect(ana.localId, isNot(old));
    expect(ana.view!.duelFighter, f);
    expect(duel(ana)!.duel!.seats[f]!.away, lessThanOrEqualTo(away));
    expect(duel(bea)!.duel!.paused, isFalse);

    // The host leaves: everyone is told and the fight is not decided.
    await host.saveNow();
    await host.net!.disconnect();
    await pumpEventQueue();
    expect(ana.view!.disconnected, isNotNull);
    expect(saved.last.tournamentTest!.fight, fight);
    // Opened again, the same fight starts over.
    final town = TownState.fromJson(
        jsonDecode(jsonEncode(saved.last.toJson())) as Map<String, Object?>);
    expect(town.tournamentTest!.fight, fight);
    expect(town.tournamentTest!.live, isFalse);
  });

  test('a prize is only confirmed once it is on disk', () async {
    const id = 'dddddddddddddddddddddddddddddddd';
    host = await open(TownState(
        sky: const SkyState(day: 5, seed: 3),
        tourneyPrizes: [
          TourneyPrize(id: id, key: _keys['b']!, gold: 500, champion: true),
          TourneyPrize(id: id, key: _keys['a']!, gold: 100),
        ]));
    // The host has its own, with the same steps.
    await run(0.5);
    expect(host.view!.me!.profile.tourneyPrizes, {id: false});
    await until(() => host.town.tourneyPrizes.length == 1, max: 10);
    expect((await host.store.load())!.tourneyPrizes, {id: false});
    expect(saved.last.tourneyPrizes, hasLength(1));

    final store = _SlowStore();
    await store.save(_fighter('Ana', 'maga'));
    final before = (await store.load())!.credits;
    store.gate = Completer<void>();
    var ana = await join('Ana', 'maga', 'b', store);
    await until(() => ana.view?.me?.profile.champion ?? false, max: 5);
    expect(ana.view!.me!.profile.credits, before + 500);
    await run(5);
    expect(host.town.tourneyPrizes, hasLength(1), reason: 'not on disk yet');
    // It drops before saving: the prize is still there, paid once.
    ana.dispose();
    await ana.net!.disconnect();
    await run(0.5);
    store.gate = null;
    ana = await join('Ana', 'maga', 'b', store);
    await until(() => host.town.tourneyPrizes.isEmpty, max: 10);
    final back = (await store.load())!;
    expect(back.credits, before + 500);
    expect(back.champion, isTrue);
    expect(saved.last.tourneyPrizes, isEmpty);
    await run(3);
    expect(ana.view!.me!.profile.credits, before + 500);
  });

  test('already saved before reconnecting: not paid again, just confirmed',
      () async {
    const id = 'dddddddddddddddddddddddddddddddd';
    host = await open(TownState(
        sky: const SkyState(day: 5, seed: 3),
        tourneyPrizes: [
          TourneyPrize(id: id, key: _keys['b']!, gold: 500, champion: true),
        ]));
    final store = InMemoryProfileStore(
        _fighter('Ana', 'maga').copyWith(tourneyPrizes: {id: true}));
    final before = (await store.load())!.credits;
    final ana = await join('Ana', 'maga', 'b', store);
    await until(() => host.town.tourneyPrizes.isEmpty, max: 10);
    expect(ana.view!.me!.profile.credits, before);
    expect((await store.load())!.credits, before);
  });

  test('checking a character keeps its receipts and its title', () {
    final p = _fighter('Ana', 'maga').copyWith(tourneyPrizes: {'d' * 32: true});
    final n = sessionEngine().progression.normalize(p);
    expect(n.tourneyPrizes, p.tourneyPrizes);
    expect(n.champion, isTrue);
  });

  test('both sides see their own fighter first', () {
    final m = DuelMatch(fight: 'x', turnSec: 60, seats: {
      DuelMatch.a: DuelSeat(playerId: 'h'),
      DuelMatch.b: DuelSeat(playerId: 'p1'),
    });
    expect(m.fighterOf('h'), DuelMatch.a);
    expect(m.fighterOf('p1'), DuelMatch.b);
    expect(m.fighterOf('p2'), isNull);
  });
}

/// Nothing was seen or killed.
final isEmptyBestiary = predicate<BestiaryProgress>((b) => b.kills.isEmpty,
    'an empty bestiary');
