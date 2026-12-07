import 'package:material_ui/material_ui.dart';

import 'ds_tokens.dart';

/// Barra de filtros (molécula, v0.49.88): búsqueda + menús en UNA fila
/// compacta. Los menús van densos (`DsMenuButton(dense: true)`), con el
/// nombre del filtro de rótulo (o el valor elegido, con borde dorado) y
/// el filtro entero en el tooltip. Solo si de verdad no entra, baja a
/// otra fila antes que cortar o achicar el texto.
class DsFilterBar extends StatelessWidget {
  const DsFilterBar({super.key, this.search, this.filters = const []});

  /// `DsSearchField` (o nada).
  final Widget? search;

  /// Los `DsMenuButton` densos, en orden.
  final List<Widget> filters;

  /// La búsqueda crece hasta mostrar su hint entero (v0.49.89; en un
  /// Wrap tiene el ancho de la fila como tope) y los menús bajan a otra
  /// línea si no entran: una Row fija desbordaba con texto grande.
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: DsSpace.xs,
        runSpacing: DsSpace.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [if (search != null) search!, ...filters],
      );
}
