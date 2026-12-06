import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/data/biomes_catalog.dart';
import '../../../../game_engine/data/smithing_catalog.dart';
import '../../../../game_engine/data/trade_events_catalog.dart';
import '../../../../game_engine/models/player_profile.dart';
import '../../../../game_engine/models/session_action.dart';
import '../../../../game_engine/rules/trade_event_rules.dart';
import '../session_controller.dart';
import '../world_strings.dart';
import 'legend_reel_meter.dart';
import 'life_icon.dart';

/// Subtabs of EVENTOS (never stacked sections).
enum TradeEventsSubtab { today, orders, books }

/// OFICIOS › EVENTOS (docs/specs/trade_events.md § 17): today's trade
/// events, mastery orders and collection books, each one a grid with its
/// detail on the right. Presentational: reads the town state and sends
/// cozy ops through the controller.
class TradeEventsView extends StatefulWidget {
  const TradeEventsView(
      {super.key, required this.profile, required this.controller});

  final PlayerProfile profile;
  final SessionController controller;

  @override
  State<TradeEventsView> createState() => _TradeEventsViewState();
}

class _TradeEventsViewState extends State<TradeEventsView> {
  var _sub = TradeEventsSubtab.today;
  int _sel = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('trade-events-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsTabBar(
          tabs: [
            for (final t in TradeEventsSubtab.values)
              DsTab(context.t('ui.town.tev.tab.${t.name}'),
                  key: ValueKey('tev-sub-${t.name}')),
          ],
          index: _sub.index,
          onChanged: (i) => setState(() {
            _sub = TradeEventsSubtab.values[i];
            _sel = 0;
          }),
        ),
        SizedBox(height: DsSpace.xs),
        Expanded(child: _grid(context)),
      ],
    );
  }

  Widget _grid(BuildContext context) {
    final items = switch (_sub) {
      TradeEventsSubtab.today => _today(context),
      TradeEventsSubtab.orders => _orders(context),
      TradeEventsSubtab.books => _books(context),
    };
    final sel = items.isEmpty ? null : items[_sel.clamp(0, items.length - 1)];
    return DsGridDetailLayout(
      keyPrefix: 'tev-${_sub.name}',
      count: items.length,
      empty: Center(
          child: Text(context.t('ui.town.tev.empty.${_sub.name}'),
              style: DsText.meta())),
      cell: (ctx, i, size) => DsItemCell(
        key: ValueKey('tev-cell-${_sub.name}-$i'),
        dimension: size,
        icon: items[i].icon,
        border: items[i].border,
        count: items[i].count,
        selected: items[i] == sel,
        onTap: () => setState(() => _sel = i),
      ),
      detail: sel == null
          ? null
          : DsDetailPane(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DsInfoRow(
                      title: sel.title,
                      leading: sel.icon,
                      titleColor: DsColors.textTitle),
                  SizedBox(height: DsSpace.sm),
                  if (sel.bar != null) ...[sel.bar!, SizedBox(height: DsSpace.sm)],
                  for (final l in sel.lines)
                    Padding(
                      padding: EdgeInsets.only(bottom: DsSpace.xs),
                      child: Text(l.$1, style: l.$2 ? DsText.key() : DsText.body()),
                    ),
                  if (sel.lore != null)
                    Text(sel.lore!, style: DsText.detail()),
                ],
              ),
              actions: sel.action == null
                  ? null
                  : DsButton(sel.action!.$1,
                      key: const ValueKey('tev-action'),
                      kind: DsButtonKind.primary,
                      onPressed: sel.action!.$2),
            ),
    );
  }

  PlayerProfile get _p => widget.profile;
  TradeEventsState get _st => widget.controller.town.trade;

  void _op(CozyOp op, [String? id]) => widget.controller.tradeOp(op, id: id);

  List<_Entry> _today(BuildContext context) {
    final out = <_Entry>[];
    for (final e in _st.active) {
      final name = context.t('ui.town.tev.kind.${e.kind.name}');
      final lines = <(String, bool)>[
        (context.t('ui.town.tev.desc.${e.kind.name}'), false),
        if (e.place.isNotEmpty)
          (context.t('ui.town.tev.where', {'place': _place(e.place)}), true),
      ];
      Widget? bar;
      if (e.kind.pooled && e.maxHp > 0) {
        bar = DsBossHealthBar(
          name: name,
          hp: e.hp,
          maxHp: e.maxHp,
          width: 260,
          gates: const [2 / 3, 1 / 3],
          phaseText: context.t('ui.town.tev.phase.${e.phase.clamp(0, 2)}'),
        );
        final mine = e.contrib[_p.name] ?? 0;
        final total = e.contrib.values.fold<int>(0, (a, b) => a + b);
        lines.add((
          context.t('ui.town.tev.share',
              {'pct': total == 0 ? 0 : (mine * 100 / total).round()}),
          false
        ));
      }
      (String, VoidCallback?)? action;
      String? lore;
      DsIcon icon = DsIcon.tradeEvent;
      switch (e.kind) {
        case TradeEventKind.legend:
          icon = DsIcon.tradeLegend;
          final l = kTradeLegends[e.id];
          if (l != null) {
            lines.insert(0, (context.t('ui.town.tev.legend.${l.id}'), true));
            lines.add((context.t('ui.town.tev.raft'), true));
            lore = context.t('ui.town.tev.legend_lore.${l.id}');
            if (widget.controller.onRaft) {
              bar = Column(children: [
                bar ?? const SizedBox.shrink(),
                SizedBox(height: DsSpace.sm),
                LegendReelMeter(
                    onRound: (won) =>
                        _op(won ? CozyOp.tevReel : CozyOp.tevSlip)),
              ]);
            }
          }
        case TradeEventKind.vein || TradeEventKind.collapse:
          // Status only: the vein and the rubble are mined in the world
          // with the pick (trade_events.md § 17).
          if (e.kind == TradeEventKind.vein) icon = DsIcon.tradeVein;
          lines.add((context.t('ui.town.tev.mine_hint'), true));
        case TradeEventKind.pest:
          action = (context.t('ui.town.tev.clear'), () => _op(CozyOp.tevClear));
        case TradeEventKind.giant ||
              TradeEventKind.cross ||
              TradeEventKind.offspring:
          final done = e.got.contains(_p.name);
          action = (
            context.t(done ? 'ui.town.tev.claimed' : 'ui.town.tev.claim'),
            done ? null : () => _op(CozyOp.tevClaim, e.kind.name)
          );
        default:
      }
      out.add(_Entry(
          title: name,
          icon: DsUiIcon(icon, size: DsSizes.itemIcon),
          border: DsColors.textKey,
          lines: lines,
          bar: bar,
          lore: lore,
          action: action));
    }
    final geodes = _p.life.ore(kGeode);
    if (geodes > 0) {
      out.add(_Entry(
          title: context.t('data.materials.smith.$kGeode.name'),
          icon: const LifeIcon(kGeode, LifeIconKind.herramienta),
          border: DsColors.border,
          count: geodes,
          lines: [(context.t('ui.town.tev.geode'), false)],
          action: (
            context.t('ui.town.tev.open'),
            () => _op(CozyOp.tevGeode)
          )));
    }
    return out;
  }

  List<_Entry> _orders(BuildContext context) {
    final t = widget.controller.town;
    final z = t.openZone < 1 ? 1 : t.openZone;
    final biome = [kBosque, kRuinas, kCavernas, kGrieta, kAbismo]
        .lastWhere((b) => (kBiomeOres[b]?.tier ?? 99) <= z, orElse: () => kBosque);
    final list = TradeEventRules.orders(t.sky.seed, t.sky.day, biome);
    return [
      for (var i = 0; i < list.length; i++)
        () {
          final o = list[i];
          final done =
              _st.orders.contains(TradeEventRules.orderKey(i, _p.name));
          final isMat = kSmithMaterials.containsKey(o.item);
          final have = isMat ? _p.life.ore(o.item) : _p.life.count(o.item);
          final name = isMat
              ? context.t('data.materials.smith.${o.item}.name')
              : context.t('data.materials.fish.${o.item}.name');
          return _Entry(
              title: name,
              icon: LifeIcon(o.item,
                  isMat ? LifeIconKind.herramienta : LifeIconKind.pescado),
              border: done ? DsColors.border : DsColors.textKey,
              count: o.qty,
              lines: [
                (context.t('ui.town.tev.order_need',
                    {'n': o.qty, 'have': have}), true),
                (context.t('ui.town.tev.order_pay', {'n': o.credits}), false),
                (context.t('ui.town.tev.order_level'), false),
              ],
              action: (
                context.t(done ? 'ui.town.tev.delivered' : 'ui.town.tev.deliver'),
                done || have < o.qty ? null : () => _op(CozyOp.tevOrder, '$i')
              ));
        }(),
    ];
  }

  List<_Entry> _books(BuildContext context) {
    final tr = _p.life.trophies;
    return [
      for (final b in kTradeBooks.keys)
        _Entry(
          title: context.t('ui.town.tev.book.$b'),
          icon: DsUiIcon(
              b == 'legends'
                  ? DsIcon.tradeLegend
                  : b == 'gems'
                      ? DsIcon.tradeVein
                      : DsIcon.tradeEvent,
              size: DsSizes.itemIcon),
          border: TradeEventRules.bookDone(tr, b)
              ? DsColors.textKey
              : DsColors.border,
          lines: [
            (
              context.t('ui.town.tev.pages', {
                'n': TradeEventRules.bookPages(tr, b),
                'total': kTradeBooks[b]!.length
              }),
              true
            ),
          ],
          action: (
            context.t(tr.contains(TradeEventRules.bookKey(b))
                ? 'ui.town.tev.claimed'
                : 'ui.town.tev.claim'),
            TradeEventRules.canClaimBook(tr, b)
                ? () => _op(CozyOp.tevBook, b)
                : null
          ),
        ),
    ];
  }

  String _place(String p) {
    final m = p.split(':');
    final b = m.length > 1 ? m[1] : p;
    return context.t('ui.town.tev.biome.$b');
  }
}

class _Entry {
  _Entry(
      {required this.title,
      required this.icon,
      required this.border,
      this.count,
      this.lines = const [],
      this.bar,
      this.lore,
      this.action});
  final String title;
  final Widget icon;
  final Color border;
  final int? count;
  final List<(String, bool)> lines;
  final Widget? bar;
  final String? lore;
  final (String, VoidCallback?)? action;
}
