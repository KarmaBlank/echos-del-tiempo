import 'dart:collection';

import 'package:echos_del_tiempo/game_engine/data/classes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/passive_tree_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/summoner_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/weapons_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/attributes.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/passive_tree.dart';
import 'package:echos_del_tiempo/game_engine/models/player_state.dart';
import 'package:echos_del_tiempo/game_engine/models/status.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/passive_tree_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/stats_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

// Invocador desde nivel 1 (docs/specs/summoner.md § 9): Grimorio de
// Aprendiz, recorrido del árbol, hitos, Sendas, Vínculo Protector y
// Resonancia Elemental.

final _stats =
    StatsCalculator(classes: kClasses, treeRules: PassiveTreeRules(kPassiveTree));

Map<String, int> _dist(String from) {
  final d = {from: 0};
  final q = Queue.of([from]);
  while (q.isNotEmpty) {
    final id = q.removeFirst();
    for (final l in kPassiveTree.nodes[id]!.links) {
      if (d.containsKey(l)) continue;
      d[l] = d[id]! + 1;
      q.add(l);
    }
  }
  return d;
}

BattleState _start(BattleEngine e, String weapon, List<String> nodes,
    {int enemies = 1}) {
  final cls = kClasses['maga']!;
  final s = e.start(party: [
    BattlePartyMember(
      id: 'p1',
      name: 'Maga',
      build: PlayerBuild(
        classId: 'maga',
        level: 15,
        attributes: PlayerAttributes.base(cls.baseAttributes),
        equippedWeapon: kWeapons[weapon]!,
        passiveProgress: PlayerPassiveProgress(nodes),
      ),
    ),
  ], enemyTypes: [for (var i = 0; i < enemies; i++) 'golem']).state;
  for (final c in s.enemies) {
    c
      ..maxHp = 99999
      ..hp = 99999;
  }
  s.party.first
    ..mp = 999
    ..maxHp = 9999
    ..hp = 9999;
  s.currentId = 'p1';
  return s;
}

BattleEngine _engine({double roll = 0.99}) => BattleEngine(
    stats: _stats,
    random: () => roll,
    breakEnabled: false,
    familiesEnabled: false);

BattleState _cast(BattleEngine e, BattleState s, String skill) {
  s.currentId = 'p1';
  return e.command(s, 'p1', SkillCommand(skill, targetId: 'e0'))!.state;
}

void main() {
  test('Grimorio de Aprendiz: 4.ª base inicial de la Maga, Fuego y Gólem', () {
    const cat = GameCatalog.standard;
    final w = kWeapons[kSummonerStarterWeapon]!;
    expect((w.classId, w.type, w.tier, w.level, w.price), ('maga', 'tomo', 0, 1, 0));
    expect(w.skillIds, ['invFuego', 'invGolem']);
    expect(cat.starterIds('maga'),
        containsAll(['baculo_aprendiz', 'tomo_aprendiz', 'varita_aprendiz', 'grimorio_aprendiz']));
    expect(kWeapons['tomo_aprendiz']!.skillIds, ['chispa', 'detener']);
  });

  test('los tomos del Invocador se venden en la tienda (precio > 0)', () {
    for (final w in kSummonerWeapons.values) {
      expect(w.price, greaterThan(0), reason: w.id);
      expect(kWeapons[w.id], same(w));
    }
  });

  test('recorrido: puntos desde el inicio de la Maga = nivel − 1', () {
    final d = _dist('s_mag');
    expect(d['invocador_e1'], 1, reason: 'nivel 2');
    expect(d['invocador_v1'], 4, reason: 'nivel 5');
    expect(d['invocador_v2'], 4);
    expect(d['invocador_sp'], 9, reason: 'nivel 10');
    expect(d['invocador_sc'], 9);
    expect(d['invocador_rs'], 14, reason: 'nivel 15');
    // Un hito de cada par.
    final rules = PassiveTreeRules(kPassiveTree);
    final path = ['invocador_e1', 'invocador_h1', 'invocador_h2', 'invocador_v1'];
    expect(rules.canTake('maga', 10, PlayerPassiveProgress(path), 'invocador_v2'),
        isFalse);
    expect(rules.canTake('maga', 10, PlayerPassiveProgress(path), 'invocador_j1'),
        isTrue);
    expect(kPassiveTree.exclusions['invocador_sp'], 'invocador_sc');
  });

  test('Sendas: el nodo da la habilidad con cualquier arma', () {
    final e = _engine();
    final sp = _start(e, 'baculo_aprendiz', ['invocador_sp']).party.first;
    expect(sp.skillIds, contains('invEspiritu'));
    expect(sp.skillIds, isNot(contains('sacrificio')));
    final sc = _start(e, 'baculo_aprendiz', ['invocador_sc']).party.first;
    expect(sc.skillIds, contains('sacrificio'));
    final none = _start(e, 'baculo_aprendiz', const []).party.first;
    expect(none.skillIds, isNot(contains('invEspiritu')));
  });

  test('Vínculo de Batalla: elementales +15% de daño', () {
    final e = _engine();
    var a = _cast(e, _start(e, kSummonerStarterWeapon, const []), 'invFuego');
    var b = _cast(
        e, _start(e, kSummonerStarterWeapon, ['invocador_v1']), 'invFuego');
    expect(b.summons.first.attack, greaterThan(a.summons.first.attack));
  });

  test('Vínculo Protector: escudo más grande y el Gólem cura al irse', () {
    final e = _engine();
    var s = _start(e, kSummonerStarterWeapon, ['invocador_v2']);
    s = _cast(e, s, 'invGolem');
    final g = s.summons.single;
    s.party.first.hp = 100;
    s.currentId = g.id;
    var step = e.enemyTurn(s)!;
    s = step.state;
    final shield = step.events.whereType<ShieldEvent>().first.amount;
    var t = _start(e, kSummonerStarterWeapon, const []);
    t = _cast(e, t, 'invGolem');
    t.party.first.hp = 100;
    t.currentId = t.summons.single.id;
    final plain =
        e.enemyTurn(t)!.events.whereType<ShieldEvent>().first.amount;
    expect(shield, greaterThan(plain));
    // Se va al terminar sus turnos: cura al grupo.
    final hp = s.party.first.hp;
    for (var i = 0; i < kSummonTurns && s.summons.isNotEmpty; i++) {
      s.currentId = s.summons.single.id;
      step = e.enemyTurn(s)!;
      s = step.state;
    }
    expect(s.summons, isEmpty);
    expect(step.events.whereType<HealEvent>(), isNotEmpty);
    expect(s.party.first.hp, greaterThan(hp));
  });

  test('Resonancia Elemental: dos elementales distintos detonan su reacción',
      () {
    // Tirada baja: la Resonancia (35%) entra.
    final e = _engine(roll: 0.1);
    // Hielo reacciona con Mojado (Agua).
    final w = kWeapons['grimorio_mareas_vivas']!;
    for (final (nodes, primed) in [
      (['invocador_rs'], true),
      (const <String>[], false),
    ]) {
      var s = _start(e, w.id, nodes);
      s = _cast(e, s, 'invAgua');
      s = _cast(e, s, 'invHielo');
      final ice = s.summons.firstWhere((x) => x.summonKind == 'hielo');
      s.currentId = ice.id;
      final step = e.enemyTurn(s)!;
      final reacted = step.events.whereType<ReactionEvent>().isNotEmpty;
      expect(reacted, primed, reason: '$nodes');
      if (!primed) {
        expect(step.state.enemies.first.stacks(StatusKind.wet), 0);
      }
    }
  });
}
