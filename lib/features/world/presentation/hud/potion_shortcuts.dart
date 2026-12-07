import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/settings/game_settings.dart';
import '../../../../core/settings/settings_providers.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/models/battle_command.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/models/loot.dart' show StackKind;
import '../../../../game_engine/data/mine_catalog.dart' show kMineTorch;
import '../../../../game_engine/data/farming_catalog.dart' show kCrops;
import '../../../inventory/domain/item_names.dart';
import '../../../inventory/presentation/item_widgets.dart' as inv;
import '../../../inventory/presentation/item_widgets.dart' show iconForStack;
import '../panels/life_icon.dart';
import '../session_controller.dart';
import '../world_strings.dart';

/// Quick bar 1–8 of the World HUD (ux_journey.md § 4, decision 10):
/// eight [QuickSlot]s, freely rearranged by dragging one slot onto
/// another (swap; the order is saved in the settings). By default 1 and 2
/// are the potions (with their count). The wandering flame has its own
/// fixed L slot before the bar. Disabled slots are grey with the reason.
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

    void put(int to, String id) => ref
        .read(gameSettingsProvider.notifier)
        .update(ref.read(gameSettingsProvider).copyWith(
            quickBar: [for (var i = 0; i < bar.length; i++) i == to ? id : bar[i]]));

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
      final keyLabel = '${i + 1}';
      final why = id.isEmpty ? null : controller.quickBlock(i);
      Widget? icon;
      String? count;
      String tip;
      var selected = false;
      Key key = ValueKey('hud-quick-$i');
      switch (id) {
        case 'potion' || 'ether' || 'aether':
          final (item, stack) = switch (id) {
            'potion' => (BattleItem.potion, StackKind.potion),
            'ether' => (BattleItem.ether, StackKind.ether),
            _ => (BattleItem.aether, StackKind.aether),
          };
          final (k, accent) = iconForStack(stack);
          icon = inv.PixelIcon(k, accent: accent, size: size, procKey: k);
          count = '×${prof.itemCount(item)}';
          tip = context.t('ui.world.hud.use_item', {
            'item': switch (item) {
              BattleItem.potion => context.t('ui.world.hud.potion.hp'),
              BattleItem.ether => context.t('ui.world.hud.potion.mp'),
              BattleItem.aether => stack.label,
            }
          });
          key = ValueKey('hud-use-${item.name}');
        case final s when s.startsWith('seed:'):
          final seed = s.substring(5);
          icon = LifeIcon('semilla_$seed', LifeIconKind.semilla, size: size);
          count = '×${prof.life.farm.seeds[seed] ?? 0}';
          tip = context.t('ui.world.hud.quick.seed',
              {'name': kCrops[seed]?.seedText ?? seed});
        case final s when s.startsWith('tool:'):
          final tool = s.substring(5);
          icon = LifeIcon(tool, LifeIconKind.herramienta, size: size);
          tip = context.t('ui.world.hud.quick.tool');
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
      // A slot dragged onto another swaps them; an item dragged from
      // INVENTARIO (potions, seeds, tools) takes the slot (decision 10).
      return DragTarget<Object>(
        onWillAcceptWithDetails: (d) =>
            d.data is _SlotDrag ||
            (d.data is QuickBarDrag && isQuickBarId((d.data as QuickBarDrag).id)),
        onAcceptWithDetails: (d) => switch (d.data) {
          _SlotDrag(:final from) => swap(from, i),
          QuickBarDrag(:final id) => put(i, id),
          _ => null,
        },
        builder: (context, cand, _) => id.isEmpty
            ? q
            : Draggable<Object>(
                data: _SlotDrag(i),
                feedback: Opacity(opacity: 0.8, child: q),
                childWhenDragging: Opacity(opacity: 0.3, child: q),
                child: q,
              ),
      );
    }

    // The wandering flame: its own fixed L slot, apart from 1–8.
    final wispWhy = controller.wispBlock();
    final flame = QuickSlot(
      key: const ValueKey('hud-flame'),
      keyLabel: 'L',
      icon: LifeIcon(kMineTorch, LifeIconKind.herramienta, size: size),
      selected: on,
      tip: wispWhy != null
          ? context.t(wispWhy)
          : context.t(on ? 'ui.world.hud.flame.off' : 'ui.world.hud.flame.on'),
      onPressed: wispWhy != null ? null : controller.toggleWisp,
    );

    return Row(
      key: const ValueKey('hud-potions'),
      mainAxisSize: MainAxisSize.min,
      children: [
        flame,
        SizedBox(width: DsSpace.md),
        for (var i = 0; i < bar.length; i++) ...[
          if (i > 0) SizedBox(width: DsSpace.xs),
          slot(i),
        ],
      ],
    );
  }
}

/// A quick bar slot being dragged onto another one (swap).
class _SlotDrag {
  const _SlotDrag(this.from);
  final int from;
}
