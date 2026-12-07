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

  /// Con espacio, la búsqueda crece hasta mostrar su hint entero y solo
  /// recorta con "…" si no queda lugar (v0.49.89); en anchos chicos la
  /// fila vuelve a bajar los menús a otra línea.
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (search == null || !c.hasBoundedWidth || c.maxWidth < 420) {
          return Wrap(
            spacing: DsSpace.xs,
            runSpacing: DsSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [if (search != null) search!, ...filters],
          );
        }
        return Row(children: [
          Flexible(child: search!),
          for (final f in filters) ...[SizedBox(width: DsSpace.xs), f],
        ]);
      });
}
