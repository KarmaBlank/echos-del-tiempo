import 'package:echos_del_tiempo/core/tip_layout/item_tip_layout.dart';
import 'package:echos_del_tiempo/features/inventory/domain/item_text.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../app/text_size_test.dart' show legendWand;
import '../../game_engine/session_test_helpers.dart' show progression;
import 'loot_fixtures.dart';

/// Weapon tooltip by blocks (docs/specs/item_tip_blocks.md).
void main() {
  test('JSON round trip; missing ids hidden, unknown ones skipped', () {
    final l = ItemTipLayout.parse(
        '{"blocks":[{"id":"skills"},{"id":"nope"},'
        '{"id":"requirements","when":"unmet"}]}');
    expect(l.blocks.first.id, TipBlockId.skills);
    expect(l.of(TipBlockId.requirements).when, TipWhen.unmet);
    expect(l.of(TipBlockId.header).place, TipPlace.hidden);
    expect(l.blocks, hasLength(TipBlockId.values.length));
    expect(ItemTipLayout.parse(ItemTipLayout.standard.toJson()),
        ItemTipLayout.standard);
  });

  test('move reorders and place changes where a block goes', () {
    final l = ItemTipLayout.standard
        .move(TipBlockId.skills, -100)
        .put(const TipBlock(TipBlockId.mods, place: TipPlace.hidden));
    expect(l.blocks.first.id, TipBlockId.skills);
    expect(l.at(TipPlace.main).map((b) => b.id),
        isNot(contains(TipBlockId.mods)));
  });

  test('the tooltip follows the layout: no counters, no section labels', () {
    final p = lootWarrior(extra: [legendWand]);
    final std = itemTipParts(progression, legendWand,
        level: p.level, attributes: p.attributes);
    expect(std.summary, isNot(contains('Mods ')));
    expect(std.summary, isNot(contains('PREFIJOS')));
    expect(std.summary, contains('<term'));
    expect(std.summary, contains(kTipRule));
    expect(std.sections.single.$1, kMoreDetailTitle);
    // Hidden skills and nothing in detail: no fold.
    var l = ItemTipLayout.standard
        .put(const TipBlock(TipBlockId.skills, place: TipPlace.hidden));
    for (final id in [TipBlockId.weight, TipBlockId.origin, TipBlockId.flavor]) {
      l = l.put(TipBlock(id, place: TipPlace.hidden));
    }
    final custom = itemTipParts(progression, legendWand,
        level: p.level, attributes: p.attributes, layout: l);
    expect(custom.sections, isEmpty);
    expect(custom.summary.length, lessThan(std.summary.length));
  });
}
