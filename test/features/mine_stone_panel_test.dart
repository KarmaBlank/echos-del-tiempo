import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/mine_stone_panel.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_view.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/rules/mine_stone_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../game_engine/session_test_helpers.dart';
import 'panel_test_harness.dart';

/// PIEDRAS DE PASO inside a mine (mining_smithing.md § 1.1.1). With
/// `STONE_PREVIEW=<folder>` it saves an image per text size.
void main() {
  for (final size in TextSize.values) {
    testWidgets('E activa, la lista y VIAJAR (${size.name})', (tester) async {
      final c = await pumpPanel(tester,
          profile: newProfile('Ana', 'guerrero').copyWith(level: 40),
          engine: sessionEngine(zones: true),
          textSize: size,
          build: (v, c) => RepaintBoundary(
              key: const ValueKey('shot'), child: MineStonePanel(controller: c)));
      final top = MiningRules.placeOf(kBosque, 0);
      final below = MiningRules.placeOf(kBosque, 0, 1);
      expect(c.travelPlace(kBosque), isTrue);
      final front = MiningRules.entranceFront(kBosque, 0);
      c.teleport(front.x, front.y);
      c.local
        ..fx = 0
        ..fy = -1;
      c.interact();
      expect(c.session!.place, top);

      // Beside the entrance stone, facing it.
      final at =
          MineStoneRules.arrival(top, 0, worldId: c.session!.worldId)!;
      c.closePanel();
      c.teleport(at.x, at.y);
      c.local
        ..fx = 0
        ..fy = -1;
      c.interact();
      expect(c.mineStoneActive(0), isTrue);
      expect(c.view!.panel, WorldPanel.mineStone);
      c.debugTown((t) => MineStoneRules.activate(t, 'Ana', below, 3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // It opens on the one you are at; it cannot travel to itself.
      expect(find.byKey(const ValueKey('mine-stone-go-0')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('mine-stone-go-0')),
          warnIfMissed: false);
      expect(c.session!.place, top);

      if (Platform.environment['STONE_PREVIEW'] case final dir?) {
        await tester.runAsync(() async {
          final img = await tester
              .renderObject<RenderRepaintBoundary>(
                  find.byKey(const ValueKey('shot')))
              .toImage();
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/stone_${size.name}.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      await tester.tap(find.byKey(const ValueKey('mine-stone-3')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('mine-stone-go-3')));
      await tester.pumpAndSettle();
      expect(c.session!.place, below);
      final b = MineStoneRules.arrival(below, 3, worldId: c.session!.worldId)!;
      expect((c.local.x, c.local.y), (b.x, b.y));
      expect(c.nearMineStone, 3);
      expect(tester.takeException(), isNull);
    });
  }
}
