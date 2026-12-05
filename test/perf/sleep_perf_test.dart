import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/home_interior_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game_engine/session_test_helpers.dart';

const _town = r'''{"sides":{"e":2,"o":1,"n":1},"builds":[{"id":"l0","k":"lago","p":[[3,10,8,6],[4,6,6,6]]},{"id":"h0","k":"huerta","p":[[21,17,4,3]],"pl":{"0,2":{},"1,0":{"s":"helecho_dulce","g":260.5,"wg":234.6,"wr":0.6,"wb":"Granjero"},"3,0":{"s":"trigo_dorado","g":200.5,"wg":174.6,"wr":0.6,"wb":"Granjero"},"2,2":{},"3,1":{"wr":0.6},"1,1":{},"3,2":{}},"hp":1,"ch":{"calabaza_sendero@0":1},"tk":[3],"cr":[{"x":12}]},{"id":"h1","k":"huerta","p":[[33,8,6,4],[38,8,4,3]],"pl":{"1,0":{},"0,0":{},"3,0":{},"4,0":{},"5,0":{},"5,2":{},"3,3":{},"0,1":{},"1,1":{},"0,2":{},"1,3":{}},"hp":3},{"id":"l2","k":"lago","p":[[30,-4,4,4],[26,-6,6,6]]},{"id":"h3","k":"huerta","p":[[39,15,4,3]],"pl":{"0,1":{},"2,1":{},"3,0":{}}},{"id":"l4","k":"lago","p":[[0,-5,4,4],[3,-3,4,4],[-3,-4,6,6]]}],"wild":{"bosque:6":240},"sky":{"d":40,"c":64.0,"m":"tormenta"},"res":[{"n":"ilda","r":2,"q":1,"gd":1}]}''';

/// Sleeping (player_house.md § 4) skips ~330 s of world time inside a
/// single host frame. The skip steps 5 s at a time so the
/// frame stays short (v0.49.82: it ran 330 one-second steps, ~50 ms).
void main() {
  test('the sleep skip of a played town fits in a couple of frames', () {
    final e = sessionEngine(zones: true);
    var s = e.create();
    s = e.addPlayer(s, 'p0', newProfile('P0', 'guerrero'))!.state;
    final t = TownState.fromJson(jsonDecode(_town));
    s.town = t.copyWith(sky: t.sky.copyWith(clock: SkyRules.daySec + 10));
    final secs = HomeInteriorRules.skipSeconds(s.town.sky);
    // Warm-up (catalogs, JIT) crossing a day change too.
    e.fastForward(s.copy(), secs);
    final sw = Stopwatch()..start();
    final step = e.fastForward(s, secs);
    sw.stop();
    expect(SkyRules.isNight(step.state.town.sky), isFalse);
    // ignore: avoid_print
    print('sleep skip ${secs.toStringAsFixed(0)} s: '
        '${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(40));
  });
}
