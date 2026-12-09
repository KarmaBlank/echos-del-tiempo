import '../../../../core/i18n/game_text.dart';
import '../../../../core/text/plain_text.dart';
import '../../../../core/text/text_detail.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../app/theme/proto_markup.dart';
import '../../../../game_engine/data/bait_catalog.dart' show kBaits;
import '../../../../game_engine/data/cooking_catalog.dart' show kMeals;
import '../../../../game_engine/data/fishing_catalog.dart' show kRods;
import '../../../../game_engine/data/smithing_catalog.dart'
    show kSmithMaterials;
import '../../../../game_engine/models/item.dart' show CraftMaterial;
import '../../../../game_engine/models/player_profile.dart';
import '../../../../game_engine/rules/farming_rules.dart';
import '../../../../game_engine/rules/fishing_rules.dart';
import '../../../../game_engine/rules/life_tree_rules.dart';
import '../world_strings.dart';

/// Localized name of a life tree node.
String lifeNodeName(LifeTreeNode n) =>
    GameText.name('data.life_trees.node.${n.id}.name', n.name);

/// Localized name of branch [b] of [k].
String lifeBranchName(LifeSkillKind k, String b) =>
    GameText.name('data.life_trees.branch.${k.name}.$b', b.toUpperCase());

String _num(String fx, double v) => LifeFx.raw.contains(fx)
    ? (v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(2))
    : '${(v * 100).round()}';

/// Effect lines of [n] with the Balance numbers (life_trees_v2.md § 5).
List<String> lifeNodeEffects(BuildContext context, LifeTreeNode n) => [
      for (final e in n.effects.entries)
        context.t('ui.town.trades.fx.${e.key}',
            {'v': _num(e.key, LifeTreeRules.t.d(e.value))}),
    ];

String _itemName(String kind, String id) => switch (kind) {
      'mat' => GameText.name('ui.endgame.material.$id',
          CraftMaterial.values.where((m) => m.name == id).firstOrNull?.label ??
              id),
      'ore' => GameText.name(
          'data.materials.smith.$id.name', kSmithMaterials[id]?.name ?? id),
      'craft' => GameText.name('data.materials.life.$id.name', id),
      'bait' => GameText.name(
          'data.materials.bait.$id.name', kBaits[id]?.name ?? id),
      'rod' =>
        GameText.name('data.materials.rod.$id.name', kRods[id]?.name ?? id),
      'meal' => GameText.name(
          'data.materials.meal.$id.name', kMeals[id]?.name ?? id),
      _ => id,
    };

/// One-time reward lines of [n] (life_trees_v2.md § 4).
List<String> lifeNodeGrants(BuildContext context, LifeTreeNode n) {
  final out = <String>[];
  for (final e in n.grants.entries) {
    final parts = e.key.split(':');
    final amount = LifeTreeRules.amount(e.value);
    final id = parts.length > 1 ? parts[1] : '';
    out.add(switch (parts.first) {
      'gold' => context.t('ui.town.trades.grant.gold', {'n': amount}),
      'weapon' => context.t('ui.town.trades.grant.weapon', {'n': id}),
      'recipe' => context.t('ui.town.trades.grant.recipe',
          {'item': context.t('ui.town.compost.$id')}),
      'meal' => context.t('ui.town.trades.grant.meal', {
          'n': amount,
          'item': _itemName('meal', id),
          'q': context.t(
              'ui.town.crop_quality.${CropQuality.values[(int.tryParse(parts.length > 2 ? parts[2] : '0') ?? 0).clamp(0, CropQuality.values.length - 1)].name}'),
        }),
      _ => context.t('ui.town.trades.grant.item',
          {'n': amount, 'item': _itemName(parts.first, id)}),
    });
  }
  return out;
}

/// Full plain text of [n]: effects and rewards, one per line.
String lifeNodeText(BuildContext context, LifeTreeNode n) =>
    [...lifeNodeEffects(context, n), ...lifeNodeGrants(context, n)]
        .join('\n');


/// Pixel icon of what [n] grants or improves (ui_oficios mockup): its
/// first one-time reward, else its first effect; capstones get a star.
/// Only existing UI sprites, the closest one per kind.
DsIcon lifeNodeIcon(LifeTreeNode n) {
  if (n.capstone) return DsIcon.star;
  for (final g in n.grants.keys) {
    return switch (g.split(':').first) {
      'weapon' => DsIcon.attack,
      'gold' => DsIcon.diamond,
      'recipe' => DsIcon.skill,
      _ => DsIcon.item,
    };
  }
  for (final e in n.effects.keys) {
    return switch (e) {
      LifeFx.hp => DsIcon.heart,
      LifeFx.atk || LifeFx.forge || LifeFx.forgeAffix => DsIcon.attack,
      LifeFx.xp => DsIcon.up,
      LifeFx.sell || LifeFx.orderPay || LifeFx.orderChest => DsIcon.diamond,
      LifeFx.legend || LifeFx.big || LifeFx.animalLegend =>
        DsIcon.tradeLegend,
      LifeFx.veinArea ||
      LifeFx.rareOre ||
      LifeFx.mineSpeed ||
      LifeFx.detect ||
      LifeFx.smeltDouble =>
        DsIcon.tradeVein,
      LifeFx.auto || LifeFx.calm || LifeFx.raft || LifeFx.grow =>
        DsIcon.delay,
      LifeFx.chest || LifeFx.loot || LifeFx.salvage => DsIcon.box,
      LifeFx.meal || LifeFx.fishMeal || LifeFx.mealPower => DsIcon.heart,
      LifeFx.twin || LifeFx.extra || LifeFx.animalDouble => DsIcon.dual,
      _ => DsIcon.tradeEvent,
    };
  }
  return DsIcon.tradeEvent;
}

/// Pestaña OFICIOS de PERSONAJE (life_trees_v2.md § 3, ui_oficios
/// mockup): one tab per profession, its level and XP, the tree as named
/// branch columns read bottom (tier 1) to top (capstone) and the detail
/// of the chosen node with TAKE. Same rules; only the drawing changed.
class LifeSkillsView extends StatefulWidget {
  const LifeSkillsView(
      {super.key,
      required this.profile,
      this.editBlocked,
      required this.onTake,
      required this.onReset});

  final PlayerProfile profile;

  /// Why it can't be touched now (e.g. in battle); `null` = it can.
  final String? editBlocked;
  final void Function(LifeSkillKind k, String node) onTake;
  final void Function(LifeSkillKind k) onReset;

  @override
  State<LifeSkillsView> createState() => _LifeSkillsViewState();
}

class _LifeSkillsViewState extends State<LifeSkillsView> {
  LifeSkillKind _kind = LifeSkillKind.pesca;
  String? _sel;

  PlayerProfile get p => widget.profile;

  /// The chosen node, or the first non-root node of the tree.
  LifeTreeNode get _node {
    final nodes = kLifeTrees[_kind]!;
    return lifeTreeNode(_kind, _sel ?? '') ??
        nodes.firstWhere((n) => !n.root, orElse: () => nodes.first);
  }

  @override
  Widget build(BuildContext context) {
    final k = _kind;
    final n = _node;
    final has = LifeTreeRules.has(p, k, n.id);
    final why = widget.editBlocked ?? _why(k, n);
    return DsBranchTreeTemplate(
      key: ValueKey('life-tree-${k.name}'),
      tabs: DsTabBar(
        tabs: [
          for (final s in LifeSkillKind.values)
            DsTab(s.label.toUpperCase(),
                badge: context.t('ui.town.trades.tier',
                    {'n': LifeTreeRules.level(p, s)}),
                key: ValueKey('life-row-${s.name}')),
        ],
        index: k.index,
        onChanged: (i) => setState(() {
          _kind = LifeSkillKind.values[i];
          _sel = null;
        }),
      ),
      // Tree v2 refund (life_trees_v2.md § 6): until a node is taken again.
      notice: p.life.refunded
          ? Text(context.t('ui.town.trades.refunded'),
              key: const ValueKey('life-refunded'),
              style: DsText.body(DsColors.reward))
          : null,
      summary: _summary(k),
      reset: DsButton(context.t('ui.town.trades.reset'),
          key: const ValueKey('life-reset'),
          size: DsButtonSize.compact,
          onPressed: widget.editBlocked != null ||
                  LifeTreeRules.taken(p, k).isEmpty
              ? null
              : () => widget.onReset(k)),
      lanes: _lanes(k),
      detail: _detail(k, n),
      take: has || n.root
          ? null
          : DsButton(
              [
                context.t('ui.town.trades.take'),
                context.t('ui.town.trades.cost', {'n': n.cost}),
              ].join(' · '),
              key: const ValueKey('life-take'),
              kind: DsButtonKind.primary,
              size: DsButtonSize.compact,
              onPressed: why == null ? () => widget.onTake(k, n.id) : null),
    );
  }

  /// Name, level, free points, XP bar and tools of [k].
  Widget _summary(LifeSkillKind k) {
    final lvl = LifeTreeRules.level(p, k);
    final (cur, need) = switch (k) {
      LifeSkillKind.pesca => FishingRules.progress(p.life.fishXp),
      LifeSkillKind.cultivo => FarmingRules.progress(p.life.farm.xp),
      LifeSkillKind.herreria => SmithRules.progress(p.life.smithXp),
    };
    final free = LifeTreeRules.free(p, k);
    final tool = switch (k) {
      LifeSkillKind.pesca => kRods[p.life.rod]?.name ?? '',
      LifeSkillKind.cultivo =>
        '${kFarmTools[p.life.farm.hoe]?.name} · ${kFarmTools[p.life.farm.can]?.name}',
      LifeSkillKind.herreria => context.t('ui.town.trades.smith_tools'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: DsSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(k.label.toUpperCase(), style: DsText.subtitle()),
            Text(context.t('ui.town.trades.level', {'n': lvl}),
                key: ValueKey('life-level-${k.name}'),
                style: DsText.body(DsColors.textSubtitle)),
            Text(
                context.t('ui.town.trades.points', {
                  'free': free,
                  'earned': LifeTreeRules.earned(p, k),
                }),
                key: const ValueKey('life-points'),
                style: DsText.detail()),
            if (free > 0)
              DsBadge(context.t('ui.town.trades.free', {'n': free}),
                  key: ValueKey('life-free-${k.name}')),
          ],
        ),
        SizedBox(height: DsSpace.xs),
        Wrap(
          spacing: DsSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DsPercent(need > 0 ? (cur * 100 ~/ need) : 100,
                key: ValueKey('life-xp-${k.name}'),
                label: context.t('ui.town.trades.xp_of', {'skill': k.label}),
                barWidth: 160),
            Text(
                need > 0
                    ? context.t('ui.town.trades.xp_left',
                        {'xp': cur, 'need': need, 'left': need - cur})
                    : context.t('ui.town.trades.max_level'),
                style: DsText.detail()),
            Text(tool, style: DsText.detail()),
          ],
        ),
      ],
    );
  }

  /// The tree as named branch columns, capstone row on top.
  Widget _lanes(LifeSkillKind k) {
    final bs = lifeBranchesOf(k);
    final lvl = LifeTreeRules.level(p, k);
    final nodes = kLifeTrees[k]!;
    // Highest tier already reached: the "you are here" line sits on it.
    var top = 0;
    for (var t = 1; t <= kLifeTiers; t++) {
      if (lvl >= LifeTreeRules.tierLevel(t)) top = t;
    }
    return DsLaneTree(
      keyPrefix: 'life-node',
      selected: _node.id,
      onSelect: (id) => setState(() => _sel = id),
      headers: [
        for (final b in bs)
          DsLaneHeader(lifeBranchName(k, b),
              subtitle: lifeBranchGroup(k, b) == null
                  ? null
                  : context.t('data.life_trees.group.${lifeBranchGroup(k, b)}')),
      ],
      rows: [
        for (var t = kLifeTiers; t >= 1; t--)
          DsLaneRow(
            context.t('ui.town.trades.tier',
                {'n': LifeTreeRules.tierLevel(t)}),
            reached: t <= top,
            mark: t == top + 1,
            cells: [
              for (final b in bs)
                [
                  for (final n in nodes
                      .where((n) => n.branch == b && n.tier == t)
                      .toList()
                    ..sort((x, y) =>
                        (isLifeFork(x) ? 1 : 0) - (isLifeFork(y) ? 1 : 0)))
                    DsLaneNode(
                      id: n.id,
                      icon: lifeNodeIcon(n),
                      state: _state(k, n),
                      big: n.capstone,
                      tooltip: _tooltip(k, n),
                    ),
                ],
            ],
          ),
      ],
    );
  }

  Widget _tooltip(LifeSkillKind k, LifeTreeNode n) {
    final text = lifeNodeText(context, n);
    return DsTooltipCard(
        title: lifeNodeName(n),
        subtitle: n.branch == null
            ? null
            : protoEsc(context.t('ui.town.trades.tier_of',
                {'branch': lifeBranchName(k, n.branch!), 'n': n.tier})),
        detail: text,
        children: [
          if (text.isNotEmpty)
            DsRichText.effect(TextDetail.isSummary ? plainShort(text) : text),
          // Why it can't be taken is KEY INFO (design_system.md § 3.4).
          Text(_stateText(k, n),
              style: _why(k, n) != null && !LifeTreeRules.has(p, k, n.id)
                  ? DsText.key()
                  : DsText.muted()),
        ]);
  }

  Widget _detail(LifeSkillKind k, LifeTreeNode n) {
    final has = LifeTreeRules.has(p, k, n.id);
    final why = widget.editBlocked ?? _why(k, n);
    final fx = lifeNodeEffects(context, n);
    final gr = lifeNodeGrants(context, n);
    final claimed = LifeTreeRules.claimed(p, n.id);
    final branch = n.branch;
    final inBranch = branch == null
        ? const <LifeTreeNode>[]
        : [
            for (final m in kLifeTrees[k]!)
              if (m.branch == branch && LifeTreeRules.has(p, k, m.id)) m
          ];
    final caps = branch == null
        ? const <LifeTreeNode>[]
        : [
            for (final m in kLifeTrees[k]!)
              if (m.branch == branch && m.capstone) m
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsSectionHeader(lifeNodeName(n).toUpperCase(),
            trailing: Text(
                n.root
                    ? context.t('ui.town.trades.root')
                    : context.t('ui.town.trades.cost', {'n': n.cost}),
                style: DsText.body())),
        if (branch != null)
          Text(
              context.t('ui.town.trades.tier_of',
                  {'branch': lifeBranchName(k, branch), 'n': n.tier}),
              style: DsText.detail()),
        if (!n.root)
          Text(
              context.t('ui.town.trades.needs_level',
                  {'n': LifeTreeRules.tierLevel(n.tier)}),
              style: DsText.body(
                  LifeTreeRules.level(p, k) >= LifeTreeRules.tierLevel(n.tier)
                      ? null
                      : DsColors.danger)),
        if (fx.isNotEmpty) ...[
          SizedBox(height: DsSpace.sm),
          Text(context.t('ui.town.trades.effects'), style: DsText.subtitle()),
          for (final l in fx) Text(l, style: DsText.body()),
        ],
        if (gr.isNotEmpty) ...[
          SizedBox(height: DsSpace.sm),
          Text(context.t('ui.town.trades.rewards'),
              style: DsText.subtitle(DsColors.reward)),
          for (final l in gr)
            Text(l,
                style: DsText.body(claimed ? DsColors.textDisabled : null)),
          if (claimed)
            Text(context.t('ui.town.trades.claimed'),
                key: const ValueKey('life-claimed'), style: DsText.body()),
        ],
        if (n.capstone)
          Text(context.t('ui.town.trades.capstone'), style: DsText.body()),
        SizedBox(height: DsSpace.sm),
        Text(has ? _stateText(k, n) : why ?? _stateText(k, n),
            key: const ValueKey('life-node-state'),
            style: has || why == null ? DsText.body() : DsText.key()),
        if (inBranch.isNotEmpty) ...[
          SizedBox(height: DsSpace.sm),
          Text(context.t('ui.town.trades.in_branch'),
              style: DsText.detail()),
          Text(inBranch.map(lifeNodeName).join(' · '),
              key: const ValueKey('life-in-branch'), style: DsText.body()),
        ],
        if (caps.isNotEmpty && !n.capstone) ...[
          SizedBox(height: DsSpace.sm),
          Text(
              context.t('ui.town.trades.branch_cap', {
                'n': LifeTreeRules.tierLevel(kLifeTiers),
                'node': caps.map(lifeNodeName).join(' / '),
              }),
              style: DsText.detail()),
        ],
      ],
    );
  }

  /// Why [n] can't be taken now (`null` = it can).
  String? _why(LifeSkillKind k, LifeTreeNode n) {
    final blk = LifeTreeRules.block(p, k, n.id);
    return blk == null
        ? null
        : context.t(blk.key, {
            'have': blk.have,
            'need': blk.need,
            'node': blk.node == null ? '' : lifeNodeName(blk.node!),
          });
  }

  String _stateText(LifeSkillKind k, LifeTreeNode n) =>
      LifeTreeRules.has(p, k, n.id)
          ? context.t('ui.town.trades.taken')
          : _why(k, n) ?? context.t('ui.town.trades.available');

  DsLaneNodeState _state(LifeSkillKind k, LifeTreeNode n) => n.root
      ? DsLaneNodeState.start
      : LifeTreeRules.has(p, k, n.id)
          ? DsLaneNodeState.taken
          : LifeTreeRules.block(p, k, n.id) == null
              ? DsLaneNodeState.available
              : DsLaneNodeState.locked;
}
