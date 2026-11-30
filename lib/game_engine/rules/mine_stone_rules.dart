import '../data/tuning_catalog.dart';
import '../models/game_map.dart';
import '../models/world_save.dart';
import 'mining_rules.dart';

/// Waystones inside the mines (mining_smithing.md § 1.1.1): one at the way
/// in of each level and one next to its shaft. Fast travel between the
/// ones a player activated in that mine, kept per player with the region
/// waystones (`TownState.waystones`). Pure.
///
/// The id of a stone is `level * 2`, plus 1 for the one at the shaft.
abstract final class MineStoneRules {
  static double get reach => tuning(TuningId.regions).d('waystoneReach');

  static int levelOf(int stone) => stone ~/ 2;
  static bool atShaft(int stone) => stone.isOdd;

  static String _key(String player, String biome, int i, int stone) =>
      '$player|${MiningRules.placeOf(biome, i)}:s$stone';

  /// Every stone of the mine [place] is in, top to bottom.
  static List<int> stones(String? place, {String? worldId}) {
    final m = MiningRules.parse(place);
    if (m == null) return const [];
    return [
      for (var l = 0; l < MiningRules.levels; l++) ...[
        l * 2,
        if (MiningRules.level(MiningRules.placeOf(m.$1, m.$2, l),
                worldId: worldId)
            case final lvl? when lvl.shaft != null)
          l * 2 + 1,
      ]
    ];
  }

  /// The place [stone] of the mine of [place] is in, or `null`.
  static String? placeOf(String? place, int stone) {
    final m = MiningRules.parse(place);
    if (m == null || stone < 0 || levelOf(stone) >= MiningRules.levels) {
      return null;
    }
    return MiningRules.placeOf(m.$1, m.$2, levelOf(stone));
  }

  /// The tile of [stone] in its level [lvl], or `null` if it has none.
  static (int, int)? tileOf(MineLevel lvl, int stone) =>
      levelOf(stone) != lvl.level
          ? null
          : atShaft(stone)
              ? lvl.shaftStone
              : lvl.entryStone;

  /// The stone in reach of ([x], [y]) px at [place], the nearest one.
  static int? near(String? place, double x, double y, {String? worldId}) {
    final lvl = MiningRules.level(place, worldId: worldId);
    if (lvl == null) return null;
    int? best;
    var bd = reach * reach;
    for (final stone in [lvl.level * 2, lvl.level * 2 + 1]) {
      final at = tileOf(lvl, stone);
      if (at == null) continue;
      final dx = (at.$1 + 0.5) * 16 - x, dy = (at.$2 + 0.5) * 16 - y;
      final d = dx * dx + dy * dy;
      if (d <= bd) (bd, best) = (d, stone);
    }
    return best;
  }

  static bool isActive(
      TownState town, String player, String? place, int stone) {
    final m = MiningRules.parse(place);
    return m != null &&
        town.waystones.contains(_key(player, m.$1, m.$2, stone));
  }

  /// [town] with [stone] activated for [player] (same instance if it was).
  static TownState activate(
      TownState town, String player, String? place, int stone) {
    final m = MiningRules.parse(place);
    if (m == null || isActive(town, player, place, stone)) return town;
    return town.copyWith(
        waystones: {...town.waystones, _key(player, m.$1, m.$2, stone)});
  }

  /// Whether [player] at ([x], [y]) of [place] can go to stone [to] of the
  /// same mine, from the active stone in reach.
  static bool canGo(TownState town, String player, String? place, double x,
      double y, int to,
      {String? worldId}) {
    final from = near(place, x, y, worldId: worldId);
    return from != null &&
        from != to &&
        isActive(town, player, place, from) &&
        isActive(town, player, place, to) &&
        arrival(place, to, worldId: worldId) != null;
  }

  /// Where a traveller to [stone] of the mine of [place] arrives (px): the
  /// open tile beside it.
  static WorldPoint? arrival(String? place, int stone, {String? worldId}) {
    final lvl =
        MiningRules.level(placeOf(place, stone), worldId: worldId);
    final at = lvl == null ? null : tileOf(lvl, stone);
    if (at == null) return null;
    // Below the one at the way in; above (beside the shaft) the other.
    final y = atShaft(stone) ? at.$2 - 1 : at.$2 + 1;
    return WorldPoint((at.$1 + 0.5) * 16, (y + 0.5) * 16);
  }
}
