import '../../../inventory/domain/item_names.dart';
import '../../domain/town_names.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/data/biomes_catalog.dart';
import '../../../../game_engine/rules/tree_rules.dart';
import '../../../../game_engine/data/fishing_catalog.dart';
import '../../../../game_engine/models/world_save.dart';
import '../../../../game_engine/rules/town_plan.dart';
import '../../../../game_engine/rules/helper_rules.dart';
import '../../../../game_engine/models/session_action.dart' show TownOp;
import '../../../../game_engine/rules/resident_rules.dart';
import '../../../../game_engine/rules/town_rules.dart';
import '../../../../game_engine/data/cozy_catalog.dart' show kFarmDecos;
import '../session_controller.dart';
import 'fishing_widgets.dart' show fishRarityColor;
import 'item_source_text.dart' show itemCostGrid;
import 'animal_buy_view.dart';
import 'life_icon.dart';
import 'life_item_grid.dart';
import 'town_build_palette.dart';
import 'town_path_picker.dart';
import '../world_strings.dart';

/// Interfaz de la edición del pueblo (town_editor.md § 1): barra de
/// arriba con LISTO, y a la derecha el menú del paso en curso (ampliar,
/// qué construir, opciones de un lago o una huerta, soltar peces,
/// confirmar el borrado). El mapa (cámara, fantasmas) lo dibuja
/// `TownEditLayer`.
class TownEditOverlay extends StatelessWidget {
  const TownEditOverlay({super.key, required this.controller});

  final SessionController controller;

  /// Alto reservado para la barra de arriba (las tarjetas de las franjas
  /// van debajo).
  static const barHeight = 96.0;

  /// Ancho de la columna de la derecha para una pantalla de [w] px.
  static double sideWidth(double w) => (w * 0.3).clamp(240.0, 320.0);

  /// Ancho del panel CONSTRUIR, a la izquierda, en una pantalla de [w] px.
  static double dockWidth(double w) => (w * 0.3).clamp(340.0, 440.0);

  /// Widest a centered window gets (AGREGAR ESPECIES, § 1.3).
  static const windowWidth = 860.0;

  /// Steps that need a wide centered window: two grids side by side do
  /// not fit in the side column.
  static bool windowed(TownEditStep step) =>
      step == TownEditStep.stocking || step == TownEditStep.addAnimals;

  /// Hay algo en la columna de la derecha (menú o info).
  static bool sideOpen(SessionController c) {
    final e = c.townEdit;
    // CONSTRUIR va a la izquierda: mirando o poniendo, la derecha queda
    // libre salvo el panel de info.
    if (e == null) return false;
    if (e.mode == TownEditMode.paths && e.pick == null) return true;
    return switch (e.step) {
      TownEditStep.browse => e.hoverBuild != null,
      TownEditStep.placing => false,
      _ => !windowed(e.step),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final e = c.townEdit;
    if (e == null) return const SizedBox.shrink();
    final s = worldStrings(context);
    final menu = _menu(context, s, c, e);
    final info = _info(s, c, e);
    // Barra de arriba a todo el ancho y, debajo a la derecha, una sola
    // columna: el menú del paso y el panel de info de lo que está bajo
    // el mouse (town_editor.md § 1.3). Nada se superpone.
    // CAMINOS: why the brush is red, in a tooltip by the mouse (§ 4.6).
    final brushWhy = e.mode == TownEditMode.paths &&
            e.step == TownEditStep.browse &&
            e.pick == null
        ? switch (e.hoverTile) {
            (final x, final y) => c.pathBrushError(x, y),
            _ => null,
          }
        : null;
    return LayoutBuilder(builder: (context, box) {
      final mouse = e.hoverScreen;
      return Stack(children: [
        Positioned.fill(child: _body(s, c, e, box.maxWidth, menu, info)),
        if (brushWhy != null && mouse != null)
          Positioned(
            left: (mouse.$1 + 16).clamp(0.0, box.maxWidth - 260),
            top: (mouse.$2 + 16).clamp(0.0, box.maxHeight - 80),
            child: IgnorePointer(
              child: DsTooltipCard(
                  key: const ValueKey('town-paths-brush-why'),
                  title: s.t('ui.town.paths.title'),
                  children: [
                    Text(brushWhy, style: DsText.detail(DsColors.danger)),
                  ]),
            ),
          ),
      ]);
    });
  }

  Widget _body(Strings s, SessionController c, TownEdit e, double width,
      Widget? anyMenu, Widget? info) {
    final window = windowed(e.step) ? anyMenu : null;
    final menu = window == null ? anyMenu : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        key: const ValueKey('town-edit-bar'),
        color: DsColors.background,
        padding: EdgeInsets.symmetric(
            horizontal: DsSpace.md, vertical: DsSpace.xs),
        child: Row(children: [
          Text(
              switch (e.pick) {
                BuildKind.casa => s.t('ui.town.edit.house_pick_title'),
                BuildKind.huerta => s.t('ui.town.edit.hire_farmer'),
                BuildKind.lago => s.t('ui.town.edit.hire_fisher'),
                BuildKind.gallinero ||
                BuildKind.establo =>
                  s.t('ui.town.edit.hire_rancher'),
                _ => s.t('ui.town.edit.title'),
              },
              style: DsText.title()),
          SizedBox(width: DsSpace.md),
          Expanded(
              child: Text(_hint(s, c, e),
                  key: const ValueKey('town-edit-hint'),
                  maxLines: 2,
                  softWrap: true,
                  style: DsText.subtitle())),
          SizedBox(width: DsSpace.md),
          DsButton(
              e.pick == null
                  ? s.t('ui.town.edit.done')
                  : s.t('ui.town.edit.cancel_esc'),
              key: ValueKey(
                  e.pick == null ? 'town-edit-done' : 'town-hire-cancel'),
              size: DsButtonSize.compact,
              kind: DsButtonKind.primary,
              onPressed: c.exitTownEdit),
        ]),
      ),
      // Tools, always visible with their hotkey (town_editor.md § 1.7).
      if (e.pick == null)
        Container(
          key: const ValueKey('town-edit-modes'),
          color: DsColors.background,
          padding: EdgeInsets.fromLTRB(DsSpace.md, 0, DsSpace.md, DsSpace.xs),
          // Wrap: with 16 px labels (R1) the modes take two lines
          // instead of overflowing.
          child: Wrap(spacing: 0, runSpacing: DsSpace.xs, children: [
            for (final m in TownEditMode.values) ...[
              DsButton(s.t('ui.town.mode.${m.name}', {'key': m.hotkey}),
                  key: ValueKey('town-edit-mode-${m.name}'),
                  size: DsButtonSize.compact,
                  selected: e.mode == m,
                  kind: e.mode == m
                      ? DsButtonKind.primary
                      : DsButtonKind.secondary,
                  tooltip: s.t('ui.town.mode.${m.name}_tip'),
                  onPressed: () => c.setEditMode(m)),
              SizedBox(width: DsSpace.xs),
            ],
          ]),
        ),
      Expanded(
        child: Stack(children: [
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: EdgeInsets.all(DsSpace.sm),
              child: SizedBox(
                width: sideWidth(width),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (menu != null)
                                  Container(
                                    key: const ValueKey('town-edit-menu'),
                                    color: DsColors.background,
                                    padding: EdgeInsets.all(DsSpace.sm),
                                    child: menu,
                                  ),
                                if (menu != null && info != null)
                                  SizedBox(height: DsSpace.xs),
                                if (info != null)
                                  Container(
                                    key: const ValueKey('town-edit-hover'),
                                    color: DsColors.background,
                                    padding: EdgeInsets.all(DsSpace.sm),
                                    child: info,
                                  ),
                              ]),
                        ),
                      ),
                    ]),
              ),
            ),
          ),
          if (window != null)
            Center(
              child: Container(
                key: const ValueKey('town-edit-window'),
                constraints: const BoxConstraints(maxWidth: windowWidth),
                margin: EdgeInsets.all(DsSpace.sm),
                decoration: BoxDecoration(
                  color: DsColors.background,
                  border: Border.all(color: DsColors.border, width: 2),
                ),
                padding: EdgeInsets.all(DsSpace.sm),
                child: SingleChildScrollView(child: window),
              ),
            ),
          // CONSTRUIR pegado a la izquierda, sin tapar el resto del
          // mapa (town_editor.md § 1.2).
          if (e.buildShown)
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                key: const ValueKey('town-build-window'),
                width: dockWidth(width),
                margin: EdgeInsets.all(DsSpace.sm),
                decoration: BoxDecoration(
                  color: DsColors.background,
                  border: Border.all(color: DsColors.border, width: 2),
                ),
                padding: EdgeInsets.all(DsSpace.sm),
                child: TownBuildPalette(
                    controller: c, onClose: () => c.setBuildOpen(false)),
              ),
            )
          else if (e.buildAvailable && window == null)
            Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: EdgeInsets.all(DsSpace.sm),
                child: DsButton(
                    switch (e.placeDef) {
                      final id? when e.step == TownEditStep.placing =>
                        s.t('ui.town.edit.build_toggle_piece', {
                          'name': TownBuildPalette.pieces(s, c)
                                  .where((p) => p.id == id)
                                  .firstOrNull
                                  ?.name ??
                              id
                        }),
                      _ => s.t('ui.town.edit.build_toggle'),
                    },
                    key: const ValueKey('town-build-toggle'),
                    size: DsButtonSize.compact,
                    kind: DsButtonKind.primary,
                    onPressed: () => c.setBuildOpen(true)),
              ),
            ),
        ]),
      ),
    ]);
  }

  /// Info de la construcción bajo el mouse (las franjas muestran su
  /// costo en su tarjeta). `null` si no hay nada o si ya hay un menú.
  static Widget? _info(Strings s, SessionController c, TownEdit e) {
    final town = c.town;
    // What a click does with the tool in hand (town_editor.md § 1.7).
    final click = switch (e.mode) {
      TownEditMode.move => s.t('ui.town.mode.click_move'),
      TownEditMode.erase => s.t('ui.town.mode.click_erase'),
      _ => s.t('ui.town.edit.click_options'),
    };
    if (e.step != TownEditStep.browse) return null;
    final b = town.builds.where((b) => b.id == e.hoverBuild).firstOrNull;
    if (e.houseFor != null) {
      if (e.selected != null || b == null || b.kind != BuildKind.casa) {
        return null;
      }
      final why = c.pickWhy(b);
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DsSectionHeader(
                s.t('ui.town.edit.house_title', {'level': b.level})),
            Text(why ?? s.t('ui.town.edit.house_free'),
                key: const ValueKey('town-house-info'),
                style:
                    DsText.detail(why == null ? null : DsColors.textDisabled)),
          ]);
    }
    if (e.hire case final kind?) {
      if (b == null || !SessionController.hireKindMatches(kind, b.kind)) return null;
      final why = c.hireWhy(b);
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DsSectionHeader(b.kind.text),
            Text(TownRules.helperLine(b), style: DsText.detail()),
            DsGoldText(
                why ??
                    s.t('ui.town.edit.hire_info', {
                      'cost': HelperRules.costText(HelperRules.hireCost(b.kind))
                    }),
                key: const ValueKey('town-hire-info'),
                style:
                    DsText.detail(why == null ? null : DsColors.textDisabled)),
          ]);
    }
    if (TownState.parseDecorId(e.hoverBuild) case (final x, final y)?) {
      final id =
          town.decor.where((d) => d.$2 == x && d.$3 == y).firstOrNull?.$1;
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DsSectionHeader(s.t('ui.town.decor.${id ?? 'fence'}.name')),
            Text(
                s.t(TreeRules.treeBiome(id) != null
                    ? 'ui.town.decor.tree.text'
                    : kFarmDecos[id]?.town ?? false
                        ? 'ui.town.decor.grown.text'
                        : 'ui.town.decor.text'),
                style: DsText.detail()),
            Text(s.t('ui.town.edit.click_options'), style: DsText.detail()),
          ]);
    }
    if (TownState.parseLightId(e.hoverBuild) != null) {
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DsSectionHeader(s.t('ui.town.edit.lamp')),
            Text(s.t('ui.town.edit.lamp_text'), style: DsText.detail()),
            Text(click, style: DsText.detail()),
          ]);
    }
    if (b == null) {
      final l = TownPlan.landmarksOf(town)
          .where((l) => l.id == e.hoverBuild)
          .firstOrNull;
      if (l == null) return null;
      return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DsSectionHeader(l.name),
            Text(s.t('ui.town.edit.landmark_text'), style: DsText.detail()),
            Text(
                e.mode == TownEditMode.erase
                    ? s.t('ui.town.mode.no_erase_place')
                    : s.t('ui.town.edit.click_move'),
                style: DsText.detail()),
          ]);
    }
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DsSectionHeader(b.kind == BuildKind.casa
              ? s.t('ui.town.edit.house_title', {'level': b.level})
              : b.kind.text),
          if (switch (b.kind) {
                BuildKind.lago => TownRules.lakeSignText(town, b),
                BuildKind.huerta => TownRules.farmSignText(b),
                BuildKind.casa => b.resident == null
                    ? s.t('ui.town.edit.house_empty')
                    : s.t('ui.town.edit.house_lives',
                        {'name': biomeNpcName(b.resident!)}),
                _ => null,
              }
              case final text?)
            Text(text, style: DsText.detail()),
          Text(click, style: DsText.detail()),
        ]);
  }

  static String _hint(Strings s, SessionController c, TownEdit e) =>
      switch (e.step) {
        TownEditStep.browse
            when e.pick == null && e.mode == TownEditMode.paths =>
          switch (e.hoverTile) {
            (final x, final y) when c.pathBrushError(x, y) != null =>
              c.pathBrushError(x, y)!,
            _ => s.t(e.pathErase
                ? 'ui.town.mode.hint_paths_erase'
                : 'ui.town.mode.hint_paths'),
          },
        TownEditStep.browse
            when e.pick == null && e.mode == TownEditMode.move =>
          s.t('ui.town.mode.hint_move'),
        TownEditStep.browse
            when e.pick == null && e.mode == TownEditMode.erase =>
          s.t('ui.town.mode.hint_erase'),
        _ when e.houseFor != null => s.t('ui.town.edit.hint_house',
            {'name': biomeNpc(e.houseFor!)?.name ?? e.houseFor!}),
        _ when e.hire == BuildKind.huerta =>
          s.t('ui.town.edit.hint_hire_farmer'),
        _ when e.hire == BuildKind.lago => s.t('ui.town.edit.hint_hire_fisher'),
        _ when e.hire?.ranch ?? false =>
          s.t('ui.town.edit.hint_hire_rancher'),
        TownEditStep.moving ||
        TownEditStep.placing =>
          c.editGhostError ?? s.t('ui.town.edit.hint_place'),
        _ => s.t('ui.town.edit.hint_browse'),
      };

  /// Cost and SUBIR NIVEL of [npc]'s house: the same action and rules as
  /// the resident's CASA card (overworld_biomes.md § 10.4).
  List<Widget> _houseUpgrade(BuildContext context, String npc) {
    final s = worldStrings(context);
    final c = controller;
    final p = c.view?.me?.profile;
    final n = biomeNpc(npc);
    final h = c.town.houseOf(npc);
    if (p == null || n == null || h == null) return const [];
    if (h.level >= ResidentRules.t.i('resMaxHouse')) {
      return [Text(s.t('ui.town.edit.house_max'), style: DsText.detail())];
    }
    final cost = ResidentRules.investCost(n, h.level + 1);
    final why = ResidentRules.cannotInvest(p, c.town, npc);
    return [
      SizedBox(height: DsSpace.xs),
      DsGold(cost.cost.gold,
          style: DsText.body(p.credits >= cost.cost.gold
              ? DsColors.reward
              : DsColors.danger)),
      SizedBox(height: DsSpace.xs),
      itemCostGrid(context, p, {...cost.cost.mats, cost.loot: cost.lootN},
          key: ValueKey('town-edit-house-cost-$npc')),
      SizedBox(height: DsSpace.xs),
      DsButton(s.t('ui.town.npc.invest'),
          key: ValueKey('town-edit-house-up-$npc'),
          size: DsButtonSize.compact,
          kind: DsButtonKind.primary,
          tooltip: why,
          onPressed: why == null
              ? () => c.residentOp(TownOp.invest, npc)
              : null),
    ];
  }

  Widget? _menu(BuildContext context, Strings s, SessionController c, TownEdit e) {
    final town = c.town;
    final b = c.editSelected;
    Widget cancel() => DsButton(s.t('ui.town.edit.cancel'),
        key: const ValueKey('town-edit-cancel'),
        size: DsButtonSize.compact,
        onPressed: c.editBack);
    Widget col(List<Widget> ch) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: ch);
    // Casa elegida para el habitante: confirmar (overworld_biomes.md § 10.1).
    if (e.houseFor case final npc?) {
      if (e.selected == null) return null;
      final name = biomeNpc(npc)?.name ?? npc;
      return col([
        DsSectionHeader(s.t('ui.town.edit.house_pick_title')),
        Text(s.t('ui.town.edit.house_confirm_text', {'name': name}),
            style: DsText.detail()),
        SizedBox(height: DsSpace.xs),
        Row(children: [
          Expanded(
            child: DsButton(s.t('ui.town.edit.house_confirm', {'name': name}),
                key: const ValueKey('town-house-confirm'),
                size: DsButtonSize.compact,
                kind: DsButtonKind.primary,
                onPressed: c.confirmHouse),
          ),
          SizedBox(width: DsSpace.xs),
          cancel(),
        ]),
      ]);
    }
    switch (e.step) {
      case TownEditStep.browse when e.mode == TownEditMode.paths:
        return TownPathPicker(controller: c);
      case TownEditStep.browse:
        // La paleta va en la ventana CONSTRUIR centrada (§ 1.2).
        return null;
      case TownEditStep.side:
        final side = e.side!;
        final why = c.cannotExpandTown(side);
        return col([
          DsSectionHeader(
              s.t('ui.town.edit.expand_title', {'side': side.label})),
          DsGoldText(
              s.t('ui.town.edit.expand_text', {
                'tiles': kTownStrip,
                'cost': TownRules.costText(TownRules.cost(town.expansions + 1))
              }),
              style: DsText.detail()),
          SizedBox(height: DsSpace.xs),
          Row(children: [
            DsButton(s.t('ui.town.edit.expand'),
                key: const ValueKey('town-edit-expand'),
                size: DsButtonSize.compact,
                kind: DsButtonKind.primary,
                tooltip: why,
                onPressed: why == null
                    ? () {
                        if (c.expandTown(side)) c.editBack();
                      }
                    : null),
            SizedBox(width: DsSpace.xs),
            cancel(),
          ]),
        ]);
      case TownEditStep.options:
        final decor = TownState.parseDecorId(e.selected);
        final decorId = decor == null
            ? null
            : town.decor.where((d) => (d.$2, d.$3) == decor).firstOrNull?.$1;
        if (TownState.parseLightId(e.selected) != null || decorId != null) {
          return col([
            DsSectionHeader(decorId != null
                ? s.t('ui.town.decor.$decorId.name')
                : s.t('ui.town.edit.lamp')),
            Text(
                decorId != null
                    ? s.t(TreeRules.treeBiome(decorId) != null
                        ? 'ui.town.decor.tree.text'
                        : kFarmDecos[decorId]?.town ?? false
                            ? 'ui.town.decor.grown.text'
                            : 'ui.town.decor.text')
                    : s.t('ui.town.edit.lamp_text'),
                key: const ValueKey('town-edit-info'),
                style: DsText.detail()),
            SizedBox(height: DsSpace.xs),
            Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
              DsButton(s.t('ui.town.edit.move'),
                  key: const ValueKey('town-edit-move'),
                  size: DsButtonSize.compact,
                  onPressed: c.editStartMove),
              DsButton(s.t('ui.town.edit.delete'),
                  key: const ValueKey('town-edit-delete-ok'),
                  size: DsButtonSize.compact,
                  onPressed: c.editRemove),
              cancel(),
            ]),
          ]);
        }
        if (c.editLandmark case final l? when b == null) {
          return col([
            DsSectionHeader(l.name),
            Text(s.t('ui.town.edit.landmark_text'),
                key: const ValueKey('town-edit-info'), style: DsText.detail()),
            SizedBox(height: DsSpace.xs),
            Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
              DsButton(s.t('ui.town.edit.move'),
                  key: const ValueKey('town-edit-move'),
                  size: DsButtonSize.compact,
                  onPressed: c.editStartMove),
              cancel(),
            ]),
          ]);
        }
        if (b == null) return null;
        if (b.kind == BuildKind.casa) {
          // Casa (town_editor.md § 3.4): a quién se le asigna.
          final living = ResidentRules.living(town);
          return col([
            DsSectionHeader(
                s.t('ui.town.edit.house_title', {'level': b.level})),
            Text(
                b.resident == null
                    ? s.t('ui.town.edit.house_empty')
                    : s.t('ui.town.edit.house_lives',
                        {'name': biomeNpcName(b.resident!)}),
                key: const ValueKey('town-edit-info'),
                style: DsText.detail()),
            if (b.resident != null) ..._houseUpgrade(context, b.resident!),
            SizedBox(height: DsSpace.xs),
            Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
              for (final n in living)
                DsButton(
                    s.t('ui.town.edit.assign', {'name': n.name.toUpperCase()}),
                    key: ValueKey('town-edit-assign-${n.id}'),
                    size: DsButtonSize.compact,
                    onPressed: b.resident == n.id
                        ? null
                        : () =>
                            c.residentOp(TownOp.assign, n.id, target: b.id)),
              if (living.isEmpty)
                Text(s.t('ui.town.edit.nobody_lives'), style: DsText.detail()),
            ]),
            SizedBox(height: DsSpace.xs),
            Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
              DsButton(s.t('ui.town.edit.move'),
                  key: const ValueKey('town-edit-move'),
                  size: DsButtonSize.compact,
                  onPressed: c.editStartMove),
              DsButton(s.t('ui.town.edit.delete'),
                  key: const ValueKey('town-edit-delete'),
                  size: DsButtonSize.compact,
                  onPressed: () => c.editStep(TownEditStep.confirmDelete)),
              cancel(),
            ]),
          ]);
        }
        final lake = b.kind == BuildKind.lago;
        return col([
          DsSectionHeader(b.kind.text),
          Text(
              lake
                  ? TownRules.lakeSignText(town, b)
                  : b.kind.ranch
                      ? s.t('ui.town.edit.ranch_info',
                          {'n': b.animals.length, 'chest': b.chestTotal})
                      : TownRules.farmSignText(b),
              key: const ValueKey('town-edit-info'),
              style: DsText.detail()),
          if (b.kind.ranch) ...[
            SizedBox(height: DsSpace.xs),
            AnimalHerd(build_: b),
          ],
          SizedBox(height: DsSpace.xs),
          // Ayudantes (farming.md § 8): uno por área, tope por tamaño.
          DsSectionHeader(
              lake
                  ? s.t('ui.town.edit.fishers')
                  : b.kind.ranch
                      ? s.t('ui.town.edit.ranchers')
                      : s.t('ui.town.edit.farmers'),
              trailing: DsBadge(
                  s.t('ui.town.edit.count_of',
                      {'n': b.helper, 'max': TownRules.helperCap(b)}),
                  key: const ValueKey('town-edit-helpers'))),
          Text(TownRules.helperLine(b), style: DsText.detail()),
          Builder(builder: (_) {
            final p = c.view?.me?.profile;
            final why = p == null
                ? s.t('ui.town.edit.no_character')
                : (c.hireLevelWhy(b.kind) ??
                    TownRules.cannotHire(p, town, b.id));
            return Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
              DsButton(s.t('ui.town.edit.hire_helper'),
                  key: const ValueKey('town-edit-hire'),
                  size: DsButtonSize.compact,
                  kind: DsButtonKind.primary,
                  tooltip:
                      why ?? HelperRules.costText(HelperRules.hireCost(b.kind)),
                  onPressed: why == null ? () => c.hireHelper(b.id) : null),
              DsButton(s.t('ui.town.edit.fire'),
                  key: const ValueKey('town-edit-fire'),
                  size: DsButtonSize.compact,
                  onPressed: b.helper > 0 ? () => c.fireHelper(b.id) : null),
            ]);
          }),
          SizedBox(height: DsSpace.xs),
          Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
            if (b.kind.ranch)
              DsButton(s.t('ui.town.ranch.add.button'),
                  key: const ValueKey('town-edit-add-animal'),
                  size: DsButtonSize.compact,
                  kind: DsButtonKind.primary,
                  onPressed: () => c.editStep(TownEditStep.addAnimals)),
            if (lake)
              DsButton(s.t('ui.town.edit.add_species'),
                  key: const ValueKey('town-edit-stock'),
                  size: DsButtonSize.compact,
                  onPressed: () => c.editStep(TownEditStep.stocking)),
            DsButton(s.t('ui.town.edit.move'),
                key: const ValueKey('town-edit-move'),
                size: DsButtonSize.compact,
                onPressed: c.editStartMove),
            DsButton(
                lake
                    ? s.t('ui.town.edit.delete_lake')
                    : s.t('ui.town.edit.delete'),
                key: const ValueKey('town-edit-delete'),
                size: DsButtonSize.compact,
                onPressed: () => c.editStep(TownEditStep.confirmDelete)),
            cancel(),
          ]),
        ]);
      case TownEditStep.addAnimals:
        if (b == null || !b.kind.ranch) return null;
        return col([
          DsSectionHeader(s.t('ui.town.ranch.add.title',
              {'home': b.kind.text.toUpperCase()})),
          SizedBox(height: DsSpace.xs),
          SizedBox(
              height: 380, child: AnimalBuyView(controller: c, buildId: b.id)),
          SizedBox(height: DsSpace.xs),
          Align(
              alignment: Alignment.centerLeft,
              child: DsButton(s.t('ui.town.edit.back'),
                  key: const ValueKey('town-edit-back'),
                  size: DsButtonSize.compact,
                  onPressed: () => c.editStep(TownEditStep.options))),
        ]);
      case TownEditStep.stocking:
        if (b == null) return null;
        final p = c.view?.me?.profile;
        final cap = TownRules.lakeCapacity(b);
        final fish = [
          for (final f in kFish.values)
            if ((p?.life.count(f.id) ?? 0) > 0 && f.biome != kWaterJunkBiome) f
        ];
        return col([
          DsSectionHeader(s.t('ui.town.edit.add_species'),
              trailing: DsBadge('${b.stockTotal}/$cap',
                  key: const ValueKey('town-edit-lake-count'))),
          Text(s.t('ui.town.edit.stock_text'), style: DsText.detail()),
          SizedBox(height: DsSpace.xs),
          // Plantilla TRASPASO: tu bolsa a la izquierda, el lago a la derecha.
          DsTransferTemplate(
            key: const ValueKey('town-edit-release-grid'),
            keyPrefix: 'town-edit-release',
            leftTitle: s.t('ui.town.edit.your_bag'),
            rightTitle: s.t('ui.town.edit.in_lake'),
            left: [
              for (final f in fish)
                DsTransferItem(
                  id: f.id,
                  icon: LifeIcon(f.id, LifeIconKind.pescado,
                      size: LifeItemGrid.iconSize),
                  name: f.text,
                  border: fishRarityColor(f.rarity),
                  count: p?.life.count(f.id) ?? 0,
                  tag: f.rarity.name,
                  info: s.t('ui.town.edit.fish_info',
                      {'rarity': f.rarity.label, 'n': b.stock[f.id] ?? 0}),
                ),
            ],
            right: [
              for (final en in b.stock.entries)
                if (kFish[en.key] case final f?)
                  DsTransferItem(
                    id: f.id,
                    icon: LifeIcon(f.id, LifeIconKind.pescado,
                        size: LifeItemGrid.iconSize),
                    name: f.text,
                    border: fishRarityColor(f.rarity),
                    count: en.value,
                    tag: f.rarity.name,
                    info: en.value >= 2
                        ? s.t('ui.town.edit.breeds')
                        : s.t('ui.town.edit.release_more'),
                  ),
            ],
            filters: [
              DsTransferFilter(s.t('ui.town.edit.all'), null),
              for (final r in FishRarity.values)
                DsTransferFilter(r.label.toUpperCase(), r.name),
            ],
            searchHint: s.t('ui.town.edit.search_fish'),
            quantities: const [1],
            gridHeight: 180,
            allowRightToLeft: false,
            leftEmpty: s.t('ui.town.edit.bag_empty'),
            rightEmpty: s.t('ui.town.edit.lake_empty'),
            canMove: (_, id) =>
                b.stockTotal >= cap ? s.t('ui.town.edit.lake_full') : null,
            onMove: (_, id, n) => c.stockFish(id, b.id),
          ),
          SizedBox(height: DsSpace.xs),
          Align(
              alignment: Alignment.centerLeft,
              child: DsButton(s.t('ui.town.edit.back'),
                  key: const ValueKey('town-edit-back'),
                  size: DsButtonSize.compact,
                  onPressed: () => c.editStep(TownEditStep.options))),
        ]);
      case TownEditStep.confirmDelete:
        if (b == null) return null;
        final lake = b.kind == BuildKind.lago;
        final n = lake ? b.stockTotal : TownRules.seedsBack(b);
        return col([
          DsSectionHeader(b.kind == BuildKind.casa
              ? s.t('ui.town.edit.delete_house')
              : lake
                  ? s.t('ui.town.edit.delete_lake')
                  : b.kind.ranch
                      ? s.t('ui.town.edit.delete_ranch')
                      : s.t('ui.town.edit.delete_farm')),
          Text(
              b.kind == BuildKind.casa
                  ? s.t('ui.town.edit.delete_house_warn')
                  : lake
                      ? s.t('ui.town.edit.delete_lake_warn', {'n': n})
                      : b.kind.ranch
                          ? s.t('ui.town.edit.delete_ranch_warn')
                          : s.t('ui.town.edit.delete_farm_warn', {'n': n}),
              key: const ValueKey('town-edit-delete-warn'),
              style: DsText.detail()),
          SizedBox(height: DsSpace.xs),
          Row(children: [
            DsButton(s.t('ui.town.edit.delete'),
                key: const ValueKey('town-edit-delete-ok'),
                size: DsButtonSize.compact,
                kind: DsButtonKind.primary,
                onPressed: c.editRemove),
            SizedBox(width: DsSpace.xs),
            cancel(),
          ]),
        ]);
      case TownEditStep.placing:
        // Poniendo: el mapa queda libre; la ayuda va en la barra y el
        // botón CONSTRUIR del borde muestra la pieza (§ 1.2).
        return null;
      case TownEditStep.moving:
        return col([
          DsSectionHeader(s.t('ui.town.edit.move')),
          Text(c.editGhostError ?? s.t('ui.town.edit.click_map_place'),
              key: const ValueKey('town-edit-ghost'), style: DsText.detail()),
          if (c.editSelected?.kind == BuildKind.lago)
            Text(s.t('ui.town.edit.lake_merge'), style: DsText.detail()),
          SizedBox(height: DsSpace.xs),
          Align(alignment: Alignment.centerLeft, child: cancel()),
        ]);
    }
  }
}
