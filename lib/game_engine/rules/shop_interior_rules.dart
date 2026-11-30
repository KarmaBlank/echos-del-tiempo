import 'dart:math' as math;

import '../data/biomes_catalog.dart' show kPueblo;
import '../data/town_layout.dart';
import '../data/tuning_catalog.dart';
import '../models/game_map.dart';
import '../models/game_session.dart' show GameSession, ShopSlot;
import '../models/world_save.dart' show TownState;
import 'map_generator.dart';
import 'world_rules.dart';

/// Interior of the players' shop (docs/specs/player_shop.md § 6): a
/// separate lobby map entered through the TIENDA door in town, like a
/// mine. One counter per player of the world; pure data, no Flutter.
abstract final class ShopInteriorRules {
  /// Place id of the interior (`GameSession.place`).
  static const place = 'shop';

  static bool isShop(String? p) => p == place;

  static const width = 16;
  static const height = 11;

  /// `#` walls and shelves, `.` floor ([map] adds the counters as `C`);
  /// the door is the two wall tiles at the bottom middle ([door]).
  static const rows = [
    '################',
    '#####......#####',
    '#..............#',
    '#..............#',
    '#..............#',
    '#..............#',
    '#..............#',
    '#..............#',
    '#..............#',
    '#..............#',
    '#######..#######',
  ];

  /// Door tiles (left corner, 2 wide) in the bottom wall.
  static const door = (7, 10);

  /// Counter corners (2 x 1 tiles), in slot order.
  static const counterTiles = [
    (4, 4), (10, 4), (4, 7), (10, 7), //
    (1, 4), (13, 4), (1, 7), (13, 7),
  ];

  /// Wall lamps of the room (tile coordinates of their light, just in
  /// front of each lamp): two by the alcove, one on each side wall. Lit
  /// by the light system at night (`LightId.lamparaTienda`).
  static const lamps = [(5.6, 1.4), (10.4, 1.4), (1.2, 5.6), (14.8, 5.6)];

  /// How many counters there are at least (tunable, at most
  /// [counterTiles]).
  static int get counters => tuning(TuningId.town)
      .i('shopCounters')
      .clamp(1, counterTiles.length);

  /// Where a player stands on arrival: just inside the door.
  static const arrival = WorldPoint(8.0 * 16, 9.0 * 16 + 6);

  /// Counters of [s]: [counters], or more if there are more players.
  static int counterCount(GameSession s) => math
      .max(counters, owners(s).length)
      .clamp(1, counterTiles.length);

  /// Counters that stand in the shop map [m].
  static int countOf(GameMap m) =>
      counterTiles.where((c) => m.tileAt(c.$1, c.$2) == 'C').length;

  static final _maps = <int, GameMap>{};

  /// The interior map with [count] counters.
  static GameMap map([int? count]) => _maps[count ??= counters] ??= GameMap(
        width: width,
        height: height,
        rows: [
          for (var y = 0; y < height; y++)
            [
              for (var x = 0; x < width; x++)
                counterTiles.take(count).any(
                        (c) => c.$2 == y && (c.$1 == x || c.$1 + 1 == x))
                    ? 'C'
                    : rows[y][x],
            ].join(),
        ],
        theme: TownLayout.theme,
        spawn: arrival,
        lobby: true,
        place: place,
      );

  /// Only town ↔ shop: the shop is entered from town and left to town.
  static bool canTravel(String? from, String to) =>
      isShop(to) ? from == null : isShop(from) && to == kPueblo;

  /// Where a player lands back in town: in front of the TIENDA door, in
  /// map px ([origin]: the base town inside an expanded map, § 6.4).
  static WorldPoint townFront(List<TownLandmark> marks,
      [(int, int) origin = (0, 0)]) {
    final l = marks.firstWhere((l) => l.spot == TownSpot.shop,
        orElse: () => TownLayout.landmarks
            .firstWhere((l) => l.spot == TownSpot.shop));
    return WorldPoint((l.x + origin.$1 + l.w / 2) * 16,
        (l.y + origin.$2 + l.h) * 16 + 8.0);
  }

  /// Safety net (§ 6.4): [p] moved to the nearest walkable tile of the
  /// map the player lands on ([to]: the shop or the town of [town]) if
  /// something solid sits there.
  static WorldPoint safeLanding(String to, TownState town, WorldPoint p) =>
      WorldRules.safeLanding(isShop(to) ? map() : MapGenerator.town(town), p);

  /// The counter owners in slot order (`null`: free). The host keeps them
  /// for the whole world (`GameSession.shopSlots`); with a single room,
  /// its players in the order they joined.
  static List<ShopSlot?> owners(GameSession s) => s.shopSlots.isNotEmpty
      ? s.shopSlots
      : [
          for (final p in s.playerList
              .where((p) => !p.isCompanion)
              .take(counterTiles.length))
            ShopSlot(p.id, p.name, [
              for (final l in p.profile.life.stall.listings.take(4)) l.cell,
            ]),
        ];

  static double _rectDist(double x, double y, int tx, int ty, int w, int h) {
    final x0 = tx * 16.0, y0 = ty * 16.0;
    final dx = math.max(math.max(x0 - x, 0.0), x - (x0 + w * 16));
    final dy = math.max(math.max(y0 - y, 0.0), y - (y0 + h * 16));
    return math.sqrt(dx * dx + dy * dy);
  }

  /// Reach (px) to a counter or the door.
  static const reach = 12.0;

  /// Slot of the counter in reach of ([x], [y]), or `null`.
  static int? counterNear(double x, double y, [int? count]) {
    int? best;
    var bd = reach;
    for (var i = 0; i < (count ?? counters); i++) {
      final (tx, ty) = counterTiles[i];
      final d = _rectDist(x, y, tx, ty, 2, 1);
      if (d < bd) (bd, best) = (d, i);
    }
    return best;
  }

  /// In reach of the exit door.
  static bool nearDoor(double x, double y) =>
      _rectDist(x, y, door.$1, door.$2, 2, 1) < reach;
}
