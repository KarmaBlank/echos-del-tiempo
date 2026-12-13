import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/core/i18n/strings.dart';
import 'package:echos_del_tiempo/features/world/presentation/town_edit_text.dart';
import 'package:echos_del_tiempo/game_engine/models/town_build.dart';
import 'package:echos_del_tiempo/game_engine/rules/helper_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Town edit mode (BUILD / MOVE / DELETE / PATHS) in English shows no
/// Spanish; es-AR stays byte-identical (docs/specs/i18n.md § 3.10).
void main() {
  final tables = StringTables.loadDirectorySync(StringTables.assetRoot)!;
  final en = CatalogStrings(tables, LocaleId.en);
  final es = CatalogStrings(tables, LocaleId.esAR);
  const HelperCost cost = (gold: 800, mats: {'tabla': 3}, level: 1);

  test('placement reasons: English in en, unchanged in es-AR', () {
    expect(TownEditText.reason(en, 'Se pisa con otra construcción'),
        'It overlaps another building');
    expect(TownEditText.reason(es, 'Se pisa con otra construcción'),
        'Se pisa con otra construcción');
    for (final e in TownEditText.fixedReasons.entries) {
      // The es-AR table mirrors the engine text exactly.
      expect(es.t('ui.town.why.${e.value}'), e.key, reason: e.value);
      final t = TownEditText.reason(en, e.key);
      expect(t, isNot(e.key), reason: e.value);
      expect(t, isNot(startsWith('ui.')), reason: e.value);
    }
  });

  test('costs name materials in the active language', () {
    expect(TownEditText.helperCost(en, cost), '₵800 + 3 treated plank');
    expect(TownEditText.helperCost(es, cost), HelperRules.costText(cost));
    expect(TownEditText.helperCost(es, cost), '₵800 + 3 tabla tratada');
    const ExpansionCost x = (gold: 500, esquirlas: 2, cristales: 1);
    expect(TownEditText.expansionCost(en, x), '₵500 · 2 Shards · 1 Era Crystals');
    expect(TownEditText.expansionCost(es, x), TownRules.costText(x));
  });

  test('missing gold / material lines', () {
    const craft = 'Falta Tabla tratada (1/3): se hace en el TALLER DE OFICIOS';
    expect(TownEditText.reason(en, craft),
        'Missing Treated plank (1/3): made at the CRAFTS WORKSHOP');
    expect(TownEditText.reason(es, craft), craft);
    expect(TownEditText.reason(en, 'Falta oro (10/800)'),
        'Not enough gold (10/800)');
    expect(TownEditText.reason(en, 'Faltan Esquirlas (0/2)'),
        'Not enough Shards (0/2)');
    expect(TownEditText.reason(en, 'Sin personaje'), 'No character');
    expect(TownEditText.reason(en, 'algo nuevo'), 'algo nuevo');
  });

  test('helper line', () {
    const b = TownBuild('h0', BuildKind.huerta, [TownRect(0, 0, 4, 4)]);
    expect(TownEditText.helperLine(es, b), TownRules.helperLine(b));
    expect(TownEditText.helperLine(en, b), startsWith('Farmers 0 / '));
  });
}
