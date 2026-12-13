import '../data/biomes_catalog.dart';
import '../data/duel_npc_catalog.dart';
import '../models/battle_state.dart';
import '../models/duel.dart';
import '../models/duel_key.dart';
import '../models/game_map.dart' show WorldPoint;
import '../models/game_mode.dart';
import '../models/game_session.dart';
import '../models/player_profile.dart';
import '../models/session_action.dart';
import '../models/session_event.dart';
import '../models/session_world.dart';
import '../models/tournament.dart';
import '../models/tutorial.dart' show TutorialInvite, kTutorialVersion;
import '../models/world_save.dart' show TownState;
import 'abyss_rules.dart';
import 'biome_rules.dart';
import 'bracket_rules.dart';
import 'duel_rules.dart';
import 'duel_npc_rules.dart';
import 'dungeon_rules.dart';
import 'eco_portal_rules.dart';
import 'session_engine.dart';
import 'tournament_rules.dart';
import 'trial_rules.dart';
import 'world_event_rules.dart';
import 'mine_stone_rules.dart';
import 'mining_rules.dart';
import 'shop_interior_rules.dart';
import 'home_interior_rules.dart';
import 'town_plan.dart';
import 'world_rules.dart';
import 'zone_rules.dart';

export '../models/session_world.dart';

part 'world_engine_tourney.dart';

/// Lo que dejó un paso del mundo: los eventos de cada jugador (los de su
/// instancia, más los de la que dejó si se movió).
class WorldStep {
  WorldStep(this.events);
  final Map<String, List<SessionEvent>> events;

  List<SessionEvent> eventsFor(String playerId) => events[playerId] ?? const [];
}

/// Movimiento libre por jugador (docs/specs/free_movement.md): enruta las
/// acciones a la instancia de cada uno, corre todas, mueve jugadores entre
/// instancias y comparte lo común. Reglas del host; Dart puro.
///
/// Trabaja sobre [SessionWorld] en el lugar (es del host); cada
/// [GameSession] de adentro se reemplaza por la que devuelve
/// [SessionEngine].
class WorldEngine {
  WorldEngine(this.engine);

  final SessionEngine engine;

  /// La Travesía es una sola sala: sin instancias.
  bool get split =>
      engine.freeMovement && engine.gameMode == GameModeKind.mundo;

  /// Arma el mundo con [town] como pueblo.
  SessionWorld create(GameSession town) =>
      SessionWorld(town.copy()..instance = kTownRoom);

  // ---------------- entradas ----------------

  /// Entra un jugador (al pueblo). `null` si la sala está llena o ya está.
  WorldStep? addPlayer(SessionWorld w, String id, PlayerProfile profile,
      {int tutorialVersion = kTutorialVersion, String? duelKey}) {
    if (w.allPlayers.length >= engine.maxPlayers || w.roomOf(id) != null) {
      return null;
    }
    final step =
        engine.addPlayer(w.town, id, profile, tutorialVersion: tutorialVersion);
    if (step == null) return null;
    final op = _W(this, w);
    step.state.ownerId ??= id;
    if (duelKey != null && split) w.duelKeys[id] = duelKey;
    op
      ..put(kTownRoom, step)
      ..arenaBack(id);
    return op.finish();
  }

  /// Starts [fight] in the arena (tournament.md § 6) and takes its human
  /// fighters there. `null` if there is a duel already, or a human is
  /// not free or not the owner of its key. [entrants]: the keys of
  /// everyone signed up.
  WorldStep? startDuel(
    SessionWorld w, {
    required String fight,
    required DuelSide a,
    required DuelSide b,
    required int seed,
    Set<String> entrants = const {},
    List<DuelSide> withA = const [],
    List<DuelSide> withB = const [],
  }) {
    if (!split || w.rooms.containsKey(kArenaRoom)) return null;
    final op = _W(this, w);
    return op.startDuel(fight, [a, ...withA], [b, ...withB], seed, entrants)
        ? op.finish()
        : null;
  }

  /// Un jugador se fue de la sala.
  WorldStep? removePlayer(SessionWorld w, String id) {
    final key = w.roomOf(id);
    if (key == null) return null;
    final step = engine.removePlayer(w.rooms[key]!, id);
    if (step == null) return null;
    w.duelKeys.remove(id);
    final op = _W(this, w)..put(key, step);
    return op.finish();
  }

  /// [senderId] manda [action] (como [actorId], él o un compañero suyo).
  /// `null` = rechazada (nada cambia).
  WorldStep? apply(SessionWorld w, String senderId, SessionAction action,
      {String? actorId}) {
    final key = w.roomOf(senderId);
    if (key == null) return null;
    final s = w.rooms[key]!;
    final op = _W(this, w);
    final actor = actorId ?? senderId;
    if (split && actor == senderId) {
      final p = s.players[senderId]!;
      if (action is LeaveDungeonAction) {
        return op.leave(key, p, action.poiId) ? op.finish() : null;
      }
      if (action is JoinPlayerAction) {
        return op.join(key, p, action.targetId) ? op.finish() : null;
      }
      if (action is TravelAction) {
        return op.travel(key, p, action.place,
                ecoZone: action.ecoZone, stone: action.stone)
            ? op.finish()
            : null;
      }
      // Arena (tournament.md § 6.1).
      if (action is ArenaEnterAction) {
        return op.arenaEnter(key, p, action.fight) ? op.finish() : null;
      }
      if (action is ArenaLeaveAction) {
        return op.arenaLeave(key, p) ? op.finish() : null;
      }
      if (action is TourneyAction) {
        return op.tourneyAction(key, p, action) ? op.finish() : null;
      }
      // Group tutorial (combat_tutorial.md § 1.1).
      switch (action) {
        case InviteTutorialAction():
          return op.invite(key, p) ? op.finish() : null;
        case AnswerTutorialInviteAction(:final invite, :final join):
          return op.answerInvite(key, p, invite, join) ? op.finish() : null;
        case CancelTutorialInviteAction(:final invite):
          return op.cancelInvite(key, p, invite) ? op.finish() : null;
        case StartTutorialAction(:final invite?):
          return op.startInvite(key, p, invite) ? op.finish() : null;
        default:
      }
      if (_starts(action) &&
          !SessionWorld.isDungeon(key) &&
          s.mode == SessionMode.lobby &&
          s.run == null &&
          !p.isCompanion) {
        // Straight in (v0.49.20, no gathering): friends join the running
        // mission with UNIRSE on the player's card (free_movement.md § 2.1).
        return op.enter(key, p, action) ? op.finish() : null;
      }
    }
    final step = actor == senderId
        ? engine.apply(s, senderId, action)
        : engine.applyFor(s, senderId, actor, action);
    if (step == null) return null;
    op.put(key, step);
    return op.finish();
  }

  /// Aplica [step] (calculado afuera sobre la instancia [key], p. ej.
  /// sumar un compañero) y comparte lo común.
  WorldStep commit(SessionWorld w, String key, SessionStep step) {
    final op = _W(this, w)..put(key, step);
    return op.finish();
  }

  /// Cambia lo común en todas las instancias (Atlas, tiempo de turno...).
  void setAll(SessionWorld w, GameSession Function(GameSession) f) {
    for (final k in [...w.rooms.keys]) {
      w.rooms[k] = f(w.rooms[k]!);
    }
  }

  /// `hostTick` de todas las instancias. El reloj del pueblo corre una
  /// sola vez (en `pueblo`).
  WorldStep tick(SessionWorld w, double dt) {
    final op = _W(this, w);
    final day0 = w.town.town.sky.day;
    for (final k in [...w.rooms.keys]) {
      final s = w.rooms[k];
      if (s == null) continue;
      final town = k == kTownRoom || !split;
      // One room failing never stops the others (netcode.md § "Tick a
      // prueba de fallos"): before, the town's error froze every dungeon.
      SessionEngine.guardRule(
          'room',
          () => op.put(
              k,
              engine.tick(s, dt,
                  world: town, away: town && split ? _away(w) : const [])));
    }
    if (split) {
      SessionEngine.guardRule('sleep', () => _sleep(w, op));
      SessionEngine.guardRule('stall', () => _stalls(w, op, day0));
    }
    if (split) {
      SessionEngine.guardRule('tourney', () => op.tourneyTick(dt));
    }
    return op.finish();
  }

  /// The humans outside the town room (helpers count them, v0.49.61).
  List<SessionPlayer> _away(SessionWorld w) => [
        for (final e in w.rooms.entries)
          if (e.key != kTownRoom)
            for (final p in e.value.players.values)
              if (!p.isCompanion) p
      ];

  /// New world days since [day0]: the stalls of the players outside the
  /// town room sell too (player_shop.md § 3), once a day each.
  void _stalls(SessionWorld w, _W op, int day0) {
    final day1 = w.town.town.sky.day;
    if (day1 <= day0) return;
    for (final k in [...w.rooms.keys]) {
      if (k == kTownRoom) continue;
      for (var d = day0 + 1; d <= day1; d++) {
        final r = w.rooms[k]!;
        if (r.players.values.every((p) => p.isCompanion)) break;
        op.put(k, engine.stallDay(r, d));
      }
    }
  }

  /// Beds across rooms (player_house.md § 4): the time skips only when
  /// every human of the world is in bed; meanwhile each room shows the
  /// wait count. The skip runs the town room's normal step.
  void _sleep(SessionWorld w, _W op) {
    final humans = [
      for (final r in w.rooms.values)
        for (final p in r.players.values)
          if (!p.isCompanion) p
    ];
    final (x, n) = HomeInteriorRules.sleepers(humans);
    final wait = x == 0 ? null : (x, n);
    if (n > 0 && x == n) {
      final town = w.rooms[kTownRoom];
      if (town == null) return;
      op.put(
          kTownRoom,
          engine.fastForward(town, HomeInteriorRules.skipSeconds(town.town.sky),
              away: _away(w)),
          also: [for (final p in humans) p.id]);
      for (final k in [...w.rooms.keys]) {
        final r = w.rooms[k]!;
        if (r.sleepWait == null && r.players.values.every((p) => !p.inBed)) {
          continue;
        }
        final c = r.copy()..sleepWait = null;
        for (final p in c.players.values) {
          p.inBed = false;
        }
        w.rooms[k] = c;
      }
      return;
    }
    for (final k in [...w.rooms.keys]) {
      final r = w.rooms[k]!;
      if (r.sleepWait == wait) continue;
      w.rooms[k] = r.copy()..sleepWait = wait;
    }
  }

  /// El pueblo para guardar el mundo: con las mazmorras de zona que
  /// siguen abiertas guardadas tal como están (persistent_dungeons.md § 2).
  TownState savedTown(SessionWorld w) {
    var t = w.town.town;
    for (final e in w.rooms.entries) {
      if (!SessionWorld.isDungeon(e.key) || e.value.mission == null) continue;
      t = DungeonRules.park(e.value.copy()..town = t, engine.catalog);
    }
    return t;
  }

  static bool _starts(SessionAction a) =>
      a is ProposeMissionAction ||
      a is ProposeEcoAction ||
      a is ProposeTrialAction ||
      a is ProposeAbyssAction ||
      a is ProposeRiftAction ||
      a is StartTutorialAction;

  /// IR CON (free_movement.md § 2.5): desde [from] a [to] solo fuera de
  /// batalla y de la Travesía / TUTORIAL; a una mazmorra, solo si está en
  /// el campo sin resultado.
  static bool canJoin(GameSession from, GameSession to) {
    bool calm(GameSession s) =>
        (s.mode == SessionMode.lobby || s.mode == SessionMode.field) &&
        s.result == null &&
        s.run == null &&
        s.tutorial == null;
    return calm(from) && calm(to);
  }

  /// Dónde está la instancia [key], listo para mostrar.
  String placeLabel(SessionWorld w, String key) {
    if (key == kTownRoom) return 'Pueblo';
    if (key == kArenaRoom) return 'Arena';
    final r = w.rooms[key];
    if (key == kArenaRoom) return 'Coliseo';
    if (!SessionWorld.isDungeon(key)) return MiningRules.placeName(key);
    if (r == null) return 'Mazmorra';
    if (r.tutorial != null) return 'Tutorial';
    final id = r.mission?.missionId ?? r.vote?.missionId ?? r.prep?.missionId;
    return (id == null ? null : engine.missionOf(r, id)?.name) ?? 'Mazmorra';
  }

  /// [placeLabel] as a [LogLine], so the chat shows it in the active
  /// language (biome and mine names stay es-AR for now).
  LogLine placeLine(SessionWorld w, String key) {
    LogLine k(String id, String es) => LogLine.named('ui.battle_log.sys.place.$id', es);
    final es = placeLabel(w, key);
    if (key == kTownRoom) return k('town', es);
    if (key == kArenaRoom) return k('arena', es);
    if (!SessionWorld.isDungeon(key)) {
      return ShopInteriorRules.isShop(key) ? k('shop', es) : LogLine.raw(es);
    }
    final r = w.rooms[key];
    if (r?.tutorial != null) return k('tutorial', es);
    if (es == 'Mazmorra') return k('dungeon', es);
    final id = r?.mission?.missionId ?? r?.vote?.missionId ?? r?.prep?.missionId;
    if (id == null) return LogLine.raw(es);
    final slug = id
        .replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}')
        .replaceAll(RegExp('[^a-z0-9_]'), '_');
    return LogLine.named('data.missions.$slug.name', es);
  }

  /// Clave de destino de la instancia [key] (free_movement.md § 3):
  /// `pueblo`, el id del bioma o `m:<misión>`; vacía si no hay misión.
  String placeId(SessionWorld w, String key) {
    if (!SessionWorld.isDungeon(key)) return key;
    final r = w.rooms[key];
    if (r == null || r.tutorial != null) return '';
    final id = r.mission?.missionId ?? r.vote?.missionId ?? r.prep?.missionId;
    return id == null ? '' : 'm:$id';
  }
}

/// One side of a duel: a connected human, by its key, or an [npc].
class DuelSide {
  const DuelSide.human(String this.key) : npc = null;
  const DuelSide.npc(BattlePartyMember this.npc) : key = null;
  final String? key;
  final BattlePartyMember? npc;
}

/// Un paso del mundo en curso.
class _W {
  _W(this.we, this.w);
  final WorldEngine we;
  final SessionWorld w;
  final out = <String, List<SessionEvent>>{};

  SessionEngine get engine => we.engine;

  void _emit(Iterable<String> ids, List<SessionEvent> evs) {
    if (evs.isEmpty) return;
    for (final id in ids) {
      out.putIfAbsent(id, () => []).addAll(evs);
    }
  }

  /// Guarda el resultado de [key] y comparte lo común con las demás.
  void put(String key, SessionStep step, {Iterable<String> also = const []}) {
    w.rooms[key] = step.state;
    _emit({...step.state.players.keys, ...also}, step.events);
    _share(key);
  }

  void _share(String from) {
    final src = w.rooms[from]!;
    for (final k in [...w.rooms.keys]) {
      if (k == from) continue;
      final o = w.rooms[k]!;
      final lost = !_same(o.lostLoot, src.lostLoot);
      if (identical(o.town, src.town) &&
          !lost &&
          identical(o.atlas, src.atlas) &&
          o.combatMode == src.combatMode &&
          o.turnTimer == src.turnTimer &&
          o.worldId == src.worldId &&
          o.worldName == src.worldName &&
          o.pausedBy == src.pausedBy &&
          o.pausedName == src.pausedName &&
          identical(o.tutorialInvite, src.tutorialInvite) &&
          o.ownerId == src.ownerId) {
        continue;
      }
      final n = o.copy()
        ..town = src.town
        ..atlas = src.atlas
        ..combatMode = src.combatMode
        ..turnTimer = src.turnTimer
        ..worldId = src.worldId
        ..worldName = src.worldName
        ..pausedBy = src.pausedBy
        ..pausedName = src.pausedName
        ..tutorialInvite = src.tutorialInvite
        ..ownerId = src.ownerId;
      if (lost) {
        n.lostLoot
          ..clear()
          ..addAll(src.lostLoot);
      }
      w.rooms[k] = n;
    }
  }

  static bool _same<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  /// Una instancia nueva, vacía, con lo común del pueblo.
  GameSession _fresh(String? place) {
    var seq = 0;
    for (final r in w.rooms.values) {
      if (r.seq > seq) seq = r.seq;
    }
    final n = w.town.copy()
      ..mode = SessionMode.lobby
      ..mission = null
      ..battle = null
      ..vote = null
      ..prep = null
      ..result = null
      ..afterLevelUp = null
      ..eco = null
      ..ecoOwner = null
      ..trial = null
      ..abyss = null
      ..abyssOwner = null
      ..rift = null
      ..tutorial = null
      ..townEditor = null
      ..place = place
      ..seq = seq + 1;
    n.players.clear();
    n.ground.clear();
    n.leaveReady.clear();
    return n;
  }

  /// Pasa [p] y sus compañeros de [from] a [to].
  void _move(SessionPlayer p, String from, String to,
      {String? leave, String? arrive}) {
    final src = w.rooms[from]!;
    final group = [
      p,
      ...src.playerList.where((q) => q.leaderId == p.id),
    ];
    for (final q in group) {
      final first = identical(q, p);
      final r =
          engine.release(w.rooms[from]!, q.id, text: first ? leave : null);
      if (r != null) put(from, r, also: [q.id]);
      var dst = w.rooms[to]!;
      if (dst.seq < src.seq) dst = dst.copy()..seq = src.seq;
      final a = engine.admit(dst, q, text: first ? arrive : null);
      if (a != null) put(to, a);
    }
    _dropEmpty(from);
  }

  void _dropEmpty(String key) {
    if (key == kTownRoom) return;
    final r = w.rooms[key];
    if (r == null || r.players.isNotEmpty) return;
    // Sale el último: la mazmorra de zona queda guardada en el mundo
    // (persistent_dungeons.md § 2), no se descarta.
    if (SessionWorld.isDungeon(key) && r.mission != null) {
      w.rooms[key] = engine.parkDungeon(r);
      _share(key);
    }
    w.rooms.remove(key);
  }

  /// Sale solo de la mazmorra al exterior donde está su entrada (o al
  /// pueblo); la instancia sigue para los demás y se cierra si queda vacía.
  bool leave(String key, SessionPlayer p, int? poiId) {
    final s = w.rooms[key]!;
    if (!SessionWorld.isDungeon(key) ||
        !engine.canLeave(s, p.id, poiId: poiId)) {
      return false;
    }
    final place = s.place;
    final to = place ?? kTownRoom;
    w.rooms.putIfAbsent(to, () => _fresh(place)..instance = to);
    final zone = s.mission?.zone ?? 0;
    final label = we.placeLabel(w, to);
    _move(p, key, to,
        leave: '${p.name} salió de la mazmorra.',
        arrive: '${p.name} salió de la mazmorra.');
    // Aparece frente a la entrada de esa zona (si el lugar la tiene).
    final dst = w.rooms[to]!;
    final ent =
        engine.mapFor(dst).entrances.where((e) => e.zone == zone).firstOrNull;
    final q = dst.players[p.id];
    if (ent != null && q != null) {
      final n = dst.copy();
      n.players[p.id]!
        ..x = ent.front.x
        ..y = ent.front.y;
      w.rooms[to] = n;
    }
    _emit([p.id], [
      SystemMessageEvent('Volviste a $label.', LogLine(
          'ui.battle_log.sys.back_to', {'place': we.placeLine(w, to)}))
    ]);
    return true;
  }

  /// IR CON [targetId] (free_movement.md § 2.5): pasa a [p] (y sus
  /// compañeros) a la instancia del otro, a su posición.
  bool join(String key, SessionPlayer p, String targetId) {
    final to = w.roomOf(targetId);
    if (to == null || to == key || p.isCompanion) return false;
    if (!WorldEngine.canJoin(w.rooms[key]!, w.rooms[to]!)) return false;
    final target = w.rooms[to]!.players[targetId];
    if (target == null || target.isCompanion) return false;
    _move(p, key, to,
        leave: '${p.name} fue con ${target.name}.', arrive: '${p.name} llegó.');
    final dst = w.rooms[to]!;
    if (!dst.players.containsKey(p.id)) return false;
    final n = dst.copy();
    for (final q in n.playerList) {
      if (q.id != p.id && q.leaderId != p.id) continue;
      q
        ..x = target.x
        ..y = target.y;
    }
    w.rooms[to] = n;
    return true;
  }

  bool travel(String key, SessionPlayer p, String place,
      {int? ecoZone, int? stone}) {
    final s = w.rooms[key]!;
    final portal = ecoZone == null ? null : EcoPortalRules.of(ecoZone);
    if (ecoZone != null && portal?.biome != place) return false;
    if (s.mode != SessionMode.lobby ||
        s.run != null ||
        p.isCompanion ||
        SessionWorld.isDungeon(key) ||
        !(HomeInteriorRules.isHome(place) || HomeInteriorRules.isHome(s.place)
            ? HomeInteriorRules.canTravel(s.place, place) &&
                HomeInteriorRules.housesOf(s.town).isNotEmpty
            : ShopInteriorRules.isShop(place) || ShopInteriorRules.isShop(s.place)
            ? ShopInteriorRules.canTravel(s.place, place)
            : stone != null
            ? MineStoneRules.placeOf(s.place, stone) == place &&
                MineStoneRules.canGo(
                    s.town, p.profile.name, s.place, p.x, p.y, stone,
                    worldId: s.worldId)
            : MiningRules.isMine(place) || MiningRules.isMine(s.place)
            ? MiningRules.canTravel(s.place, place)
            : BiomeRules.canTravelTo(place,
                unlockedZone: ZoneRules.worldZone(s.town, p.profile)))) {
      return false;
    }
    final fromMine = MiningRules.parse(s.place);
    final to = place == kPueblo ? kTownRoom : place;
    if (to == key && portal == null) return false;
    if (to != key) {
      w.rooms.putIfAbsent(
          to, () => _fresh(to == kTownRoom ? null : to)..instance = to);
      final name = MiningRules.placeName(place);
      _move(p, key, to,
          leave: '${p.name} viajó a $name.', arrive: '${p.name} llegó.');
      // Out of a mine: in front of its entrance (mining_smithing.md § 1.1);
      // between levels, at the way up or the shaft (§ 1.4).
      var arrive = stone == null
          ? MiningRules.arrival(s.place, place, worldId: s.worldId)
          : MineStoneRules.arrival(s.place, stone, worldId: s.worldId);
      // Into / out of the shop (player_shop.md § 6).
      if (ShopInteriorRules.isShop(place)) arrive = ShopInteriorRules.arrival;
      if (ShopInteriorRules.isShop(s.place)) {
        arrive = ShopInteriorRules.townFront(
            TownPlan.landmarksOf(s.town), s.town.origin);
      }
      if (ShopInteriorRules.isShop(place) || ShopInteriorRules.isShop(s.place)) {
        arrive = ShopInteriorRules.safeLanding(place, s.town, arrive!);
      }
      // Into / out of the player house (player_house.md § 2).
      if (HomeInteriorRules.isHome(place)) arrive = HomeInteriorRules.arrival;
      if (HomeInteriorRules.isHome(s.place)) {
        arrive = HomeInteriorRules.townFront(s.town);
      }
      if (HomeInteriorRules.isHome(place) || HomeInteriorRules.isHome(s.place)) {
        arrive = HomeInteriorRules.safeLanding(place, s.town, arrive!);
      }
      if ((fromMine != null || arrive != null) &&
          w.rooms[to]!.players.containsKey(p.id)) {
        final n = w.rooms[to]!.copy();
        final f = arrive ??
            MiningRules.entranceFront(fromMine!.$1, fromMine.$2);
        for (final q in n.playerList) {
          if (q.id != p.id && q.leaderId != p.id) continue;
          q
            ..x = f.x
            ..y = f.y
            ..moving = false;
        }
        w.rooms[to] = n;
      }
    }
    // ECOS: frente al portal de esa zona (ecos_zone.md § 5).
    if (portal != null && w.rooms[to]!.players.containsKey(p.id)) {
      final n = w.rooms[to]!.copy();
      final f = portal.front;
      for (final q in n.playerList) {
        if (q.id != p.id && q.leaderId != p.id) continue;
        q
          ..x = f.x
          ..y = f.y
          ..moving = false;
      }
      w.rooms[to] = n;
    }
    return true;
  }

  /// ENTRAR: a la instancia de amigos que juegan lo mismo, o a una nueva.
  bool enter(String key, SessionPlayer p, SessionAction a,
      {List<String> guests = const []}) {
    final s = w.rooms[key]!;
    // Valida como si propusiera acá (sin guardar nada).
    final probe = engine.apply(s, p.id, a);
    if (probe == null) return false;
    final join = _joinable(a);
    if (join != null) {
      _move(p, key, join,
          leave: '${p.name} entró a ${we.placeLabel(w, join)}.',
          arrive: '${p.name} se sumó.');
      return true;
    }
    final to = 'd${w.nextDungeon++}';
    w.rooms[to] = _fresh(s.place)..instance = to;
    final (px, py) = (p.x, p.y);
    _move(p, key, to, leave: null);
    final origin = {p.id: (key, s.place)};
    for (final id in guests) {
      final from = w.roomOf(id);
      if (from == null || from == to) continue;
      origin[id] = (from, w.rooms[from]!.place);
      _move(w.rooms[from]!.players[id]!, from, to);
    }
    // Mismo lugar (p. ej. frente al portal de Ecos, ecos_zone.md § 4).
    if (w.rooms[to]!.players[p.id] case final q?) {
      q
        ..x = px
        ..y = py;
    }
    final ok = _start(to, p.id, a);
    if (!ok) {
      for (final e in origin.entries) {
        final back = w.rooms[to]?.players[e.key];
        if (back == null) continue;
        final (room, place) = e.value;
        w.rooms.putIfAbsent(room, () => _fresh(place)..instance = room);
        _move(back, to, room);
      }
      w.rooms.remove(to);
      return false;
    }
    if (w.rooms[key] case final src?) {
      _emit(src.players.keys,
          [
            SystemMessageEvent(
                '${p.name} entró a ${we.placeLabel(w, to)}.',
                LogLine('ui.battle_log.sys.entered',
                    {'a': p.name, 'place': we.placeLine(w, to)}))
          ]);
    }
    return true;
  }

  // ---- arena (tournament.md § 6) ----

  /// Fighter ids: the first of each side is [DuelMatch.a] / [DuelMatch.b]
  /// (it stands for the side in the result); teammates add a letter.
  bool startDuel(String fight, List<DuelSide> a, List<DuelSide> b, int seed,
      Set<String> entrants) {
    String fid(String side, int i) =>
        i == 0 ? side : '$side${String.fromCharCode(97 + i)}';
    final sides = {
      for (var i = 0; i < a.length; i++) fid(DuelMatch.a, i): a[i],
      for (var i = 0; i < b.length; i++) fid(DuelMatch.b, i): b[i],
    };
    final ids = <String, String>{};
    final members = <String, BattlePartyMember>{};
    for (final e in sides.entries) {
      var m = e.value.npc;
      if (e.value.key case final key?) {
        final id = w.playerOfKey(key);
        if (id == null || ids.containsValue(id) || !_free(id)) return false;
        ids[e.key] = id;
        m = engine.partyMember(w.rooms[w.roomOf(id)]!.players[id]!);
      }
      members[e.key] = BattlePartyMember(
        id: e.key,
        name: m!.name,
        build: m.build,
        fusedSkillId: m.fusedSkillId,
        extraSkills: m.extraSkills,
        skillScale: m.skillScale,
      );
    }
    final room = _fresh(null)..instance = kArenaRoom;
    w.arenaKeys
      ..clear()
      ..addAll({
        for (final e in sides.entries)
          if (e.value.key case final key?) e.key: key
      });
    w.arenaEntrants
      ..clear()
      ..addAll(entrants)
      ..addAll(w.arenaKeys.values);
    w.duelResult = null;
    w.rooms[kArenaRoom] = room
      ..mode = SessionMode.battle
      ..battle = SessionBattle(
        id: room.seq,
        state: engine.battles
            .startDuel(
                a: members[DuelMatch.a]!,
                b: members[DuelMatch.b]!,
                withA: [
                  for (var i = 1; i < a.length; i++) members[fid(DuelMatch.a, i)]!
                ],
                withB: [
                  for (var i = 1; i < b.length; i++) members[fid(DuelMatch.b, i)]!
                ],
                seed: seed)
            .state,
        fieldEnemyId: -1,
        boss: false,
        elite: false,
        wait: DuelRules.introSec,
        duel: DuelMatch(
          fight: fight,
          turnSec: DuelRules.turnSec(room.turnTimer.seconds),
          seats: {
            for (final id in sides.keys)
              id: DuelSeat(
                  npc: !ids.containsKey(id),
                  playerId: ids[id],
                  away: ids.containsKey(id) ? DuelRules.reconnectSec : 0),
          },
        ),
      );
    for (final id in ids.values) {
      final from = w.roomOf(id)!;
      _move(w.rooms[from]!.players[id]!, from, kArenaRoom);
    }
    return true;
  }

  bool arenaEnter(String key, SessionPlayer p, String fight) {
    final b = w.rooms[kArenaRoom]?.battle;
    if (key == kArenaRoom ||
        b?.duel?.fight != fight ||
        b!.endTimer != null ||
        p.isCompanion ||
        w.town.pausedBy != null ||
        !_free(p.id)) {
      return false;
    }
    _move(p, key, kArenaRoom);
    return true;
  }

  /// Fighters don't leave: they give up.
  bool arenaLeave(String key, SessionPlayer p) {
    if (key != kArenaRoom ||
        p.isCompanion ||
        w.rooms[key]!.battle?.duel?.fighterOf(p.id) != null) {
      return false;
    }
    _move(p, key, kTownRoom);
    return true;
  }

  /// A fighter that comes back to the world goes straight to its duel.
  void arenaBack(String id) {
    final key = w.duelKeyOf(id);
    if (key == null ||
        !w.arenaKeys.containsValue(key) ||
        !w.rooms.containsKey(kArenaRoom)) {
      return;
    }
    _move(w.town.players[id]!, kTownRoom, kArenaRoom);
  }

  /// Who controls each fighter, worked out again after every change: the
  /// connection that owns its key, if it is in the arena. Closes a
  /// finished or empty arena.
  void _arena() {
    var r = w.rooms[kArenaRoom];
    final b = r?.battle, m = b?.duel;
    if (r != null && (m == null || m.done)) {
      final duel = b?.state.duel;
      if (duel?.winner case final winner?) {
        w.duelResult = DuelResult(m!.fight, winner, duel!.end!, {
          for (final e in duel.fighters.entries)
            if (e.value.actions > 0 && !m.seats[e.key]!.npc)
              if (w.arenaKeys[e.key] case final key?) key
        });
      }
      for (final p in [...r.playerList.where((q) => !q.isCompanion)]) {
        if (!(w.rooms[kArenaRoom]?.players.containsKey(p.id) ?? false)) {
          continue;
        }
        _move(w.rooms[kArenaRoom]!.players[p.id]!, kArenaRoom, kTownRoom);
      }
      for (final p in [...?w.rooms[kArenaRoom]?.playerList]) {
        if (!w.rooms.containsKey(kArenaRoom)) break;
        _move(p, kArenaRoom, kTownRoom);
      }
      w.rooms.remove(kArenaRoom);
      r = null;
    }
    if (r == null) {
      w.arenaKeys.clear();
      w.arenaEntrants.clear();
      return;
    }
    final now = {
      for (final e in w.arenaKeys.entries)
        e.key: switch (w.playerOfKey(e.value)) {
          final id? when r.players.containsKey(id) => id,
          _ => null,
        }
    };
    final on = r.players.keys.any((id) {
      final key = w.duelKeyOf(id);
      return key != null && w.arenaEntrants.contains(key);
    });
    if (m!.clockOn == on &&
        now.entries.every((e) => m.seats[e.key]!.playerId == e.value)) {
      return;
    }
    final n = r.copy();
    final d = n.battle!.duel!..clockOn = on;
    for (final e in now.entries) {
      d.seats[e.key]!.playerId = e.value;
    }
    w.rooms[kArenaRoom] = n;
  }

  // ---- group tutorial (combat_tutorial.md § 1.1) ----

  void _setInvite(TutorialInvite? i) =>
      we.setAll(w, (r) => r.copy()..tutorialInvite = i);

  /// [id] can be taken into a tutorial: out of missions and fights.
  bool _free(String id) {
    final key = w.roomOf(id);
    final r = w.rooms[key];
    return key != null &&
        r != null &&
        key != kArenaRoom &&
        !SessionWorld.isDungeon(key) &&
        r.mode == SessionMode.lobby &&
        r.run == null;
  }

  bool invite(String key, SessionPlayer p) {
    if (w.town.tutorialInvite != null ||
        w.town.pausedBy != null ||
        p.isCompanion ||
        !_free(p.id) ||
        w.allPlayers.every((q) => q.isCompanion || q.id == p.id)) {
      return false;
    }
    _setInvite(TutorialInvite(w.nextInvite++, p.id, p.name));
    return true;
  }

  /// The open invite, only if it is [id] (late messages do nothing).
  TutorialInvite? _invite(int id) {
    final i = w.town.tutorialInvite;
    return i?.id == id && w.town.pausedBy == null ? i : null;
  }

  bool answerInvite(String key, SessionPlayer p, int id, bool join) {
    final i = _invite(id);
    if (i == null ||
        p.isCompanion ||
        p.id == i.byId ||
        (join ? i.yes.containsKey(p.id) : i.no.contains(p.id))) {
      return false;
    }
    _setInvite(i.answer(p.id, p.name, join: join));
    return true;
  }

  bool cancelInvite(String key, SessionPlayer p, int id) {
    if (_invite(id)?.byId != p.id) return false;
    _setInvite(null);
    return true;
  }

  /// Starts with who joined and is free now; the rest stay put. [finish]
  /// closes the invite (the inviter is now in an instance).
  bool startInvite(String key, SessionPlayer p, int id) {
    final i = _invite(id);
    if (i == null || i.byId != p.id || !_free(p.id)) return false;
    return enter(key, p, const StartTutorialAction(companions: false),
        guests: [
          for (final q in i.yes.keys)
            if (_free(q)) q
        ]);
  }

  /// Closes the invite when the inviter left or went into an instance.
  void _pruneInvite() {
    final i = w.town.tutorialInvite;
    if (i == null) return;
    final at = w.roomOf(i.byId);
    final next = at == null || SessionWorld.isDungeon(at)
        ? null
        : i.only((id) => w.roomOf(id) != null);
    if (!identical(next, i)) _setInvite(next);
  }

  /// Aplica la acción en la instancia nueva y resuelve sola la votación y
  /// el LISTO (es el único humano).
  bool _start(String key, String id, SessionAction a) {
    final s = w.rooms[key]!;
    final step = engine.apply(s, id, a);
    if (step == null) return false;
    put(key, step);
    for (var i = 0; i < 3; i++) {
      final r = w.rooms[key]!;
      if (r.mode == SessionMode.prep) {
        for (final h in r.playerList.where((q) => !q.isCompanion)) {
          final ready =
              engine.apply(w.rooms[key]!, h.id, const ReadyAction(true));
          if (ready != null) put(key, ready);
        }
      }
      if (r.mode != SessionMode.lobby && r.mode != SessionMode.prep) break;
      put(key, engine.tick(w.rooms[key]!, 0, world: false));
    }
    final r = w.rooms[key]!;
    return r.mode != SessionMode.lobby && r.mode != SessionMode.prep;
  }

  /// La instancia de mazmorra a la que se suma quien hace [a], o `null`.
  String? _joinable(SessionAction a) {
    for (final e in w.rooms.entries) {
      if (!SessionWorld.isDungeon(e.key)) continue;
      final r = e.value;
      final m = r.mission;
      if (m == null ||
          r.result != null ||
          r.tutorial != null ||
          r.run != null ||
          r.players.length >= engine.maxPlayers ||
          !(r.mode == SessionMode.field || r.mode == SessionMode.battle)) {
        continue;
      }
      final hit = switch (a) {
        ProposeMissionAction(:final missionId) =>
          m.missionId == missionId && r.eco == null,
        ProposeTrialAction(:final trial) =>
          m.missionId == TrialRules.missionId && r.trial == trial,
        ProposeAbyssAction(:final boss) =>
          m.missionId == AbyssRules.missionId && r.abyss == boss,
        ProposeRiftAction(:final uid) =>
          m.missionId == WorldEventRules.riftMissionId && r.rift == uid,
        _ => false,
      };
      if (hit) return e.key;
    }
    return null;
  }

  /// Cierra las mazmorras que volvieron al pueblo y los lugares vacíos;
  /// recalcula quién está en otro lado.
  WorldStep finish() {
    for (final k in [...w.rooms.keys]) {
      final r = w.rooms[k];
      if (r == null || k == kTownRoom) continue;
      if (SessionWorld.isDungeon(k) &&
          r.mode == SessionMode.lobby &&
          r.mission == null &&
          r.vote == null &&
          r.prep == null &&
          r.run == null) {
        for (final p in [...r.playerList.where((q) => !q.isCompanion)]) {
          if (!(w.rooms[k]?.players.containsKey(p.id) ?? false)) continue;
          _move(w.rooms[k]!.players[p.id]!, k, kTownRoom,
              arrive: '${p.name} volvió al pueblo.');
        }
        // Compañeros sueltos (sin líder en la instancia).
        for (final p in [...?w.rooms[k]?.playerList]) {
          if (!w.rooms.containsKey(k)) break;
          _move(p, k, kTownRoom);
        }
        w.rooms.remove(k);
        continue;
      }
      _dropEmpty(k);
    }
    _arena();
    if (we.split) SessionEngine.guardRule('tourney', tourneySync);
    _pruneInvite();
    _away();
    _shop();
    return WorldStep(out);
  }

  /// One fixed shop counter per player of the world, wherever they are
  /// (player_shop.md § 6): kept until they leave the world.
  void _shop() {
    if (!we.split) return;
    final all = {
      for (final p in w.allPlayers)
        if (!p.isCompanion) p.id: p,
    };
    final ids = [for (final o in w.town.shopSlots) o?.id];
    for (var i = 0; i < ids.length; i++) {
      if (!all.containsKey(ids[i])) ids[i] = null;
    }
    for (final id in all.keys) {
      if (ids.contains(id)) continue;
      final free = ids.indexOf(null);
      if (free >= 0) {
        ids[free] = id;
      } else if (ids.length < ShopInteriorRules.counterTiles.length) {
        ids.add(id);
      }
    }
    while (ids.isNotEmpty && ids.last == null) {
      ids.removeLast();
    }
    final slots = [
      for (final id in ids)
        if (all[id] case final p?)
          ShopSlot(p.id, p.name,
              [for (final l in p.profile.life.stall.listings.take(4)) l.cell])
        else
          null,
    ];
    final sig = [
      ...w.rooms.keys,
      for (final o in slots)
        o == null ? '' : '${o.id}\u0001${o.name}\u0001${o.cells.join(',')}',
    ].join('\u0002');
    if (sig == w.shopSig) return;
    w.shopSig = sig;
    for (final k in [...w.rooms.keys]) {
      final r = w.rooms[k]!.copy()..shopSlots = slots;
      w.rooms[k] = r;
      if (!ShopInteriorRules.isShop(r.place)) continue;
      // Nobody ends up inside a counter that just appeared.
      final map = engine.mapFor(r);
      for (final p in r.playerList) {
        if (!WorldRules.collides(map, p.x, p.y)) continue;
        final to = WorldRules.safeLanding(map, WorldPoint(p.x, p.y));
        p
          ..x = to.x
          ..y = to.y
          ..epoch += 1;
      }
    }
  }

  void _away() {
    if (!we.split) return;
    final where = <String, String>{};
    final ids = <String, String>{};
    final busy = <String, bool>{};
    final sig = StringBuffer();
    for (final e in w.rooms.entries) {
      final label = we.placeLabel(w, e.key);
      where[e.key] = label;
      ids[e.key] = we.placeId(w, e.key);
      busy[e.key] = !WorldEngine.canJoin(e.value, e.value);
      for (final p in e.value.playerList) {
        if (p.isCompanion) continue;
        sig.write(
            '${p.id}\u0001${p.name}\u0001$label\u0001${ids[e.key]}\u0001${busy[e.key]}\u0002');
      }
    }
    final key = sig.toString();
    if (key == w.awaySig) return;
    w.awaySig = key;
    for (final k in [...w.rooms.keys]) {
      final r = w.rooms[k]!;
      final away = [
        for (final e in w.rooms.entries)
          if (e.key != k)
            for (final p in e.value.playerList)
              if (!p.isCompanion)
                AwayPlayer(
                    p.id, p.name, where[e.key]!, ids[e.key]!, busy[e.key]!),
      ];
      w.rooms[k] = r.copy()..away = away;
    }
  }
}
