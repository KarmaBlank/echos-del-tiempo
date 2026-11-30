import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/world_events_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/localized_text.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/session_event.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/dungeon_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/quest_track_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_event_rules.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ecos_session_test.dart' show endgamer, lobby, winBattle;
import 'session_test_helpers.dart';

// Event NPCs (docs/specs/world_events.md § 3.6): gift, rumor, duel and
// the pending mark, host-authoritative.

SessionEngine _engine() => SessionEngine(
      battles: BattleEngine(stats: statsCalc, random: rolls(const [])),
      progression: zoneProgression,
      random: rolls(const []),
      seeds: () => 123,
      ecoRandom: () => 0.999,
      abyssRandom: () => 0.5,
    );

const _auto =
    ActiveWorldEvent('wanderer_automaton', biome: kRuinas, start: 10, end: 13);
const _pilgrim =
    ActiveWorldEvent('wanderer_forest', biome: kBosque, start: 10, end: 13);
const _rift = ActiveWorldEvent('echo_rift', biome: kCavernas, start: 10, end: 13);

GameSession _setup(SessionEngine e, List<ActiveWorldEvent> active,
    ActiveWorldEvent at, {int players = 1}) {
  final s = lobby(e, [
    for (var i = 0; i < players; i++) endgamer(['Ana', 'Beto'][i])
  ]);
  s.town = s.town.copyWith(
      events: WorldEventsState(seed: 1, last: 10, active: active));
  s.place = at.biome;
  final (x, y) = WorldEventRules.spot(s.town, at)!;
  for (final p in s.players.values) {
    p
      ..x = x
      ..y = y;
  }
  return s;
}

int _idx(String def, EventActionKind k) =>
    kWorldEvents.def(def)!.actions.indexWhere((a) => a.kind == k);

void main() {
  tearDown(() => kWorldEvents = kWorldEventsDefaults);

  test('catalog defaults: every event NPC has 1–2 valid actions', () {
    for (final d in kWorldEventsDefaults.events.where((d) => d.isNpc)) {
      expect(d.actions.length, inInclusiveRange(1, 2), reason: d.id);
      expect(d.greeting.source, isNotEmpty, reason: d.id);
    }
    expect(
        kWorldEventsDefaults.validate(const ['es-AR', 'en', 'zh-Hans'],
            biomes: {for (final b in kBiomes) b.id},
            items: WorldEventRules.giftItems),
        isEmpty);
  });

  group('regalo', () {
    test('se da una sola vez por jugador', () {
      final e = _engine();
      var s = _setup(e, [_auto], _auto, players: 2);
      final i = _idx('wanderer_automaton', EventActionKind.gift);
      final cog0 = s.players['p0']!.profile.life.ore('rare_cog');
      s = act(e, s, 'p0', EventNpcActAction(_auto.uid, i));
      expect(s.players['p0']!.profile.life.ore('rare_cog'), cog0 + 1);
      expect(s.town.events.doneBy(_auto.uid, i, 'p0'), isTrue);
      // A second time is refused for p0 …
      expect(e.apply(s, 'p0', EventNpcActAction(_auto.uid, i)), isNull);
      // … but p1 still gets theirs.
      s = act(e, s, 'p1', EventNpcActAction(_auto.uid, i));
      expect(s.town.events.doneBy(_auto.uid, i, 'p1'), isTrue);
    });

    test('lejos del NPC no se da', () {
      final e = _engine();
      final s = _setup(e, [_auto], _auto);
      s.players['p0']!
        ..x = 0
        ..y = 0;
      expect(e.apply(s, 'p0', EventNpcActAction(_auto.uid, 0)), isNull);
    });

    test('cebo y oro', () {
      final p = endgamer('Ana');
      final g = WorldEventRules.gift(
          p,
          const EventNpcAction(EventActionKind.gift,
              item: 'lombriz', params: {'qty': 2, 'gold': 30}))!;
      expect(g.life.baitCount('lombriz'), p.life.baitCount('lombriz') + 2);
      expect(g.credits, p.credits + 30);
      expect(
          WorldEventRules.gift(
              p, const EventNpcAction(EventActionKind.gift, item: 'nada')),
          isNull);
    });
  });

  group('rumor', () {
    test('marca la grieta activa en el mapa de quien lo oyó', () {
      final e = _engine();
      var s = _setup(e, [_pilgrim, _rift], _pilgrim);
      final i = _idx('wanderer_forest', EventActionKind.rumor);
      expect(WorldEventRules.rumorMarks(s.town.events, 'p0'), isEmpty);
      s = act(e, s, 'p0', EventNpcActAction(_pilgrim.uid, i));
      expect(WorldEventRules.rumorMarks(s.town.events, 'p0'), {kCavernas});
      expect(WorldEventRules.rumorMarks(s.town.events, 'p1'), isEmpty);
    });

    test('a un bioma fijo', () {
      const caravan =
          ActiveWorldEvent('caravan_relics', biome: kPueblo, start: 10, end: 13);
      final st = const WorldEventsState(active: [caravan])
          .markDone(caravan.uid, _idx('caravan_relics', EventActionKind.rumor), 'p0');
      expect(WorldEventRules.rumorMarks(st, 'p0'), {kRuinas});
    });
  });

  group('duelo', () {
    // A roaming foe's duel is an elite victory, never a mission end
    // (world_events.md § 3.6, bosses.md, missions.md).
    GameSession duelStart(SessionEngine e, GameSession s, String uid) {
      s = act(e, s, 'p0', ProposeRiftAction(uid));
      s = e.tick(s, 0.05).state;
      expect(s.mode, SessionMode.prep);
      s = act(e, s, 'p0', const ReadyAction(true));
      s = e.tick(s, 0.05).state;
      expect(s.mode, SessionMode.battle);
      return s;
    }

    test('empieza, se gana, paga y suma renombre; vuelve al mismo lugar', () {
      final e = _engine();
      var s = _setup(e, [_auto], _auto);
      final r = WorldEventRules.riftOf(s.town.events, _auto.uid)!.$2;
      expect(r.bossId, 'guardianReloj');
      expect(r.duel, isTrue);
      final (x0, y0) = (s.players['p0']!.x, s.players['p0']!.y);
      final zone0 = s.players['p0']!.profile.unlockedZone;
      final dungeons0 = s.town.dungeons.length;
      s = duelStart(e, s, _auto.uid);
      expect(s.battle!.state.enemies.map((x) => x.enemyType),
          contains('guardianReloj'));
      expect(s.battle!.boss, isFalse);
      expect(s.battle!.elite, isTrue);
      final gold0 = s.players['p0']!.profile.credits;
      final rifts0 = s.town.renown.rifts;
      final log = <SessionEvent>[];
      s = winBattle(e, s, log: log, until: (x) => x.mode == SessionMode.lobby);
      // No mission end, no results, no boss state.
      expect(log.whereType<MissionEndedEvent>(), isEmpty);
      expect(s.result, isNull);
      expect(s.mission, isNull);
      expect(s.rift, isNull);
      // Back in the biome, at the same spot.
      expect(s.place, kRuinas);
      expect(s.players['p0']!.x, x0);
      expect(s.players['p0']!.y, y0);
      // Nothing about the zone changed.
      expect(s.players['p0']!.profile.unlockedZone, zone0);
      expect(s.town.dungeons.length, dungeons0);
      expect(s.players['p0']!.profile.credits - gold0,
          greaterThanOrEqualTo(WorldEventRules.riftGold(r)));
      expect(s.town.renown.rifts, rifts0 + 1);
      final d = kWorldEvents.def(_auto.def)!;
      expect(
          WorldEventRules.actionDone(s.town.events, _auto, d,
              _idx(_auto.def, EventActionKind.duel), 'p0'),
          isTrue);
      // Won: cannot duel again.
      expect(e.apply(s, 'p0', ProposeRiftAction(_auto.uid)), isNull);
    });

    test('élite errante: no es el jefe, ni barrera, ni Ofrenda', () {
      const elite = ActiveWorldEvent('explore_elite',
          biome: kBosque, start: 10, end: 13);
      final e = _engine();
      var s = _setup(e, [elite], elite);
      final r = WorldEventRules.riftOf(s.town.events, elite.uid);
      expect(r, isNotNull);
      expect(r!.$2.duel, isTrue);
      final (x0, y0) = (s.players['p0']!.x, s.players['p0']!.y);
      s = duelStart(e, s, elite.uid);
      final m = s.mission!;
      // The roaming elite is an elite field enemy, never the boss.
      expect(m.enemies.single.boss, isFalse);
      expect(m.enemies.single.elite, isTrue);
      expect(DungeonRules.boss(m), isNull);
      expect(DungeonRules.altarActive(m), isFalse);
      expect(DungeonRules.persistent(s, zone: m.zone), isFalse);
      final log = <SessionEvent>[];
      s = winBattle(e, s, log: log, until: (x) => x.mode == SessionMode.lobby);
      expect(log.whereType<MissionEndedEvent>(), isEmpty);
      expect(log.whereType<ZoneUnlockedEvent>(), isEmpty);
      expect(s.result, isNull);
      expect(s.place, kBosque);
      expect(s.players['p0']!.x, x0);
      expect(s.players['p0']!.y, y0);
    });

    test('el día cambia en plena pelea: igual vuelve al mismo lugar', () {
      const elite = ActiveWorldEvent('explore_elite',
          biome: kBosque, start: 10, end: 11);
      final e = _engine();
      var s = _setup(e, [elite], elite);
      s.town = s.town.copyWith(sky: s.town.sky.copyWith(day: 10));
      final (x0, y0) = (s.players['p0']!.x, s.players['p0']!.y);
      s = duelStart(e, s, elite.uid);
      s.town = s.town.copyWith(sky: s.town.sky.copyWith(day: 11));
      for (var i = 0; i < 15; i++) {
        s = e.tick(s, 0.1).state;
      }
      expect(s.mode, SessionMode.battle);
      expect(WorldEventRules.riftOf(s.town.events, s.rift), isNotNull);
      s = winBattle(e, s, until: (x) => x.mode == SessionMode.lobby);
      expect(s.place, kBosque);
      expect(s.players['p0']!.x, x0);
      expect(s.players['p0']!.y, y0);
      // Once it is over, it expires as usual.
      expect(WorldEventRules.expire(s.town.events, 11, fought: s.rift).active,
          isNot(contains(elite)));
    });

    test('perder el duelo tampoco termina una misión', () {
      final e = _engine();
      var s = _setup(e, [_auto], _auto);
      s = duelStart(e, s, _auto.uid);
      for (final c in s.battle!.state.party) {
        c.hp = 0;
      }
      s.battle!.state.outcome = const BattleOutcome(victory: false);
      final log = <SessionEvent>[];
      for (var i = 0; i < 400 && s.mode != SessionMode.lobby; i++) {
        final st = e.tick(s, 0.1);
        log.addAll(st.events);
        s = st.state;
      }
      expect(log.whereType<MissionEndedEvent>(), isEmpty);
      expect(s.result, isNull);
      expect(s.place, kRuinas);
    });
  });

  test('la marca ! solo mientras queda algo pendiente', () {
    final d = kWorldEvents.def('wanderer_forest')!;
    var st = const WorldEventsState(active: [_pilgrim]);
    expect(WorldEventRules.mark(st, _pilgrim, d, 'p0'), NpcMark.news);
    st = st.markDone(_pilgrim.uid, 0, 'p0');
    expect(WorldEventRules.mark(st, _pilgrim, d, 'p0'), NpcMark.news);
    st = st.markDone(_pilgrim.uid, 1, 'p0');
    expect(WorldEventRules.mark(st, _pilgrim, d, 'p0'), NpcMark.none);
    expect(WorldEventRules.mark(st, _pilgrim, d, 'p1'), NpcMark.news);
    // Trade alone never asks for attention.
    const v = WorldEventDef(
        id: 'v',
        category: WorldEventCategory.visitor,
        actions: [EventNpcAction(EventActionKind.trade)]);
    expect(
        WorldEventRules.mark(const WorldEventsState(),
            const ActiveWorldEvent('v', biome: kPueblo, start: 1, end: 2), v, 'p0'),
        NpcMark.none);
  });

  group('validación', () {
    const tags = ['es-AR', 'en', 'zh-Hans'];
    List<String> check(WorldEventDef d) => WorldEventsConfig(events: [d])
        .validate(tags,
            biomes: {for (final b in kBiomes) b.id},
            enemies: {'slime'},
            items: WorldEventRules.giftItems);

    test('máximo 2 acciones, duelo solo en el campo, idiomas', () {
      final full = kWorldEventsDefaults.def('wanderer_automaton')!;
      final three = WorldEventDef(
          id: 'z',
          category: WorldEventCategory.overworldNpc,
          title: full.title,
          notice: full.notice,
          body: full.body,
          greeting: full.greeting,
          actions: [...full.actions, full.actions.first]);
      expect(check(three).any((m) => m.contains('máximo 2')), isTrue);
      final duelInTown = WorldEventDef(
          id: 'x',
          category: WorldEventCategory.visitor,
          greeting: full.greeting,
          title: full.title,
          notice: full.notice,
          body: full.body,
          actions: [
            EventNpcAction(EventActionKind.duel,
                label: full.title, line: full.title, target: 'slime')
          ]);
      expect(check(duelInTown).any((m) => m.contains('duelo')), isTrue);
      final noEn = WorldEventDef(
          id: 'y',
          category: WorldEventCategory.overworldNpc,
          title: full.title,
          notice: full.notice,
          body: full.body,
          greeting: const LocalizedText('Hola'),
          actions: [
            EventNpcAction(EventActionKind.gift,
                label: full.title, line: full.title, item: 'nada'),
          ]);
      final p = check(noEn);
      expect(p.any((m) => m.contains('y.greeting:en')), isTrue);
      expect(p.any((m) => m.contains('objeto desconocido')), isTrue);
    });
  });

  test('ida y vuelta JSON: catálogo, estado y acción', () {
    final j = jsonDecode(jsonEncode(kWorldEventsDefaults.toJson()));
    final back = WorldEventsConfig.fromJson(j);
    expect(jsonEncode(back.toJson()), jsonEncode(kWorldEventsDefaults.toJson()));
    expect(back.def('wanderer_automaton')!.actions[1].target, 'guardianReloj');
    final st = const WorldEventsState(seed: 3, active: [_auto])
        .markDone(_auto.uid, 0, 'p0');
    final st2 = WorldEventsState.fromJson(jsonDecode(jsonEncode(st.toJson())));
    expect(st2, st);
    expect(st2.doneBy(_auto.uid, 0, 'p0'), isTrue);
    expect(st.without(_auto.uid).done, isEmpty);
    final a = ActionJson.fromJson(
        ActionJson.toJson(const EventNpcActAction('u@1', 1)));
    expect((a as EventNpcActAction).uid, 'u@1');
    expect(a.index, 1);
  });
}
