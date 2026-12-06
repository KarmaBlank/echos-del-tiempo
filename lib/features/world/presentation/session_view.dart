import '../../../game_engine/models/duel.dart';
import '../../combat/domain/duel_view.dart';
import '../../../game_engine/models/battle_state.dart';
import '../../../game_engine/models/atlas.dart';
import '../../../game_engine/models/bestiary.dart';
import '../../../game_engine/models/battle_event.dart';
import '../../../game_engine/models/game_map.dart';
import '../../../game_engine/models/game_session.dart';
import '../../../game_engine/models/loot.dart';
import '../../../game_engine/rules/atlas_rules.dart';
import '../../../game_engine/rules/session_engine.dart' show battleAgreesOrder;

/// Panel abierto sobre el mapa (`panel` del prototipo).
///
/// `inventory` es el panel de personaje abierto en la pestaña INVENTARIO
/// (tecla I).
/// `ecoPortal`: el Portal del Eco del pueblo (ECOS y ATLAS,
/// docs/specs/ecos_atlas.md).
/// `ascension`: la Estatua del Tiempo (PRUEBAS y ASCENSIÓN,
/// docs/specs/ascension.md).
enum WorldPanel {
  /// Kitchen station of the player house (player_house.md § 8.2).

  /// Weapon rack of the player house: pick what it shows (§ 8.2).
  homeRack,

  /// Miners of a mine level: picks and upgrades (mining_smithing.md § 1.7).
  miners,

  missionBoard,

  /// Region waystones: fast travel inside a biome (biome_regions.md § 4).
  waystone,

  /// Waystones inside a mine (mining_smithing.md § 1.1.1).
  mineStone,

  /// ARMERÍA: comprar y vender armas (v0.32.3).
  armory,

  /// FORJA: mejorar, condensar y fusionar (v0.32.3).
  forge,

  /// TALLER DE OFICIOS del pueblo (town_loop.md § 2.1, v0.32.3).
  workshop,

  /// The town kitchen (farming.md § 17): RECETAS / COMIDAS / COLECCIÓN.
  kitchen,
  character,
  prep,
  inventory,
  ecoPortal,

  /// Portal de Ecos de una zona, en el exterior de su bioma
  /// (ecos_zone.md § 4).
  ecoZone,
  ascension,

  /// Mapa del piso en grande (tecla M, v0.8.1; exploration.md § "HUD").
  map,

  /// El alijo de la cuenta (tecla B; characters.md § 3.2).
  stash,

  /// La party jugando solo (tecla P, solo en el pueblo;
  /// docs/specs/solo_party.md § 2.3).
  party,

  /// El pozo Loot perdido del pueblo (missions.md § "Loot perdido").
  lostLoot,

  /// Puesto del agropecuario (fishing.md § 5).
  trader,

  /// The player's own stall (player_shop.md § 5), from its town spot.
  stall,

  /// Fuente rúnica: mejoras del pueblo (farming.md § 6).
  fountain,

  /// Mapa de viaje: pueblo y biomas (overworld_biomes.md § 1).
  travel,

  /// Habitante de un bioma (overworld_biomes.md § 9).
  biomeNpc,

  /// Pescador nativo del bioma (fishing.md § 12).
  biomeFisher,

  /// Mine NPC dialogue (cozy_life.md § 3).
  mineNpc,

  /// A neighbour's apprentice dialogue (apprentices.md § 2).
  apprentice,

  /// NPC hecho con datos (npc_editor.md § 6): charla del cuadro de diálogo.
  customNpc,

  /// A world event actor: talk, shop or rift (world_events.md § 6).
  worldEvent,

  /// Registro de encargos de los habitantes (overworld_biomes.md § 10.2).
  questLog,

  /// The Coliseum managed at its NPC: sign up, bracket, prizes
  /// (ux_journey.md § 4, decision 11).
  tourney,

  /// ASIGNAR CASAS from the rune fountain (town_editor.md § 1.1).
  houses,

  /// HABITANTES: who lives in town (town_editor.md § 1.2).
  residents,
  /// Un ayudante (granjero o pescador): semillas, tareas y cofre
  /// (farming.md § 8, v0.25.5).
  helper,

  /// Coop / barn: the animals, their care and the hay store
  /// (animals.md § 5).
  animals,

  /// Altar de la Ofrenda del jefe vencido (persistent_dungeons.md § 4).
  offering,
}

/// Una línea del chat (`addChat`): de un jugador o de sistema (`sys`).
class ChatLine {
  const ChatLine(this.from, this.text);
  const ChatLine.system(this.text) : from = null;

  /// Nombre de quien escribió; `null` = mensaje de sistema.
  final String? from;
  final String text;

  bool get system => from == null;
}

/// Aviso de interacción cerca de algo (`[E] ...` del prototipo).
enum WorldPrompt {
  missionBoard('[E] Ver misiones'),
  armory('[E] Armería'),
  forge('[E] Forja'),
  workshop('[E] Taller de oficios'),

  /// The town kitchen door (farming.md § 17).
  kitchen('[E] Cocina'),
  seal('[E] Activar sello'),
  merchant('[E] Tienda y herrería'),

  /// Frente al Portal del Eco del pueblo.
  ecoPortal('[E] Portal del Eco'),

  /// Frente al portal de Ecos de una zona (ecos_zone.md § 4).
  ecoZone('[E] Portal de Ecos'),

  /// Frente a la Estatua del Tiempo (ascension.md § 1).
  statue('[E] Estatua del Tiempo'),

  /// Frente a la torrecita del Loot perdido (v0.20.22).
  lostLoot('[E] Loot perdido'),

  /// Punto de pesca del lago (fishing.md § 4).
  fishing('[E o clic] Pescar'),

  /// Puesto del agropecuario (fishing.md § 5).
  trader('[E] Agropecuario'),

  /// The player's own counter inside the shop (player_shop.md § 6).
  stall('[E] Mi puesto'),

  /// The TIENDA door in town (player_shop.md § 6).
  shop('[E] Entrar a la tienda'),

  /// Cartel del lago.
  sign('[E] Leer cartel'),

  /// Al lado de un granjero o un pescador (G: la huerta usa E).
  helper('[G] Ayudante'),

  /// Al lado del cofre de una huerta o un lago.
  chest('[E] Recoger cofre'),

  /// Fuente rúnica (farming.md § 6).
  fountain('[E] Fuente rúnica'),

  /// Huerta: el texto real (arar, plantar, regar, cosechar) va en
  /// [SessionView.promptText].
  farm('[E] Huerta'),

  /// Frente a la entrada de una zona (mapa del mundo). El texto real
  /// (`[E] Entrar: <zona>`, bloqueada, próximamente) va en
  /// [SessionView.promptText].
  entrance('[E] Entrar'),

  /// Sobre una escalera (`[E] Bajar al piso N` / `[E] Subir al piso N`).
  stairs('[E] Escalera'),

  /// Frente a un punto de interés del piso (worldgen.md § 11.3). El texto
  /// real va en [SessionView.promptText].
  poi('[E] Usar'),

  /// Nothing to use in front, in a dungeon or a wild biome: the action
  /// button slashes (slash.md § 3).
  attack('[E / clic] Atacar'),

  /// Something already used (a wilds chest or shrine today): grey, no
  /// key; the text goes in [SessionView.promptText].
  spent('Ya lo usaste');

  const WorldPrompt(this.label);

  /// The es-AR text; the shown one is [key] (docs/specs/i18n.md).
  final String label;

  /// Key of the shown text in `ui.world`.
  String get key => 'ui.world.prompt.$name';
}

/// Lo que la UI dibuja: el snapshot autoritativo de la sesión + el
/// estado propio del cliente (panel, avisos, registro). Inmutable; el
/// `SessionController` emite uno nuevo en cada tick o acción.
class SessionView {
  const SessionView({
    required this.session,
    required this.localId,
    required this.map,
    this.panel,
    this.prompt,
    this.messages = const [],
    this.chat = const [],
    this.battleEvents = const [],
    this.battleEventSeq = 0,
    this.roomCode,
    this.disconnected,
    this.saveError,
    this.saving = false,
    this.missionLoot = const [],
    this.promptText,
    this.atlas,
    this.atlasGain,
    this.bestiary,
    this.companions = const [],
    this.auto = const {},
    this.actingId,
  });

  /// El miembro activo de la party (solo_party.md § 6): sobre quién
  /// actúan los paneles de personaje, inventario y tiendas. `null` = el
  /// jugador local.
  final String? actingId;

  /// Id del miembro activo (el local si no hay otro elegido o ya no está).
  String get actorId {
    final a = actingId;
    return a != null && isCompanion(a) && session.players.containsKey(a)
        ? a
        : localId;
  }

  /// El jugador que muestran los paneles de personaje (ver [actorId]).
  SessionPlayer? get actor => session.players[actorId];

  /// El miembro activo es un compañero (no el jugador local).
  bool get actingCompanion => actorId != localId;

  /// Compañeros de la party de este dispositivo (ids de jugador, en
  /// orden; docs/specs/solo_party.md). Vacío con red.
  final List<String> companions;

  /// Compañeros con AUTO prendido.
  final Set<String> auto;

  /// [playerId] es un compañero de este dispositivo.
  bool isCompanion(String? playerId) => companions.contains(playerId);

  /// Este dispositivo elige las acciones de [playerId] (el local o un
  /// compañero).
  bool controls(String? playerId) =>
      playerId == localId || isCompanion(playerId);

  /// El bestiario de la cuenta de este dispositivo (`null` hasta
  /// cargarlo; docs/specs/bestiary.md § 2).
  final BestiaryProgress? bestiary;

  /// El Atlas de la cuenta de este dispositivo (`null` hasta cargarlo).
  final AtlasProgress? atlas;

  /// Lo que ganó el Atlas local con el último Eco completado (para el
  /// resultado); `null` si todavía no hubo uno en esta misión.
  final AtlasGain? atlasGain;

  /// Texto del aviso cuando depende del contexto (entradas de zona,
  /// escaleras); si es `null` se usa `prompt.label`.
  final String? promptText;

  /// Lo que dice el aviso de interacción (o `null`).
  String? get promptLabel => promptText ?? prompt?.label;

  /// Drops del jugador local desde que empezó la misión actual (o la
  /// última), en orden (`LootDropEvent`). Para la pantalla de resultado.
  final List<LootDrop> missionLoot;

  final GameSession session;
  final String localId;

  /// Mapa actual (`mapFor`): lobby o el de la misión.
  final GameMap map;
  final WorldPanel? panel;
  final WorldPrompt? prompt;

  /// Mensajes de sistema, el más nuevo al final (máx. 50).
  final List<String> messages;

  /// Chat y mensajes de sistema mezclados, el más nuevo al final (máx. 50).
  final List<ChatLine> chat;

  /// Eventos del último paso de batalla (para números de daño).
  final List<BattleEvent> battleEvents;

  /// Sube con cada `BattleStepEvent` (para animar una sola vez).
  final int battleEventSeq;

  /// Código de la sala de red (`Sala: X` del HUD); `null` sin red.
  final String? roomCode;

  /// Motivo si se perdió la sala (p. ej. el host se fue): la pantalla
  /// del juego vuelve al título y lo muestra.
  final String? disconnected;

  /// El progreso no se pudo guardar (se sigue intentando): el HUD lo
  /// avisa en rojo (docs/specs/characters.md § 1.4). `null` = guardado.
  final String? saveError;

  /// Hay algo escribiéndose a disco (pueblo, perfil, niebla): el HUD
  /// muestra el aviso de guardado (docs/specs/save_indicator.md).
  final bool saving;

  SessionMode get mode => session.mode;
  SessionPlayer? get me => session.players[localId];
  bool get mustAllocate => session.mustAllocate(localId);

  /// Le toca al jugador local (o a un compañero suyo sin AUTO) y el host
  /// espera su comando.
  /// Turnos porBando (Travesía, roguelike.md § 6): en el turno del grupo
  /// nadie tiene el turno; manda el primero de los que faltan que maneja
  /// este dispositivo (el local primero, después sus compañeros sin AUTO).
  /// Action queue (turn_modes.md § 3.1): players with a queued command
  /// are skipped.
  String? get groupActor {
    final b = session.battle;
    final st = b?.state;
    if (b == null || st == null || !st.awaitingGroup) return null;
    final ids = [for (final p in st.pendingGroup) p.id];
    bool free(String id) => !auto.contains(id) && !b.queued(id);
    if (ids.contains(localId) && free(localId)) return localId;
    for (final id in ids) {
      if (controls(id) && free(id)) return id;
    }
    return null;
  }

  /// Quien actúa ahora desde este dispositivo (el del turno, o en el
  /// turno del grupo [groupActor]).
  String? get turnActor {
    final st = session.battle?.state;
    final cur = st?.current;
    if (cur != null && cur.isPlayer) return cur.id;
    return groupActor ?? st?.currentId;
  }

  /// [id] may confirm a command now even if the host is animating (it
  /// goes to the action queue; mirrors `SessionEngine.queueOpen`): only in
  /// Por fases / porBando or the front party block of a Por rondas round,
  /// with 2+ human players (never timeline or solo, where companions don't count).
  bool canQueue(String? id) {
    final b = session.battle;
    if (id == null ||
        b == null ||
        b.duel != null ||
        session.tutorial != null) {
      return false;
    }
    final st = b.state;
    if (b.endTimer != null || st.ended || b.queued(id)) return false;
    if (!st.grouped) return false;
    final humans = st.party
        .where((c) =>
            c.isPlayer &&
            !c.isSummon &&
            session.players.containsKey(c.id) &&
            !isCompanion(c.id) &&
            session.players[c.id]?.isCompanion != true)
        .length;
    if (humans < 2) return false;
    final holder = st.current;
    return (st.awaitingGroup || holder != null && holder.isPlayer) &&
        st.pendingGroup.any((c) => c.id == id);
  }

  /// Humans of the block who must agree the queue order (mirrors
  /// `SessionEngine.queueAgreed`, turn_modes.md § 3.1).
  List<String> get _blockHumans {
    final st = session.battle?.state;
    if (st == null) return const [];
    return [
      for (final c in st.pendingGroup)
        if (c.isPlayer &&
            !c.isSummon &&
            session.players[c.id] != null &&
            session.players[c.id]!.isCompanion != true)
          c.id,
    ];
  }

  /// The local player may reorder / agree the queue: it is a pending
  /// human of the block and there is something queued.
  bool get canAgreeQueue {
    final b = session.battle;
    return b != null &&
        battleAgreesOrder(session) &&
        b.queue.isNotEmpty &&
        b.endTimer == null &&
        _blockHumans.contains(localId);
  }

  /// (agreed, needed) of the queue order; `null` without a queue.
  (int, int)? get queueAgreement {
    final b = session.battle;
    if (b == null || b.queue.isEmpty || !battleAgreesOrder(session)) {
      return null;
    }
    final need = _blockHumans;
    return (need.where(b.queueReady.contains).length, need.length);
  }

  /// Entries of the action queue to show, in resolution order. None in
  /// the Mundo, where nobody agrees an order (§ 3.0).
  List<QueuedBattleCommand> get battleQueue => battleAgreesOrder(session)
      ? session.battle?.queue ?? const []
      : const [];

  /// El estado de batalla que se dibuja: en el turno del grupo, con
  /// [groupActor] como el de turno (solo vista; el host no cambia).
  BattleState? get shownBattle {
    final st = session.battle?.state;
    if (st != null && duel != null) return duelSideView(st, duel!, localId);
    final g = groupActor;
    if (st == null || g == null) return st;
    final cur = st.current;
    if (cur != null && cur.isPlayer) return st;
    return st.copy()..currentId = g;
  }

  /// The duel being played here (docs/specs/tournament.md § 6).
  DuelMatch? get duel => session.battle?.duel;

  /// The fighter the local player controls; `null` when watching.
  String? get duelFighter => duel?.fighterOf(localId);

  bool get myTurn {
    final b = session.battle;
    if (b != null && duel != null) {
      return b.waitingForPlayer &&
          !duel!.paused &&
          duelFighter != null &&
          b.state.currentId == duelFighter;
    }
    final cur = turnActor;
    return b != null &&
        (b.waitingForPlayer && !b.queued(cur ?? '') || canQueue(cur)) &&
        controls(cur) &&
        !auto.contains(cur) &&
        (session.players[cur]?.alive ?? false);
  }

  SessionView copyWith({
    GameSession? session,
    GameMap? map,
    WorldPanel? Function()? panel,
    WorldPrompt? Function()? prompt,
    List<String>? messages,
    List<ChatLine>? chat,
    List<BattleEvent>? battleEvents,
    int? battleEventSeq,
  }) =>
      SessionView(
        session: session ?? this.session,
        localId: localId,
        map: map ?? this.map,
        panel: panel != null ? panel() : this.panel,
        prompt: prompt != null ? prompt() : this.prompt,
        messages: messages ?? this.messages,
        chat: chat ?? this.chat,
        battleEvents: battleEvents ?? this.battleEvents,
        battleEventSeq: battleEventSeq ?? this.battleEventSeq,
        roomCode: roomCode,
        disconnected: disconnected,
        saveError: saveError,
        saving: saving,
        missionLoot: missionLoot,
        promptText: prompt != null ? null : promptText,
        atlas: atlas,
        atlasGain: atlasGain,
        bestiary: bestiary,
        companions: companions,
        auto: auto,
        actingId: actingId,
      );
}
