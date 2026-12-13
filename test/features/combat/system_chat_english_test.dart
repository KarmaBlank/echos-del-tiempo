import 'package:echos_del_tiempo/core/i18n/battle_log_text.dart';
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// System chat lines (`ui.battle_log.sys.*`) and enemy names on the HUD
/// have no es-AR text left in English.
void main() {
  final tables = StringTables.loadDirectorySync(StringTables.assetRoot)!;
  final en = tables.strings(LocaleId.en);
  final es = tables.strings(LocaleId.source);

  Combatant foe(String name, {bool player = false}) => Combatant(
        id: name,
        name: name,
        isPlayer: player,
        hp: 10,
        maxHp: 10,
        speed: 5,
        attack: 5,
        critChance: 0,
      );

  test('a sample of system chat lines shows English', () {
    final lines = [
      LogLine('ui.battle_log.sys.fish_caught', {
        'a': 'Ana',
        'item': LogLine.named('data.materials.fish.escoria.name', 'Escoria'),
        'cm': 30,
        'rarity': LogLine.named('ui.town.fish_rarity.raro', 'raro'),
      }),
      const LogLine('ui.battle_log.sys.fish_sold', {
        'a': 'Ana',
        'n': 3,
        'pay': LogLine('ui.battle_log.sys.pay.gold_shards',
            {'gold': 12, 'shards': 2}),
      }),
      LogLine('ui.battle_log.sys.entered', {
        'a': 'Ana',
        'place': LogLine.named('ui.battle_log.sys.place.town', 'Pueblo'),
      }),
      const LogLine('ui.battle_log.sys.joined_party', {'a': 'Ana'}),
      const LogLine('ui.battle_log.sys.rift_wave', {'n': 2, 'of': 5}),
      const LogLine('ui.battle_log.sys.tutorial_repeat'),
      const LogLine('ui.battle_log.sys.slept_morning'),
    ];
    final all = [for (final l in lines) battleLogText(l, strings: en)];
    expect(all[0], 'Ana caught Slag (30 cm, rare).');
    expect(all[1], 'Ana sold 3 fish for 12 gold and 2 Shards.');
    expect(all[2], 'Ana entered Town.');
    for (final w in ['pescó', 'Escoria', 'vendió', 'Pueblo', 'la party',
        'oleada', 'etapa', 'Durmieron']) {
      expect(all.join(' '), isNot(contains(w)), reason: w);
    }
    expect(battleLogText(lines[2], strings: es), 'Ana entró a Pueblo.');
  });

  test('enemy names on the HUD are translated; players stay as is', () {
    expect(combatantName(foe('Limo'), strings: en), 'Slime');
    expect(combatantName(foe('Limo Élite'), strings: en), 'Elite Slime');
    expect(combatantName(foe('Limo'), strings: es), 'Limo');
    expect(combatantName(foe('Limo', player: true), strings: en), 'Limo');
  });
}
