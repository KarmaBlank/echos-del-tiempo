/// Guarda el JSON de la ficha de arma en el repo. `null` = sin disco.
typedef ItemTipWriter = Future<void> Function(String json);

/// Sin `dart:io`: no hay dónde guardar.
ItemTipWriter? createItemTipWriter(String? repoRoot) => null;
