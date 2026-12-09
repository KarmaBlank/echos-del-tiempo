import '../models/game_session.dart';

/// Holds a walking NPC in place while a player talks to it
/// (overworld_biomes.md § 10.7). NPC walks are a pure function of the
/// room clock, so every client keeps its own [NpcHold]: the "who talks
/// to whom" state ([SessionPlayer.talkTo]) is what travels in the
/// snapshot, and each client freezes and releases the same NPCs.
///
/// On release the NPC does not jump: it eases from where it stood back
/// onto its clock path over [blend] seconds.
class NpcHold {
  NpcHold({this.blend = 0.6});

  /// Seconds to rejoin the clock path after the dialogue closes.
  final double blend;

  final _held = <String, _Hold>{};

  /// Whether any player of [s] has [npc]'s dialogue open.
  static bool talking(GameSession s, String npc) =>
      s.players.values.any((p) => p.talkTo == npc);

  /// The position to draw / target [npc] at, given its [live] clock
  /// position; [held] = someone is talking to it.
  (double, double)? apply(String npc, (double, double)? live,
      {required bool held, required double time}) {
    final h = _held[npc];
    if (held) {
      if (h == null) {
        if (live == null) return null;
        _held[npc] = _Hold(live);
        return live;
      }
      h.releasedAt = null;
      return h.at;
    }
    if (h == null) return live;
    if (live == null) {
      _held.remove(npc);
      return null;
    }
    final from = h.releasedAt ??= time;
    final k = blend <= 0 ? 1.0 : (time - from) / blend;
    if (k >= 1 || k < 0) {
      _held.remove(npc);
      return live;
    }
    return (
      h.at.$1 + (live.$1 - h.at.$1) * k,
      h.at.$2 + (live.$2 - h.at.$2) * k,
    );
  }

  /// Whether [npc] is standing still because of a dialogue.
  bool isHeld(String npc) => _held[npc]?.releasedAt == null && _held.containsKey(npc);
}

class _Hold {
  _Hold(this.at);
  final (double, double) at;
  double? releasedAt;
}
