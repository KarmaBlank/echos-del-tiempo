// AGROPECUARIO and NPC shop: inventory grid (44 px icon cells, no text
// under the icon), filters (kind, seed biome, grow time), standard hover
// card and buying, without overflow at 1280x720 (fishing.md § 5).
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/seed_text.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/trader_panel.dart';
import 'package:echos_del_tiempo/game_engine/data/farming_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/rules/cooking_rules.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

PlayerProfile _profile() => progression.normalize(PlayerProfile(
      name: 'Ana',
      classId: 'guerrero',
      credits: 900,
      life: LifeSkills(
        farm: FarmSkills(
          hoes: const ['azada_rama'],
          cans: const ['regadera_lata'],
        ),
      ),
    ));

List<CropDef> get _seeds => [
      for (final s in kCrops.values)
        if (s.seedPrice > 0) s
    ];

String _gold(WidgetTester tester) =>
    tester
        .widget<DsGoldText>(find.byKey(const ValueKey('trade-gold-have')))
        .text;

Future<void> _open(WidgetTester tester, Size size, {int? gold}) async {
  await pumpPanel(tester,
      profile: _profile().copyWith(credits: gold),
      build: (v, c) => TraderPanel(view: v, controller: c, mode: 0, tab: 1));
  tester.view.physicalSize = size;
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('trade-filter-semillas')));
  await tester.pump();
}

void main() {
  testWidgets('the trader panel has no MI PUESTO button', (tester) async {
    await _open(tester, const Size(1280, 720));
    expect(find.byKey(const ValueKey('trade-stall')), findsNothing);
  });

  testWidgets('meals: their own filter, sold by the amount chosen',
      (tester) async {
    final key = mealKey('sopa_nabo', CropQuality.raro);
    final base = _profile();
    final c = await pumpPanel(tester,
        profile: base.copyWith(
            life: base.life
                .copyWith(farm: base.life.farm.copyWith(meals: {key: 3}))),
        build: (v, c) => TraderPanel(view: v, controller: c, mode: 1, tab: 1));
    await tester.tap(find.byKey(const ValueKey('trade-filter-meals')));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('trade-meal-$key')));
    await tester.pump();
    final had = c.view!.me!.profile.credits;
    await tester.tap(find.byKey(ValueKey('trade-meal-sell1-$key')));
    await tester.pump();
    expect(c.view!.me!.profile.life.farm.mealCount(key), 2);
    expect(c.view!.me!.profile.credits, greaterThan(had));
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(1280, 720), Size(1920, 1080)]) {
    testWidgets('seed grid fits at ${size.width.toInt()}', (tester) async {
      await _open(tester, size);
      expect(tester.takeException(), isNull);
      final s = _seeds.first;
      // INVENTARIO's cell (44 px at x1, scaled in its steps).
      final cell =
          tester.getSize(find.byKey(ValueKey('trade-seed-${s.id}-tip')));
      expect(cell.width, cell.height);
      expect(cell.width, greaterThanOrEqualTo(44));
    });
  }

  testWidgets('seeds are bought by 10, grey without the gold',
      (tester) async {
    final low = _seeds.map((s) => s.seedPrice).reduce((a, b) => a < b ? a : b);
    await _open(tester, const Size(1280, 720), gold: low * 10);
    final s = _seeds.reduce((a, b) => a.seedPrice < b.seedPrice ? a : b);
    await tester.tap(find.byKey(ValueKey('trade-seed-${s.id}')));
    await tester.pump();
    final ten = find.byKey(ValueKey('trade-seed-buy10-${s.id}'));
    expect(ten.hitTestable(), findsOneWidget);
    final before = _gold(tester);
    await tester.tap(ten);
    await tester.pumpAndSettle();
    expect(_gold(tester), isNot(before));
    final dear = _seeds.reduce((a, b) => a.seedPrice > b.seedPrice ? a : b);
    expect(dear.seedPrice, greaterThan(0));
    await tester.ensureVisible(find.byKey(ValueKey('trade-seed-${dear.id}')));
    await tester.tap(find.byKey(ValueKey('trade-seed-${dear.id}')));
    await tester.pump();
    expect(
        tester
            .widget<DsButton>(
                find.byKey(ValueKey('trade-seed-buy10-${dear.id}')))
            .onPressed,
        isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seed filters: biome and grow time', (tester) async {
    await _open(tester, const Size(1280, 720));
    final long = _seeds.where((s) => GrowBucket.of(s) == GrowBucket.long);
    final short = _seeds.where((s) => GrowBucket.of(s) == GrowBucket.short);
    await tester.tap(find.byKey(const ValueKey('trade-grow-long')));
    await tester.pump();
    for (final s in long) {
      expect(find.byKey(ValueKey('trade-seed-${s.id}')), findsOneWidget);
    }
    for (final s in short) {
      expect(find.byKey(ValueKey('trade-seed-${s.id}')), findsNothing);
    }
    await tester.tap(find.byKey(const ValueKey('trade-grow-all')));
    await tester.pump();
    final b = _seeds.first.biome;
    await tester.tap(find.byKey(ValueKey('trade-biome-$b')));
    await tester.pump();
    for (final s in _seeds) {
      expect(find.byKey(ValueKey('trade-seed-${s.id}')),
          s.biome == b ? findsOneWidget : findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('hover shows the standard card; buying still works',
      (tester) async {
    await _open(tester, const Size(1280, 720));
    final s = _seeds.first;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    // Another seed: its card on hover.
    await mouse.moveTo(tester.getCenter(
        find.byKey(ValueKey('trade-seed-${_seeds[1].id}-tip'))));
    await tester.pumpAndSettle();
    expect(find.byType(DsTooltipCard), findsOneWidget);
    // The selected one is already in the detail pane: no repeated card
    // (v0.49.89).
    await mouse.moveTo(
        tester.getCenter(find.byKey(ValueKey('trade-seed-${s.id}-tip'))));
    await tester.pumpAndSettle();
    expect(find.byType(DsTooltipCard), findsNothing);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('trade-seed-${s.id}')));
    await tester.pump();
    final before = _gold(tester);
    await tester.tap(find.byKey(ValueKey('trade-seed-buy-${s.id}')));
    await tester.pumpAndSettle();
    expect(_gold(tester), isNot(before));
    expect(tester.takeException(), isNull);
  });
}
