import '../../../game_engine/models/battle_state.dart';
import '../../../game_engine/models/player_state.dart';
import '../../../game_engine/models/skill.dart';
import '../../../game_engine/rules/js_math.dart';
import '../../../core/i18n/catalog_names.dart';
import '../../../core/i18n/catalog_text.dart';
import '../../../core/text/text_detail.dart';
import '../../combat/domain/skill_text.dart';

/// Ficha de una habilidad fuera de la batalla (fusión, forja, tienda,
/// inventario, ascensión, plan de build): el **mismo texto** que la
/// descripción del menú de batalla (`describeSkillMarkup`, con sus
/// variantes y efectos del kit) más una línea de tipo. Con [stats] (los
/// del jugador que mira) los números salen calculados (`= 31`). Ver
/// docs/specs/panels.md § "Ficha de habilidad (v0.5.1)".

/// `Físico` / `Mágico` / `Curación` / `Apoyo`.
String skillKindLabel(SkillDef s) => switch (s.kind) {
      SkillKind.physical => _t('kind.physical', 'Físico'),
      SkillKind.magical => _t('kind.magical', 'Mágico'),
      SkillKind.heal || SkillKind.regen => _t('kind.heal', 'Curación'),
      _ => _t('kind.support', 'Apoyo'),
    };

/// Skill tooltip text in the active language (`ui.inventory.skill.*`).
String _t(String key, String src, [Map<String, Object?> args = const {}]) =>
    CatalogText.of('ui.inventory.skill.$key', src, args);

/// `barra ULT` (the ultimate's cost).
String _ultCost() => _t('ult_cost', 'barra ULT');

/// A quién apunta (una palabra o dos).
String skillTargetLabel(SkillDef s) => switch (s.kind) {
      SkillKind.physical ||
      SkillKind.magical =>
        s.allTargets
            ? _t('target.all_foes', 'todos los enemigos')
            : _t('target.one_foe', '1 enemigo'),
      SkillKind.heal ||
      SkillKind.regen =>
        s.lowestAlly
            ? _t('target.lowest_ally', 'el aliado más herido')
            : _t('target.whole_party', 'todo el grupo'),
      SkillKind.taunt || SkillKind.protect => _t('target.self', 'tú'),
      _ => _t('target.party', 'el grupo'),
    };

/// Un combatiente "de mentira" con los stats de quien mira, para que
/// `describeSkillMarkup` calcule los números.
Combatant? tipUser(DerivedStats? s) => s == null
    ? null
    : Combatant(
        id: '_tip',
        name: '',
        isPlayer: true,
        hp: s.maxHp,
        maxHp: s.maxHp,
        mp: s.maxMp.toDouble(),
        maxMp: s.maxMp,
        speed: s.speed,
        attack: s.attack,
        magic: s.magic,
        critChance: s.critChance,
        critMultiplier: s.critMultiplier,
        defense: s.defense,
        // Invocador: los nodos del árbol que tocan a las invocaciones.
        mechanics: s.mechanics,
        keystones: s.keystones,
        statusBonus: s.statusBonus,
      );

/// ` · crítico 18%`.
String _crit(int pct) => _t('crit', ' · crítico $pct%', {'pct': pct});

/// Ficha completa (markup): la de batalla + `Tipo · Objetivo · Crítico`.
String skillTipMarkup(SkillDef s,
    {DerivedStats? stats, bool ultimate = false, String? note}) {
  final d = describeSkillMarkup(s, tipUser(stats),
      ultimate: ultimate, nameColor: ultimate ? '#e84393' : null);
  final i = d.indexOf('<br>');
  final head = i < 0 ? d : d.substring(0, i);
  final rest = i < 0 ? '' : d.substring(i);
  // RESUMIDO: la línea principal ya dice a quién; sin tipo ni crítico.
  if (TextDetail.isSummary) {
    return '$head${note == null ? '' : '<br>$note'}$rest';
  }
  final crit = stats != null &&
          (s.kind == SkillKind.physical || s.kind == SkillKind.magical)
      ? _crit(jsRound(stats.critChance * 100 + s.critBonus * 100))
      : '';
  final kind = skillKindLabel(s), target = skillTargetLabel(s);
  final line = _t('kind_line', '$kind · a $target$crit',
      {'kind': kind, 'target': target, 'crit': crit});
  return '$head<br><span class="k">$line</span>'
      '${note == null ? '' : '<br>$note'}$rest';
}

/// Una línea (para tooltips de objetos y listas): `Nombre (8 MP · Físico):
/// efecto · efecto`.
String skillOneLineMarkup(SkillDef s,
    {DerivedStats? stats, bool ultimate = false}) {
  final lines =
      describeSkillMarkup(s, tipUser(stats), ultimate: ultimate, element: false)
          .split('<br>')
          .skip(1)
          .toList();
  final name = ultimate
      ? '<b style="color:#e84393">ULT ${s.tr}</b>'
      : '<b>${s.tr}</b>';
  final cost = ultimate ? _ultCost() : '${s.mp} MP';
  return '$name <span class="k">($cost · ${skillKindLabel(s)})</span>'
      '${lines.isEmpty ? '' : ': ${lines.join(' · ')}'}';
}

/// Una línea por habilidad para el tooltip plegado (v0.9.11): nombre,
/// costo y lo principal; el resto del detalle (stacks, Pulso...) va en
/// su propio ▸ ([tipSubFold]).
(String, String) skillShortLineMarkup(SkillDef s,
    {DerivedStats? stats, bool ultimate = false}) {
  final lines =
      describeSkillMarkup(s, tipUser(stats), ultimate: ultimate, element: false)
          .split('<br>')
          .skip(1)
          .toList();
  final name = ultimate
      ? '<b style="color:#e84393">ULT ${s.tr}</b>'
      : '<b>${s.tr}</b>';
  final cost = ultimate ? _ultCost() : '${s.mp} MP';
  return (
    '$name <span class="k">($cost)</span>'
        '${lines.isEmpty ? '' : ' ${lines.first}'}',
    lines.skip(1).join('<br>'),
  );
}
