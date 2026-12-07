import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Early access log: a room whose mission id no longer resolves (its Eco,
/// trial, abyss or rift is gone) threw "Null check operator" in every
/// host tick and froze. Now the map falls back to town and the room
/// goes back to the lobby.
void main() {
  for (final id in ['eco', 'no_such_mission']) {
    test('stale mission "$id" recovers instead of throwing', () {
      final errors = <String>[];
      SessionEngine.onRuleError = (r, e, _) => errors.add(r);
      addTearDown(() => SessionEngine.onRuleError = null);
      final e = sessionEngine();
      var s = inField(e, 'm1');
      final m = s.mission!;
      s.mission = MissionRun(
          missionId: id,
          seed: m.seed,
          goal: m.goal,
          objectives: m.objectives,
          enemies: m.enemies,
          items: m.items);
      s.eco = null;
      expect(() => e.mapFor(s), returnsNormally);
      s = e.tick(s, 0.05).state;
      expect(s.mode, SessionMode.lobby);
      expect(s.mission, isNull);
      expect(errors, ['staleMission']);
      s = wait(e, s, 0.5);
      expect(() => e.mapFor(s), returnsNormally);
    });
  }
}
