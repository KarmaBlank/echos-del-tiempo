import 'dart:math' as math;

import '../models/battle_state.dart';

/// Who opens a battle started by field contact (docs/specs/combat.md
/// § "Encounter initiative").
enum EncounterKind {
  /// A player's slash hit the enemy on the field: the party opens, the
  /// striker first.
  firstStrike,

  /// Any other contact: the enemies open, the strongest enemy first.
  ambush,
}

/// Pure rules of the encounter initiative (no Flutter, no network).
abstract final class EncounterRules {
  /// Minimum squared length (px²) of a field step for it to count: below
  /// 0.5 px it is the 0.1 px rounding of the sent position, not movement.
  static const minStep2 = 0.25;

  /// Reach of the slash (px from the player's center, slash.md § 1).
  static const slashRange = 30.0;

  /// Half-width of the slash arc: cos of 70°, in front of the player.
  static const slashCos = 0.34;

  /// The slash of a player at ([px], [py]) facing ([fx], [fy]) hits the
  /// enemy at ([ex], [ey]) of contact radius [radius]: within
  /// [slashRange] + [radius] and inside the front arc (a touching enemy
  /// always counts, whatever the facing).
  static bool slashHits({
    required double px,
    required double py,
    required double fx,
    required double fy,
    required double ex,
    required double ey,
    double radius = 0,
  }) {
    final dx = ex - px, dy = ey - py;
    final d2 = dx * dx + dy * dy;
    final reach = slashRange + radius;
    if (d2 > reach * reach) return false;
    final d = math.sqrt(d2);
    if (d <= radius) return true;
    final fl = math.sqrt(fx * fx + fy * fy);
    if (fl == 0) return false;
    return (dx * fx + dy * fy) / (d * fl) >= slashCos;
  }

  /// The strongest enemy of [state] (combat.md § "Iniciativa"): the boss,
  /// else an elite, else the most dangerous (`maxHp × max(attack, magic)`);
  /// ties keep list order. `null` with no enemies.
  static String? strongest(BattleState state) {
    Combatant? best;
    num score(Combatant c) =>
        (c.boss ? 4e12 : 0) +
        (c.elite ? 2e12 : 0) +
        c.maxHp * math.max(c.attack, c.magic);
    for (final c in state.enemies) {
      if (!c.alive) continue;
      if (best == null || score(c) > score(best)) best = c;
    }
    return best?.id;
  }

  /// Timeline mode: makes [openerId] the earliest `nextTurn` of [state]
  /// (half the earliest of everyone else). Idempotent; a no-op when the
  /// opener is missing or already first.
  static void applyTimelineOpener(BattleState state, String? openerId) {
    if (openerId == null || state.grouped) return;
    final all = [...state.party, ...state.enemies, ...state.summons];
    final opener = all.where((c) => c.id == openerId).firstOrNull;
    if (opener == null) return;
    var minOthers = double.infinity;
    for (final c in all) {
      if (c.id != openerId) minOthers = math.min(minOthers, c.nextTurn);
    }
    if (!minOthers.isFinite) return;
    var target = minOthers * 0.5;
    if (target >= minOthers) target = minOthers - 1e-3;
    opener.nextTurn = math.min(opener.nextTurn, target);
  }
}
