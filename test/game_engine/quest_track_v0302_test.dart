import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/quest_track_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../design/ds_harness.dart';
import 'session_test_helpers.dart';

/// Encargos seguidos, marcas y diálogo de habitantes (roles.md § 8,
/// ui_minimal.md § 10).
void main() {
  test('revelar, marcar, seguir y guardar', () {
    final ilda = biomeNpc('ilda')!;
    final town =
        const TownState().withResident(const ResidentState('ilda', rep: 1));
    var p = PlayerProfile(name: 'A', classId: 'guerrero');
    // El paso nuevo no aparece hasta que te lo cuenta: "!" en su cabeza.
    expect(QuestTrackRules.forNpc(p, town, ilda), isEmpty);
    expect(QuestTrackRules.mark(p, town, ilda), NpcMark.news);
    p = QuestTrackRules.markSeen(p, town, 'ilda')!;
    expect(QuestTrackRules.markSeen(p, town, 'ilda'), isNull);
    expect(QuestTrackRules.mark(p, town, ilda), isNot(NpcMark.news));
    final a = QuestTrackRules.forNpc(p, town, ilda).single;
    expect(a.kind, QuestTrackKind.encargo);
    p = QuestTrackRules.toggle(p, town, a.key)!;
    expect(QuestTrackRules.active(p, town).single.tracked, isTrue);
    final back = PlayerProfile.fromJson(p.toJson());
    expect(back.tracked, p.tracked);
    expect(back.npcSeen, p.npcSeen);
    // Tope de seguidos: cinco activos (y Ilda queda afuera).
    const others = ['velda', 'kael', 'brann', 'oren'];
    var busy = town;
    for (final id in others) {
      busy = busy.withResident(ResidentState(id,
          rep: 1, order: id == 'kael' ? 'madera' : null, orderN: 1));
      p = QuestTrackRules.markSeen(p, busy, id)!;
    }
    final full = p.copyWith(tracked: [
      for (final id in others)
        QuestTrackRules.trackKey(QuestTrackKind.encargo, id),
      QuestTrackRules.trackKey(QuestTrackKind.orden, 'kael'),
    ]);
    expect(QuestTrackRules.prune(full, busy).tracked, hasLength(5));
    expect(QuestTrackRules.toggle(full, busy, a.key), isNull);
    expect(QuestTrackRules.isFull(full, busy), isTrue);
    // Los que ya no están activos dejan su lugar, pero solo si hace falta.
    final stale = p.copyWith(tracked: [for (var i = 0; i < 5; i++) 'x:$i']);
    expect(QuestTrackRules.isFull(stale, busy), isFalse);
    expect(QuestTrackRules.toggle(stale, busy, a.key)!.tracked, [a.key]);
    final some = p.copyWith(tracked: ['x:0']);
    expect(
        QuestTrackRules.toggle(some, busy, a.key)!.tracked, ['x:0', a.key]);
    expect(QuestTrackRules.toggle(p, town, a.key)!.tracked, isEmpty);
  });

  test('entrar a una sala conserva los seguidos y las marcas', () {
    final raw = PlayerProfile(
      name: 'A',
      classId: 'guerrero',
      tracked: ['encargo:ilda', 'encargo:ilda', 'pedido:ilda'],
      npcSeen: {'ilda': 'q0|r-0|o-0', QuestTrackRules.fountainKey: '1'},
    );
    final engine = sessionEngine();
    final s = engine
        .addPlayer(GameSession(), 'p1',
            PlayerProfile.fromJson(raw.toJson()))!
        .state;
    final p = s.players['p1']!.profile;
    expect(p.tracked, ['encargo:ilda', 'pedido:ilda']);
    expect(p.npcSeen, raw.npcSeen);
    expect(QuestTrackRules.seenFountain(p), isTrue);
    // Cargarlo otra vez no cambia nada.
    final again = progression.normalize(p);
    expect(again.tracked, p.tracked);
    expect(again.npcSeen, p.npcSeen);
  });

  testWidgets('diálogo: se escribe, se saltea y muestra opciones',
      (tester) async {
    var picked = '';
    await pumpDs(
        tester,
        SizedBox(
          width: 1200,
          child: DsDialogueBox(
            portrait: const SizedBox(),
            name: 'Ilda',
            role: 'Herbolaria',
            text: 'Hola, viajero del eco.',
            skipLabel: 'Saltar [Enter]',
            choices: [
              DsChoice('Comprar',
                  key: const ValueKey('c-buy'),
                  onSelected: () => picked = 'buy'),
              const DsChoice('Casa',
                  key: ValueKey('c-house'), reason: 'Primero invitalo'),
            ],
          ),
        ));
    expect(find.byKey(const ValueKey('c-buy')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ds-dialogue')));
    await tester.pump();
    expect(find.text('Hola, viajero del eco.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('c-house')));
    expect(picked, '');
    await tester.tap(find.byKey(const ValueKey('c-buy')));
    expect(picked, 'buy');
  });
}
