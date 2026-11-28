// Chests side by side (docs/specs/loot.md § 23): the dungeon chests in
// their three tiers and guarded, a wilds chest on the grass, a mine chest
// closed and open and the town craft chest, with the real sprites. With
// PREVIEW=1 (or PREVIEW_SHOTS=1) writes docs/preview/chests/<stage>.png,
// stage from CHEST_STAGE (default `after`):
//   $env:PREVIEW = "1"; flutter test test/features/world/chest_sprite_preview_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/actor_painter.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/tile_painter.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/mine_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/exploration.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';

final _shots = Platform.environment['PREVIEW'] != null ||
    Platform.environment['PREVIEW_SHOTS'] != null;
final _stage = Platform.environment['CHEST_STAGE'] ?? 'after';

void main() {
  testWidgets('chests: dungeon, wilds, mine and town side by side',
      (tester) async {
    late GameSprites sprites;
    await tester.runAsync(() async {
      final cat = await SpriteCatalog.load();
      sprites = await GameSprites.load(cat);
    });
    final e = sessionEngine(zones: true);
    var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!
        .state;
    s = act(e, s, 'p0', const TravelAction(kBosque));
    final wildsTheme = e.mapFor(s).theme;

    const cols = 8, w = cols * 24.0 + 8, h = 40.0, scale = 6.0;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(scale);
    c.drawRect(const Rect.fromLTWH(0, 0, w, h),
        Paint()..color = const Color(0xFF2B2A33));
    final tiles = TilePainter();
    final actors = ActorPainter(sprites);
    double col(int i) => 8 + i * 24.0;

    // Dungeon chests on a stone floor: wood, silver, gold, guarded.
    final tiers = [ChestTier.madera, ChestTier.plata, ChestTier.oro];
    for (var i = 0; i < 4; i++) {
      c.drawRect(Rect.fromLTWH(col(i), 12, 16, 16),
          Paint()..color = const Color(0xFF4A4756));
      final it = MissionItem(
          id: 0,
          kind: MissionItemKind.chest,
          x: col(i) + 8,
          y: 20,
          tier: tiers[i % 3]);
      actors.item(c, it, 0, locked: i == 3);
    }
    // Wilds chest on the grass of the forest.
    tiles.draw(c, MineTile.chest, col(4), 12, wildsTheme, 0, 0,
        t: 0, gateOpen: false, lobby: false);
    // Mine chest, closed and open.
    String? at(int x, int y) => Tile.floor;
    tiles.draw(c, MineTile.chest, col(5), 12, 'mina_bosque', 0, 0,
        t: 0, gateOpen: false, lobby: false, at: at);
    tiles.draw(c, MineTile.chestOpen, col(6), 12, 'mina_bosque', 0, 0,
        t: 0, gateOpen: false, lobby: false, at: at);
    // Town craft chest.
    if (sprites.lifeIcon('cofre_oficio', 'herramienta') case final im?) {
      c.drawRect(Rect.fromLTWH(col(7), 12, 16, 16),
          Paint()..color = const Color(0xFF5FAE4A));
      c.drawImage(im, Offset(col(7), 12), SpriteCatalog.pixelPaint());
    }

    final pic = rec.endRecording();
    if (!_shots) {
      pic.dispose();
      return;
    }
    await tester.runAsync(() async {
      final img = await pic.toImage((w * scale).round(), (h * scale).round());
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      Directory('docs/preview/chests').createSync(recursive: true);
      File('docs/preview/chests/$_stage.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
