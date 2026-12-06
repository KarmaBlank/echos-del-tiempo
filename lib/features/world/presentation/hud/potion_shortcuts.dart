import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/settings/settings_providers.dart';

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

/// Quick bar 1–8 of the World HUD (ux_journey.md § 4, decision 10):
/// eight [QuickSlot]s, freely rearranged by dragging one slot onto
/// another (swap; the order is saved in the settings). By default 1 and 2
/// are the potions (with their count), 3 the wandering flame (also L) and
/// 4 the ULT. Disabled slots are grey with the reason.
class PotionShortcuts extends ConsumerWidget {
  const PotionShortcuts({
    super.key,
    required this.controller,
    required this.player,
  });

  final SessionController controller;
  final SessionPlayer player;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(gameSettingsProvider);
    final bar = settings.quickBar;
    controller.quickBar = bar;
    final size = QuickSlot.sizeOf(context) * 0.7;
    final prof = player.profile;
    final on = controller.wispOn;

    void swap(int from, int to) {
      if (from == to) return;
      final next = [...bar];
      final t = next[from];
      next[from] = next[to];
      next[to] = t;
      ref
          .read(gameSettingsProvider.notifier)
          .update(ref.read(gameSettingsProvider).copyWith(quickBar: next));
    }

    Widget slot(int i) {
      final id = bar[i];
      // The flame keeps its L shortcut on the label (decision 12).
      final keyLabel = id == 'flame' ? 'L' : '${i + 1}';
      final why = id.isEmpty ? null : controller.quickBlock(i);
      Widget? icon;
      String? count;
      String tip;
      var selected = false;
      Key key = ValueKey('hud-quick-$i');
      switch (id) {
        case 'potion' || 'ether':
          final item = id == 'potion' ? BattleItem.potion : BattleItem.ether;
          final (k, accent) = iconForStack(
              id == 'potion' ? StackKind.potion : StackKind.ether);
          icon = inv.PixelIcon(k, accent: accent, size: size, procKey: k);
          count = '×${id == 'potion' ? prof.potions : prof.ethers}';
          tip = context.t('ui.world.hud.use_item', {
            'item': context.t(
                id == 'potion' ? 'ui.world.hud.potion.hp' : 'ui.world.hud.potion.mp')
          });
          key = ValueKey('hud-use-${item.name}');
        case 'flame':
          icon = LifeIcon(kMineTorch, LifeIconKind.herramienta, size: size);
          selected = on;
          tip = context
              .t(on ? 'ui.world.hud.flame.off' : 'ui.world.hud.flame.on');
          key = const ValueKey('hud-flame');
        case 'ult':
          final (k, accent) = iconForStack(StackKind.prisma);
          icon = inv.PixelIcon(k, accent: accent, size: size, procKey: k);
          tip = context.t('ui.world.hud.quick.ult');
        default:
          tip = context.t('ui.world.hud.quick.empty');
      }
      final q = QuickSlot(
        key: key,
        keyLabel: keyLabel,
        icon: icon,
        count: count,
        selected: selected,
        tip: why ?? tip,
        onPressed: id.isEmpty || why != null
            ? null
            : () => controller.runQuick(i),
      );
      return DragTarget<int>(
        onAcceptWithDetails: (d) => swap(d.data, i),
        builder: (context, cand, _) => id.isEmpty
            ? q
            : Draggable<int>(
                data: i,
                feedback: Opacity(opacity: 0.8, child: q),
                childWhenDragging: Opacity(opacity: 0.3, child: q),
                child: q,
              ),
      );
    }

    return Row(
      key: const ValueKey('hud-potions'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < bar.length; i++) ...[
          if (i > 0) SizedBox(width: DsSpace.xs),
          slot(i),
        ],
      ],
    );
  }
}
