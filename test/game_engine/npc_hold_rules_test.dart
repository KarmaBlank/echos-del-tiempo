import 'package:echos_del_tiempo/game_engine/rules/npc_hold_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('NPC stands still while talked to, then eases back onto its path',
      () {
    final h = NpcHold(blend: 1);
    expect(h.apply('ilda', (0, 0), held: false, time: 0), (0.0, 0.0));
    expect(h.apply('ilda', (10, 0), held: true, time: 1), (10.0, 0.0));
    expect(h.isHeld('ilda'), isTrue);
    // The clock keeps going but the NPC does not move.
    expect(h.apply('ilda', (50, 0), held: true, time: 5), (10.0, 0.0));
    // Released: halfway back after half the blend, then on the path.
    expect(h.apply('ilda', (60, 0), held: false, time: 6), (10.0, 0.0));
    expect(h.isHeld('ilda'), isFalse);
    expect(h.apply('ilda', (70, 0), held: false, time: 6.5), (40.0, 0.0));
    expect(h.apply('ilda', (80, 0), held: false, time: 7), (80.0, 0.0));
    expect(h.apply('ilda', (90, 0), held: false, time: 8), (90.0, 0.0));
  });
}
