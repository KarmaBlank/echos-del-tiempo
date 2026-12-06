import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('quick bar: potions on 1 and 2 by default, saved and reloaded', () {
    const d = GameSettings();
    expect(d.quickBar.take(2), ['potion', 'ether']);
    final moved = d.copyWith(
        quickBar: ['ether', 'potion', '', 'ult', 'flame', '', '', '']);
    final back = GameSettings.fromJson(moved.toJson());
    expect(back.quickBar, moved.quickBar);
    expect(back, moved);
  });

  test('quick bar: unknown ids become empty slots, always 8', () {
    expect(quickBarFromJson(['potion', 'nope']),
        ['potion', '', '', '', '', '', '', '']);
    expect(quickBarFromJson(null), kDefaultQuickBar);
  });

  test('quick bar: potions, seeds and tools dragged from INVENTARIO', () {
    expect(quickBarIdOf('pot'), 'potion');
    expect(quickBarIdOf('eterV'), 'aether');
    expect(quickBarIdOf('life-seed-trigo'), 'seed:trigo');
    expect(quickBarIdOf('life-tool-cana_roble'), 'tool:cana_roble');
    expect(quickBarIdOf('mat:cristal'), isNull);
    expect(quickBarFromJson(['seed:trigo', 'tool:x', 'seed:', 'aether']),
        ['seed:trigo', 'tool:x', '', 'aether', '', '', '', '']);
  });
}
