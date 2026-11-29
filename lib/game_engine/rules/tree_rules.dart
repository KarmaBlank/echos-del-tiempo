import 'dart:convert';
import 'dart:typed_data';

import '../data/biomes_catalog.dart';
import '../data/cozy_catalog.dart';
import '../data/tuning_catalog.dart';
import '../models/game_map.dart';
import '../models/player_profile.dart';
import '../models/world_save.dart';

/// Axe, felled trees and tree seeds (docs/specs/cozy_life.md § 3.1).
/// Pure: the host and the client use the same rules.
abstract final class TreeRules {
  static TuningDef get t => tuning(TuningId.regions);

  static int get axeCost => t.i('axeCost');
  static double get chopSec => t.d('chopSec').clamp(0.1, 10.0);

  static int index(int x, int y) => y * BiomeLayout.width + x;

  static const _bytes = (BiomeLayout.width * BiomeLayout.height + 7) ~/ 8;
  static final Map<String, Set<int>> _decoded = {};

  /// Felled tiles of a packed value (base64, one bit per tile). Cached;
  /// an unreadable value or one of another size reads as nothing felled.
  static Set<int> unpack(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    if (_decoded[raw] case final hit?) return hit;
    if (_decoded.length > 16) _decoded.clear();
    final out = <int>{};
    try {
      final bytes = base64Decode(raw);
      if (bytes.length == _bytes) {
        for (var i = 0; i < BiomeLayout.width * BiomeLayout.height; i++) {
          if (bytes[i >> 3] & (1 << (i & 7)) != 0) out.add(i);
        }
      }
    } on FormatException {
      // Nothing felled.
    }
    return _decoded[raw] = Set.unmodifiable(out);
  }

  static String pack(Set<int> tiles) {
    final b = Uint8List(_bytes);
    for (final i in tiles) {
      b[i >> 3] |= 1 << (i & 7);
    }
    return base64Encode(b);
  }

  static Set<int> felled(TownState s, String biome) =>
      unpack(s.felled[biome]);

  static bool isFelled(TownState s, String biome, int x, int y) =>
      felled(s, biome).contains(index(x, y));

  /// What the axe can cut at ([x], [y]): the forage spot's index, -1 for
  /// a tree inside the frame, or `null` (the frame, the echo bloom,
  /// nothing).
  static int? choppable(TownState s, BiomeLayout lay, int x, int y) {
    if (x < 0 ||
        y < 0 ||
        x >= BiomeLayout.width ||
        y >= BiomeLayout.height ||
        isFelled(s, lay.id, x, y)) {
      return null;
    }
    if (lay.looseTrees.contains(index(x, y))) return -1;
    final i = lay.forage.indexWhere((f) => f.x == x && f.y == y);
    if (i < 0 ||
        kForageKinds[lay.forage[i].kind].cls == ForageClass.echoBloom) {
      return null;
    }
    return i;
  }

  /// Why the axe cannot cut the tree or bush at ([x], [y]) of [map]: an
  /// i18n key, or `null` (it can, or nothing stands there).
  static String? chopBlock(
      TownState s, BiomeLayout lay, GameMap map, int x, int y) {
    if (!map.contains(x, y) || choppable(s, lay, x, y) != null) return null;
    return switch (map.tileAt(x, y)) {
      Tile.tree => 'ui.world.cozy.chop_border',
      Tile.forage || Tile.forageUsed => 'ui.world.cozy.chop_bloom',
      _ => null,
    };
  }

  static TownState fell(TownState s, String biome, int x, int y) =>
      s.copyWith(felled: {
        ...s.felled,
        biome: pack({...felled(s, biome), index(x, y)}),
      });

  /// Tree seeds a cut of [what] ([choppable]) gives; [r] (0..1) rolls
  /// the bush chance.
  static int seedsOf(int what, double r) => what < 0
      ? t.i('treeSeedPerTree')
      : (r < t.d('bushTreeSeedChance') ? 1 : 0);

  /// [p] with the axe, or `null` (already owned, not enough gold).
  static PlayerProfile? buyAxe(PlayerProfile p) {
    if (p.life.farm.axe || p.credits < axeCost) return null;
    return p.copyWith(
        credits: p.credits - axeCost,
        life: p.life.copyWith(farm: p.life.farm.copyWith(axe: true)));
  }

  /// Biome of the town tree [decor], or `null` for other decorations.
  static String? treeBiome(String? decor) => kFarmDecos[decor]?.treeBiome;
}
