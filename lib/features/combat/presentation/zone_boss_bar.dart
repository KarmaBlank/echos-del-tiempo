import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/battle_log_text.dart';
import '../../../app/design/design.dart';
import '../../../core/i18n/data_text.dart';
import '../../../core/i18n/strings.dart';
import '../../../game_engine/data/zone_bosses_catalog.dart';
import '../../../game_engine/models/abyss.dart';
import '../../../game_engine/models/battle_state.dart';
import '../../../game_engine/rules/abyss_rules.dart';

/// Text key of each phase label of the zone bosses.
const _labelKeys = {
  'Corte de Gel': 'corte_gel',
  'División': 'division',
  'Marea Real': 'marea_real',
};

String _label(Strings s, String label) {
  final k = _labelKeys[label];
  return k == null ? label : s.t('ui.combat.boss_bar.label.$k');
}

/// Name of a boss move, translated when it has a key.
///
/// The Abyss strikes keep no `labelKey` in the catalog (the battle log
/// and the recorded reference fights carry their plain name), so their
/// key comes from [_abyssMoveKeys] here, on the UI side.
String bossMoveLabel(Strings s, AbyssMoveDef m) {
  final key = m.labelKey ??
      switch (_abyssMoveKeys[m.name]) {
        final k? => 'ui.combat.boss_bar.label.$k',
        _ => null,
      };
  if (key != null) return s.t(key);
  return m.name ?? bossMoveKindLabel(s, m.kind);
}

/// Text key of each named Abyss strike (`ui.combat.boss_bar.label.*`).
const _abyssMoveKeys = {
  'Diluvio': 'diluvio',
  'Descarga': 'descarga',
  'Lamento': 'lamento',
  'Colapso Temporal': 'colapso_temporal',
  'Era': 'era',
  'Nova': 'nova',
  'Llanto': 'llanto',
};

/// Generic name of a boss move kind (`ui.combat.abyss.move_kind.*`).
String bossMoveKindLabel(Strings s, AbyssMoveKind k) =>
    s.data('ui.combat.abyss.move_kind.${k.name}', k.label);

/// The boss bar of [b] (bosses.md § v0.50 § 3): only with a living phased
/// zone boss; `null` otherwise.
Widget? zoneBossBar(Strings s, BattleState b, {bool eco = false}) {
  for (final e in b.enemies) {
    final d = zonePhasesOf(e);
    if (d == null || !e.alive) continue;
    final i = AbyssRules.phaseIndex(d, e);
    final ph = AbyssRules.phaseOf(d, e);
    final next = AbyssRules.nextMove(d, e);
    return DsBossHealthBar(
      key: const ValueKey('zone-boss-bar'),
      name: combatantName(e, strings: s),
      hp: e.hp,
      maxHp: e.maxHp,
      gates: [for (final p in d.phases.skip(1)) p.gate],
      phaseText: s.t('ui.combat.boss_bar.phase', {
        'n': i + 1,
        'of': d.phases.length,
        'name': _label(s, ph.name),
      }),
      nextText: next.kind.telegraphed
          ? switch (b.byId(e.reactFocus ?? '')) {
              final p? when next.single => s.t('ui.combat.boss_bar.next_at',
                  {'move': bossMoveLabel(s, next), 'name': p.name}),
              _ when next.ignoresGuard => s.t(
                  'ui.combat.boss_bar.next_no_guard',
                  {'move': bossMoveLabel(s, next)}),
              _ => s.t(
                  'ui.combat.boss_bar.next', {'move': bossMoveLabel(s, next)}),
            }
          : null,
      tag: eco ? s.t('ui.combat.boss_bar.eco') : null,
      danger: i == d.phases.length - 1,
    );
  }
  return null;
}
