import 'dart:io';

import '../../../core/tip_layout/item_tip_layout_catalog.dart';

/// Guarda el JSON de la ficha de arma en el repo.
typedef ItemTipWriter = Future<void> Function(String json);

/// Escribe `<repo>/assets/layouts/item_tip.tip.json`.
ItemTipWriter? createItemTipWriter(String? repoRoot) {
  if (repoRoot == null) return null;
  return (json) async {
    final f = File('$repoRoot/${ItemTipLayoutCatalog.path}');
    await f.parent.create(recursive: true);
    await f.writeAsString(json);
  };
}
