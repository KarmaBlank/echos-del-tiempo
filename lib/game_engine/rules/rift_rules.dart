import '../data/eco_catalog.dart';
import '../models/atlas.dart';
import '../models/game_session.dart';

/// Time Rifts of the Atlas (docs/specs/ecos_atlas.md § 5.4). Pure.
abstract final class RiftRules {
  /// Numbers of a rift ([major]: Greater Rift).
  static RiftSpec specOf({required bool major}) =>
      major ? kRiftMajor : kRiftNormal;

  /// Whether an Echo with these Atlas effects brings a rift, given a
  /// roll in [0, 1).
  static bool appears(AtlasEffects atlas, double roll) =>
      atlas.rift > 0 && roll < atlas.rift.clamp(0.0, 1.0);

  /// Waves that should be out at event [clock] (the first one at 0).
  static int wavesDue(RiftSpec spec, double clock) {
    if (clock < 0) return 0;
    final n = (clock / spec.interval).floor() + 1;
    return n > spec.waves ? spec.waves : n;
  }

  /// Groups of wave [index] (from 0): normal ones and whether an elite
  /// group comes too.
  static ({int normal, bool elite}) waveOf(RiftSpec spec, int index) => (
        normal: spec.groups,
        elite: spec.eliteLast && index == spec.waves - 1,
      );

  /// All waves out and every rift enemy dead: the rift closes.
  static bool cleared(
          RiftEvent r, RiftSpec spec, bool Function(int id) alive) =>
      r.wave >= spec.waves && !r.enemyIds.any(alive);

  /// The event clock runs only in the field with the party on the
  /// rift's floor.
  static bool clockRuns(
          {required bool field,
          required int partyFloor,
          required int riftFloor}) =>
      field && partyFloor == riftFloor;
}
