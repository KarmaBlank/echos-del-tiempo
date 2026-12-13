import '../../../core/text/plain_text.dart';
import '../../../core/text/text_detail.dart';
import '../../../game_engine/data/eco_catalog.dart';
import '../../../game_engine/data/weapon_elements_catalog.dart';
import '../../../game_engine/models/atlas.dart';
import '../../../game_engine/models/attributes.dart';
import '../../../game_engine/models/eco.dart';
import '../../../game_engine/models/elements.dart';
import '../../../game_engine/models/item.dart';
import '../../../game_engine/models/loot.dart';
import '../../../game_engine/models/player_state.dart';
import '../../../game_engine/models/upgrade_stat.dart';
import '../../../game_engine/models/weapon.dart';
import '../../../game_engine/data/smithing_catalog.dart';
import '../../../game_engine/rules/eco_rules.dart';
import '../../../game_engine/rules/gear_v2_rules.dart';
import '../../../game_engine/rules/item_rules.dart';
import '../../../game_engine/rules/loot_filter_rules.dart';
import '../../../game_engine/rules/progression_rules.dart';
import '../../../game_engine/rules/weapon_weight.dart';
import 'battle_impact.dart';
import 'skill_tip.dart';
import 'weapon_text.dart';
import 'item_names.dart';
import 'eco_text.dart';
import '../../../core/text/term_markup.dart';
import '../../../core/tip_layout/item_tip_layout.dart';
import '../../../core/i18n/catalog_names.dart';
import '../../../core/i18n/catalog_text.dart';

/// Text of the item tooltip in the active language (`ui.inventory.tip.*`):
/// [src] is the es-AR text already filled in, [args] fill the translation.
String _t(String key, String src, [Map<String, Object?> args = const {}]) =>
    CatalogText.of('ui.inventory.tip.$key', src, args);

/// `Nv 12` in the active language.
String _lv(int n) => _t('level', 'Nv $n', {'n': n});

/// Weapon type (`espada+escudo`) in the active language.
String weaponTypeText(String type) => _t(
    'type.${type.replaceAll('+', '_').replaceAll('á', 'a')}', type);

/// `Ligera` / `Media` / `Pesada` in the active language.
String weightClassText(WeightClass c) => _t('weight.${c.name}', c.label);

/// Forge stat name (`Poder`) in the active language.
String upgradeStatText(UpgradeStat s) => _t('forge_stat.${s.key}', s.label);

/// Textos de objetos del loot v2 (ficha / tooltip, requisitos, mods) en
/// el markup del prototipo (`ProtoMarkup`). Ver docs/specs/panels.md §
/// "Ficha de objeto".

/// Met / unmet (DsColors.statusOk / statusBad, design_system.md § 3.4).
const _green = '#9cff2e';
const _red = '#ff648b';
const _orange = '#ff9f43';
const _dim = '#7d8bc4';

/// Mod lines: Body role (plain text). The old sky blue read as Ice and
/// the unique orange as Fire / Legendary (design_system.md § 3.4).
String _mod(String text) => '<span>$text</span>';

/// Fixed mods of a unique, weapon passives and "moved" notes: KEY role
/// (the old violet was exactly the Electro colour).
String _keyText(String text) => '<key>$text</key>';

/// `#rrggbb` del color de una rareza (`LootFilterRules.rarityColor`:
/// Común blanco, Mágico azul, Raro amarillo, Épico violeta, Legendario
/// naranja), el mismo que usa el filtro en el mapa.
String rarityHex(Rarity r) {
  final c = LootFilterRules.rarityColor(r);
  String h(int v) => v.toRadixString(16).padLeft(2, '0');
  return '#${h(c.r)}${h(c.g)}${h(c.b)}';
}

/// `<span style="color:#hex">`.
String _c(String hex, String text) => '<span style="color:$hex">$text</span>';

/// Subtitle role (section labels; design_system.md § 3.4).
String _sub(String text) => '<sub>$text</sub>';

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// Requisitos que faltan con [a], p. ej. `FUE 14 DES 8`.
String missingRequirements(WeaponDef w, PlayerAttributes a) => [
      for (final e in w.requirements.entries)
        if (a[e.key] < e.value) '${attributeShort(e.key)} ${e.value}',
    ].join(' ');

/// `Requiere: Nv L FUE 14 DES 8`, cada uno verde (cumple) o rojo (falta).
String requirementsLineMarkup(WeaponDef w, int level, PlayerAttributes a) {
  final parts = [
    _c(level >= w.level ? _green : _red, _lv(w.level)),
    for (final e in w.requirements.entries)
      _c(a[e.key] >= e.value ? _green : _red,
          '${attributeShort(e.key)} ${e.value}'),
  ];
  // An unmet requirement is KEY INFO (design_system.md § 3.4).
  final unmet = level < w.level ||
      w.requirements.entries.any((e) => a[e.key] < e.value);
  final req = _t('requires', 'Requiere:');
  return '${unmet ? '<key>$req</key>' : '<sub>$req</sub>'} '
      '${parts.join(' ')}';
}

/// Name of an item in the Title role (tooltip header; the rarity
/// colour goes on the rarity word of the next line).
String itemTitleMarkup(ProgressionRules rules, ItemInstance it) =>
    '<title>${_esc(localItemName(rules.items, it))}</title>';

/// Header of an item tooltip: name (title role) and item level.
String itemTitleLevelMarkup(ProgressionRules rules, ItemInstance it) =>
    '${itemTitleMarkup(rules, it)} <sub>${_lv(it.itemLevel)}</sub>';

/// The base stat that decides a weapon: `ATQ base 14` (or MAG).
String weaponBaseStatMarkup(WeaponDef w) =>
    (w.mag != null && w.mag!.base > w.atk.base)
        ? '${_t('mag_base', 'MAG base')} <b>${w.mag!.base.round()}</b>'
        : '${_t('atk_base', 'ATQ base')} <b>${w.atk.base.round()}</b>';

/// Most content lines of a tooltip (ui_reform.md, tooltips); the same
/// value as `DsMetrics.tooltipMaxLines`.
const kTooltipMaxLines = 7;

/// Nombre de un objeto en el color de su rareza (negrita).
String itemNameMarkup(ProgressionRules rules, ItemInstance it) =>
    '<b style="color:${rarityHex(it.rarity)}">'
    '${_esc(localItemName(rules.items, it))}</b>';

/// Texto de un mod con su tier, en azul (los fijos de un único, naranja).
String affixMarkup(ProgressionRules rules, AffixRoll a, {ItemInstance? on}) =>
    (a.fixed ? _keyText : _mod)(
        _esc(modShort(localAffixText(rules.items, a, on: on))));

/// Texto de un mod (afijo, implícito, pasiva del arma) según TEXTOS:
/// en RESUMIDO sin abreviaturas ni fórmulas (ui_minimal.md § 8).
String modShort(String text) => TextDetail.isSummary
    ? plainShort(text, sentence: text.trimRight().endsWith('.'))
    : text;

/// Nombre visible del lado de un mod (loot.md § "Prefijos y sufijos").
String affixSideLabel(AffixSlot s) =>
    s == AffixSlot.prefix ? _t('prefix', 'PREFIJO') : _t('suffix', 'SUFIJO');

/// Plural of [affixSideLabel] (`PREFIJOS`).
String affixSidePlural(AffixSlot s) => s == AffixSlot.prefix
    ? _t('prefixes', 'PREFIJOS')
    : _t('suffixes', 'SUFIJOS');

/// Qué tipo de mod va en cada lado, en palabras del jugador.
String affixSideKind(AffixSlot s) =>
    s == AffixSlot.prefix
        ? _t('prefix_kind', 'ataque')
        : _t('suffix_kind', 'atributos y defensa');

/// Explicación corta de prefijos y sufijos (tooltip de las etiquetas
/// `PREFIJOS` / `SUFIJOS` en fichas y en la forja). [r]: con la rareza,
/// cuántos entran de cada lado.
String affixSidesHelp([Rarity? r]) {
  final cupo = r == null || r.maxMods == 0
      ? _t('sides_any',
          'Cada arma tiene lugar para la mitad de sus mods de cada lado.')
      : _t(
          'sides_cap',
          'Un arma ${r.text} lleva hasta ${r.maxMods} mods: hasta '
              '${r.affixSideCap} prefijos y hasta ${r.affixSideCap} sufijos.',
          {'rarity': r.text, 'max': r.maxMods, 'side': r.affixSideCap});
  return '${_sub(_t('sides_title', 'Prefijos y sufijos'))}<br>'
      '${_sub(affixSideLabel(AffixSlot.prefix))}: ${_t('sides_prefix', 'mod de ataque (daño, magia, crítico, velocidad, estados).')}<br>'
      '${_sub(affixSideLabel(AffixSlot.suffix))}: ${_t('sides_suffix', 'mod de atributos o defensa (FUE, VIT, HP, MP, defensa, robo de vida...).')}<br>'
      '$cupo<br>'
      '${_t('sides_room', 'Al agregar o traer un mod tiene que quedar lugar de su lado: si los prefijos están llenos, solo entra un sufijo (y al revés).')}';
}

/// Mods de [it] agrupados por lado: una línea de título `PREFIJOS
/// (ataque) n/tope` y sus mods, lo mismo con `SUFIJOS`. Los que no tienen
/// lado conocido van al final, sin título. [line] arma cada mod (por
/// defecto `• mod`; la forja marca nuevos y quitados).
List<String> affixGroupsMarkup(ProgressionRules rules, ItemInstance it,
    {String Function(AffixRoll a)? line}) {
  final items = rules.items;
  String mod(AffixRoll a) =>
      line?.call(a) ?? '• ${affixMarkup(rules, a, on: it)}';
  final cap = it.rarity.affixSideCap;
  final out = <String>[];
  for (final side in AffixSlot.values) {
    final group = [
      for (final a in it.affixes)
        if (items.affixOf(a)?.slot == side) a
    ];
    if (group.isEmpty && (it.rarity.maxMods == 0 || cap == 0)) continue;
    out.add('${_sub(affixSidePlural(side))} '
        '${_c(_dim, '(${affixSideKind(side)}) ${group.length}/$cap')}');
    for (final a in group) {
      out.add(mod(a));
      if (affixHelpMarkup(rules, a) case final h?) out.add('  $h');
    }
  }
  for (final a in it.affixes) {
    if (items.affixOf(a) != null) continue;
    out.add(mod(a));
  }
  return out;
}

/// Línea de ayuda debajo del afijo Quebrantador en una ficha.
String? affixHelpMarkup(ProgressionRules rules, AffixRoll a) =>
    rules.items.affixOf(a)?.stat == ModStat.breakSkill
        ? _c(_dim, _esc(ItemRules.breakSkillHelp))
        : null;

/// Habilidades del objeto (base y trasladadas) y la ULT del tipo.
String itemSkillsMarkup(ProgressionRules rules, ItemInstance it) {
  final cat = rules.catalog;
  final w = cat.weapons[it.baseId];
  final names = [
    for (final id in rules.items.skillsOf(it))
      if (cat.skills[id] case final s?)
        (w?.skillIds.contains(id) ?? false)
            ? _esc(s.name)
            : '${_esc(s.name)} ${_keyText(_t('moved', '(trasladada)'))}',
  ];
  // ULT libres del arma (ultimates_v2.md § 2.1): el arma no muestra ULT.
  return names.isEmpty ? '—' : names.join(' · ');
}

/// Una línea por habilidad (`• Nombre (8 MP · Físico): efecto · ...`, las
/// trasladadas con `(trasladada)`). La ULT ya no es del arma.
List<String> itemSkillLinesMarkup(ProgressionRules rules, ItemInstance it,
    {DerivedStats? stats}) {
  final cat = rules.catalog;
  final w = cat.weapons[it.baseId];
  return [
    for (final id in rules.items.skillsOf(it))
      if (cat.skills[id] case final s?)
        '• ${skillOneLineMarkup(s, stats: stats)}'
            '${(w?.skillIds.contains(id) ?? false) ? '' : ' ${_keyText(_t('moved', '(trasladada)'))}'}',
  ];
}

/// Línea plegable dentro de una sección de tip: `head` a la vista y
/// `detail` en su propio ▸ (lo dibuja `RetroTipFold`). Separadores
/// U+0001 (cabeza / detalle) y U+0002 (saltos del detalle).
/// Color de cada elemento en los textos (mismos tonos que el aura).
String elementHex(GameElement e) => switch (e) {
      GameElement.fisico => '#dfe6e9',
      GameElement.fuego => '#ff7b29',
      GameElement.hielo => '#74b9ff',
      GameElement.veneno => '#7bed9f',
      GameElement.sagrado => '#fff3b0',
      GameElement.agua => '#3fa9f5',
      GameElement.electro => '#c39bff',
    };

/// Elemento de base como pasiva fija (weapon_identity.md § 4): `null` sin
/// elemento.
String? weaponElementMarkup(ItemInstance it) {
  final e = weaponElementOf(it);
  if (e == null) return null;
  final hex = elementHex(e);
  const every = kWeaponElementHitsPerStack;
  final pct = (kWeaponElementSynergy * 100).round();
  final name = _esc(e.tr);
  final title = _t('element', 'Elemento $name', {'name': name});
  final body = _t(
      'element_body',
      'Ataque básico de $name: +1 pila cada $every golpes · '
          '+$pct % a habilidades de $name',
      {'name': name, 'every': every, 'pct': pct});
  return '${_c(hex, '<b style="color:$hex">$title</b>')} '
      '${_c(_dim, _t('fixed', '(fijo)'))} '
      '${_c(hex, body)}';
}

/// Profession gear v2 (profession_gear_v2.md § 1, § 5–7): where the
/// weapon comes from, its affinity, parts and masterwork. `null` = not v2.
String? gearOriginMarkup(ItemInstance it) {
  final pt = it.parts;
  if (pt.isEmpty) return null;
  final aff = GearV2Rules.affinityOf(it);
  final hex = elementHex(aff);
  String mat(String id) => _esc(kSmithMaterials[id]?.name ?? id);
  final origin = switch (pt.first) {
    'living' => _t('origin_living', 'Arma viva (crece del abono que más tiene)'),
    'fish' => _t('origin_fish', 'Forjada por Brann de un pez del otro tiempo'),
    'v1' => _t('origin_trade', 'Arma de oficio'),
    _ => _t('origin_parts',
        'Forjada por piezas: ${[for (final x in pt) mat(x)].join(' · ')}',
        {'parts': [for (final x in pt) mat(x)].join(' · ')}),
  };
  final affinity = _esc(aff.tr);
  return [
    _c(_dim, _esc(origin)),
    _c(hex, _t('affinity', 'Afinidad $affinity (elige el elemento y el pool de ULT)', {'element': affinity})),
    if (it.masterwork) _keyText(_t('masterwork', 'Obra maestra: +1 mod sobre el máximo')),
  ].join('<br>');
}

String tipSubFold(String head, String detail) =>
    '$head\u0001${detail.replaceAll('<br>', '\u0002')}';

/// `Forja +3/8 (Poder 2, Crítico 1)`.
String forgeText(ItemInstance it) {
  final f = it.forge;
  final parts = [
    for (final s in UpgradeStat.values)
      if (f.level(s) > 0) '${upgradeStatText(s)} ${f.level(s)}',
  ];
  return '${_t('forge', 'Forja')} +${it.forgeLevel}/${ItemRules.forgeCapOf(it)}'
      '${parts.isEmpty ? '' : ' (${parts.join(', ')})'}';
}

/// Ficha completa de un arma (tooltip y detalle). [level] y [attributes]
/// son los de quien mira (colorean los requisitos); [stats] = sus stats
/// si la equipara (ATQ / MAG con mods y forja), opcional.
String itemTooltipMarkup(
  ProgressionRules rules,
  ItemInstance it, {
  required int level,
  required PlayerAttributes attributes,
  DerivedStats? stats,
  bool equipped = false,
  bool skills = true,
  bool skillDetails = false,
}) {
  final items = rules.items;
  final w = items.baseOf(it);
  // Roles (design_system.md § 3.4): name = Title, the rarity word in
  // its rarity colour (the point of the line), the rest Subtitle.
  final l = <String>[itemTitleMarkup(rules, it)];
  final base = w?.text ?? it.baseId;
  final generated = it.rarity.index >= Rarity.raro.index;
  l.add('${_c(rarityHex(it.rarity), it.rarity.text)}'
      '<sub> · ${w == null ? '?' : weaponTypeText(w.type)} · ${_t('item_level', 'nivel de objeto ${it.itemLevel}', {'n': it.itemLevel})}</sub>'
      '${generated ? ' ${_c(_dim, _esc(base))}' : ''}'
      '${equipped ? ' <title>${_t('equipped', 'EQUIPADA')}</title>' : ''}');
  // Travesía: las armas no piden nivel ni atributos (roguelike.md § 12.2).
  if (w != null && !rules.ignoreRequirements) {
    l.add(requirementsLineMarkup(w, level, attributes));
  }
  if (stats != null) {
    l.add('${_t('atk', 'ATQ')} <b>${stats.attack}</b> · ${_t('mag', 'MAG')} <b>${stats.magic}</b>'
        '${_c(_dim, ' ${_t('with_attrs', '(con tus atributos)')}')}');
  }
  // Peso: siempre, también las ligeras (panels.md § "Peso del arma").
  if (w != null) l.addAll(weightLinesMarkup(rules, w, stats: stats));
  final implicit = w == null ? const <ItemMod>[] : items.implicitMods(w);
  if (implicit.isNotEmpty) {
    l.add('<span class="k">${_t('implicit', 'Implícito:')}</span> '
        '${implicit.map((m) => _esc(modShort(m.tr))).join(', ')}');
  }
  if (it.rarity.maxMods > 0 || it.affixes.isNotEmpty) {
    l.add('<span class="k">${_t('mods', 'Mods')} ${it.modCount}/${it.rarity.maxMods}</span>');
    l.addAll(affixGroupsMarkup(rules, it));
  }
  // El mod "ULT: <nombre>" ya no se muestra: la ULT se aprende al
  // conseguir el arma (ultimates_v2.md § 2.1).
  if (weaponElementMarkup(it) case final el?) l.add(el);
  final passive = items.passiveText(it);
  if (passive != null) {
    l.add('${_keyText(_t('passive', 'Pasiva'))} ${_mod(_esc(modShort(passive)))}');
  }
  if (it.forgeLevel > 0 || ItemRules.forgeCapOf(it) > 0) l.add(forgeText(it));
  // [skillDetails]: qué hace cada una (el texto de la batalla, en una
  // línea; tooltips de la grilla). [skills] `false`: las dibuja el que
  // llama (fichas con `SkillChips`).
  if (skills && skillDetails) {
    l.add('<span class="k">${_t('skills_label', 'Habilidades:')}</span>');
    l.addAll(itemSkillLinesMarkup(rules, it, stats: stats));
  } else if (skills) {
    l.add('<span class="k">${_t('skills_label', 'Habilidades:')}</span> ${itemSkillsMarkup(rules, it)}');
  }
  final flavor = items.uniqueOf(it)?.flavorText;
  if (flavor != null && flavor.isNotEmpty) l.add(_c(_dim, _esc(flavor)));
  return l.join('<br>');
}

/// Markup of each block of [it]'s tooltip (docs/specs/item_tip_blocks.md
/// § 2). A block with nothing to show for [it] is missing. [reqWhen]: when
/// the requirements line shows.
Map<TipBlockId, String> itemTipBlocks(
  ProgressionRules rules,
  ItemInstance it, {
  required int level,
  required PlayerAttributes attributes,
  DerivedStats? stats,
  bool equipped = false,
  TipWhen reqWhen = TipWhen.always,
}) {
  final items = rules.items;
  final cat = rules.catalog;
  final w = items.baseOf(it);
  final out = <TipBlockId, String>{};
  out[TipBlockId.header] = itemTitleLevelMarkup(rules, it);
  // Rarity · type, weight (underlined: what it changes) · damage kind.
  final kind = StringBuffer(_c(rarityHex(it.rarity), it.rarity.text));
  if (w != null) {
    final el = weaponElementOf(it);
    final elName = (el ?? GameElement.fisico).tr.toLowerCase();
    final dmg = w.mag != null && w.mag!.base > w.atk.base
        ? _t('dmg_magic', 'daño mágico')
        : _t('dmg_element', 'daño $elName', {'element': elName});
    final type = weaponTypeText(w.type);
    final t = type.isEmpty ? '?' : type[0].toUpperCase() + type.substring(1);
    final c = weightClassOf(w);
    final weight = protoTerm(
        weightClassText(c).toLowerCase(),
        '<b style="color:${weightClassHex(c)}">${weightClassText(c)}</b>: '
            '${_esc(weightTradeoffText(w))}');
    kind.write('<sub> · ${_t('role', '$t $weight', {'type': t, 'weight': weight})}'
        ' · $dmg</sub>');
  }
  if (equipped) kind.write(' <title>${_t('equipped', 'EQUIPADA')}</title>');
  out[TipBlockId.kind] = kind.toString();
  if (stats != null) {
    out[TipBlockId.stats] = '${_t('atk', 'ATQ')} <b>${stats.attack}</b> · '
        '${_t('mag', 'MAG')} <b>${stats.magic}</b>';
  } else if (w != null) {
    out[TipBlockId.stats] = weaponBaseStatMarkup(w);
  }
  if (w != null &&
      !rules.ignoreRequirements &&
      (reqWhen == TipWhen.always ||
          missingRequirements(w, attributes).isNotEmpty)) {
    out[TipBlockId.requirements] = requirementsLineMarkup(w, level, attributes);
  }
  final implicit = w == null ? const <ItemMod>[] : items.implicitMods(w);
  if (implicit.isNotEmpty) {
    out[TipBlockId.implicit] = [
      for (final m in implicit) _c(_dim, _esc(modShort(m.tr)))
    ].join('<br>');
  }
  if (it.affixes.isNotEmpty) {
    out[TipBlockId.mods] = [
      for (final a in it.affixes)
        (a.fixed ? _keyText : _mod)(
            _esc(modShort(localAffixText(items, a, on: it))))
    ].join('<br>');
  }
  final el = weaponElementOf(it);
  if (el != null) {
    final hex = elementHex(el);
    final name = _esc(el.tr);
    out[TipBlockId.element] = protoTerm(
        '<b style="color:$hex">${_t('element', 'Elemento $name', {'name': name})}</b>',
        weaponElementMarkup(it) ?? '');
  }
  final passive = items.passiveText(it);
  if (passive != null) {
    out[TipBlockId.passive] =
        '${_keyText(_t('passive_colon', 'Pasiva:'))} ${_mod(_esc(modShort(passive)))}';
  }
  final skills = [
    for (final id in items.skillsOf(it))
      if (cat.skills[id] case final sk?)
        '${protoTerm(_esc(sk.name), skillOneLineMarkup(sk, stats: stats))}'
            '${(w?.skillIds.contains(id) ?? false) ? '' : ' ${_keyText(_t('moved', '(trasladada)'))}'}',
  ];
  if (skills.isNotEmpty) out[TipBlockId.skills] = skills.join(' · ');
  if (w != null) {
    final c = weightClassOf(w);
    final forge = it.forgeLevel > 0 || ItemRules.forgeCapOf(it) > 0
        ? ' · ${forgeText(it)}'
        : '';
    out[TipBlockId.weight] = _c(_dim,
        '${weightClassText(c)} · ${_esc(weightTradeoffText(w))}$forge');
  }
  if (gearOriginMarkup(it) case final g?) out[TipBlockId.origin] = g;
  final flavor = items.uniqueOf(it)?.flavorText;
  if (flavor != null && flavor.isNotEmpty) {
    out[TipBlockId.flavor] = _c(_dim, _esc(flavor));
  }
  return out;
}

/// Line break that the tooltip draws as a thin rule (the `separator`
/// block; `RetroTipFolds` splits the summary on it).
const kTipRule = '<hr>';

/// Weapon tooltip (ui_style.md § "Tooltips cortos"; item_tip_blocks.md):
/// [summary] = the blocks placed `main`, in order; [sections] = one fold
/// [kMoreDetailTitle] with the `detail` blocks. [layout]: the Editor's
/// (`ItemTipLayoutCatalog`), the standard one by default.
({String summary, List<(String, String)> sections}) itemTipParts(
  ProgressionRules rules,
  ItemInstance it, {
  required int level,
  required PlayerAttributes attributes,
  DerivedStats? stats,
  bool equipped = false,
  ItemTipLayout? layout,
}) {
  final l = layout ?? ItemTipLayout.standard;
  final blocks = itemTipBlocks(rules, it,
      level: level,
      attributes: attributes,
      stats: stats,
      equipped: equipped,
      reqWhen: l.of(TipBlockId.requirements).when);
  String join(TipPlace place) {
    final out = StringBuffer();
    var rule = false;
    for (final b in l.at(place)) {
      if (b.id == TipBlockId.separator) {
        // Only between two shown lines.
        rule = out.isNotEmpty;
        continue;
      }
      final m = blocks[b.id];
      if (m == null) continue;
      if (out.isNotEmpty) out.write(rule && place == TipPlace.main ? kTipRule : '<br>');
      rule = false;
      out.write(m);
    }
    return out.toString();
  }

  final detail = join(TipPlace.detail);
  return (
    summary: join(TipPlace.main),
    sections: [if (detail.isNotEmpty) (kMoreDetailTitle, detail)],
  );
}

/// Título del plegable con la ficha completa en RESUMIDO.
String get kMoreDetailTitle => _t('more_detail', 'MÁS DETALLE');

/// Rol del arma en una línea: `Espada pesada · daño físico`.
String weaponRoleLine(WeaponDef w, ItemInstance it) {
  final el = weaponElementOf(it);
  final elName = (el ?? GameElement.fisico).tr.toLowerCase();
  final kind = w.mag != null && w.mag!.base > w.atk.base
      ? _t('dmg_magic', 'daño mágico')
      : _t('dmg_element', 'daño $elName', {'element': elName});
  final type = weaponTypeText(w.type);
  final t = type.isEmpty ? '?' : type[0].toUpperCase() + type.substring(1);
  final weight = weightClassText(weightClassOf(w)).toLowerCase();
  return '${_t('role', '$t $weight', {'type': t, 'weight': weight})} · $kind';
}

/// Ficha RESUMIDA de un arma (TEXTOS, ui_minimal.md § 8.4): nombre,
/// rareza y tipo, rol en una línea, stat principal, cada mod en una línea
/// corta, implícito y pasiva cortos. La ficha DETALLADA entera va en el
/// único plegable [kMoreDetailTitle].
({String summary, List<(String, String)> sections}) itemTipSummaryParts(
  ProgressionRules rules,
  ItemInstance it, {
  required int level,
  required PlayerAttributes attributes,
  DerivedStats? stats,
  bool equipped = false,
}) {
  final items = rules.items;
  final w = items.baseOf(it);
  String short(String t) => _esc(plainShort(t, sentence: false));
  final l = <String>[
    itemTitleLevelMarkup(rules, it),
    '${_c(rarityHex(it.rarity), it.rarity.text)}'
        '${w == null ? '' : '<sub> · ${_esc(weaponRoleLine(w, it))}</sub>'}'
        '${equipped ? ' <title>EQUIPADA</title>' : ''}',
    if (stats != null)
      '${_t('atk', 'ATQ')} <b>${stats.attack}</b> · ${_t('mag', 'MAG')} <b>${stats.magic}</b>'
    else if (w != null)
      weaponBaseStatMarkup(w),
    if (w != null && !rules.ignoreRequirements &&
        missingRequirements(w, attributes).isNotEmpty)
      requirementsLineMarkup(w, level, attributes),
  ];
  final implicit = w == null ? const <ItemMod>[] : items.implicitMods(w);
  for (final m in implicit) {
    l.add(_c(_dim, '• ${short(m.tr)}'));
  }
  for (final a in it.affixes) {
    l.add((a.fixed ? _keyText : _mod)(
        '• ${short(localAffixText(items, a, on: it))}'));
  }
  final passive = items.passiveText(it);
  if (passive != null) {
    l.add('${_keyText(_t('passive_colon', 'Pasiva:'))} ${_mod(_esc(plainShort(passive)))}');
  }
  // Tope de líneas de un tooltip (DsMetrics.tooltipMaxLines): lo que no
  // entra queda en MÁS DETALLE (la ficha entera).
  if (l.length > kTooltipMaxLines) l.removeRange(kTooltipMaxLines, l.length);
  final full = TextDetail.run(
      TextDetail.full,
      () => itemTooltipMarkup(rules, it,
          level: level,
          attributes: attributes,
          stats: stats,
          equipped: equipped,
          skillDetails: true));
  return (summary: l.join('<br>'), sections: [(kMoreDetailTitle, full)]);
}

// ---------------------------------------------------------------------
// Peso (docs/specs/loot.md § 1.1, panels.md § "Peso del arma")
// ---------------------------------------------------------------------

/// Color de cada categoría de peso: Ligera verde, Media amarilla,
/// Pesada naranja.
String weightClassHex(WeightClass c) => switch (c) {
      WeightClass.ligera => _green,
      WeightClass.media => '#ffd166',
      WeightClass.pesada => _orange,
    };

/// Etiqueta corta en su color (`Pesada`), para filas de listas.
String weightTagMarkup(WeaponDef w) {
  final c = weightClassOf(w);
  return _c(weightClassHex(c), weightClassText(c));
}

/// Qué cambia por la categoría (sin el nombre): `sin penalización de
/// velocidad` / `−0.5 vel. · algo más lenta a cambio de poder` /
/// `−1.3 vel. · suele dar más ATQ`.
String weightTradeoffText(WeaponDef w) => TextDetail.isSummary
    ? switch (weightClassOf(w)) {
        WeightClass.ligera => _t('wt_light_s', 'no te frena'),
        WeightClass.media => _t('wt_medium_s', 'un poco más lenta, más poder'),
        WeightClass.pesada => _t('wt_heavy_s', 'más lenta, más ataque'),
      }
    : switch (weightClassOf(w)) {
        WeightClass.ligera => _t('wt_light', 'sin penalización de velocidad'),
        WeightClass.media => _t(
            'wt_medium',
            '−${fmtNum(w.weight)} vel. · algo más lenta a cambio de poder',
            {'n': fmtNum(w.weight)}),
        WeightClass.pesada => _t('wt_heavy',
            '−${fmtNum(w.weight)} vel. · suele dar más ATQ', {'n': fmtNum(w.weight)}),
      };

/// Líneas del peso de la ficha: `Ligera · sin penalización de velocidad`
/// o `Pesada: −1.3 vel. · suele dar más ATQ`, y con [stats] (los de quien
/// mira **con** esta arma) lo que le cuesta en turnos.
List<String> weightLinesMarkup(ProgressionRules rules, WeaponDef w,
    {DerivedStats? stats}) {
  final c = weightClassOf(w);
  final tag = '<b style="color:${weightClassHex(c)}">${weightClassText(c)}</b>';
  final head = c == WeightClass.ligera
      ? '$tag ${_c(_dim, '· ${weightTradeoffText(w)}')}'
      : '$tag: ${_c(_dim, weightTradeoffText(w))}';
  final turn = stats == null ? null : weightTurnLine(rules, stats, w.weight);
  return [head, if (turn != null) _c(_dim, turn)];
}

/// Ficha de una pila (pociones, éteres, materiales).
String stackTooltipMarkup(StackKind k, int count) {
  final m = k.material;
  final desc = switch (k) {
    StackKind.potion => 'Cura vida (también fuera de batalla).',
    StackKind.ether => 'Recupera maná (también fuera de batalla).',
    StackKind.aether =>
      'Revive a un aliado caído con toda la vida (solo en batalla).',
    _ => m!.description,
  };
  return '<b style="color:#78e6dc">${_esc(k.label)}</b> x$count<br>'
      '${_sub(m == null ? 'Consumible' : 'Material de fusión')} · '
      'máx. ${k.maxStack}<br>${_esc(modShort(desc))}';
}

/// Una línea para listas: nombre en su color + `Nv · tipo`.
String itemRowMarkup(ProgressionRules rules, ItemInstance it) {
  final w = rules.items.baseOf(it);
  return '${itemNameMarkup(rules, it)}<br>'
      '<small>${it.rarity.text} · ${w == null ? '?' : weaponTypeText(w.type)} · ${_lv(w?.level ?? 1)}'
      '</small>';
}

/// Plural de una rareza para los lotes: `Comunes`, `Mágicos`...
String rarityPlural(Rarity r) => switch (r) {
      Rarity.comun => 'Comunes',
      Rarity.magico => 'Mágicos',
      Rarity.raro => 'Raros',
      Rarity.epico => 'Épicos',
      Rarity.legendario => 'Legendarios',
    };

/// Lo que se gana al desarmar o vender (`CraftResult`): `+₵N`,
/// `+2 Esquirla del Eco` y lo que puede salir. Texto plano.
String gainsText(
    {int credits = 0,
    Map<CraftMaterial, int> materials = const {},
    List<String> chances = const []}) {
  final parts = [
    if (credits > 0) '+₵$credits',
    for (final e in materials.entries) '+${e.value} ${e.key.label}',
  ];
  if (parts.isEmpty) {
    return chances.isEmpty
        ? 'sin materiales'
        : 'puede salir: ${chances.join(', ')}';
  }
  final sure = parts.join(' · ');
  return chances.isEmpty ? sure : '$sure (puede salir: ${chances.join(', ')})';
}

/// Habilidad por id → nombre (o el id).
String skillName(ProgressionRules rules, String id) =>
    rules.catalog.skills[id]?.name ?? id;

/// La pasiva de [it] como quedaría con [forgeLevels] niveles de forja.
String? passiveAtMarkup(
    ProgressionRules rules, ItemInstance it, int forgeLevels) {
  final t = rules.crafting.passiveAt(it, forgeLevels);
  return t == null ? null : _mod(_esc(t));
}

// ---------------------------------------------------------------------
// Ecos (docs/specs/ecos_atlas.md § 2)
// ---------------------------------------------------------------------

/// Turquesa de los Ecos.
const kEcoHex = '#5ae6d2';

/// Nombre de un Eco en el color de su rareza, con su tier.
String ecoNameMarkup(ProgressionRules rules, EcoItem e) =>
    '<b style="color:${rarityHex(e.rarity)}">'
    '${_esc(ecoNameText(rules.ecos, e))}</b> ${_c(kEcoHex, 'T${e.tier}')}';

/// Ficha de un Eco: tier y nivel, zona, jefe, pisos, mods y lo que suman
/// al botín. [atlas] = efectos del Atlas de la sala (Potencia cambia el
/// bonus); [players] = jugadores en la sala (+10% cantidad por extra).
String ecoTooltipMarkup(ProgressionRules rules, EcoItem e,
    {AtlasEffects atlas = AtlasEffects.none, int players = 1}) {
  final eco = rules.ecos;
  final z = eco.zoneOf(e);
  final l = <String>[
    ecoNameMarkup(rules, e),
    '<span class="k">Eco ${e.rarity.text} · Tier ${e.tier} · '
        'monstruos nivel ${e.monsterLevel}</span>',
    'Zona: <b>${_esc(z?.name ?? '?')}</b> · '
        '${e.floors} piso${e.floors == 1 ? '' : 's'}',
    'Jefe: <key>${_esc(eco.bossName(e))}</key>',
  ];
  final cap = ecoModRange(e.rarity).$2;
  if (cap > 0 || e.mods.isNotEmpty) {
    l.add('<span class="k">Modificadores ${e.mods.length}/$cap</span>');
    for (final m in e.mods) {
      final d = kEcoMods[m.id];
      l.add('• ${_c(_red, _esc(EcoRules.modText(m)))}'
          '${d == null ? '' : ' ${_c(_dim, '(+${d.quantity}% cant. +${d.rarity}% rar.)')}'}');
    }
  }
  final b = EcoRules.lootBonus(e, atlas: atlas, players: players);
  l.add('Botín: ${_c(_green, '+${(b.quantity * 100).round()}% cantidad')} · '
      '${_c(_green, '+${(b.rarity * 100).round()}% rareza')}'
      '${players > 1 ? ' ${_c(_dim, '(con el grupo)')}' : ''}');
  l.add(_c(
      _dim,
      'Se abre en el portal de su zona, en el exterior del bioma. '
      'Se consume al entrar, se complete o no.'));
  return l.join('<br>');
}
