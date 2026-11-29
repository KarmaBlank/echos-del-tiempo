// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:echos_del_tiempo/features/world/presentation/session_view.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fishing_map_harness.dart';

/// With the axe out every tree next to the player has a cursor and a
/// prompt (docs/specs/cozy_life.md § 3.1).
void main() {
  testWidgets('hacha: árbol interior se tala, el del borde dice por qué no',
      (t) async {
    final h = await FishingMapHarness.pump(t,
        profile: PlayerProfile(
            name: 'Ana',
            classId: 'guerrero',
            unlockedZone: 5,
            life: LifeSkills(farm: FarmSkills(axe: true))));
    h.c.session!.place = kBosque;
    // The first ticks bind the real seed of the world: its map, not the
    // default one.
    await h.frames(30);
    final map = h.c.view!.map;
    expect(map.width, BiomeLayout.width);

    Future<void> check({required bool frame}) async {
      (int, int)? spot;
      for (var y = 1; y < map.height - 1 && spot == null; y++) {
        for (var x = 1; x < map.width - 1 && spot == null; x++) {
          if (map.tileAt(x, y) == Tile.tree &&
              BiomeLayout.isFrame(x, y) == frame &&
              Tile.isWalkable(map.tileAt(x, y + 1))) {
            spot = (x, y);
          }
        }
      }
      final (x, y) = spot!;
      h.c.teleport((x + 0.5) * 16, (y + 1.5) * 16);
      await h.frames(20);
      expect(identical(h.c.view!.map, map) ||
          h.c.view!.map.rows.join() == map.rows.join(), isTrue);
      if (!h.c.axeOut) h.c.toggleAxe();
      h.c.aimHover((x, y));
      final g = h.c.gatherTarget!;
      expect(g.tile, (x, y));
      expect(g.ok, !frame);
      expect(h.c.actionTarget?.tile, (x, y));
      await h.frames(2);
      final p = h.c.view!.prompt;
      expect(p, frame ? WorldPrompt.spent : WorldPrompt.poi);
      expect(h.c.gatherPress((x, y)), isTrue);
      expect(h.c.gathering, !frame);
      h.c.gatherHoldEnd();
    }

    await check(frame: false);
    await check(frame: true);
  });
}
