// Reference fights (docs/specs/tournament.md § 7.3), recorded with the
// engine as it was before sides were split (v0.49.51). Every step's
// events and full state JSON must stay identical.
//
// Each step's digest includes the one before, so the file holds only one
// every 20 steps (and the last): a change in any step shows, and the
// failure names its block. NEVER record it again to make this pass: fix the code.
// REFERENCE_RECORD=1 only writes it when it doesn't exist.
// REFERENCE_DUMP=<scenario> writes every step of that one to a temp file,
// to compare two versions of the engine.
import 'dart:convert';
import 'dart:io';

import 'package:echos_del_tiempo/game_engine/data/ascension_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/passive_tree_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/summoner_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/uniques_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/zone_bosses_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/ascension.dart';
import 'package:echos_del_tiempo/game_engine/models/attributes.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/item.dart';
import 'package:echos_del_tiempo/game_engine/models/passive_tree.dart';
import 'package:echos_del_tiempo/game_engine/models/player_state.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/tutorial.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/boss_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/loot_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mulberry32.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:echos_del_tiempo/game_engine/models/session_event.dart';
import 'package:echos_del_tiempo/game_engine/rules/zone_rules.dart';
import 'package:echos_del_tiempo/game_engine/serialization/event_json.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:echos_del_tiempo/game_engine/rules/encounter_rules.dart';
import 'package:echos_del_tiempo/game_engine/models/passive_mechanic.dart';
import 'package:flutter_test/flutter_test.dart';

import 'run_sim_harness.dart';
import 'session_test_helpers.dart';

const _file = 'test/game_engine/fixtures/battle_reference.json';
const _catalog = GameCatalog.standard;
const _sj = SessionJson();
const _ej = EventJson();
final _dump = Platform.environment['REFERENCE_DUMP'];

const _every = 20;

/// Fights per turn rule.
const _fights = 150;

/// FNV-1a over two 32-bit lanes: stable across Dart versions.
String _digest(String s) {
  var a = 0x811c9dc5, b = 0x9747b28c;
  for (final c in utf8.encode(s)) {
    a = ((a ^ c) * 0x01000193) & 0xffffffff;
    b = ((b ^ c) * 0x01000193 + 0x5bd1e995) & 0xffffffff;
  }
  String hex(int v) => v.toRadixString(16).padLeft(8, '0');
  return '${hex(a)}${hex(b)}';
}

class _Trace {
  _Trace(this.name);
  final String name;
  final steps = <String>[];
  var count = 0;
  var _last = '';

  /// The stored digests: one per block, the last step and the length.
  List<String> get digests => [...steps, _last, '$count'];
  final lines = <String>[];

  void add(BattleState s, [Iterable<Object?> events = const []]) {
    final text = jsonEncode({
      's': _sj.battleStateToJson(s),
      'e': [
        for (final e in events)
          e is BattleEvent ? _ej.battleToJson(e) : e.toString()
      ],
    });
    _last = _digest('$_last$text');
    if (count++ % _every == 0) steps.add(_last);
    if (_dump == name) lines.add(text);
  }
}

/// Adds every session step that moved a battle: its state and all its
/// battle events, even when one tick resolves several actions.
class _SessionTrace {
  _SessionTrace(String name) : trace = _Trace(name);
  final _Trace trace;
  BattleState? _last;
  var events = 0;

  void add(SessionStep step) {
    final evs = [
      for (final e in step.events)
        if (e is BattleStepEvent) ...e.events
    ];
    final b = step.state.battle?.state;
    final s = b ?? _last;
    if (s == null || (evs.isEmpty && (b == null || identical(b, _last)))) {
      return;
    }
    events += evs.length;
    trace.add(s, evs);
    _last = b;
  }
}

/// What the fights reached, to prove the references cover it.
class _Coverage {
  final skills = <String>{};
  final enemies = <String>{};
  final events = <Type>{};
  final commands = <Type>{};
  final ended = <bool>{};
  var summons = 0, joins = 0, leaves = 0, phases = 0, traps = 0;
}

/// Content added after the recording (summoner.md § 9): left out of the
/// random builds so the draws stay the same.
final _after = {
  kSummonerStarterWeapon,
  for (final n in kSummonerJourneyNodes) n.$1,
};

T _pick<T>(double Function() r, List<T> l) => l[(r() * l.length).floor()];

BattlePartyMember _member(double Function() r, String id, String classId) {
  final level = 1 + (r() * 50).floor();
  final bases = [
    for (final w in _catalog.weapons.values)
      if (w.classId == classId && !_after.contains(w.id)) w
  ];
  final uniques = [
    for (final u in kUniques.values)
      if (_catalog.weapons[u.baseId]?.classId == classId) u
  ];
  const loot = LootRules();
  final item = uniques.isNotEmpty && r() < 0.5
      ? loot.generateUnique(r, _pick(r, uniques), level)
      : loot.generate(r,
          itemLevel: level,
          rarity: _pick(r, Rarity.values),
          baseId: _pick(r, bases).id);
  final asc = [
    for (final a in kAscensions.values)
      if (a.classId == classId) a
  ];
  final a = asc.isEmpty || r() < 0.3 ? null : _pick(r, asc);
  final share = r() * 0.6;
  return BattlePartyMember(
    id: id,
    name: id,
    build: PlayerBuild(
      classId: classId,
      level: level,
      attributes: PlayerAttributes.base(
          _catalog.classes[classId]!.baseAttributes),
      equippedWeapon: _catalog.weapons[item.baseId]!,
      item: item,
      passiveProgress: PlayerPassiveProgress([
        for (final n in kPassiveTree.nodes.values)
          if (n.kind != 'st' && !_after.contains(n.id) && r() < share)
            n.id
      ]),
      ascension: a == null
          ? AscensionProgress.empty
          : AscensionProgress(id: a.id, nodes: [
              for (final n in a.nodes)
                if (r() < 0.8) n.id
            ]),
    ),
    ult: r() < 0.6 ? 100 : 0,
    potions: 2,
    ethers: 2,
    aethers: 1,
    // Every skill of the game shows up in some fight.
    extraSkills: [
      for (var i = 0; i < 6; i++) _pick(r, _catalog.skills.keys.toList())
    ],
  );
}

BattleCommand _command(double Function() r, BattleState s, Combatant p) {
  final foes = [for (final e in s.enemies) if (e.alive) e.id];
  final all = [...foes, for (final q in s.party) q.id];
  final target = all.isEmpty || r() < 0.1
      ? null
      : _pick(r, r() < 0.75 && foes.isNotEmpty ? foes : all);
  final x = r();
  if (x < 0.62 && p.skillIds.isNotEmpty) {
    return SkillCommand(_pick(r, p.skillIds), targetId: target);
  }
  if (x < 0.74) return UltimateCommand(targetId: target);
  if (x < 0.79) return DualCommand(_pick(r, s.party).id);
  if (x < 0.84) {
    return ItemCommand(_pick(r, BattleItem.values),
        targetPlayerId: _pick(r, s.party).id);
  }
  if (x < 0.88) return const DefendCommand();
  if (x < 0.90) return const PassCommand();
  if (x < 0.92) return const WaitCommand();
  if (x < 0.93) return const EndTurnCommand();
  return AttackCommand(targetId: target);
}

_Trace _fight(int n, TurnRule rule, _Coverage cov) {
  final t = _Trace('${rule.name}.$n');
  // The choices never share dice with the engine.
  final r = mulberry32(7001 + n * 131 + rule.index * 100003);
  final engine = BattleEngine(
      stats: statsCalc, random: mulberry32(99 + n * 17 + rule.index * 1009));
  final classes = _catalog.classes.keys.toList();
  final ids = _catalog.enemies.keys.toList();
  final size = 1 + n % 4;
  final party = [
    for (var i = 0; i < size; i++)
      _member(r, 'p${i + 1}', classes[(n + i) % classes.length])
  ];
  // The leader walks the whole enemy list, so every one fights.
  final foes = [
    ids[(n + rule.index * _fights) % ids.length],
    for (var i = (r() * 3).floor(); i > 0; i--) _pick(r, ids),
  ];
  cov.enemies.addAll(foes);
  var step = engine.start(
    party: party,
    enemyTypes: foes,
    elite: n % 5 == 0,
    triggeredBy: 'p1',
    encounter:
        n % 3 == 0 ? null : EncounterKind.values[n % EncounterKind.values.length],
    turnRule: rule,
  );
  var s = step.state;
  ZoneRules.scaleBattle(s, 1 + (r() * 45).floor(), curve: _catalog.curve);
  if (zoneBossOf(s.enemies.first.enemyType) != null) {
    BossRules.applyBattle(s, players: size, eco: n.isEven);
  }
  for (final p in s.party) {
    p.pulse = BattleEngine.pulseMax;
  }
  t.add(s, step.events);

  for (var i = 0; i < 160 && !s.ended; i++) {
    if (i == 20 && n % 6 == 0) {
      s = engine.join(s, _member(r, 'late', _pick(r, classes)), delay: r()).state;
      cov.joins++;
      t.add(s);
    }
    if (i == 45 && n % 6 == 0) {
      s = engine.leave(s, 'late').state;
      cov.leaves++;
      t.add(s);
    }
    BattleStep? next;
    final cur = s.current;
    if (s.awaitingGroup || (cur != null && cur.isPlayer && cur.alive)) {
      for (var k = 0; k < 12 && next == null; k++) {
        final actor = s.awaitingGroup ? _pick(r, s.pendingGroup) : cur!;
        final cmd = _command(r, s, actor);
        next = engine.command(s, actor.id, cmd);
        if (next == null) continue;
        cov.commands.add(cmd.runtimeType);
        if (cmd is SkillCommand) cov.skills.add(cmd.skillId);
      }
      next ??= engine.timeout(s);
    } else if (cur != null && !cur.isPlayer) {
      next = engine.enemyTurn(s);
    }
    if (next == null) {
      if (cur != null && !cur.alive) s = s.copy()..currentId = null;
      next = engine.nextTurn(s);
    }
    step = next;
    s = step.state;
    for (final e in step.events) {
      cov.events.add(e.runtimeType);
    }
    if (s.summons.isNotEmpty) cov.summons++;
    if (s.enemies.any((e) => e.phase >= 2)) cov.phases++;
    if ([...s.party, ...s.enemies]
        .any((c) => c.effects.any((f) => f.stat == BuffStat.trap))) {
      cov.traps++;
    }
    t.add(s, step.events);
  }
  if (s.ended) cov.ended.add(s.outcome!.victory);
  return t;
}

/// The tutorial script as its players would follow it.
_Trace _tutorial(int humans) {
  final t = _SessionTrace('tutorial.$humans');
  final e = sessionEngine();
  final rules = e.tutorials;
  const classes = ['guerrero', 'maga', 'tirador', 'paladin'];
  var s = e.create();
  for (var i = 0; i < humans; i++) {
    s = e
        .addPlayer(s, i == 0 ? 'h' : 'p$i', newProfile('J$i', classes[i]),
            tutorialVersion: 0)!
        .state;
  }
  void note(SessionStep? step) {
    if (step == null) return;
    t.add(step);
    s = step.state;
  }

  note(e.apply(s, 'h', const StartTutorialAction(companions: false)));

  for (var i = 0; i < 40000 && s.tutorial != null; i++) {
    if (s.tutorial!.phase == TutorialPhase.menu) break;
    note(e.tick(s, 0.05));
    final tut = s.tutorial;
    final b = s.battle;
    if (tut == null || b == null) break;
    if (tut.card != null) {
      for (final p in rules.waiting(s)) {
        note(e.apply(s, p.id, const TutorialAckAction()));
      }
      continue;
    }
    if (!b.waitingForPlayer) continue;
    final cur = b.state.current!;
    final st = rules.currentStep(tut);
    if (st is! TutorialPlayerStep || !tut.prepared) continue;
    final cmd = rules.scripted(st, cur);
    if (cmd == null) continue;
    note(e.apply(s, cur.id, BattleAction(cmd)));
  }
  expect(s.tutorial?.phase, TutorialPhase.menu, reason: 'script finished');
  expect(t.events, greaterThan(0));
  return t.trace;
}

/// A whole Travesía run.
_Trace _travesia(String classId, int seed) {
  final t = _SessionTrace('travesia.$classId.$seed');
  simulateRun(classId, seed, onStep: t.add);
  expect(t.events, greaterThan(0));
  return t.trace;
}

void main() {
  test('fights stay exactly as recorded', () {
    final cov = _Coverage();
    final traces = [
      for (final rule in TurnRule.values)
        for (var n = 0; n < _fights; n++) _fight(n, rule, cov),
      for (final h in [1, 2, 4]) _tutorial(h),
      for (final c in _catalog.classes.keys)
        for (final seed in [1, 2]) _travesia(c, seed),
    ];

    // The references are worth something only if they reach the engine.
    final steps = traces.fold(0, (a, t) => a + t.count);
    final report = 'steps $steps · '
        'skills ${cov.skills.length}/${_catalog.skills.length} · '
        'enemies ${cov.enemies.length}/${_catalog.enemies.length} · '
        'events ${cov.events.length} · commands ${cov.commands.length} · '
        'summons ${cov.summons} · traps ${cov.traps} · '
        'phases ${cov.phases} · joins ${cov.joins} · leaves ${cov.leaves} · '
        'ended ${cov.ended}';
    printOnFailure(report);
    if (Platform.environment['REFERENCE_REPORT'] == '1') {
      // ignore: avoid_print
      print('$report\nunused skills: '
          '${_catalog.skills.keys.toSet().difference(cov.skills)}\n'
          'events: ${cov.events}\ncommands: ${cov.commands}');
    }
    expect(cov.enemies, _catalog.enemies.keys.toSet());
    expect(cov.ended, {true, false});
    for (final n in [cov.summons, cov.traps, cov.phases, cov.joins, cov.leaves]) {
      expect(n, greaterThan(0));
    }

    for (final t in traces) {
      if (t.lines.isEmpty) continue;
      final f = File('${Directory.systemTemp.path}/reference_${t.name}.txt')
        ..writeAsStringSync(t.lines.join('\n'));
      // ignore: avoid_print
      print('dump: ${f.path}');
    }

    final file = File(_file);
    if (!file.existsSync() &&
        Platform.environment['REFERENCE_RECORD'] == '1') {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert({
            for (final t in traces) t.name: t.digests.join(' ')
          })}\n');
    }
    final want = (jsonDecode(file.readAsStringSync()) as Map).cast<String, String>();
    expect({for (final t in traces) t.name}, want.keys.toSet());
    final changed = <String>[];
    for (final t in traces) {
      final ref = want[t.name]!.split(' ');
      final got = t.digests;
      for (var i = 0; i < ref.length || i < got.length; i++) {
        if (i >= ref.length || i >= got.length || ref[i] != got[i]) {
          changed.add('${t.name} @ step ${i * _every} or before');
          break;
        }
      }
    }
    expect(changed, isEmpty,
        reason: 'Normal fights changed. Fix the engine; never re-record.');
  }, timeout: const Timeout(Duration(minutes: 10)));
}
