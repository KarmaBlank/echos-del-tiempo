import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/models/battle_command.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/models/loot.dart' show StackKind;
import '../../../../game_engine/data/mine_catalog.dart' show kMineTorch;
import '../../../inventory/presentation/item_widgets.dart' as inv;
import '../../../inventory/presentation/item_widgets.dart' show iconForStack;
import '../panels/life_icon.dart';
import '../session_controller.dart';
import '../world_strings.dart';

/// Atajos de pociones del HUD del mundo (exploration.md § HUD), en la
/// barra rápida como [QuickSlot]: tecla 1 (vida) y 2 (maná) con el
/// contador; desactivados con motivo ("Vida llena", "No te quedan"). Al
/// lado, la Llama errante (tecla L), seleccionada mientras alumbra.
class PotionShortcuts extends StatelessWidget {
  const PotionShortcuts({
    super.key,
    required this.controller,
    required this.player,
  });

  final SessionController controller;
  final SessionPlayer player;

  @override
  Widget build(BuildContext context) {
    final size = QuickSlot.sizeOf(context) * 0.7;
    Widget slot(BattleItem item, String key, String name, int count) {
      final why = controller.useItemBlock(item);
      final (icon, accent) = iconForStack(
          item == BattleItem.potion ? StackKind.potion : StackKind.ether);
      return QuickSlot(
        key: ValueKey('hud-use-${item.name}'),
        keyLabel: key,
        icon: inv.PixelIcon(icon, accent: accent, size: size, procKey: icon),
        count: '×$count',
        tip: why ?? context.t('ui.world.hud.use_item', {'item': name}),
        onPressed: why == null ? () => controller.useItem(item) : null,
      );
    }

    // Llama errante (lighting.md § 3.1.1): tecla L; seleccionada mientras
    // alumbra, gris con motivo si no aplica.
    final whyKey = controller.wispBlock();
    final why = whyKey == null ? null : context.t(whyKey);
    final on = controller.wispOn;
    final prof = player.profile;
    return Row(
      key: const ValueKey('hud-potions'),
      mainAxisSize: MainAxisSize.min,
      children: [
        slot(BattleItem.potion, '1', context.t('ui.world.hud.potion.hp'),
            prof.potions),
        SizedBox(width: DsSpace.xs),
        slot(BattleItem.ether, '2', context.t('ui.world.hud.potion.mp'),
            prof.ethers),
        SizedBox(width: DsSpace.xs),
        QuickSlot(
          key: const ValueKey('hud-flame'),
          keyLabel: 'L',
          icon: LifeIcon(kMineTorch, LifeIconKind.herramienta, size: size),
          selected: on,
          tip: why ??
              context.t(on ? 'ui.world.hud.flame.off' : 'ui.world.hud.flame.on'),
          onPressed: why == null ? controller.toggleWisp : null,
        ),
      ],
    );
  }
}
