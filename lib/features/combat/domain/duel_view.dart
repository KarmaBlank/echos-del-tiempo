import '../../../game_engine/models/battle_state.dart';
import '../../../game_engine/models/duel.dart';

/// How [playerId] sees a duel (docs/specs/tournament.md § 6.1): its own
/// fighter on the party side. Spectators see the first one there. Only
/// the view: the host's state never changes.
BattleState duelSideView(BattleState s, DuelMatch m, String playerId) {
  // Teammates of side B are `f1b`, `f1c` (tournament.md § 14).
  if (!(m.fighterOf(playerId)?.startsWith(DuelMatch.b) ?? false)) return s;
  final n = s.copy();
  final party = [...n.party];
  n.party
    ..clear()
    ..addAll(n.enemies);
  n.enemies
    ..clear()
    ..addAll(party);
  return n;
}
