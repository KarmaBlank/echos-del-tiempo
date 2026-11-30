import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Optional tutorial and its group invite (combat_tutorial.md § 1.1, § 2).
void main() {
  (WorldEngine, SessionWorld) world({int players = 4, int tutV = 0}) {
    final we = WorldEngine(sessionEngine(freeMovement: true));
    final w = we.create(we.engine.create());
    for (var i = 0; i < players; i++) {
      final added = we.addPlayer(
          w,
          'p$i',
          newProfile('J$i', i.isEven ? 'guerrero' : 'maga')
              .copyWith(unlockedZone: 2),
          tutorialVersion: tutV);
      expect(added, isNotNull);
    }
    return (we, w);
  }

  bool yes(WorldEngine we, SessionWorld w, String id, [int? invite]) =>
      we.apply(
          w,
          id,
          AnswerTutorialInviteAction(invite ?? w.town.tutorialInvite!.id,
              join: true)) !=
      null;

  WorldStep? start(WorldEngine we, SessionWorld w, String id, int invite) =>
      we.apply(w, id, StartTutorialAction(companions: false, invite: invite));

  Set<String> roomIds(SessionWorld w, String id) =>
      w.rooms[w.roomOf(id)]!.players.keys.toSet();

  test('sin el tutorial se puede entrar a una misión', () {
    final (we, w) = world();
    expect(we.apply(w, 'p2', const ProposeMissionAction('m1')), isNotNull);
    expect(w.rooms[w.roomOf('p2')]!.mode, SessionMode.field);
  });

  test('un invitado que no es el host empieza solo; nadie más se mueve', () {
    final (we, w) = world();
    expect(we.apply(w, 'p2', const StartTutorialAction()), isNotNull);
    expect(roomIds(w, 'p2'), {'p2'});
    expect(w.rooms[w.roomOf('p2')]!.tutorial!.order, ['p2']);
    expect(w.town.players.keys, ['p0', 'p1', 'p3']);
    expect(w.town.mode, SessionMode.lobby);
  });

  test('entran solo los que aceptaron, aunque estén en otro lugar', () {
    final (we, w) = world();
    we.apply(w, 'p1', const TravelAction(kBosque));
    expect(we.apply(w, 'p2', const InviteTutorialAction()), isNotNull);
    final id = w.town.tutorialInvite!.id;
    expect(w.rooms[kBosque]!.tutorialInvite!.byName, 'J2',
        reason: 'la invitación llega a todos los lugares');
    expect(yes(we, w, 'p1'), isTrue);
    we.apply(w, 'p0', AnswerTutorialInviteAction(id, join: false));
    // p3 no responde.
    expect(start(we, w, 'p1', id), isNull, reason: 'solo quien invitó');
    expect(start(we, w, 'p2', id), isNotNull);
    expect(roomIds(w, 'p2'), {'p1', 'p2'});
    final r = w.rooms[w.roomOf('p2')]!;
    expect(r.tutorial!.order, ['p2', 'p1'], reason: 'quien invitó maneja');
    expect(r.battle!.state.party.length, 2);
    expect(w.town.players.keys, ['p0', 'p3']);
    expect(w.rooms.values.every((r) => r.tutorialInvite == null), isTrue);
    expect(w.rooms.containsKey(kBosque), isFalse, reason: 'quedó vacío');
    // Empieza una sola vez.
    final room = w.roomOf('p2');
    expect(start(we, w, 'p2', id), isNull);
    expect(w.roomOf('p2'), room);
    // Salir: solo quien invitó; los dos vuelven al pueblo.
    expect(
        we.apply(w, 'p1', const TutorialControlAction(TutorialControl.exit)),
        isNull);
    expect(
        we.apply(w, 'p2', const TutorialControlAction(TutorialControl.exit)),
        isNotNull);
    we.tick(w, 0.05);
    expect(w.town.players.keys.toSet(), {'p0', 'p1', 'p2', 'p3'});
  });

  test('quien aceptó y está en una misión se queda en ella', () {
    final (we, w) = world();
    we.apply(w, 'p0', const InviteTutorialAction());
    final id = w.town.tutorialInvite!.id;
    yes(we, w, 'p1');
    yes(we, w, 'p2');
    we.apply(w, 'p1', const ProposeMissionAction('m1'));
    final mission = w.roomOf('p1');
    expect(start(we, w, 'p0', id), isNotNull);
    expect(roomIds(w, 'p0'), {'p0', 'p2'});
    expect(w.roomOf('p1'), mission);
    expect(w.rooms[mission]!.tutorial, isNull);
  });

  test('no vence nunca y se puede empezar sin respuestas', () {
    final (we, w) = world();
    we.apply(w, 'p0', const InviteTutorialAction());
    final id = w.town.tutorialInvite!.id;
    for (var i = 0; i < 600; i++) {
      we.tick(w, 1);
    }
    expect(w.town.tutorialInvite?.id, id);
    expect(start(we, w, 'p0', id), isNotNull);
    expect(roomIds(w, 'p0'), {'p0'});
  });

  test('cambiar, repetir y responder tarde', () {
    final (we, w) = world();
    we.apply(w, 'p0', const InviteTutorialAction());
    final id = w.town.tutorialInvite!.id;
    expect(we.apply(w, 'p1', const InviteTutorialAction()), isNull,
        reason: 'una sola a la vez');
    expect(yes(we, w, 'p0'), isFalse, reason: 'quien invita no responde');
    expect(yes(we, w, 'p1'), isTrue);
    expect(yes(we, w, 'p1'), isFalse, reason: 'repetida');
    we.apply(w, 'p1', AnswerTutorialInviteAction(id, join: false));
    expect(w.town.tutorialInvite!.yes, isEmpty);
    expect(w.town.tutorialInvite!.no, {'p1'});
    expect(yes(we, w, 'p1'), isTrue);
    expect(w.town.tutorialInvite!.no, isEmpty);
    expect(we.apply(w, 'p1', CancelTutorialInviteAction(id)), isNull);
    expect(we.apply(w, 'p0', CancelTutorialInviteAction(id)), isNotNull);
    expect(w.town.tutorialInvite, isNull);
    expect(yes(we, w, 'p1', id), isFalse);
    // Una nueva tiene otro id: la respuesta vieja no cuenta.
    we.apply(w, 'p2', const InviteTutorialAction());
    expect(w.town.tutorialInvite!.id, isNot(id));
    expect(yes(we, w, 'p1', id), isFalse);
    expect(start(we, w, 'p2', id), isNull);
  });

  test('desconexiones: sale de la lista; sin quien invitó, se cierra', () {
    final (we, w) = world();
    we.apply(w, 'p0', const InviteTutorialAction());
    yes(we, w, 'p1');
    yes(we, w, 'p2');
    we.removePlayer(w, 'p1');
    expect(w.town.tutorialInvite!.yes.keys, ['p2']);
    // Quien entra después también la ve.
    we.addPlayer(w, 'p9', newProfile('Nuevo', 'maga'));
    expect(yes(we, w, 'p9'), isTrue);
    we.removePlayer(w, 'p0');
    expect(w.rooms.values.every((r) => r.tutorialInvite == null), isTrue);
  });

  test('si quien invitó entra a una misión o empieza solo, se cierra', () {
    for (final a in const <SessionAction>[
      ProposeMissionAction('m1'),
      StartTutorialAction(),
    ]) {
      final (we, w) = world();
      we.apply(w, 'p0', const InviteTutorialAction());
      yes(we, w, 'p1');
      expect(we.apply(w, 'p0', a), isNotNull);
      expect(roomIds(w, 'p0'), {'p0'});
      expect(w.town.tutorialInvite, isNull);
    }
  });

  test('sala llena: entran todos; sin nadie más no se invita', () {
    final n = sessionEngine(freeMovement: true).maxPlayers;
    final (we, w) = world(players: n);
    we.apply(w, 'p1', const InviteTutorialAction());
    final id = w.town.tutorialInvite!.id;
    for (var i = 0; i < n; i++) {
      if (i != 1) expect(yes(we, w, 'p$i'), isTrue);
    }
    expect(start(we, w, 'p1', id), isNotNull);
    final r = w.rooms[w.roomOf('p1')]!;
    expect(r.players.length, n);
    expect(r.battle!.state.party.length, n);
    final (we1, w1) = world(players: 1);
    expect(we1.apply(w1, 'p0', const InviteTutorialAction()), isNull);
  });

  test('las etapas salen de los participantes, no del resto', () {
    final (we, w) = world(players: 2, tutV: 2);
    we.addPlayer(w, 'nuevo', newProfile('Nuevo', 'maga'), tutorialVersion: 0);
    we.apply(w, 'p0', const InviteTutorialAction());
    final id = w.town.tutorialInvite!.id;
    yes(we, w, 'p1');
    start(we, w, 'p0', id);
    final t = w.rooms[w.roomOf('p0')]!.tutorial!;
    expect(t.fromVersion, 2);
    expect(t.stages, we.engine.tutorials.stagesFor(2));
  });

  test('con la sala pausada no hace nada', () {
    final (we, w) = world();
    we.apply(w, 'p0', const InviteTutorialAction());
    final id = w.town.tutorialInvite!.id;
    we.setAll(w, (r) => r.copy()..pausedBy = 'p1');
    expect(yes(we, w, 'p1'), isFalse);
    expect(start(we, w, 'p0', id), isNull);
  });

  test('viaja por la red', () {
    final (we, w) = world();
    we.apply(w, 'p0', const InviteTutorialAction());
    final id = w.town.tutorialInvite!.id;
    yes(we, w, 'p1');
    we.apply(w, 'p2', AnswerTutorialInviteAction(id, join: false));
    final codec = SessionJson(we.engine.catalog);
    final back = codec.fromJson(
        jsonDecode(jsonEncode(codec.toJson(w.town))) as Map<String, Object?>);
    final i = back.tutorialInvite!;
    expect((i.id, i.byId, i.byName), (id, 'p0', 'J0'));
    expect(i.yes, {'p1': 'J1'});
    expect(i.no, {'p2'});
    for (final a in <SessionAction>[
      const InviteTutorialAction(),
      const AnswerTutorialInviteAction(7, join: true),
      const CancelTutorialInviteAction(7),
      const StartTutorialAction(companions: false, invite: 7),
      const StartTutorialAction(),
    ]) {
      final json = ActionJson.toJson(a);
      expect(ActionJson.toJson(ActionJson.fromJson(
              jsonDecode(jsonEncode(json)) as Map<String, Object?>)),
          json);
    }
  });
}
