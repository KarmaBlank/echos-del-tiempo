import 'dart:io';

import 'package:echos_del_tiempo/features/world/presentation/map/trade_event_layer.dart';
import 'package:echos_del_tiempo/game_engine/models/trade_events.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File('assets/sprites/sprite_manifest.yaml').readAsStringSync();

  TradeEvent ev(TradeEventKind k, {int hp = 90, int maxHp = 90}) =>
      TradeEvent(kind: k, day: 1, place: 'p', hp: hp, maxHp: maxHp);

  test('every world object of a trade event has its sprite in the manifest',
      () {
    for (final k in TradeEventKind.values) {
      final id = TradeEventLayer.spriteOf(ev(k));
      if (id == null) continue;
      expect(manifest, contains('vida_$id:'), reason: k.name);
      final file = RegExp('vida_$id: [{] idle: ([^,]+),')
          .firstMatch(manifest)!
          .group(1)!;
      expect(File('assets/sprites/$file').existsSync(), isTrue, reason: file);
    }
  });

  test('the mother vein shows one crack sprite per phase', () {
    expect(TradeEventLayer.spriteOf(ev(TradeEventKind.vein)), 'tev_vein_0');
    expect(TradeEventLayer.spriteOf(ev(TradeEventKind.vein, hp: 50)),
        'tev_vein_1');
    expect(TradeEventLayer.spriteOf(ev(TradeEventKind.vein, hp: 10)),
        'tev_vein_2');
  });
}
