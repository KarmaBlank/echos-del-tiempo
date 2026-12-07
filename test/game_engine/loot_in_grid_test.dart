import 'package:echos_del_tiempo/game_engine/models/loot.dart';
import 'package:flutter_test/flutter_test.dart';

/// Early access log: the results overlay threw every frame on a drop
/// with no Eco, weapon or stack (a gathered good). Only drops with a
/// cell reach the mission loot list.
void main() {
  test('goods have no inventory cell; stacks do', () {
    expect(const LootDrop.goods('ore:ore_copper', 3).inGrid, isFalse);
    expect(const LootDrop.stack(StackKind.potion, 2).inGrid, isTrue);
    final back = LootDrop.fromJson(const LootDrop.goods('gold', 5).toJson())!;
    expect(back.inGrid, isFalse);
    expect(back.isGoods, isTrue);
  });
}
