import 'package:material_ui/material_ui.dart';

import 'ds_button.dart';
import 'ds_components.dart';
import 'ds_collection_template.dart' show DsGridDetailLayout;
import 'ds_detail_pane.dart';
import 'ds_dialogue.dart' show DsOwnedLabel;
import 'ds_gold.dart';
import 'ds_tokens.dart';
import '../theme/retro_type.dart';
import 'ds_transfer_template.dart' show DsItemCell, DsTransferFilter;

/// Plantilla TALLER (docs/specs/ui_minimal.md § 4.1, v0.32.3): chips de
/// filtro arriba, grilla de casillas estilo INVENTARIO y el detalle de la
/// elegida a la derecha (arriba si la columna es angosta). Solo dibuja:
/// recetas, textos y botones llegan por parámetros.

/// Una receta de la grilla.
class DsCraftItem {
  const DsCraftItem({
    required this.id,
    required this.icon,
    required this.border,
    required this.name,
    this.tag,
    this.search,
    this.count,
    this.description,
    this.lines = const [],
    this.actions = const [],
    this.cellWrap,
    this.body,
  });

  /// Wraps the grid cell (e.g. a hover tooltip); the template stays
  /// agnostic of what the tooltip shows.
  final Widget Function(Widget cell)? cellWrap;

  /// Rich detail content, drawn under [description] and above [lines].
  final Widget? body;

  /// Clave estable: la casilla es `<prefijo>-cell-<id>`.
  final String id;

  /// Ícono de 32 px.
  final Widget icon;
  final Color border;
  final String name;

  /// Valor que miran los filtros (el oficio).
  final String? tag;

  /// Texto del buscador (por defecto [name]).
  final String? search;

  /// Cuántos tenés (abajo a la derecha de la casilla).
  final int? count;
  final String? description;

  /// Datos del detalle, uno por línea (receta, cuántos alcanzan).
  final List<String> lines;

  /// Botones del detalle (abajo).
  final List<Widget> actions;
}

/// Detalle de una receta (organismo): nombre, descripción, datos y botones.
/// Sobre [DsDetailPane]: los botones quedan FIJOS abajo y solo el texto
/// se desplaza (mining_smithing.md § 8: el botón principal se cortaba).
class DsCraftDetail extends StatelessWidget {
  const DsCraftDetail(this.item, {super.key});

  final DsCraftItem item;

  /// From this width (× text factor) the [DsCraftItem.body] goes in a
  /// second column beside the data instead of under it (v0.49.89: a
  /// narrow list in a wide panel).
  static const twoColumnsFrom = 560.0;

  @override
  Widget build(BuildContext context) {
    final info = <Widget>[
      Text(item.name, style: DsText.subtitle(DsColors.textTitle)),
      if (item.description != null) ...[
        SizedBox(height: DsSpace.xs),
        Text(item.description!, style: DsText.detail()),
      ],
    ];
    final lines = <Widget>[
      SizedBox(height: DsSpace.xs),
      for (final l in item.lines) DsGoldText(l, style: DsText.body()),
    ];
    final extra = item.body;
    return DsDetailPane(
        body: LayoutBuilder(builder: (context, box) {
          if (extra != null &&
              box.maxWidth >= RetroType.width(context, twoColumnsFrom)) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [...info, ...lines])),
                SizedBox(width: DsSpace.md),
                Expanded(child: extra),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ...info,
              if (extra != null) ...[SizedBox(height: DsSpace.xs), extra],
              ...lines,
            ],
          );
        }),
        actions: item.actions.isEmpty
            ? null
            : Wrap(
                spacing: DsSpace.xs,
                runSpacing: DsSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ...item.actions,
                  // How many you already have, next to the buttons.
                  if (item.count case final n?) DsOwnedLabel(n),
                ]),
      );
  }
}

/// Plantilla TALLER: filtros + grilla + detalle.
class DsCraftGridTemplate extends StatefulWidget {
  const DsCraftGridTemplate({
    super.key,
    required this.keyPrefix,
    required this.items,
    this.filters = const [],
    this.empty = 'Nada para hacer.',
    this.searchHint,
    this.side,
  });

  /// Optional left column (`<p>-side`), rebuilt with the item under the
  /// mouse, or the selected one when nothing is hovered.
  final Widget Function(DsCraftItem? focus)? side;

  /// Con texto, buscador arriba de los chips (`<p>-search`).
  final String? searchHint;

  /// Prefijo de las claves: `<p>-filter-<i>`, `<p>-cell-<id>`,
  /// `<p>-detail`, `<p>-empty`.
  final String keyPrefix;
  final List<DsCraftItem> items;
  final List<DsTransferFilter> filters;
  final String empty;

  /// Ancho del detalle y desde qué ancho va al costado.
  static const detailWidth = DsSizes.detailPaneWidth;
  static double get wideFrom => DsSizes.gridDetailWideFrom;

  @override
  State<DsCraftGridTemplate> createState() => _DsCraftGridTemplateState();
}

class _DsCraftGridTemplateState extends State<DsCraftGridTemplate> {
  int _filter = 0;
  String? _id;
  String _query = '';

  String? _hoverId;

  String _p(String s) => '${widget.keyPrefix}-$s';

  Widget _cell(DsCraftItem i, DsCraftItem? sel, double size) {
    Widget cell = DsItemCell(
      key: ValueKey(_p('cell-${i.id}')),
      dimension: size,
      icon: i.icon,
      border: i.border,
      count: i.count,
      selected: i.id == sel?.id,
      onTap: () => setState(() => _id = i.id),
    );
    if (i.cellWrap != null) cell = i.cellWrap!(cell);
    if (widget.side == null) return cell;
    return MouseRegion(
      onEnter: (_) => setState(() => _hoverId = i.id),
      onExit: (_) {
        if (_hoverId == i.id) setState(() => _hoverId = null);
      },
      child: cell,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tag = widget.filters.isEmpty ? null : widget.filters[_filter].tag;
    final shown = [
      for (final i in widget.items)
        if ((tag == null || i.tag == tag) &&
            (_query.isEmpty ||
                (i.search ?? i.name).toLowerCase().contains(_query)))
          i
    ];
    final sel = shown.where((i) => i.id == _id).firstOrNull ??
        shown.firstOrNull;
    final detail = sel == null
        ? null
        : KeyedSubtree(
            key: ValueKey(_p('detail')), child: DsCraftDetail(sel));
    final focus = shown.where((i) => i.id == _hoverId).firstOrNull ?? sel;
    final side = widget.side == null
        ? null
        : KeyedSubtree(key: ValueKey(_p('side')), child: widget.side!(focus));
    final hasHeader = widget.searchHint != null || widget.filters.length > 1;
    return DsGridDetailLayout(
      keyPrefix: widget.keyPrefix,
      header: !hasHeader
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: DsSpace.xs),
              child: Wrap(
                  spacing: DsSpace.xs,
                  runSpacing: DsSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.searchHint != null)
                      DsSearchField(
                          key: ValueKey(_p('search')),
                          hint: widget.searchHint!,
                          width: 200,
                          onChanged: (v) => setState(
                              () => _query = v.trim().toLowerCase())),
                    if (widget.filters.length > 1)
                      for (var i = 0; i < widget.filters.length; i++)
                        DsButton(widget.filters[i].label,
                            key: ValueKey(_p('filter-$i')),
                            size: DsButtonSize.compact,
                            selected: _filter == i,
                            onPressed: () => setState(() => _filter = i)),
                  ]),
            ),
      count: shown.length,
      empty: Text(widget.empty,
          key: ValueKey(_p('empty')), style: DsText.detail()),
      cell: (context, i, size) => _cell(shown[i], sel, size),
      leading: side,
      detail: detail,
    );
  }
}
