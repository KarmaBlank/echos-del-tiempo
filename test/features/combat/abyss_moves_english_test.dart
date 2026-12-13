import 'package:echos_del_tiempo/core/i18n/battle_log_text.dart';
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/features/combat/presentation/zone_boss_bar.dart';
import 'package:echos_del_tiempo/game_engine/data/abyss_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/zone_bosses_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/abyss.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_log.dart';
import 'package:flutter_test/flutter_test.dart';

/// Boss moves and battle log lines have no es-AR text left in English.
void main() {
  final tables = StringTables.loadDirectorySync(StringTables.assetRoot)!;
  final en = tables.strings(LocaleId.en);
  final es = tables.strings(LocaleId.source);

  test('every boss move has an English label', () {
    final bosses = [...kAbyssBosses.values, zoneBossOf('reyLimo')!];
    final moves = <AbyssMoveDef>[
      for (final b in bosses) ...[
        for (final p in b.phases) ...p.moves,
        ...b.reactions,
      ],
    ];
    expect(moves, isNotEmpty);
    for (final m in moves) {
      // A named move needs its own key; an unnamed one uses its kind.
      expect(m.name == null || m.labelKey != null, isTrue,
          reason: '${m.name} has no labelKey');
      final key = m.labelKey ?? 'ui.combat.abyss.move_kind.${m.kind.name}';
      expect(en.lookup(key), isNotNull, reason: key);
      expect(bossMoveLabel(en, m), isNot(contains('Golpe a todos')));
    }
    expect(bossMoveKindLabel(en, AbyssMoveKind.strike), 'Strike all');
    expect(bossMoveKindLabel(es, AbyssMoveKind.strike), 'Golpe a todos');
  });

  test('battle log and system lines show English', () {
    final lines = [
      const LogLine('ui.battle_log.turn_of', {'a': 'Limo Élite'}),
      const LogLine('ui.battle_log.turn_of', {'a': 'Murciélago'}),
      const LogLine('ui.battle_log.sys.victory_gold', {'n': 30}),
      LogLine('ui.battle_log.sys.boss_material', {
        'n': 2,
        'item': LogLine.named('data.materials.smith.boss_gelcrown.name', 'x'),
      }),
      const LogLine('ui.battle_log.sys.boss_gate_open'),
    ];
    final all = [for (final l in lines) battleLogText(l, strings: en)].join(' ');
    for (final word in ['Limo', 'Élite', 'Murciélago', 'Victoria', 'oro',
        'jefe', 'barrera']) {
      expect(all, isNot(contains(word)), reason: word);
    }
    expect(battleLogText(lines.first, strings: es), contains('Limo Élite'));
  });
}
