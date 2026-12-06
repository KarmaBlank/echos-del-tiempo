import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/models/world_save.dart';
import '../../../../game_engine/rules/resident_rules.dart';
import '../session_controller.dart';
import '../session_view.dart';
import '../world_strings.dart';
import 'life_icon.dart';
import 'house_assign_panel.dart';
import 'life_item_grid.dart';

/// HABITANTES (town_editor.md § 1.2), opened from the rune fountain: who
/// lives in town, as a paged grid of portraits, with their trade, house,
/// friendship and benefit in the detail.
class ResidentsPanel extends StatelessWidget {
  const ResidentsPanel({super.key, required this.controller});
  final SessionController controller;

  /// The residents of [town] as cells; [onHouses] opens ASIGNAR CASAS
  /// for those without a house.
  static List<LifeItemCellData> cellsOf(
      BuildContext context, TownState town, VoidCallback onHouses) {
    return [
      for (final n in ResidentRules.living(town))
        () {
          final r = town.resident(n.id);
          final house = town.houseOf(n.id);
          final noFree = ResidentRules.freeHouses(town).isEmpty;
          return LifeItemCellData(
            id: 'resident-${n.id}',
            icon: LifeIcon(n.portrait, LifeIconKind.herramienta,
                size: LifeItemGrid.iconSize),
            border: house == null ? DsColors.optional : DsColors.border,
            search: n.name,
            detail: LifeItemDetail(
              name: n.name,
              nameColor: DsColors.textTitle,
              tags: [
                house == null
                    ? (
                        context.t('ui.town.residents.no_house'),
                        DsColors.optional
                      )
                    : (
                        context
                            .t('ui.town.residents.house', {'n': house.level}),
                        DsColors.success
                      ),
              ],
              lines: [
                context.t('ui.town.residents.role', {'role': n.role.label}),
                context.t('ui.town.residents.friendship', {'n': r.rep}),
                if (house == null)
                  context.t('ui.town.residents.needs_house')
                else
                  ResidentRules.benefitText(n, ResidentRules.tier(r)),
              ],
              actions: [
                if (house == null)
                  DsButton(context.t('ui.town.fountain.houses'),
                      key: ValueKey('resident-houses-${n.id}'),
                      size: DsButtonSize.compact,
                      tooltip:
                          noFree ? context.t('ui.town.houses.no_houses') : null,
                      onPressed: noFree ? null : onHouses),
              ],
            ),
          );
        }(),
    ];
  }

  /// The residents grid (HABITANTES subtab of CASAS Y HABITANTES).
  static Widget grid(BuildContext context, SessionController c,
          {VoidCallback? onHouses}) =>
      LifeItemGrid(
        paged: true,
        groups: [
          LifeItemGroup(
              null,
              cellsOf(context, c.town,
                  onHouses ?? () => c.openPanel(WorldPanel.houses))),
        ],
        empty: context.t('ui.town.residents.none'),
        emptyKey: const ValueKey('residents-none'),
      );

  /// Opens CASAS Y HABITANTES on HABITANTES (decision 8).
  @override
  Widget build(BuildContext context) =>
      HouseAssignPanel(controller: controller, residents: true);
}
