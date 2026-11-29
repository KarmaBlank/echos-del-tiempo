// Town help belongs to each battle, not to the shared engine
// (docs/specs/tournament.md § 5.4).
import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/attributes.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/player_state.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

BattlePartyMember _member(String id) {
  const c = GameCatalog.standard;
  return BattlePartyMember(
    id: id,
    name: id,
    potions: 1,
    hp: 1,
    build: PlayerBuild(
      classId: 'guerrero',
      level: 5,
      attributes:
          PlayerAttributes.base(c.classes['guerrero']!.baseAttributes),
      equippedWeapon:
          c.weapons.values.firstWhere((w) => w.classId == 'guerrero'),
    ),
  );
}

void main() {
  test('two rooms sharing the engine keep their own town help', () {
    final engine = BattleEngine(stats: statsCalc, random: () => 0.5);
    final foe = GameCatalog.standard.enemies.keys.first;
    final helped = engine.start(
        party: [_member('p')],
        enemyTypes: [foe],
        townHp: 0.5,
        townPotion: 1).state;
    // Another room opens its own battle in between.
    final plain =
        engine.start(party: [_member('p')], enemyTypes: [foe]).state;
    expect(helped.party.first.maxHp, greaterThan(plain.party.first.maxHp));

    int potion(dynamic state) {
      final step = engine.command(state..currentId = 'p', 'p',
          const ItemCommand(BattleItem.potion, targetPlayerId: 'p'))!;
      return step.events.whereType<HealEvent>().first.amount;
    }

    final max = helped.party.first.maxHp;
    expect(potion(plain), (plain.party.first.maxHp * 0.45).round());
    expect(potion(helped), (max * 0.9).round());

    // Reinforcements get the help of the battle they join, also after a
    // round trip.
    const sj = SessionJson();
    final back = sj.battleStateFromJson(sj.battleStateToJson(helped));
    expect(back.townPotion, 1);
    expect(engine.join(back, _member('late')).state.byId('late')!.maxHp, max);
    expect(engine.join(plain, _member('late')).state.byId('late')!.maxHp,
        plain.party.first.maxHp);
  });
}
