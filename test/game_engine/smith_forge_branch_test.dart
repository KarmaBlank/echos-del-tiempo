// docs/specs/smithing_forge_branch.md § 2: the one-time Smithing refund.
import 'package:echos_del_tiempo/game_engine/data/life_tree_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a v2 save gets every Smithing point back once', () {
    final old = LifeSkills.fromJson({
      'tv': 2,
      'st': ['smith_a1', 'smith_b1', 'smith_c1'],
      'ft': ['fish_a1'],
    });
    expect(old.smithTree, isEmpty);
    expect(old.refunded, isTrue);
    expect(old.fishTree, ['fish_a1']);
    // Saved again, it is v3: the refund never repeats.
    final again = LifeSkills.fromJson(
        {...old.toJson(), 'st': ['smith_a1']});
    expect(again.toJson()['tv'], kLifeTreeVersion);
    expect(again.smithTree, ['smith_a1']);
  });

  test('nothing taken: no refund notice', () {
    final l = LifeSkills.fromJson({'tv': 2});
    expect(l.refunded, isFalse);
  });
}
