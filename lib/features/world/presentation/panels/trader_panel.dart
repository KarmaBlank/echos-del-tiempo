import '../../../inventory/domain/item_names.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/catalog_text.dart';
import '../../../../game_engine/rules/bait_rules.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/rules/trade_event_rules.dart';
import '../../../../app/theme/panel_frame.dart';
import '../../../../game_engine/data/fishing_catalog.dart';
import '../../../../game_engine/data/mine_catalog.dart';
import '../../../../game_engine/data/smithing_catalog.dart';
import '../../../../game_engine/rules/cooking_rules.dart' show parseMealKey;
import '../../../../game_engine/models/player_profile.dart';
import '../../../../game_engine/rules/meal_price_rules.dart';
import '../../../../game_engine/rules/mining_rules.dart';
import '../../../../game_engine/rules/farming_rules.dart';
import '../../../../game_engine/rules/fishing_rules.dart';
import '../../domain/town_names.dart';
import 'bait_text.dart';
import '../../../../game_engine/rules/life_time_rules.dart';
import '../../../../game_engine/rules/weather_rules.dart';
import '../session_controller.dart';
import '../session_view.dart';
import 'life_icon.dart';
import 'life_item_grid.dart';
import 'ranch_shop_rows.dart';
import 'world_event_cells.dart' show eventSaleText;
import 'seed_text.dart';
import 'fishing_widgets.dart' show fishRarityColor;
import 'buy_qty_buttons.dart';
import 'cooking_view.dart' show mealQualityColor, mealTierName;
import '../world_strings.dart';

/// Puesto del AGROPECUARIO (fishing.md § 5, v0.23.2): solo consumibles e
/// insumos (las herramientas, en el TALLER DE OFICIOS desde v0.48.5).
/// Primero COMPRAR o
/// VENDER, después PESCA o CULTIVO. Buscador y filtro por tipo siempre a
/// la vista; "Cobrar en" (oro o materiales) solo al VENDER.
class TraderPanel extends StatefulWidget {
  const TraderPanel(
      {super.key,
      required this.view,
      required this.controller,
      this.tab = 0,
      this.mode = 0});

  final SessionView view;
  final SessionController controller;

  /// Pestaña inicial: 0 PESCA, 1 CULTIVO.
  final int tab;

  /// Modo inicial: 0 COMPRAR, 1 VENDER.
  final int mode;

  @override
  State<TraderPanel> createState() => _TraderPanelState();
}

class _TraderPanelState extends State<TraderPanel> {
  bool _materials = false;
  late int _tab = widget.tab;
  late int _mode = widget.mode;
  String _query = '';
  String? _kind;
  String? _biome;
  GrowBucket? _grow;

  /// Categorías de cada vista, en orden (nunca se mezclan).
  /// Label of a filter kind (`null`: all).
  String _kindLabel(String? k) => context.t(switch (k) {
        'cañas' => 'ui.town.trader.kind.rods',
        'cebos' => 'ui.town.trader.kind.baits',
        'semillas' => 'ui.town.trader.kind.seeds',
        'abonos' => 'ui.town.trader.kind.ferts',
        'azadas' => 'ui.town.trader.kind.hoes',
        'regaderas' => 'ui.town.trader.kind.cans',
        'peces' => 'ui.town.trader.kind.fish',
        'basura' => 'ui.town.trader.kind.junk',
        'legendarios' => 'ui.town.trader.kind.legendary',
        'cultivos' => 'ui.town.trader.kind.crops',
        'meals' => 'ui.town.trader.kind.meals',
        'mine_tools' => 'ui.town.trader.kind.mine_tools',
        'mine_supplies' => 'ui.town.trader.kind.mine_supplies',
        'mine_goods' => 'ui.town.trader.kind.mine_goods',
        'hay' => 'ui.town.trader.kind.hay',
        'ranch_tools' => 'ui.town.trader.kind.ranch_tools',
        'ranch_homes' => 'ui.town.trader.kind.ranch_homes',
        'animal_goods' => 'ui.town.trader.kind.animal_goods',
        _ => 'ui.town.trader.kind.all',
      });

  List<String> get _kinds => switch ((_mode, _tab)) {
        // Tools are sold at the crafts workshop (town_loop.md § 2.1,
        // v0.48.5): the farm shop only sells consumables and inputs.
        // GRANJA (animals.md § 4.1, § 8).
        (_, 3) => _mode == 0 ? kRanchBuyKinds : kRanchSellKinds,
        (_, 2) => _mode == 0
            ? const ['mine_supplies']
            : const ['mine_goods'],
        (0, 0) => const ['cebos'],
        (0, _) => const ['semillas', 'abonos'],
        (_, 0) => const ['peces', 'basura', 'legendarios'],
        _ => const ['cultivos', 'meals', 'legendarios'],
      };

  SessionController get c => widget.controller;

  /// Fair day (trade_events.md § 10): normal sales pay more.
  bool get _fairDay => TradeEventRules.fairMult(c.town.trade) > 1;
  int _fair(int n) => (n * TradeEventRules.fairMult(c.town.trade)).round();

  @override
  Widget build(BuildContext context) {
    final p = widget.view.me?.profile;
    final fishSellAll = p != null &&
        p.life.bag.keys.any((k) => kFish[k]?.rarity != FishRarity.legendario);
    final cropSellAll = p != null &&
        p.life.farm.crops.keys
            .any((k) => parseCropKey(k)?.$1.rarity != FishRarity.legendario);
    return PanelFrame(
      key: const ValueKey('panel-trader'),
      title: context.t('ui.town.trader.title'),
      width: 760,
      fill: true,
      onClose: c.closePanel,
      actions: [
        if (_mode == 1 && _tab < 2)
          PanelButton(context.t('ui.town.trader.sell_all'),
              key: const ValueKey('trade-sell-all'),
              onPressed: (_tab == 0 ? fishSellAll : cropSellAll)
                  ? () => _tab == 0
                      ? c.sellFish(materials: _materials)
                      : c.sellCrop(null, materials: _materials)
                  : null),
        if (_mode == 1 && _tab == 3)
          PanelButton(context.t('ui.town.trader.sell_all'),
              key: const ValueKey('trade-sell-all'),
              onPressed: (p?.life.farm.goods.isNotEmpty ?? false)
                  ? () => c.sellGoods()
                  : null),
        PanelButton(context.t('ui.town.trader.close'),
            key: const ValueKey('trade-close'), onPressed: c.closePanel),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (eventSaleText(context, c.town.events) case final sale?) ...[
            Text(sale,
                key: const ValueKey('trade-event-sale'),
                softWrap: true,
                style: DsText.detail(DsColors.success)),
            SizedBox(height: DsSpace.xs),
          ],
          DsTabBar(
            tabs: [
              DsTab(context.t('ui.town.trader.buy'), key: const ValueKey('trade-mode-buy')),
              DsTab(context.t('ui.town.trader.sell'), key: const ValueKey('trade-mode-sell')),
            ],
            index: _mode,
            onChanged: (i) => setState(() {
              _mode = i;
              _kind = null;
            }),
          ),
          SizedBox(height: DsSpace.xs),
          DsTabBar(
            tabs: [
              DsTab(context.t('ui.town.trader.tab_fishing'), key: const ValueKey('trade-tab-pesca')),
              DsTab(context.t('ui.town.trader.tab_crops'), key: const ValueKey('trade-tab-cultivo')),
              DsTab(context.t('ui.town.trader.tab_mining'), key: const ValueKey('trade-tab-mina')),
              DsTab(context.t('ui.town.trader.tab_ranch'), key: const ValueKey('trade-tab-granja')),
            ],
            index: _tab,
            onChanged: (i) => setState(() {
              _tab = i;
              _kind = null;
            }),
          ),
          SizedBox(height: DsSpace.sm),
          Row(children: [
            DsSearchField(
                key: const ValueKey('trade-search'),
                hint: context.t('ui.town.trader.search'),
                onChanged: (v) => setState(() => _query = v)),
            const Spacer(),
            DsGoldText(context.t('ui.town.trader.gold', {'n': p?.credits ?? 0}),
                key: const ValueKey('trade-gold-have'), style: DsText.detail()),
          ]),
          SizedBox(height: DsSpace.xs),
          // Categorías (filtro): nunca se mezclan en la lista.
          Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
            for (final k in [null, ..._kinds])
              DsButton(_kindLabel(k),
                  key: ValueKey('trade-filter-${k ?? 'todo'}'),
                  size: DsButtonSize.compact,
                  selected: _kind == k,
                  onPressed: () => setState(() => _kind = k)),
          ]),
          if (_seedFilters) ...[
            SizedBox(height: DsSpace.xs),
            _seedFilterRow(),
          ],
          if (_mode == 1 && _tab < 2) ...[
            SizedBox(height: DsSpace.xs),
            Row(children: [
              Text(context.t('ui.town.trader.charge_in'), style: DsText.subtitle()),
              SizedBox(width: DsSpace.sm),
              DsButton(context.t('ui.town.trader.gold_button'),
                  key: const ValueKey('trade-gold'),
                  size: DsButtonSize.compact,
                  selected: !_materials,
                  onPressed: () => setState(() => _materials = false)),
              SizedBox(width: DsSpace.xs),
              DsButton(context.t('ui.town.trader.materials'),
                  key: const ValueKey('trade-mats'),
                  size: DsButtonSize.compact,
                  selected: _materials,
                  onPressed: () => setState(() => _materials = true)),
            ]),
            DsGoldText(
                _materials
                    ? context.t('ui.town.trader.materials_note', {
                        'pct': ((FishingRules.t.d('matRate') - 1) * 100).round(),
                        'gold': FishingRules.t.i('matValue')
                      })
                    : context.t('ui.town.trader.sell_all_note'),
                style: DsText.detail()),
          ],
          SizedBox(height: DsSpace.sm),
          // Grilla de casillas con el detalle de la elegida (v0.24.4).
          Expanded(
            child: LifeItemGrid(
              key: ValueKey('trade-grid-$_mode-$_tab'),
              groups: _visible(switch (_tab) {
                0 => _fishing(),
                1 => _farming(),
                2 => _mining(),
                _ => [
                    for (final r in ranchShopRows(context, c, p, c.town,
                        icon: _icon))
                      _Row(r.kind, r.cell, sell: r.sell)
                  ],
              }),
              empty: _query.isNotEmpty || _kind != null
                  ? context.t('ui.town.trader.no_match')
                  : _mode == 1
                      ? (_tab == 0
                          ? context.t('ui.town.trader.no_fish')
                          : _tab == 3
                              ? context.t('ui.town.trader.no_goods')
                              : context.t('ui.town.trader.no_crops'))
                      : context.t('ui.town.trader.nothing_to_buy'),
              emptyKey:
                  ValueKey(_tab == 0 ? 'trade-empty' : 'trade-crop-empty'),
            ),
          ),
        ],
      ),
    );
  }

  /// Seed filters (biome, grow time) only on BUY › CROPS › SEEDS.
  bool get _seedFilters => _mode == 0 && _tab == 1 && _kind == 'semillas';

  /// Biomes of the seeds on sale, in catalog order.
  static List<String> get _seedBiomes => {
        for (final s in kCrops.values)
          if (s.seedPrice > 0) s.biome
      }.toList();

  /// One row of filter chips: biome, then grow time (never stacked).
  Widget _seedFilterRow() => Wrap(
        spacing: DsSpace.xs,
        runSpacing: DsSpace.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(context.t('ui.town.trader.biome'), style: DsText.detail()),
          DsButton(context.t('ui.town.trader.kind.all'),
              key: const ValueKey('trade-biome-all'),
              size: DsButtonSize.compact,
              selected: _biome == null,
              onPressed: () => setState(() => _biome = null)),
          for (final b in _seedBiomes)
            DsButton(lifeBiomeLabel(context, b).toUpperCase(),
                key: ValueKey('trade-biome-$b'),
                size: DsButtonSize.compact,
                selected: _biome == b,
                onPressed: () => setState(() => _biome = b)),
          SizedBox(width: DsSpace.sm),
          Text(context.t('ui.town.trader.grow_time'), style: DsText.detail()),
          DsButton(context.t('ui.town.trader.kind.all'),
              key: const ValueKey('trade-grow-all'),
              size: DsButtonSize.compact,
              selected: _grow == null,
              onPressed: () => setState(() => _grow = null)),
          for (final g in GrowBucket.values)
            DsButton(g.label(context),
                key: ValueKey('trade-grow-${g.name}'),
                size: DsButtonSize.compact,
                selected: _grow == g,
                onPressed: () => setState(() => _grow = g)),
        ],
      );

  /// Cells of the current mode that pass the search and the filters, in
  /// one inventory grid (kind order; seeds sorted by grow time).
  List<LifeItemGroup> _visible(List<_Row> rows) {
    final q = _query.toLowerCase();
    bool seedOk(_Row r) =>
        r.seed == null ||
        !_seedFilters ||
        ((_biome == null || r.seed!.biome == _biome) &&
            (_grow == null || GrowBucket.of(r.seed!) == _grow));
    return [
      LifeItemGroup(null, [
        for (final k in _kinds)
          if (_kind == null || _kind == k)
            for (final r in rows)
              if (r.sell == (_mode == 1) &&
                  r.kind == k &&
                  seedOk(r) &&
                  (q.isEmpty || r.cell.search.toLowerCase().contains(q)))
                r.cell
      ]),
    ];
  }

  static const _icon = LifeItemGrid.iconSize;

  /// Botón CANJEAR de un legendario.
  Widget _swap(
          String key, VoidCallback onPressed, int cristales, int prismas) =>
      DsButton(context.t('ui.town.trader.swap'),
          key: ValueKey(key),
          size: DsButtonSize.compact,
          tooltip: context.t('ui.town.trader.swap_tip', {'crystals': cristales, 'prisms': prismas}),
          onPressed: onPressed);

  // ---------------- PESCA ----------------

  List<_Row> _fishing() {
    final p = widget.view.me?.profile;
    final bag = p?.life.bag ?? const <String, int>{};
    final t = FishingRules.t;
    final species = [
      for (final f in kFish.values)
        if ((bag[f.id] ?? 0) > 0) f
    ];
    return [
      // Cebos (fishing.md § 14.4).
      for (final b in kBaits.values)
        _Row(
            'cebos',
            LifeItemCellData(
              id: 'trade-bait-${b.id}',
              icon: LifeIcon('cebo_${b.id}', LifeIconKind.pescado, size: _icon),
              border: fishRarityColor(b.rarity),
              search: CatalogText.of(baitNameKey(b.id), b.name),
              count: (p?.life.baitCount(b.id) ?? 0) > 0
                  ? p!.life.baitCount(b.id)
                  : null,
              caption: context.t('ui.town.trader.price_short',
                  {'n': BaitRules.price(b.id)}),
              detail: LifeItemDetail(
                itemId: b.id,
                name: CatalogText.of(baitNameKey(b.id), b.name),
                nameColor: fishRarityColor(b.rarity),
                tags: [
                  (context.t('ui.town.trader.tag_bait'), DsColors.textSecondary),
                  (b.rarity.text.toUpperCase(), fishRarityColor(b.rarity)),
                ],
                lines: [
                  ...baitLines(context, b.id),
                  context.t('ui.town.trader.have',
                      {'n': p?.life.baitCount(b.id) ?? 0}),
                  context.t('ui.town.trader.price_each',
                      {'n': BaitRules.price(b.id)}),
                ],
                actions: [
                  ...buyQtyButtons(context,
                      keyOf: (q) => 'trade-bait-buy$q-${b.id}',
                      price: BaitRules.price(b.id),
                      gold: p?.credits ?? 0,
                      onBuy: (q) => c.buyBait(b.id, q)),
                ],
              ),
            )),
      for (final f in species)
        _Row(
            f.biome == kWaterJunkBiome
                ? 'basura'
                : f.rarity == FishRarity.legendario
                    ? 'legendarios'
                    : 'peces',
            sell: true,
            LifeItemCellData(
              id: 'trade-row-${f.id}',
              icon: LifeIcon(
                  f.id,
                  f.biome == kWaterJunkBiome
                      ? LifeIconKind.basura
                      : LifeIconKind.pescado,
                  size: _icon),
              border: fishRarityColor(f.rarity),
              search: f.text,
              count: bag[f.id],
              caption: context.t('ui.town.trader.price_short', {'n': _fair(f.price)}),
              detail: LifeItemDetail(
                itemId: f.id,
                name: f.text,
                nameColor: fishRarityColor(f.rarity),
                tags: [
                  (
                    f.biome == kWaterJunkBiome ? context.t('ui.town.trader.tag_junk') : context.t('ui.town.trader.tag_fish'),
                    DsColors.textSecondary
                  ),
                  (f.rarity.label.toUpperCase(), fishRarityColor(f.rarity)),
                ],
                lines: [
                  context.t('ui.town.trader.have', {'n': bag[f.id]}),
                  context.t('ui.town.trader.worth_each', {'n': _fair(f.price)}),
                  if (_fairDay) context.t('ui.town.trader.fair'),
                ],
                actions: [
                  if (f.rarity == FishRarity.legendario)
                    _swap('trade-swap-${f.id}', () => c.exchangeFish(f.id),
                        t.i('legendCristales'), t.i('legendPrismas')),
                  DsButton(context.t('ui.town.trader.sell'),
                      key: ValueKey('trade-sell-${f.id}'),
                      size: DsButtonSize.compact,
                      onPressed: () =>
                          c.sellFish(species: f.id, materials: _materials)),
                ],
              ),
            )),
    ];
  }

  // ---------------- CULTIVO ----------------

  List<_Row> _farming() {
    final p = widget.view.me?.profile;
    final f = p?.life.farm;
    final gold = p?.credits ?? 0;
    final t = FarmingRules.t;
    final seeds = [
      for (final s in kCrops.values)
        if (s.seedPrice > 0) s
    ]..sort((a, b) => a.growSec.compareTo(b.growSec));
    final crops = [
      for (final e in (f?.crops ?? const <String, int>{}).entries)
        if (parseCropKey(e.key) case final pc?) (e.key, pc.$1, pc.$2, e.value)
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [
      for (final s in seeds)
        _Row(
            'semillas',
            seed: s,
            LifeItemCellData(
              id: 'trade-seed-${s.id}',
              icon: LifeIcon('semilla_${s.id}', LifeIconKind.semilla,
                  size: _icon),
              border: fishRarityColor(s.rarity),
              search: s.seedText,
              count: (f?.seedCount(s.id) ?? 0) > 0 ? f!.seedCount(s.id) : null,
              caption: context.t('ui.town.trader.price_short', {'n': s.seedPrice}),
              detail: LifeItemDetail(
                itemId: 'semilla_${s.id}',
                name: s.seedText,
                nameColor: fishRarityColor(s.rarity),
                tags: [
                  (context.t('ui.town.trader.tag_seed'), DsColors.textSecondary),
                  (s.rarity.label.toUpperCase(), fishRarityColor(s.rarity)),
                ],
                lines: [
                  ...seedInfoLines(context, s),
                  context.t('ui.town.trader.have', {'n': f?.seedCount(s.id) ?? 0}),
                  context.t('ui.town.trader.price_each', {'n': s.seedPrice}),
                ],
                actions: [
                  ...buyQtyButtons(context,
                      keyOf: (q) => 'trade-seed-buy${q == 1 ? '' : q}-${s.id}',
                      price: s.seedPrice,
                      gold: gold,
                      onBuy: (q) => c.buySeed(s.id, q)),
                ],
              ),
            )),
      for (final d in kFertilizers.values.where((f) => f.price > 0))
        _Row(
            'abonos',
            LifeItemCellData(
              id: 'trade-fert-${d.id}',
              icon: LifeIcon(d.id, LifeIconKind.semilla, size: _icon),
              border: fishRarityColor(d.rarity),
              search: d.name,
              count: (f?.fertCount(d.id) ?? 0) > 0 ? f!.fertCount(d.id) : null,
              caption: context.t('ui.town.trader.price_short', {'n': d.price}),
              detail: LifeItemDetail(
                itemId: d.id,
                name: d.name,
                nameColor: fishRarityColor(d.rarity),
                tags: [
                  (context.t('ui.town.trader.tag_fert'), DsColors.textSecondary),
                  (d.rarity.label.toUpperCase(), fishRarityColor(d.rarity)),
                ],
                lines: [
                  context.t('ui.town.trader.fert_bias', {'n': t.d('fert${d.key}Bias')}),
                  context.t('ui.town.trader.fert_speed', {'n': t.d('fert${d.key}Speed')}),
                  context.t('ui.town.trader.have', {'n': f?.fertCount(d.id) ?? 0}),
                  context.t('ui.town.trader.price', {'n': d.price}),
                ],
                description: context.t('ui.town.trader.fert_desc'),
                actions: [
                  ...buyQtyButtons(context,
                      keyOf: (q) => 'trade-fert-buy$q-${d.id}',
                      price: d.price,
                      gold: gold,
                      onBuy: (q) => c.buyFert(d.id, q)),
                ],
              ),
            )),
      for (final (key, crop, quality, n) in crops)
        _Row(
            crop.rarity == FishRarity.legendario ? 'legendarios' : 'cultivos',
            sell: true,
            LifeItemCellData(
              id: 'trade-crop-$key',
              icon: LifeIcon('cosecha_${crop.id}', LifeIconKind.cosecha,
                  size: _icon),
              border: fishRarityColor(crop.rarity),
              search: crop.text,
              count: n,
              caption:
                  context.t('ui.town.trader.price_short', {'n': _fair(p == null ? crop.price : FarmingRules.unitPrice(p, crop, quality, WeatherRules.season(c.town.sky.day)))}),
              detail: LifeItemDetail(
                itemId: crop.id,
                name: crop.text,
                nameColor: fishRarityColor(crop.rarity),
                tags: [
                  (context.t('ui.town.trader.tag_crop'), DsColors.textSecondary),
                  (
                    context.t('ui.town.trader.tag_quality', {'q': quality.label.toUpperCase()}),
                    DsColors.textSecondary
                  ),
                ],
                lines: [
                  context.t('ui.town.trader.have', {'n': n}),
                  context.t('ui.town.trader.worth_each', {'n': _fair(p == null ? crop.price : FarmingRules.unitPrice(p, crop, quality, WeatherRules.season(c.town.sky.day)))}),
                  if (_fairDay) context.t('ui.town.trader.fair'),
                  if (LifeTimeRules.cropSeasonal(
                      crop.id, WeatherRules.season(c.town.sky.day)))
                    context.t('ui.town.trader.in_season', {
                      'n': ((FarmingRules.t.d('seasonPriceMult') - 1) * 100)
                          .round()
                    }),
                ],
                actions: [
                  if (crop.rarity == FishRarity.legendario)
                    _swap('trade-crop-swap-$key', () => c.exchangeCrop(key),
                        t.i('legendCristales'), t.i('legendPrismas')),
                  DsButton(context.t('ui.town.trader.sell'),
                      key: ValueKey('trade-crop-sell-$key'),
                      size: DsButtonSize.compact,
                      onPressed: () => c.sellCrop(key, materials: _materials)),
                ],
              ),
            )),
      if (p != null) ..._meals(p),
    ];
  }

  /// Cooked meals (farming.md § 19.4): always for gold, by amount.
  List<_Row> _meals(PlayerProfile p) {
    final season = WeatherRules.season(c.town.sky.day);
    return [
      for (final MapEntry(:key, value: n) in p.life.farm.meals.entries)
        if (parseMealKey(key) case (final m, final q)?)
          if (n > 0)
            if (MealPriceRules.unit(p, m, q, season) case final price)
              _Row(
                  'meals',
                  sell: true,
                  LifeItemCellData(
                    id: 'trade-meal-$key',
                    icon: LifeIcon('comida_${m.id}', LifeIconKind.cosecha,
                        size: _icon),
                    border: mealQualityColor(q),
                    search: m.text,
                    count: n,
                    caption: context
                        .t('ui.town.trader.price_short', {'n': price}),
                    detail: LifeItemDetail(
                      itemId: m.id,
                      name: mealTierName(m, q),
                      nameColor: mealQualityColor(q),
                      tags: [
                        (
                          context.t('ui.town.trader.kind.meals'),
                          DsColors.textSecondary
                        ),
                      ],
                      lines: [
                        context.t('ui.town.trader.have', {'n': n}),
                        context.t('ui.town.trader.worth_each', {'n': price}),
                        context.t('ui.town.trader.meal_note'),
                      ],
                      actions: [
                        for (final k in {...kBuyQtys.where((k) => k < n), n})
                          DsButton(
                              context.t('ui.town.trader.sell_qty',
                                  {'qty': k, 'n': price * k}),
                              key: ValueKey('trade-meal-sell$k-$key'),
                              size: DsButtonSize.compact,
                              onPressed: () => c.sellMeal(key, k)),
                      ],
                    ),
                  )),
    ];
  }

  // ---------------- MINERÍA (mining_smithing.md § 1.6, § 2.2) ----------------

  List<_Row> _mining() {
    final p = widget.view.me?.profile;
    final gold = p?.credits ?? 0;
    int have(String id) => p?.life.ore(id) ?? 0;
    String name(String id) =>
        context.t('data.materials.smith.$id.name');
    final buy = [
      for (final id in kMineSupplies) (id, 'mine_supplies'),
    ];
    return [
      for (final (id, kind) in buy)
        _Row(
            kind,
            LifeItemCellData(
              id: 'trade-mine-$id',
              icon: LifeIcon(id, LifeIconKind.herramienta, size: _icon),
              border: DsColors.border,
              search: name(id),
              count: have(id) > 0 ? have(id) : null,
              caption: mineTool(id) != null && have(id) > 0
                  ? context.t('ui.town.trader.owned')
                  : context.t('ui.town.trader.price_short',
                      {'n': MiningRules.price(id)}),
              detail: LifeItemDetail(
                itemId: id,
                name: name(id),
                nameColor: DsColors.textPrimary,
                tags: [
                  (_kindLabel(kind), DsColors.textSecondary),
                ],
                lines: [
                  context.t('ui.town.trader.have', {'n': have(id)}),
                  context.t('ui.town.trader.price', {'n': MiningRules.price(id)}),
                ],
                actions: [
                  ...buyQtyButtons(context,
                      keyOf: (q) => 'trade-mine-buy$q-$id',
                      price: MiningRules.price(id),
                      gold: gold,
                      room: MiningRules.t.i('stackCap') - have(id),
                      onBuy: (q) => c.buyMine(id, q)),
                ],
              ),
            )),
      for (final d in kSmithMaterials.values)
        if (have(d.id) > 0 && SmithCraftRules.sellPrice(d.id) > 0)
          _Row(
              'mine_goods',
              sell: true,
              LifeItemCellData(
                id: 'trade-mine-sell-${d.id}',
                icon: LifeIcon(d.id, LifeIconKind.herramienta, size: _icon),
                border: DsColors.border,
                search: name(d.id),
                count: have(d.id),
                caption: context.t('ui.town.trader.price_short',
                    {'n': _fair(SmithCraftRules.sellPrice(d.id))}),
                detail: LifeItemDetail(
                  itemId: d.id,
                  name: name(d.id),
                  nameColor: DsColors.textPrimary,
                  tags: [
                    (_kindLabel('mine_goods'), DsColors.textSecondary),
                  ],
                  lines: [
                    context.t('ui.town.trader.have', {'n': have(d.id)}),
                    context.t('ui.town.trader.worth_each',
                        {'n': _fair(SmithCraftRules.sellPrice(d.id))}),
                    if (_fairDay) context.t('ui.town.trader.fair'),
                  ],
                  actions: [
                    DsButton(context.t('ui.town.trader.sell'),
                        key: ValueKey('trade-mine-sell1-${d.id}'),
                        size: DsButtonSize.compact,
                        onPressed: () => c.sellMine(d.id)),
                    DsButton(context.t('ui.town.trader.sell_all'),
                        key: ValueKey('trade-mine-sellall-${d.id}'),
                        size: DsButtonSize.compact,
                        onPressed: () => c.sellMine(d.id, have(d.id))),
                  ],
                ),
              )),
    ];
  }

}

/// Una casilla del puesto: tipo (filtro), modo y la casilla.
class _Row {
  const _Row(this.kind, this.cell, {this.sell = false, this.seed});
  final String kind;
  final LifeItemCellData cell;
  final bool sell;

  /// Seed on sale (biome and grow-time filters).
  final CropDef? seed;
}
