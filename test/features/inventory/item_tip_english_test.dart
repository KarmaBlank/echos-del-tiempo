import 'package:echos_del_tiempo/core/i18n/catalog_text.dart';
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/features/inventory/domain/item_text.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/text_size_test.dart' show legendWand;
import '../../game_engine/session_test_helpers.dart' show progression;
import 'loot_fixtures.dart';

/// The weapon tooltip has no es-AR words left in English (i18n.md).
void main() {
  final tables = StringTables.loadDirectorySync(StringTables.assetRoot)!;
  tearDown(() => CatalogText.active = null);

  test('item tooltip in English has no Spanish labels', () {
    CatalogText.active = tables.strings(LocaleId.en);
    final p = lootWarrior(extra: [legendWand]);
    final full = itemTooltipMarkup(progression, legendWand,
        level: p.level, attributes: p.attributes, skillDetails: true);
    final parts = itemTipParts(progression, legendWand,
        level: p.level, attributes: p.attributes, equipped: true);
    final all = [full, parts.summary, for (final s in parts.sections) s.$1]
        .join(' ');
    for (final es in [
      'Requiere', 'Nv ', 'ImplÃ­cito', 'Pasiva', 'Habilidades', 'EQUIPADA',
      'nivel de objeto', 'PREFIJOS', 'SUFIJOS', 'varita', 'Peso y forja',
    ]) {
      expect(all, isNot(contains(es)), reason: es);
    }
    expect(all, contains('Lv '));
  });
}
