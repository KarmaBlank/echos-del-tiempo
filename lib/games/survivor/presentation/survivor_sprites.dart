import 'dart:ui' as ui;

import '../../../core/procedural/vegetation_atlas.dart';
import '../../../features/combat/presentation/sprite_catalog.dart';
import '../engine/survivor_catalog.dart';

/// Every image Vigilia draws, taken from the shared [SpriteCatalog]
/// (§ 11): heroes, foes, weapon and UI icons. No art of its own (slashes,
/// sparks and the ground are canvas strokes); a missing id draws nothing.
class SurvivorSprites {
  SurvivorSprites._(this.catalog);

  final SpriteCatalog catalog;
  final heroes = <String, ui.Image>{};
  final foes = <String, ui.Image>{};
  final foeScale = <String, double>{};

  /// Foes whose drawing faces left (`faces: left` in the manifest).
  final foeFacesLeft = <String>{};

  /// `items:` and `ui:` images by id.
  final misc = <String, ui.Image>{};

  /// The world's procedural trees and bushes (one theme per map).
  VegetationAtlas? vegetation;

  ui.Image? tree(String biome, int hash) =>
      vegetation?.tree(biome, hash)?.$1;

  ui.Image? bush(String biome, int hash) => vegetation?.bush(biome, hash);

  static const _misc = {
    'items': [
      'espada', 'hacha', 'lanza', 'baculo', 'tomo', 'dagas', 'martillo', //
      'varita', 'escudo', 'ancla', 'ballesta', 'prisma', 'cristal',
      'esquirla', 'pocion', 'pocion_acento', 'cofre', 'eco', 'esencia', 'rifle', 'fragmento',
      'espada_escudo', 'vida_mine_bomb', 'vida_decor_lightning_rod',
      'vida_camp_orb', 'chest_wood', 'chest_wood_open', 'chest_gold',
      'chest_gold_open', 'vida_gear_forja_martillo',
      // § 13.27: Guard, capstones.
      'maza_escudo', 'martillo_escudo', 'vida_arena_reloj', 'vida_guante_helado',
      'vida_engranaje_oxidado', 'vida_hueso_chamuscado', 'vida_estalactita_rota',
      'vida_manecilla_perdida',
      // § 13.28: Altar perks and tree nodes.
      'vida_camp_dummy', 'vida_guardian_core', 'vida_cosecha_trigo_dorado',
      'vida_cuerno_risco', 'vida_comida_caldo_invierno', 'vida_botas_viejas',
      'vida_corazon', 'vida_mine_torch', 'vida_camp_scrolls', 'vida_huevo_dorado',
      'vida_gear_vivo_dagas', 'vida_home_weapon_rack', 'vida_gem_chrono',
      'vida_decor_glow_plant', 'vida_rare_magma', 'vida_gear_vivo_espada_escudo',
      'vida_gear_vivo_arco', 'vida_cosecha_flor_cristal', 'vida_geode',
      // § 13.29: the new weapons.
      'vida_mat_fibra', 'vida_azada_eco', 'vida_rare_amber',
      // § 13.30: the table-built weapons.
      'vida_gear_hundido_sable',
      'vida_gear_forja_dagas',
      'vida_gear_forja_hacha',
      'vida_gear_forja_rifle',
      'vida_gear_hundido_ballesta',
      'vida_gear_hundido_tomo',
      'vida_gear_vivo_tomo',
      'vida_gear_vivo_baston',
      'vida_gear_vivo_lanza',
      'vida_gear_vivo_martillo_escudo',
      'vida_gear_vivo_maza_escudo',
      'vida_decor_lamp',
      'vida_decor_relic_lamp',
      'vida_raft_lantern',
      'vida_pick_ember',
      'vida_pick_frost',
      'vida_rare_cog',
      'vida_rare_rime',
      'vida_rare_sand',
      'vida_cosecha_chile_volcan',
      'vida_cosecha_flor_eco',
      'vida_drill_echo',
      'vida_vein_oil',
      'vida_schematic',
    ],
    'ui': [
      'icon_attr_vit', 'icon_attr_agi', 'icon_attr_fue', 'icon_attr_esp', //
      'icon_attr_des', 'icon_star', 'icon_diamond', 'icon_heart',
      'icon_attack', 'icon_skill', 'icon_defend', 'icon_up', 'icon_dual',
      'icon_delay', 'icon_close', 'icon_check', 'icon_back', 'icon_instant',
      'icon_crosshair', 'icon_place',
    ],
  };

  static Future<SurvivorSprites> load(SpriteCatalog catalog) async {
    final s = SurvivorSprites._(catalog);
    for (final h in SurvivorCatalog.heroes) {
      try {
        s.heroes[h.id] = (await catalog.character(h.id, 'idle')).image;
      } on Object {
        // missing sprite: the hero is drawn as nothing
      }
    }
    for (final f in SurvivorCatalog.foes) {
      try {
        s.foes[f.id] = (await catalog.enemy(f.id)).image;
        s.foeScale[f.id] = catalog.enemyScale(f.id);
        if (catalog.enemyFacesLeft(f.id)) s.foeFacesLeft.add(f.id);
      } on Object {
        // idem
      }
    }
    // The necromancer's minions show as the skeleton (§ 13.23).
    final skel = s.foes['esqueleto'];
    if (skel != null) s.misc['esqueleto'] = skel;
    for (final e in catalog.entries) {
      final want = _misc[e.section];
      if (want == null || !want.contains(e.key) || e.animation != 'idle') {
        continue;
      }
      try {
        final img = await catalog.image(e);
        if (img != null) s.misc[e.key] = img;
      } on Object {
        // idem
      }
    }
    try {
      s.vegetation = await catalog.vegetationAtlas();
    } on Object {
      // no vegetation: trees are drawn as plain trunks
    }
    return s;
  }

  ui.Image? item(String id) => misc[id];

  /// Icon of a level-up option (`w:axe`, `p:might`, `heal`).
  ui.Image? optionIcon(String option) {
    if (option == 'heal' || option == 'potion') return misc['pocion'];
    if (option == 'surge') return misc['icon_attack'];
    if (option == 'back') return misc['icon_back'];
    // Swapping (§ 13.27): `x:w:axe` shows what comes in, `d:w:blade:…`
    // what goes out.
    if (option.startsWith('x:') || option.startsWith('d:')) {
      return optionIcon(option.substring(2));
    }
    final name = option.split(':').length > 1 ? option.split(':')[1] : '';
    if (option == 'f:later' || option == 'e:later') return misc['icon_back'];
    if (option.startsWith('w:') ||
        option.startsWith('e:') ||
        option.startsWith('f:') ||
        option.startsWith('a:')) {
      final w = WeaponKind.byName(name);
      return w == null ? null : misc[w.sprite];
    }
    final p = PassiveKind.byName(name);
    return p == null ? null : misc[p.sprite];
  }
}
