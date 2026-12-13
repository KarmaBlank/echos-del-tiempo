import 'package:material_ui/material_ui.dart';
import '../../../../game_engine/data/cozy_catalog.dart' show kFarmDecos;
import '../../../../game_engine/rules/tree_rules.dart';
import '../../../../game_engine/rules/cozy_rules.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/data/construction_catalog.dart';
import '../../../../game_engine/models/town_build.dart';
import '../../../../game_engine/rules/animal_rules.dart';
import '../../../../game_engine/rules/farming_rules.dart' show FarmingRules;
import '../../../../game_engine/rules/helper_rules.dart';
import '../../../../game_engine/rules/home_interior_rules.dart';
import '../../../../game_engine/rules/resident_rules.dart';
import '../../../../game_engine/rules/town_rules.dart';
import '../session_controller.dart';
import '../town_edit_text.dart';
import '../world_strings.dart';
import 'item_source_text.dart';
import 'town_piece_preview.dart';

/// Filtro de la paleta (town_editor.md § 1.2).
enum TownPieceCategory { farm, tree, water, home, light }

/// Una pieza de la paleta: qué se pone, cuánto ocupa y si se puede pagar.
class TownPiece {
  const TownPiece({
    required this.id,
    required this.category,
    required this.name,
    required this.w,
    required this.h,
    required this.detail,
    this.cost,
    this.costItems = const {},
    this.flags = const [],
    this.why,
    this.unknown = false,
  });

  final String id;
  final TownPieceCategory category;
  final String name;
  final int w, h;
  final String detail;

  /// Texto del costo; `null` = gratis.
  final String? cost;

  /// Items it costs (id → amount), shown as a cost grid.
  final Map<String, int> costItems;

  /// Its own traits (lights up at night, blocks the way...), already
  /// translated; only the ones that apply to this piece.
  final List<String> flags;

  /// Por qué no se puede poner ahora (o `null`).
  final String? why;

  /// Not found yet: the cell and its card show ??? (cozy_life.md § 2.0).
  final bool unknown;

  bool get enabled => why == null;

  static TownPieceCategory categoryOf(BuildKind k) => switch (k) {
        BuildKind.huerta => TownPieceCategory.farm,
        BuildKind.lago => TownPieceCategory.water,
        BuildKind.casa || BuildKind.cocina || BuildKind.home =>
          TownPieceCategory.home,
        BuildKind.gallinero || BuildKind.establo => TownPieceCategory.farm,
      };
}

/// Organismo: el panel CONSTRUIR de la edición del pueblo
/// (town_editor.md § 1.2), al costado del mapa. Filtros, grilla estilo
/// INVENTARIO y la ficha abajo, de alto fijo. Un clic toma la pieza (otro
/// la suelta) y el panel queda abierto; el hover solo previsualiza
/// mientras no hay nada elegido.
class TownBuildPalette extends StatefulWidget {
  const TownBuildPalette({super.key, required this.controller, this.onClose});

  final SessionController controller;

  /// Botón CERRAR de la cabecera (`null`: sin botón).
  final VoidCallback? onClose;

  /// Lado de la miniatura grande del detalle.
  static const detailPreview = 72.0;

  /// Alto fijo de la ficha, abajo: el hover no mueve la grilla.
  static const detailHeight = 260.0;

  /// Las piezas que se pueden poner, con su costo y motivo.
  static List<TownPiece> pieces(Strings s, SessionController c) {
    final p = c.view?.me?.profile;
    String gold(int n) => s.t('ui.town.edit.gold', {'cost': n});
    String? cantPay(int n) => p == null
        ? s.t('ui.town.edit.no_character')
        : p.credits < n
            ? s.t('ui.town.edit.missing_gold', {'have': p.credits, 'need': n})
            : null;
    List<String> decorFlags(String id) => [
          if (kFarmDecos[id]?.light != null) s.t('ui.town.edit.flag_light'),
          if (id == 'fence' || TreeRules.treeBiome(id) != null)
            s.t('ui.town.edit.flag_blocks'),
          if (id == 'fence_gate') s.t('ui.town.edit.flag_passable'),
          if (id == 'stone_path') s.t('ui.town.edit.flag_walkable'),
        ];
    return [
      for (final d in kConstructions)
        if (animalHomeById(d.id) case final h?)
          // Coop / barn (animals.md § 3): gold and a Cultivo level.
          TownPiece(
            id: d.id,
            category: TownPieceCategory.farm,
            name: s.t('ui.town.ranch.${d.kind.name}.name'),
            w: d.w,
            h: d.h,
            detail: s.t('ui.town.ranch.${d.kind.name}.info',
                {'cap': h.cap, 'level': h.level}),
            cost: gold(h.price),
            why: p != null && FarmingRules.level(p) < h.level
                ? s.t('ui.town.ranch.need_level', {'n': h.level})
                : cantPay(h.price),
          )
        else if (d.kind == BuildKind.cocina)
          // The town kitchen (farming.md § 17): gold, one per town.
          TownPiece(
            id: d.id,
            category: TownPieceCategory.home,
            name: s.t('ui.town.build.${d.id}.name'),
            w: d.w,
            h: d.h,
            detail: s.t('ui.town.build.${d.id}.info'),
            cost: gold(TownRules.kitchenCost),
            flags: [
              s.t('ui.town.edit.flag_cooking'),
              s.t('ui.town.edit.flag_unique'),
              s.t('ui.town.edit.flag_blocks'),
            ],
            why: TownRules.hasKitchen(c.town)
                ? s.t('ui.town.edit.kitchen_built')
                : cantPay(TownRules.kitchenCost),
          )
        else if (d.kind == BuildKind.home)
          // Player house (player_house.md § 1): gold, one per town.
          TownPiece(
            id: d.id,
            category: TownPieceCategory.home,
            name: s.t('ui.town.home.name'),
            w: d.w,
            h: d.h,
            detail: s.t('ui.town.home.info'),
            cost: s.t('ui.town.home.cost', {'cost': HomeInteriorRules.price}),
            why: p == null
                ? s.t('ui.town.edit.no_character')
                : HomeInteriorRules.housesOf(c.town).length >=
                        HomeInteriorRules.maxHouses
                    ? s.t('ui.town.home.only_one')
                    : p.credits < HomeInteriorRules.price
                        ? s.t('ui.town.edit.missing_gold', {
                            'have': p.credits,
                            'need': HomeInteriorRules.price
                          })
                        : null,
          )
        else if (d.kind == BuildKind.casa)
          TownPiece(
            id: d.id,
            category: TownPieceCategory.home,
            name: s.t('ui.town.build.${d.id}.name'),
            w: d.w,
            h: d.h,
            detail: s.t('ui.town.build.${d.id}.info'),
            cost: TownEditText.helperCost(s, ResidentRules.placeCost()),
            costItems: ResidentRules.placeCost().mats,
            why: p == null
                ? s.t('ui.town.edit.no_character')
                : TownEditText.reasonOrNull(
                    s, HelperRules.cannotPay(p, ResidentRules.placeCost())),
          )
        else
          TownPiece(
            id: d.id,
            category: TownPiece.categoryOf(d.kind),
            name: s.t('ui.town.build.${d.id}.name'),
            w: d.w,
            h: d.h,
            detail: s.t('ui.town.build.${d.id}.info'),
          ),
      // Farm decorations (cozy_life.md § 2): 1×1, cheap, cosmetic.
      for (final d in kFarmDecos.values.where((d) => !d.town))
        if (d.found && (p == null || !CozyRules.lightFound(p, d.id)))
          TownPiece(
            id: d.id,
            category: TownPieceCategory.light,
            name: '???',
            w: 1,
            h: 1,
            detail: s.t('ui.town.decor.${d.id}.hint'),
            cost: '???',
            why: s.t('ui.town.decor.undiscovered'),
            unknown: true,
          )
        else
        TownPiece(
          id: d.id,
          category: d.light != null
              ? TownPieceCategory.light
              : d.treeBiome == null
              ? TownPieceCategory.farm
              : TownPieceCategory.tree,
          name: s.t('ui.town.decor.${d.id}.name'),
          w: 1,
          h: 1,
          detail: d.treeBiome == null
              ? s.t('ui.town.decor.${d.id}.info',
                  {'radius': CozyRules.lightningRodRadius})
              : s.t('ui.town.decor.tree.info'),
          cost: d.treeBiome == null
              ? gold(CozyRules.decorCost(d.id))
              : s.t('ui.town.edit.tree_seed_cost', {
                  'n': p?.life.farm.treeSeedCount(d.treeBiome!) ?? 0,
                }),
          flags: decorFlags(d.id),
          why: d.treeBiome == null
              ? p != null && CozyRules.decorLocked(p, d.id) != null
                  ? (CozyRules.t.i('lightningRodBuyable') == 0
                      ? s.t('ui.town.decor.${d.id}.not_sold')
                      : s.t('ui.town.decor.${d.id}.needs_level',
                          {'n': CozyRules.lightningRodLevel}))
                  : cantPay(CozyRules.decorCost(d.id))
              : (p?.life.farm.treeSeedCount(d.treeBiome!) ?? 0) > 0
                  ? null
                  : s.t('ui.town.edit.missing_tree_seed'),
        ),
      TownPiece(
        id: kFaroId,
        category: TownPieceCategory.light,
        name: s.t('ui.town.edit.lamp'),
        w: 1,
        h: 1,
        detail: s.t('ui.town.edit.lamp_info'),
        cost: gold(TownRules.faroCost),
        flags: [s.t('ui.town.edit.flag_light')],
        why: cantPay(TownRules.faroCost),
      ),
    ];
  }

  @override
  State<TownBuildPalette> createState() => _TownBuildPaletteState();
}

class _TownBuildPaletteState extends State<TownBuildPalette> {
  /// Filtro elegido: `null` = TODO.
  TownPieceCategory? _filter;

  /// Pieza que se tocó y no se puede poner: su ficha queda fija.
  String? _selected;

  /// Pieza bajo el mouse (solo previsualiza si no hay elegida).
  String? _hover;

  static String _catKey(TownPieceCategory? c) => switch (c) {
        null => 'ui.town.edit.cat_all',
        TownPieceCategory.farm => 'ui.town.edit.cat_farm',
        TownPieceCategory.tree => 'ui.town.edit.cat_tree',
        TownPieceCategory.water => 'ui.town.edit.cat_water',
        TownPieceCategory.home => 'ui.town.edit.cat_home',
        TownPieceCategory.light => 'ui.town.edit.cat_light',
      };

  static Color _catColor(TownPieceCategory c) => switch (c) {
        TownPieceCategory.farm => DsColors.success,
        TownPieceCategory.tree => DsColors.success,
        TownPieceCategory.water => DsColors.mp,
        TownPieceCategory.home => DsColors.warning,
        TownPieceCategory.light => DsColors.reward,
      };

  List<TownPiece> _shown(List<TownPiece> all) => [
        for (final p in all)
          if (_filter == null || p.category == _filter) p
      ];

  void _tap(TownPiece p) {
    setState(() => _selected = p.enabled ? null : p.id);
    if (p.enabled) {
      widget.controller.editChoose(p.id);
    } else if (widget.controller.townEdit?.step == TownEditStep.placing) {
      // Su ficha manda: suelta la que estaba en la mano.
      widget.controller.editBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = worldStrings(context);
    final e = c.townEdit;
    final all = TownBuildPalette.pieces(s, c);
    final cats = <TownPieceCategory?>[
      null,
      for (final k in TownPieceCategory.values)
        if (all.any((p) => p.category == k)) k,
    ];
    final shown = _shown(all);
    final placing =
        e != null && e.step == TownEditStep.placing ? e.placeDef : null;
    // La que está en la mano, o la que se tocó y no se puede poner; sin
    // ninguna, el hover previsualiza.
    final selected =
        all.where((p) => p.id == (placing ?? _selected)).firstOrNull;
    final focus = selected ?? all.where((p) => p.id == _hover).firstOrNull;
    return Column(
      key: const ValueKey('town-build-palette'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsSectionHeader(s.t('ui.town.edit.build'),
            trailing: widget.onClose == null
                ? null
                : DsButton(s.t('ui.town.edit.build_close'),
                    key: const ValueKey('town-build-close'),
                    size: DsButtonSize.compact,
                    onPressed: widget.onClose)),
        DsTabBar(
          key: const ValueKey('town-build-filters'),
          tabs: [
            for (final k in cats)
              DsTab(s.t(_catKey(k)),
                  key: ValueKey('town-build-filter-${k?.name ?? 'all'}'))
          ],
          index: cats.indexOf(_filter).clamp(0, cats.length - 1),
          onChanged: (i) => setState(() => _filter = cats[i]),
          // Narrow dock: tight tabs so AGUA / LUZ fit (scrolls if not).
          dense: true,
        ),
        SizedBox(height: DsSpace.sm),
        Expanded(
          child: DsGridDetailLayout(
            keyPrefix: 'town-build',
            count: shown.length,
            cell: (context, i, size) => _cell(s, shown[i], size,
                shown[i].id == selected?.id, shown[i].id == placing),
          ),
        ),
        SizedBox(height: DsSpace.sm),
        // Fixed height: hover only changes its content (no flicker).
        SizedBox(
          key: const ValueKey('town-build-pane'),
          height: TownBuildPalette.detailHeight,
          child: DsDetailPane(
            sunken: true,
            body: _detail(s, focus, placing != null && focus?.id == placing),
          ),
        ),
      ],
    );
  }

  Widget _detail(Strings s, TownPiece? p, bool placing) {
    if (p == null) {
      return Text(s.t('ui.town.edit.palette_empty'),
          key: const ValueKey('town-build-detail'), style: DsText.body());
    }
    final err = placing ? widget.controller.editGhostError : null;
    final gap = SizedBox(height: DsSpace.xs);
    return Column(
      key: const ValueKey('town-build-detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          if (p.unknown)
            SizedBox.square(
                dimension: TownBuildPalette.detailPreview,
                child: Center(child: Text('???', style: DsText.title())))
          else
            TownPiecePreview(p.id,
                key: const ValueKey('town-build-detail-preview'),
                size: TownBuildPalette.detailPreview),
          SizedBox(width: DsSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name,
                    key: const ValueKey('town-build-detail-name'),
                    style: DsText.title()),
                Text(s.t('ui.town.edit.size', {'w': p.w, 'h': p.h}),
                    style: DsText.detail()),
              ],
            ),
          ),
        ]),
        gap,
        DsGoldText(p.detail, style: DsText.body()),
        gap,
        DsGoldText(
            p.cost == null
                ? s.t('ui.town.edit.free')
                : s.t('ui.town.edit.cost', {'cost': p.cost}),
            style: p.enabled ? DsText.detail() : DsText.key()),
        for (final f in p.flags)
          Text(f, style: DsText.detail(DsColors.reward)),
        if (p.costItems.isNotEmpty) ...[
          gap,
          itemCostGrid(context, widget.controller.view?.me?.profile,
              p.costItems,
              key: const ValueKey('town-build-cost')),
        ],
        if (p.why case final why?)
          Text(why,
              key: const ValueKey('town-build-why'),
              style: DsText.key()),
        if (placing)
          Text(err ?? s.t('ui.town.edit.placing_info'),
              key: const ValueKey('town-edit-ghost'),
              style: DsText.detail(err == null ? null : DsColors.danger)),
      ],
    );
  }

  Widget _cell(
      Strings s, TownPiece p, double size, bool selected, bool placing) {
    final color = p.enabled ? _catColor(p.category) : DsColors.textDisabled;
    // INVENTARIO cell: only the piece preview; name, footprint and cost
    // go in the fixed-size tooltip (and the detail on the right).
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (_hover != p.id) setState(() => _hover = p.id);
      },
      onExit: (_) {
        if (_hover == p.id) setState(() => _hover = null);
      },
      child: DsTooltip(
        card: IgnorePointer(
          child: DsTooltipCard(title: p.name, children: [
            Text(s.t('ui.town.edit.size', {'w': p.w, 'h': p.h}),
                style: DsText.detail()),
            DsGoldText(
                p.cost == null
                    ? s.t('ui.town.edit.free')
                    : s.t('ui.town.edit.cost', {'cost': p.cost}),
                style: DsText.detail(p.enabled ? null : DsColors.danger)),
            for (final f in p.flags) Text(f, style: DsText.detail()),
            if (p.why case final why?)
              Text(why, style: DsText.detail(DsColors.danger)),
          ]),
        ),
        child: GestureDetector(
          key: ValueKey('town-edit-build-${p.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _tap(p),
          child: DsItemCell(
            dimension: size,
            icon: p.unknown
                ? Center(child: Text('???', style: DsText.detail()))
                : Opacity(
                    opacity: p.enabled ? 1 : 0.4,
                    child: TownPiecePreview(p.id,
                        size: DsSizes.itemIcon * size / DsSizes.itemCell),
                  ),
            border: placing ? DsColors.reward : color,
            selected: selected,
          ),
        ),
      ),
    );
  }
}
