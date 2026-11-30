import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/life_item_grid.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/residents_panel.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// HABITANTES (town_editor.md § 1.2).
void main() {
  testWidgets('con casa, sin casa y sin casas libres', (tester) async {
    Future<List<LifeItemCellData>> cells(TownState town) async {
      late List<LifeItemCellData> out;
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
          home: Builder(builder: (context) {
            out = ResidentsPanel.cellsOf(context, town, () {});
            return const SizedBox();
          }),
        ),
      ));
      return out;
    }

    const home = TownBuild('c1', BuildKind.casa, [], resident: 'ilda');
    const free = TownBuild('c2', BuildKind.casa, []);
    const people = {
      'ilda': ResidentState('ilda', invited: true, house: 1, rep: 12),
      'brann': ResidentState('brann', invited: true),
    };
    expect(await cells(const TownState()), isEmpty);

    var all = await cells(
        const TownState(builds: [home], residents: people));
    LifeItemCellData of(String id) =>
        all.singleWhere((c) => c.id == 'resident-$id');
    expect(all, hasLength(2));
    expect(of('ilda').detail.tags.single.$2, DsColors.success);
    expect(of('ilda').detail.actions, isEmpty);
    expect(of('ilda').detail.lines, contains('Relación: 12'));
    expect(of('brann').border, DsColors.optional);
    expect((of('brann').detail.actions.single as DsButton).onPressed, isNull);

    all = await cells(
        const TownState(builds: [home, free], residents: people));
    expect(
        (of('brann').detail.actions.single as DsButton).onPressed, isNotNull);
  });
}
