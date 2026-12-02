import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/data/world_events_catalog.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_event_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ecos_session_test.dart' show endgamer;
import 'session_test_helpers.dart';

/// Bug 02/12/2026: after the echo rift boss, the room froze (no move,
/// no pickup, LISTO did nothing).
void main() {
  test('rift in the world: after the win, move, pick up and LISTO', () {
    final errors = <String>[];
    SessionEngine.onRuleError = (r, e, st) => errors.add('$r: $e\n$st');
    addTearDown(() => SessionEngine.onRuleError = null);
    final we = WorldEngine(sessionEngine(freeMovement: true));
    final w = we.create(we.engine.create());
    we.addPlayer(w, 'p0', endgamer('Ana'));
    const rift =
        ActiveWorldEvent('echo_rift', biome: kBosque, start: 0, end: 99);
    we.setAll(w, (s) => s
      ..town = s.town.copyWith(
          events: const WorldEventsState(seed: 1, last: 0, active: [rift])));
    expect(we.apply(w, 'p0', const TravelAction(kBosque)), isNotNull);
    for (var i = 0; i < 4; i++) {
      we.tick(w, 0.1);
    }
    final bk = w.roomOf('p0')!;
    final (x, y) = WorldEventRules.spot(w.rooms[bk]!.town, rift)!;
    w.rooms[bk]!.players['p0']!
      ..x = x
      ..y = y;
    expect(we.apply(w, 'p0', ProposeRiftAction(rift.uid)), isNotNull);
    final d = w.roomOf('p0')!;
    for (var i = 0; i < 4000 && w.rooms[d]?.result == null; i++) {
      final s = w.rooms[d]!;
      for (final en in s.battle?.state.enemies ?? const []) {
        if (en.hp > 1) en.hp = 1;
      }
      for (final c in s.battle?.state.party ?? const []) {
        if (c.alive) c.hp = c.maxHp;
      }
      final b = s.battle;
      if (s.mode == SessionMode.prep) {
        we.apply(w, 'p0', const ReadyAction(true));
      }
      if (b != null && b.waitingForPlayer) {
        final who = b.state.currentId ??
            b.state.pendingGroup
                .where((c) => !b.queued(c.id))
                .firstOrNull
                ?.id;
        final alive = b.state.enemies.where((e) => e.alive).toList();
        if (who != null) {
          we.apply(w, who,
              BattleAction(AttackCommand(targetId: alive.firstOrNull?.id)));
        }
      }
      we.tick(w, 0.1);
    }
    final s = w.rooms[d]!;
    expect(s.victoryLap, isTrue);
    // The portal leaves the active events (it ended): the room keeps
    // its map.
    we.setAll(w, (x) => x
      ..town = x.town.copyWith(
          events: const WorldEventsState(seed: 1, last: 0)));
    for (var i = 0; i < 40; i++) {
      we.tick(w, 0.1);
    }
    final p = w.rooms[d]!.players['p0']!;
    final x0 = p.x;
    we.apply(w, 'p0', MoveAction(x0 + 4, p.y, epoch: p.epoch, moving: true));
    we.tick(w, 0.1);
    expect(w.rooms[d]!.players['p0']!.x, closeTo(x0 + 4, 0.2));
    we.apply(w, 'p0', const LeaveReadyAction(true));
    for (var i = 0; i < 10; i++) {
      we.tick(w, 0.1);
    }
    expect(errors, isEmpty);
    expect(w.roomOf('p0'), isNot(d));
  });
}
