import '../data/biomes_catalog.dart' show kBosque;
import '../data/zones_catalog.dart';
import '../models/player_profile.dart';
import '../models/zone_def.dart';

/// Steps of the first-dungeon guide (onboarding_guide.md § 2), in order.
enum FirstDungeonStep {
  /// In town: walk to the rune fountain and open MAPA DE VIAJE.
  fountain,

  /// MAPA DE VIAJE open: pick the Forest.
  travel,

  /// In the Forest: walk into the Pradera Esmeralda entrance.
  enter,

  /// In the dungeon, before the last floor: clear it and take the stairs.
  stairs,

  /// Last floor: beat the Rey Limo.
  boss,
}

/// Where the local player is, as the guide needs it (pure data: the UI
/// fills it from the session).
class GuideWhere {
  const GuideWhere(
      {this.place,
      this.missionId,
      this.floor = 0,
      this.floors = 1,
      this.travelOpen = false});

  /// Biome exterior id (`bosque`), or `null` in town / a dungeon.
  final String? place;

  /// The running mission, or `null`.
  final String? missionId;
  final int floor;
  final int floors;

  /// MAPA DE VIAJE is open.
  final bool travelOpen;
}

/// Guided first objective (onboarding_guide.md): auto-tracked on a new
/// character until the boss of zone 1 is beaten, then gone for good. No
/// saved state: the step comes from where the player is, and "done"
/// from `unlockedZone` (it rises when the Rey Limo falls), so characters
/// already past it never see it.
abstract final class FirstDungeonGuide {
  static ZoneDef get zone => kZones.first;

  /// The guide is over for [p].
  static bool done(PlayerProfile p) => p.unlockedZone > zone.index;

  /// The current step, or `null` when the guide is over.
  static FirstDungeonStep? step(PlayerProfile p, GuideWhere w) {
    if (done(p)) return null;
    if (w.missionId != null) {
      // Another dungeon (a friend's run): keep pointing at the first one.
      if (w.missionId != zone.missionId) return FirstDungeonStep.fountain;
      return w.floor >= w.floors - 1
          ? FirstDungeonStep.boss
          : FirstDungeonStep.stairs;
    }
    if (w.place == kBosque) return FirstDungeonStep.enter;
    if (w.travelOpen) return FirstDungeonStep.travel;
    return FirstDungeonStep.fountain;
  }
}
