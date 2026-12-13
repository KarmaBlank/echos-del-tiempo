import 'package:echos_del_tiempo/core/i18n/catalog_text.dart';
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/features/inventory/domain/skill_tip.dart';
import 'package:echos_del_tiempo/game_engine/data/skills_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/skill.dart';
import 'package:echos_del_tiempo/game_engine/models/status.dart';
import 'package:flutter_test/flutter_test.dart';

/// The skill tooltip has no es-AR words left in English (i18n.md).
void main() {
  final tables = StringTables.loadDirectorySync(StringTables.assetRoot)!;
  tearDown(() => CatalogText.active = null);

  test('skill tooltip in English has no Spanish labels', () {
    CatalogText.active = tables.strings(LocaleId.en);
    // Summons (summon_text.dart) and the elemental status rules
    // (element_text.dart) are not covered here yet.
    const elemental = {StatusKind.wet, StatusKind.charged, StatusKind.freeze};
    final skills = kSkills.values.where((s) =>
        s.kind != SkillKind.support &&
        !elemental.contains(s.status?.kind) &&
        !s.extraStatuses.any((x) => elemental.contains(x.kind)));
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
    for (final es in [
      'barra ULT', 'Físico', 'Mágico', 'enemigo', 'Daño', 'Crítico',
      'llena', 'golpes', 'Cura MAG',
    ]) {
      expect(all, isNot(contains(es)), reason: es);
    }
    expect(all, contains('ULT bar'));
  });
}
