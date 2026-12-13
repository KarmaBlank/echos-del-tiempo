import '../../../core/i18n/strings.dart';
import '../../../game_engine/i18n/item_keys.dart';
import '../../../game_engine/models/town_build.dart';
import '../../../game_engine/rules/helper_rules.dart';
import '../../../game_engine/rules/life_craft_rules.dart';
import '../../../game_engine/rules/town_rules.dart';

/// Town edit text in the active language (docs/specs/i18n.md § 3.10).
/// The pure rules (`TownRules`, `CozyRules`, `PathRules`, `TownAccess`,
/// `HelperRules`) still answer in es-AR; this mirrors each fixed reason
/// to a key so the BUILD / MOVE / DELETE / PATHS panels never show
/// Spanish in another language. An unknown reason passes through as is.
abstract final class TownEditText {
  static const fixedReasons = <String, String>{
    'No existe': 'not_found',
    'Ya hay una cocina': 'kitchen_exists',
    'Fuera del pueblo: ampliá hacia ese lado': 'outside_expand',
    'Ahí está la plaza, la salida o un lugar del pueblo': 'reserved',
    'Se pisa con otra construcción': 'overlap_build',
    'Se pisa con un cartel': 'overlap_sign',
    'Fuera del pueblo': 'outside',
    'Ahí hay un lugar del pueblo': 'on_landmark',
    'Se pisa con una construcción': 'on_build',
    'Se pisa con un cartel o un cofre': 'on_sign_chest',
    'Ya hay un faro': 'lighthouse_here',
    'Ahí hay un camino dibujado': 'on_path',
    'Ya hay una decoración': 'decor_here',
    'Ahí no entra': 'no_fit',
    'La plaza de la fuente no entra ahí': 'plaza_no_fit',
    'Se pisa con otro lugar del pueblo': 'overlap_landmark',
    'Ahí está la plaza de la fuente': 'on_plaza',
    'La plaza de la fuente pisa otro lugar': 'plaza_overlap',
    'Se pisa con una construcción o su cartel': 'overlap_build_sign',
    'Tapa una entrada': 'blocks_entrance',
    'Los árboles van en el pasto': 'trees_on_grass',
    'Así no se puede llegar a algo del pueblo': 'cuts_off',
    'Ahí no se puede entrar al corral': 'pen_entry',
    'Deja un corral sin entrada': 'pen_closed',
    'Tapa un árbol: movelo o sacalo primero': 'covers_tree',
    'Ahí ya hay algo': 'something_here',
    'Ahí no hay camino': 'no_path',
    'Límite de ampliación alcanzado': 'expand_max',
    'Límite de este lado': 'side_max',
    'No es una huerta ni un lago': 'not_farm_lake',
    'Ya tiene su granjero de corral': 'ranch_full',
    'No hay más lugar: agrandá la huerta': 'full_farm',
    'No hay más lugar: agrandá el lago': 'full_lake',
  };

  static final _gold = RegExp(r'^Falta oro \((\d+)/(\d+)\)$');
  static final _shards = RegExp(r'^Faltan Esquirlas \((\d+)/(\d+)\)$');
  static final _crystals =
      RegExp(r'^Faltan Cristales de Era \((\d+)/(\d+)\)$');
  static final _craft = RegExp(
      r'^Falta (.+) \((\d+)/(\d+)\): se hace en el TALLER DE OFICIOS$');
  static final _level = RegExp(r'^Necesitás subir tu oficio de '
      r'(Granjero|Pesca) a nivel (\d+) \(ahora: nivel (\d+)\)$');

  /// [why] (an es-AR reason from the town rules) in the active language.
  static String reason(Strings s, String why) {
    if (s.isSource) return why;
    if (fixedReasons[why] case final k?) return s.t('ui.town.why.$k');
    if (why == 'Sin personaje') return s.t('ui.town.edit.no_character');
    if (_gold.firstMatch(why) case final m?) {
      return s.t('ui.town.edit.missing_gold',
          {'have': int.parse(m[1]!), 'need': int.parse(m[2]!)});
    }
    if (_shards.firstMatch(why) case final m?) {
      return s.t('ui.town.why.missing_shards',
          {'have': int.parse(m[1]!), 'need': int.parse(m[2]!)});
    }
    if (_crystals.firstMatch(why) case final m?) {
      return s.t('ui.town.why.missing_crystals',
          {'have': int.parse(m[1]!), 'need': int.parse(m[2]!)});
    }
    if (_craft.firstMatch(why) case final m?) {
      final id = kLifeMaterials.entries
          .where((e) => e.value.name == m[1])
          .firstOrNull
          ?.key;
      return s.t('ui.town.why.missing_craft', {
        'name': id == null ? m[1] : material(s, id),
        'have': int.parse(m[2]!),
        'need': int.parse(m[3]!),
      });
    }
    if (_level.firstMatch(why) case final m?) {
      return s.t(
          m[1] == 'Granjero'
              ? 'ui.town.fountain.need_farming'
              : 'ui.town.fountain.need_fishing',
          {'need': int.parse(m[2]!), 'now': int.parse(m[3]!)});
    }
    return why;
  }

  /// [reason] for a nullable [why].
  static String? reasonOrNull(Strings s, String? why) =>
      why == null ? null : reason(s, why);

  /// Name of the life material [id] (`tabla`, `fibra`…).
  static String material(Strings s, String id) {
    final key = ItemKeys.lifeMaterialName(id);
    final t = s.t(key);
    return t == key ? (kLifeMaterials[id]?.name ?? id) : t;
  }

  /// [HelperRules.costText] in the active language
  /// (`₵800 + 3 tabla tratada` / `₵800 + 3 treated plank`).
  static String helperCost(Strings s, HelperCost c) {
    if (s.isSource) return HelperRules.costText(c);
    return [
      '₵${c.gold}',
      for (final e in c.mats.entries)
        '${e.value} ${material(s, e.key).toLowerCase()}',
    ].join(' + ');
  }

  /// [TownRules.costText] in the active language.
  static String expansionCost(Strings s, ExpansionCost c) {
    if (s.isSource) return TownRules.costText(c);
    return [
      '₵${c.gold}',
      if (c.esquirlas > 0) s.t('ui.town.why.cost_shards', {'n': c.esquirlas}),
      if (c.cristales > 0)
        s.t('ui.town.why.cost_crystals', {'n': c.cristales}),
    ].join(' · ');
  }

  /// [TownRules.helperLine] in the active language.
  static String helperLine(Strings s, TownBuild b) {
    if (s.isSource) return TownRules.helperLine(b);
    final args = {'n': b.helper, 'max': TownRules.helperCap(b)};
    return b.kind.ranch
        ? s.t('ui.town.why.helpers_ranch', args)
        : b.kind == BuildKind.huerta
            ? s.t('ui.town.why.helpers_farm',
                {...args, 'plots': TownRules.t.i('helperPlots')})
            : s.t('ui.town.why.helpers_fish',
                {...args, 'tiles': TownRules.t.i('fisherTiles')});
  }

  /// A resource name of [TownRules.costLines] in the active language.
  static String costLineName(Strings s, String name) {
    if (s.isSource) return name;
    return switch (name) {
      'Oro' => s.t('ui.town.why.res_gold'),
      'Esquirlas' => s.t('ui.town.why.res_shards'),
      'Cristales de Era' => s.t('ui.town.why.res_crystals'),
      _ => name,
    };
  }
}
