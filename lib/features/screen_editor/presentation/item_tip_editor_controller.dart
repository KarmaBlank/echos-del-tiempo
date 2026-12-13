import 'package:flutter/foundation.dart';

import '../../../core/tip_layout/item_tip_layout.dart';
import '../../../core/tip_layout/item_tip_layout_catalog.dart';
import '../../../game_engine/data/classes_catalog.dart';
import '../../../game_engine/data/game_catalog.dart';
import '../../../game_engine/data/passive_tree_catalog.dart';
import '../../../game_engine/models/attributes.dart';
import '../../../game_engine/models/item.dart';
import '../../../game_engine/models/weapon.dart';
import '../../../game_engine/rules/passive_tree_rules.dart';
import '../../../game_engine/rules/progression_rules.dart';
import '../../../game_engine/rules/stats_calculator.dart';
import '../data/item_tip_writer.dart';

/// Weapons the preview shows, one per rarity (item_tip_blocks.md § 5).
const kItemTipSamples = [
  ItemInstance(
      uid: 's0', baseId: 'espada_bronce', rarity: Rarity.comun, itemLevel: 3),
  ItemInstance(
      uid: 's1',
      baseId: 'hacha_bronce',
      rarity: Rarity.magico,
      itemLevel: 8,
      affixes: [AffixRoll('feroz', 2, 6)]),
  ItemInstance(
      uid: 's2',
      baseId: 'espada_ignea',
      rarity: Rarity.raro,
      itemLevel: 14,
      affixes: [AffixRoll('afilado', 3, 9), AffixRoll('certero', 5, 6)]),
  ItemInstance(
      uid: 's3',
      baseId: 'baculo_aprendiz',
      rarity: Rarity.epico,
      itemLevel: 18,
      affixes: [AffixRoll('arcano', 3, 20), AffixRoll('runico', 4, 10)]),
  ItemInstance(
    uid: 's4',
    baseId: 'varita_rayo',
    rarity: Rarity.legendario,
    itemLevel: 20,
    uniqueId: 'relampagoDormido',
    passiveId: 'arcoDormido',
    forge: WeaponUpgradeLevels(pow: 2),
    affixes: [
      AffixRoll('arcano', 0, 26),
      AffixRoll('letal', 0, 24),
      AffixRoll('certero', 5, 8),
      AffixRoll('de_la_vida', 5, 14),
    ],
  ),
];

/// State of Editor → FICHAS (docs/specs/item_tip_blocks.md § 5).
class ItemTipEditorController extends ChangeNotifier {
  ItemTipEditorController({required this.catalog, this.writer})
      : _saved = catalog.layout,
        layout = catalog.layout;

  final ItemTipLayoutCatalog catalog;
  final ItemTipWriter? writer;

  /// Rules for the preview (the standard catalog).
  final rules = ProgressionRules(
      stats: StatsCalculator(
          classes: kClasses, treeRules: PassiveTreeRules(kPassiveTree)),
      catalog: GameCatalog.standard);

  /// Attributes of the preview viewer (meets the requirements).
  final attributes = const PlayerAttributes({});

  ItemTipLayout layout;
  ItemTipLayout _saved;
  int sample = kItemTipSamples.length - 1;
  TipBlockId? selected;
  String? message;

  bool get dirty => layout != _saved;
  bool get canSave => writer != null && dirty;
  ItemInstance get item => kItemTipSamples[sample];

  void _set(ItemTipLayout l) {
    layout = l;
    message = null;
    // Live in the game's tooltips while editing.
    catalog.put(l);
    notifyListeners();
  }

  void select(TipBlockId id) {
    selected = id;
    notifyListeners();
  }

  void pickSample(int i) {
    sample = i;
    notifyListeners();
  }

  void move(TipBlockId id, int delta) => _set(layout.move(id, delta));

  void place(TipBlockId id, TipPlace p) =>
      _set(layout.put(layout.of(id).copyWith(place: p)));

  void when(TipWhen w) => _set(layout.put(
      layout.of(TipBlockId.requirements).copyWith(when: w)));

  void revert() => _set(_saved);

  void reset() => _set(ItemTipLayout.standard);

  Future<void> save() async {
    final w = writer;
    if (w == null) return;
    await w(layout.toJson());
    _saved = layout;
    message = 'Guardado en ${ItemTipLayoutCatalog.path}';
    notifyListeners();
  }
}
