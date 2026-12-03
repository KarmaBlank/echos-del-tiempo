import 'dart:collection';

import 'duel.dart';
import 'game_session.dart';

/// Clave de la instancia del pueblo (siempre existe).
const kTownRoom = 'pueblo';

/// The duel being played (docs/specs/tournament.md § 6.1): one at a time.
const kArenaRoom = 'arena';

/// Las instancias de una sala (docs/specs/free_movement.md § 2): el
/// pueblo, los exteriores de bioma con alguien y las mazmorras en juego.
/// Cada jugador está en exactamente una.
///
/// Solo del anfitrión (no viaja): cada cliente recibe su instancia. Es un
/// contenedor mutable que maneja `WorldEngine`; las [GameSession] de
/// adentro se reemplazan, nunca se tocan en el lugar.
class SessionWorld {
  SessionWorld(GameSession town)
      : rooms = LinkedHashMap.of({kTownRoom: town});

  /// Instancias por clave: `pueblo`, el id del bioma o `d1`, `d2`...
  final LinkedHashMap<String, GameSession> rooms;

  /// Contador para las claves de mazmorra.
  int nextDungeon = 1;

  /// Next tutorial invite id (combat_tutorial.md § 1.1).
  int nextInvite = 1;

  /// Coliseum key of each connected player (docs/specs/tournament.md
  /// § 3). Here, and never in a [GameSession], because sessions travel.
  final duelKeys = <String, String>{};

  /// Key of each human fighter of the arena (`f0` / `f1`).
  final arenaKeys = <String, String>{};

  /// Keys of everyone signed up: one of them in the arena keeps the time
  /// to come back running.
  final arenaEntrants = <String>{};

  /// The last finished duel, until someone takes it ([takeDuel]).
  DuelResult? duelResult;

  /// Seconds until the next fight of the bracket, and what is left of
  /// the call (`null` = all of it). The bracket itself is in the town.
  double tourneyWait = 0;
  double? tourneyCall;

  DuelResult? takeDuel() {
    final r = duelResult;
    duelResult = null;
    return r;
  }

  /// The player using [key]: the first one who came in with it.
  String? playerOfKey(String key) {
    for (final e in duelKeys.entries) {
      if (e.value == key) return e.key;
    }
    return null;
  }

  /// [playerId]'s key; `null` if it has none or someone connected
  /// earlier is already using it.
  String? duelKeyOf(String playerId) {
    final key = duelKeys[playerId];
    return key != null && playerOfKey(key) == playerId ? key : null;
  }

  /// Firma de quién está dónde (para recalcular `away` solo si cambia).
  String awaySig = '';

  /// Same for the shop counters.
  String shopSig = '';

  GameSession get town => rooms[kTownRoom]!;

  /// La clave de la instancia donde está [playerId], o `null`.
  String? roomOf(String playerId) {
    for (final e in rooms.entries) {
      if (e.value.players.containsKey(playerId)) return e.key;
    }
    return null;
  }

  /// La instancia de [playerId], o `null`.
  GameSession? sessionOf(String playerId) {
    final k = roomOf(playerId);
    return k == null ? null : rooms[k];
  }

  /// Todos los jugadores de todas las instancias.
  Iterable<SessionPlayer> get allPlayers =>
      rooms.values.expand((r) => r.playerList);

  static final _dungeonKey = RegExp(r'^d\d+$');
  static bool isDungeon(String key) => _dungeonKey.hasMatch(key);
}

/// How a duel of the arena ended.
class DuelResult {
  const DuelResult(this.fight, this.winner, this.end, this.played);
  final String fight;

  /// `f0` or `f1`.
  final String winner;
  final DuelEnd end;

  /// Keys of the human fighters that chose at least one action.
  final Set<String> played;
}
