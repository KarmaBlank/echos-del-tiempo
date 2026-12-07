import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Early access audit: the host looked up client-supplied ids with `!`.
/// An unknown player, node, skill, weapon or ascension is rejected.
void main() {
  test('unknown ids are rejected, never thrown', () {
    final e = sessionEngine();
    final s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!
        .state;
    expect(e.apply(s, 'ghost', const TakeNodeAction('x')), isNull);
    for (final a in const <SessionAction>[
      TakeNodeAction('no_node'),
      TakeNodesAction(['no_node']),
      ChooseMilestoneAction(1, 'no_node'),
      FuseAction('a', 'b', 'no_skill'),
      BuyWeaponAction('no_weapon'),
      ChooseAscensionAction('no_asc'),
    ]) {
      expect(() => e.apply(s, 'p0', a), returnsNormally, reason: '$a');
      expect(e.apply(s, 'p0', a), isNull, reason: '$a');
    }
  });
}
