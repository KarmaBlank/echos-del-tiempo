import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../world_strings.dart';

/// Amounts offered when buying supplies (overworld_biomes.md § 9.1).
const kBuyQtys = [1, 5, 10];

/// BUY ×1 / ×5 / ×10 with each total price. One is grey when [gold] or
/// [room] (how many more fit) is not enough.
List<Widget> buyQtyButtons(
  BuildContext context, {
  required String Function(int qty) keyOf,
  required int price,
  required int gold,
  required void Function(int qty) onBuy,
  int? room,
}) =>
    [
      for (final q in kBuyQtys)
        DsButton(
            context.t('ui.town.trader.buy_qty', {'qty': q, 'n': price * q}),
            key: ValueKey(keyOf(q)),
            size: DsButtonSize.compact,
            onPressed: gold >= price * q && (room == null || room >= q)
                ? () => onBuy(q)
                : null),
    ];
