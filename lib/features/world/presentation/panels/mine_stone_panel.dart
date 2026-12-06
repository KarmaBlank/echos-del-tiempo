import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../app/theme/panel_frame.dart';
import '../../../../game_engine/rules/mine_stone_rules.dart';
import '../session_controller.dart';
import '../world_strings.dart';
import 'life_item_grid.dart';

/// The waystones of the mine one is in (mining_smithing.md § 1.1.1): a
/// cell per stone, the detail and VIAJAR on the right. The ones not
/// activated yet show as "???".
class MineStonePanel extends StatelessWidget {
  const MineStonePanel({super.key, required this.controller});
  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final here = c.nearMineStone;

    LifeItemCellData cell(int stone) {
      final on = c.mineStoneActive(stone);
      final shaft = MineStoneRules.atShaft(stone);
      final level = MineStoneRules.levelOf(stone) + 1;
      final name = on
          ? context.t(
              shaft ? 'ui.world.way.mine_shaft' : 'ui.world.way.mine_entry',
              {'level': level})
          : context.t('ui.world.way.unknown');
      final color = on ? DsColors.textTitle : DsColors.textSecondary;
      return LifeItemCellData(
        id: 'mine-stone-$stone',
        icon: Center(
            child: DsGoldText.auto(on ? '$level${shaft ? '▼' : '▲'}' : '???',
                style: DsText.body(color))),
        border: on ? DsColors.selected : DsColors.border,
        search: name,
        detail: LifeItemDetail(
          name: name,
          nameColor: color,
          tags: [
            if (stone == here)
              (context.t('ui.world.way.mine_here'), DsColors.success),
          ],
          lines: [
            if (!on) context.t('ui.world.way.mine_locked'),
          ],
          actions: [
            DsButton(context.t('ui.world.way.mine_go'),
                key: ValueKey('mine-stone-go-$stone'),
                size: DsButtonSize.compact,
                kind: DsButtonKind.primary,
                onPressed: on && stone != here && here != null
                    ? () => c.travelMineStone(stone)
                    : null),
          ],
        ),
      );
    }

    return PanelFrame(
      key: const ValueKey('panel-mine-stone'),
      title: context.t('ui.world.way.title'),
      width: 680,
      fill: true,
      onClose: c.closePanel,
      actions: [
        PanelButton(context.t('ui.world.way.close'),
            key: const ValueKey('mine-stone-close'), onPressed: c.closePanel),
      ],
      child: LifeItemGrid(
        groups: [
          LifeItemGroup(null, [for (final s in c.mineStones) cell(s)]),
        ],
        initial: here == null ? null : 'mine-stone-$here',
        empty: '',
      ),
    );
  }
}
