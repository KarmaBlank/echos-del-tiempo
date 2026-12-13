import 'package:echos_del_tiempo/core/i18n/catalog_text.dart';
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/features/inventory/domain/item_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tables = StringTables.loadDirectorySync(StringTables.assetRoot)!;
  tearDown(() => CatalogText.active = null);

  test('rolled Rare names show in English; unknown names stay', () {
    CatalogText.active = tables.strings(LocaleId.en);
    expect(rolledNameText('Lamento Lejano'), 'Distant Lament');
    expect(rolledNameText('Marea Sin Fin'), 'Endless Tide');
    expect(rolledNameText('Mi Espada'), 'Mi Espada');
    expect(rolledNameText(null), isNull);
  });

  test('es-AR keeps the rolled text', () {
    CatalogText.active = tables.strings(LocaleId.fromTag('es-AR')!);
    expect(rolledNameText('Lamento Lejano'), 'Lamento Lejano');
  });
}
