import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/models/world_save.dart';
import '../../../../game_engine/rules/animal_rules.dart';
import '../../../inventory/domain/item_names.dart';
import '../session_controller.dart';
import '../world_strings.dart';
import 'life_icon.dart';
import 'life_item_grid.dart';

/// Molecule: who lives in a coop / barn: total and capacity, then each
/// species with how many there are (animals.md § 4.1).
class AnimalHerd extends StatelessWidget {
  const AnimalHerd({super.key, required this.build_});
  final TownBuild build_;

  /// How many of each species live in [b], in catalog order.
  static Map<String, int> countOf(TownBuild b) => {
        for (final a in kAnimals.values)
          if (b.animals.where((x) => x.species == a.id).length case final n
              when n > 0)
            a.id: n,
      };

  @override
  Widget build(BuildContext context) {
    final b = build_;
    return Wrap(
      spacing: DsSpace.md,
      runSpacing: DsSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DsBadge(
            context.t('ui.town.ranch.add.count',
                {'n': b.animals.length, 'max': AnimalRules.homeOf(b)!.cap}),
            key: const ValueKey('animal-herd-count')),
        for (final e in countOf(b).entries)
          Row(
            key: ValueKey('animal-herd-${e.key}'),
            mainAxisSize: MainAxisSize.min,
            children: [
              LifeIcon(kAnimals[e.key]!.sprite, LifeIconKind.herramienta,
                  size: LifeItemGrid.iconSize),
              SizedBox(width: DsSpace.xs),
              Text(
                  context.t('ui.town.ranch.add.species',
                      {'name': kAnimals[e.key]!.text, 'n': e.value}),
                  style: DsText.body()),
            ],
          ),
      ],
    );
  }
}

/// Organism: AGREGAR ANIMAL to one coop / barn (animals.md § 4.1). Only
/// the species that live there; the herd above and the count on each cell
/// go up with every purchase. Used by its panel and by EDITAR PUEBLO.
class AnimalBuyView extends StatelessWidget {
  const AnimalBuyView(
      {super.key, required this.controller, required this.buildId});
  final SessionController controller;
  final String buildId;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final b = c.town.build(buildId);
    final p = c.view?.me?.profile;
    if (b == null || !b.kind.ranch) return const SizedBox.shrink();
    final gold = p?.credits ?? 0;
    final herd = AnimalHerd.countOf(b);

    LifeItemCellData cell(AnimalDef a) {
      final why = p == null
          ? null
          : AnimalRules.cannotBuy(p, c.town, a.id, home: b.id);
      final n = herd[a.id] ?? 0;
      return LifeItemCellData(
        id: 'animal-buy-${a.id}',
        icon: LifeIcon(a.sprite, LifeIconKind.herramienta,
            size: LifeItemGrid.iconSize),
        border: DsColors.border,
        search: a.text,
        count: n > 0 ? n : null,
        detail: LifeItemDetail(
          name: a.text,
          nameColor: DsColors.textTitle,
          cost: DsGold(a.price, affordable: gold >= a.price),
          tags: [
            (context.t('ui.town.ranch.add.here', {'n': n}), DsColors.success),
          ],
          lines: [
            context.t('ui.town.ranch.gives',
                {'item': a.productDef.text, 'n': a.every}),
            if (a.tool case final t?)
              context.t('ui.town.ranch.needs_tool', {'tool': t.text})
            else
              context.t('ui.town.ranch.on_floor'),
            context.t('ui.town.ranch.level', {'n': a.level}),
            if (why != null) why,
          ],
          actions: [
            DsButton(context.t('ui.town.ranch.buy'),
                key: ValueKey('animal-buy-go-${a.id}'),
                size: DsButtonSize.compact,
                kind: DsButtonKind.primary,
                tooltip: why,
                onPressed: p != null && why == null
                    ? () => c.buyAnimal(a.id, home: b.id)
                    : null),
          ],
        ),
      );
    }

    return LifeItemGrid(
      key: ValueKey('animal-buy-$buildId'),
      extra: Wrap(
        spacing: DsSpace.lg,
        runSpacing: DsSpace.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AnimalHerd(build_: b),
          DsGold(gold, key: const ValueKey('animal-buy-gold')),
        ],
      ),
      groups: [
        LifeItemGroup(null, [
          for (final a in kAnimals.values)
            if (a.home == b.kind) cell(a)
        ]),
      ],
      empty: '',
    );
  }
}
