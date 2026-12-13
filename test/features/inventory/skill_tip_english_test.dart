import 'package:echos_del_tiempo/core/i18n/catalog_text.dart';
import 'package:echos_del_tiempo/core/i18n/game_text.dart';
import 'package:echos_del_tiempo/core/text/text_detail.dart';
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/features/inventory/domain/skill_tip.dart';
import 'package:echos_del_tiempo/game_engine/data/skills_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// The skill tooltip has no es-AR words left in English (i18n.md).
void main() {
  final tables = StringTables.loadDirectorySync(StringTables.assetRoot)!;
  setUp(() {
    CatalogText.active = tables.strings(LocaleId.en);
    GameText.current = tables.strings(LocaleId.en);
  });
  tearDown(() {
    CatalogText.active = null;
    GameText.current = null;
    TextDetail.current = TextDetail.full;
  });

  String allTips() {
    final skills = kSkills.values;
    final all = [
      for (final s in skills) ...[
        skillTipMarkup(s),
        skillOneLineMarkup(s),
      ],
      for (final s in kAllUltimates.values) ...[
        skillTipMarkup(s, ultimate: true),
        skillOneLineMarkup(s, ultimate: true),
        skillShortLineMarkup(s, ultimate: true).$1,
      ],
    ].join(' ');
    return all;
  }

  void expectEnglish(String all) {
    for (final es in [
      'barra ULT', 'Físico', 'Mágico', 'enemigo', 'Daño', 'Crítico',
      'llena', 'golpes', 'Cura MAG', 'Invoca', 'No hace daño',
      'reacciona', 'Elemento', 'Quebrar', 'Cargado', 'Mojado', 'turnos',
      ' de ',
    ]) {
      expect(all, isNot(contains(es)), reason: es);
    }
  }

  test('skill tooltip in English has no Spanish labels', () {
    final all = allTips();
    expectEnglish(all);
    expect(all, contains('ULT bar'));
  });

  test('summary skill tooltip in English has no Spanish labels', () {
    TextDetail.current = TextDetail.summary;
    expectEnglish(allTips());
  });
}
