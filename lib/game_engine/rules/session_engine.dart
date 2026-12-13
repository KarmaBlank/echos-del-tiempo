import '../i18n/item_keys.dart';
import 'apprentice_help_rules.dart';
import 'apprentice_rules.dart';
import 'npc_camp_rules.dart';
import 'boss_rules.dart';
import 'gear_v2_rules.dart';
import 'profession_gear_rules.dart';
import 'oficio_storage_rules.dart';
import 'cooking_rules.dart';
import 'meal_price_rules.dart';
import 'weather_rules.dart';
import 'bait_rules.dart';
import 'renown_rules.dart';
import 'dart:math' as math;

import '../data/ascension_catalog.dart';
import '../data/construction_catalog.dart';
import 'life_give_rules.dart';
import 'stall_rules.dart';
import '../data/exploration_catalog.dart';
import '../data/game_catalog.dart';
import '../data/items_catalog.dart';
import '../data/trials_catalog.dart';
import '../data/uniques_catalog.dart';
import '../models/battle_command.dart';
import '../models/battle_event.dart';
import '../models/atlas.dart';
import '../models/battle_state.dart';
import '../models/run_save.dart';
import '../models/attributes.dart';
import '../data/run_boons.dart';
import 'meta_progress_rules.dart';
import '../models/build_wants.dart';
import '../models/combat_mode.dart';
import '../models/eco.dart';
import '../models/fish_line.dart';
import '../models/game_map.dart';
import '../models/game_mode.dart';
import '../models/game_session.dart';
import '../models/item.dart';
import '../models/loot.dart';
import '../models/loot_filter.dart';
import '../models/mission_def.dart';
import '../models/player_profile.dart';
import '../models/session_action.dart';
import '../models/session_event.dart';
import '../models/zone_def.dart';
import '../data/abyss_catalog.dart';
import '../data/achievements_catalog.dart';
import 'achievement_rules.dart';
import 'abyss_rules.dart';
import 'encounter_rules.dart';
import 'atlas_rules.dart';
import 'battle_engine.dart';
import 'quest_track_rules.dart' show QuestTrackRules;
import '../data/npc_talk_catalog.dart' show kNpcTalks, nativeId;
import 'npc_talk_rules.dart';
import 'custom_npc_rules.dart';
import '../models/custom_npc.dart' show kCustomNpcs;
import 'resident_rules.dart' show ResidentRules, kResidentRelics;
import 'resident_milestone_rules.dart';
import 'dungeon_rules.dart';
import 'eco_portal_rules.dart';
import 'eco_rules.dart';
import 'rift_rules.dart';
import 'exploration_rules.dart';
import 'wild_loot_rules.dart';
import 'cozy_rules.dart';
import 'path_rules.dart';
import '../data/cozy_catalog.dart';
import 'goods_rules.dart';
import 'inventory_rules.dart';
import 'js_math.dart';
import 'loot_filter_rules.dart';
import 'loot_rules.dart';
import 'map_fishing.dart';
import 'raft_rules.dart';
import 'map_generator.dart';
import 'mulberry32.dart';
import 'party_limits.dart';
import 'passive_tree_rules.dart';
import 'progression_rules.dart';
import 'reward_offer_rules.dart';
import 'run_rules.dart';
import 'run_tuning.dart';
import 'trial_rules.dart';
import 'tutorial_rules.dart';
import 'duel_npc_rules.dart';
import 'duel_rules.dart';
import '../models/duel.dart';
import 'companion_ai.dart';
import 'consumable_rules.dart';
import 'world_rules.dart';
import 'zone_rules.dart';
import 'ult_rules.dart';
import '../data/ults_v2_catalog.dart';
import '../data/branch_ults_catalog.dart' show kWeaponUltSkills;
import '../data/tuning_catalog.dart';
import '../data/fishing_catalog.dart';
import '../data/town_layout.dart' show TownLayout, TownSpot;
import 'fishing_rules.dart';
import 'farming_rules.dart';
import 'life_tree_rules.dart';
import 'biome_fisher_rules.dart';
import 'life_time_rules.dart';
import 'helper_rules.dart';
import 'animal_rules.dart';
import 'light_rules.dart';
import 'mine_stone_rules.dart';
import 'trade_event_rules.dart';
import '../data/trade_events_catalog.dart';
import 'mining_rules.dart';
import 'mine_work_rules.dart';
import 'shop_interior_rules.dart';
import 'home_interior_rules.dart';
import '../data/mine_catalog.dart';
import '../data/smithing_catalog.dart';
import 'sky_rules.dart';
import 'town_mood_rules.dart';
import 'town_plan.dart';
import 'ending_rules.dart';
import 'town_props_rules.dart';
import 'tree_rules.dart';
import 'rumor_rules.dart';
import 'town_rules.dart';
import 'biome_rules.dart';
import 'cart_station_rules.dart';
import 'map_discovery_rules.dart';
import 'waystone_rules.dart';
import 'world_event_rules.dart';
import '../data/world_events_catalog.dart';
import '../data/biomes_catalog.dart';
import '../models/world_save.dart'
    show TownState, TownSide, BuildKind, TownBuild, HelperUpgrade, Weather;
import '../models/ult_def.dart';
import '../fx/cinematic_durations.dart';
import 'trailer_cheats.dart';

part 'session_engine_tutorial.dart';
part 'session_engine_run.dart';
part 'session_engine_fishing.dart';
part 'session_engine_farming.dart';
part 'session_engine_animals.dart';
part 'session_engine_biome.dart';
part 'session_engine_mining.dart';
part 'session_engine_cozy.dart';
part 'session_engine_home.dart';
part 'session_engine_duel.dart';
part 'session_engine_trade.dart';

/// Genera la semilla de cada misión (`(Math.random() * 1e9) | 0`).
typedef SeedSource = int Function();

/// Resultado de un paso de la sesión: el estado nuevo y lo que pasó.
/// Segundos de cinemática de un paso de batalla (los mismos que la pausa
/// `wait` tras una ULT o un dúo): 0 si no hay ninguna. Con eso se alarga
/// la pausa final cuando el golpe que cierra la batalla es una ULT, un
/// dúo o una ULT enemiga (battle_presentation.md § "Fin de batalla").
/// La duración sale de los datos de la animación ([durations], por
/// defecto [CinematicDurations.shared]; game_editor.md § 4.3).
double battleCinematicHold(List<BattleEvent> evs,
    [CinematicDurations? durations]) {
  final d = durations ?? CinematicDurations.shared;
  var hold = 0.0;
  for (final ev in evs) {
    final h = d.holdFor(ev);
    if (h > hold) hold = h;
  }
  return hold;
}

class SessionStep {
  final GameSession state;
  final List<SessionEvent> events;
  const SessionStep(this.state, this.events);
}

/// Reglas del host — puerto de `onMsg`, `addPlayer`, `hostTick`,
/// `fieldTick`, `battleTick`, `startMission`, `openChest`, `updateOpen`,
/// `calmEnemies`, `finishBattle`, `missionEnd` y `toLobby` del prototipo.
/// Specs: docs/specs/missions.md, world.md y progression.md.
///
/// Sin estado de juego propio (solo un caché de mapas, que son función
/// pura de la semilla): cada método recibe un [GameSession], trabaja
/// sobre una copia y devuelve un [SessionStep]. Orden de uso:
/// 1. [create] la sala y [addPlayer] por cada jugador que entra.
/// 2. [apply] con cada acción que llega de un jugador (`null` = rechazada).
/// 3. [tick] a ritmo fijo (el prototipo usa 50 ms) para avanzar el mundo,
///    la batalla y las transiciones de modo.
class SessionEngine {
  SessionEngine({
    required this.battles,
    required this.progression,
    RandomSource? random,
    SeedSource? seeds,
    this.groundLoot = false,
    RandomSource? ecoRandom,
    this.devTools = false,
    this.atlasRules = const AtlasRules(),
    RandomSource? abyssRandom,
    TutorialRules? tutorials,
    this.maxPlayers = kDefaultMaxPlayers,
    int Function()? nowSeconds,
    this.achievementsEnabled = true,
    this.cinematics,
    this.gameMode = GameModeKind.mundo,
    this.freeMovement = false,
  })  : nowSeconds =
            nowSeconds ?? (() => DateTime.now().millisecondsSinceEpoch ~/ 1000),
        tutorials = tutorials ?? TutorialRules(catalog: progression.catalog),
        _random = random ?? math.Random().nextDouble,
        _ecoRandom = ecoRandom ?? math.Random().nextDouble,
        _abyssRandom = abyssRandom ?? math.Random().nextDouble,
        _seeds = seeds ?? (() => math.Random().nextInt(1000000000));

  /// Host only: session time of each player's last dummy hit of the
  /// day (`<player>:<day>`), Kael's drill rate limit (apprentices.md § 10).
  final drillLastHit = <String, double>{};

  /// Last pooled trade-event hit per `<player>|<kind>` (trade_events.md).
  final tradeLastHit = <String, double>{};

  /// Host only: who did what in the current fight (ending.md § 2.2), so
  /// the end of the era can name the heroes of the final one.
  FightTally? fightTally;

  /// Versión del juego (docs/specs/roguelike.md § 9): la inyecta el
  /// composition root. En [GameModeKind.travesia] la sala juega la run.
  final GameModeKind gameMode;

  /// Movimiento libre por jugador (docs/specs/free_movement.md): lo prende
  /// el composition root. Apagado, `WorldEngine` deja una sola sala (el
  /// flujo de votación de antes, que usan los tests viejos).
  final bool freeMovement;

  /// Azar propio de los Jefes del Abismo (Fragmentos y recompensas
  /// exclusivas, docs/specs/abyss_bosses.md § 1.1): no mueve ninguna
  /// tirada de antes.
  final RandomSource _abyssRandom;

  /// El TUTORIAL: Ecos de práctica (docs/specs/combat_tutorial.md).
  final TutorialRules tutorials;

  /// Hazañas (docs/specs/achievements.md § 5.1): fecha de las logradas.
  final int Function() nowSeconds;

  /// Detectar y pagar hazañas. Apagado solo en herramientas y tests que
  /// comparan una vista previa con el resultado exacto de una acción.
  final bool achievementsEnabled;

  /// Duración de las cinemáticas (fin de batalla); `null` = la tabla
  /// compartida que carga el catálogo de fx (game_editor.md § 4.3).
  final CinematicDurations? cinematics;
  final achievements = const AchievementRules();

  /// Seguimiento de la batalla actual para las hazañas de combate (solo
  /// en el host; no viaja).
  final _trackers = <String, AchievementBattleTracker>{};

  /// Uno por instancia (free_movement.md § 2): dos peleas a la vez no se
  /// mezclan.
  AchievementBattleTracker trackerFor(String instance) =>
      _trackers.putIfAbsent(instance, AchievementBattleTracker.new);

  /// Reglas de los Jefes del Abismo.
  AbyssRules get abyssRules => AbyssRules(catalog: catalog);

  /// La pelea de un Jefe del Abismo: el mapa de su zona base, 1 piso.
  /// The arena of a rift fight (world_events.md § 3.3).
  /// The rift each mission seed was built from: the portal closes (and
  /// can leave the active events) while the group still walks the boss
  /// area collecting loot, and the map must not change (bug 02/12/2026:
  /// every host tick threw and the room froze).
  final _riftBySeed = <int, EchoRiftBoss>{};

  GameMap _riftMap(EchoRiftBoss r, int seed) {
    if (_riftBySeed.length > 16) _riftBySeed.clear();
    _riftBySeed[seed] = r;
    final key = 'rift:${r.bossId}:$seed';
    final hit = _maps[key];
    if (hit != null) return hit;
    if (_maps.length > 8) _maps.clear();
    return _maps[key] = MapGenerator.zone(WorldEventRules.riftZone(r), seed);
  }

  GameMap _abyssMap(AbyssBossDef d, int seed) {
    final key = 'abyss:${d.number}:$seed';
    final hit = _maps[key];
    if (hit != null) return hit;
    if (_maps.length > 8) _maps.clear();
    return _maps[key] = MapGenerator.zone(abyssRules.zoneDef(d), seed);
  }

  /// Azar propio de los Ecos (drops de Ecos y Anclas, mods gratis): así
  /// las tiradas de siempre no cambian de orden (ecos_atlas.md § 3).
  final RandomSource _ecoRandom;

  /// Acepta `DevGrantEcoAction` (solo el flavor de desarrollo).
  final bool devTools;
  final AtlasRules atlasRules;

  EcoRules get ecoRules => progression.ecos;

  /// Efectos del Atlas de la sala (el del anfitrión).
  AtlasEffects atlasOf(GameSession s) => atlasRules.effects(s.atlas);

  /// La misión [id] en la sala [s]: la del Eco si es `eco` y hay uno.
  MissionDef? missionOf(GameSession s, String id) {
    if (id == EcoRules.missionId) {
      final eco = s.eco;
      return eco == null ? null : ecoRules.missionDef(eco);
    }
    if (id == TrialRules.missionId) {
      final t = trialDef(s.trial);
      return t == null ? null : trialRules.missionDef(t);
    }
    if (id == AbyssRules.missionId) {
      final d = abyssRules.def(s.abyss);
      return d == null ? null : abyssRules.missionDef(d);
    }
    if (id == WorldEventRules.riftMissionId) {
      final r = WorldEventRules.riftOf(s.town.events, s.rift);
      return r == null ? null : WorldEventRules.riftMission(r.$2);
    }
    return catalog.mission(id);
  }

  /// Reglas de las Pruebas del Tiempo (docs/specs/ascension.md § 1).
  TrialRules get trialRules => progression.trials;

  /// La mazmorra de una Prueba: función pura de su número y la semilla.
  GameMap _trialMap(TrialDef t, int seed) {
    final key = 'trial:${t.number}:$seed';
    final hit = _maps[key];
    if (hit != null) return hit;
    if (_maps.length > 8) _maps.clear();
    return _maps[key] = trialRules.map(t, seed);
  }

  /// El anfitrión fija su Atlas para la sala (al crearla y cada vez que
  /// lo cambia en el pueblo). Los nodos inválidos se ignoran al usarlos.
  SessionStep setAtlas(GameSession session, List<String> nodes) {
    final s = session.copy()..atlas = List.unmodifiable(nodes);
    return SessionStep(s, const []);
  }

  /// El anfitrión (o el jugador solo) fija el tiempo de turno de la sala
  /// (docs/specs/accessibility.md § 7): al crearla y cada vez que lo
  /// cambia en CONFIGURACIÓN. Un turno en curso sigue con lo que lleva;
  /// con [TurnTimer.unlimited] nunca se pasa por tiempo.
  /// El anfitrión elige el modo de combate de la sala (turn_modes.md § 1).
  /// Rige desde la próxima pelea; la que está en curso no cambia.
  SessionStep setCombatMode(GameSession session, CombatMode? mode) {
    if (session.combatMode == mode) return SessionStep(session, const []);
    final s = session.copy()..combatMode = mode;
    return SessionStep(s, const []);
  }

  /// El mundo de la sala (town_loop.md § 11c): id, nombre y su pozo del
  /// Loot perdido guardado. Lo pone quien corre el motor al abrir la sala.
  SessionStep setWorld(GameSession session, String? id, String? name,
      {List<GroundLoot> lostLoot = const [],
      List<String>? lake,
      TownState? town}) {
    final s = session.copy()
      ..worldId = id
      ..worldName = name;
    // El pueblo del mundo (farming.md § 10): huerta, ampliaciones y lago.
    if (town != null) {
      s.town = MiningRules.rebase(BiomeRules.rebase(town, s.time), s.time);
      // Self-healing farm (farming.md § 8.7): plots no rule can read.
      s.town = GearRules.repairPlots(s.town);
    }
    // From here on the cart station never moves by itself
    // (mining_smithing.md § 1.8).
    s.town = CartStationRules.settle(s.town);
    // A new world picks its sky seed now, so the biome regions (which
    // come from it, biome_regions.md § 1) do not change after the first
    // sky tick.
    if (!s.town.sky.started) {
      s.town = s.town.copyWith(sky: SkyRules.start(_random));
    }
    BiomeRegions.bind(s.town.sky.seed);
    final before = s.town;
    s.town = BiomeRegions.migrate(s.town);
    // A regenerated layout (biome_exploration.md § 7): anyone standing in
    // a biome exterior goes to its arrival point, never inside a new wall.
    if (!identical(before, s.town) &&
        s.place != null &&
        !MiningRules.isMine(s.place) &&
        !ShopInteriorRules.isShop(s.place) &&
        !HomeInteriorRules.isHome(s.place) &&
        s.mission == null) {
      final sp = mapFor(s).spawn;
      var i = 0;
      for (final p in s.players.values) {
        final pos = _Op._around(sp, i++);
        p
          ..x = pos.x
          ..y = pos.y
          ..fishLine = null
          ..epoch += 1;
      }
    }
    if (lake != null && lake.isNotEmpty) {
      s.town = s.town.copyWith(lake: List.unmodifiable(lake));
    }
    s.lostLoot
      ..clear()
      ..addAll(lostLoot);
    return SessionStep(s, const []);
  }

  /// Pesca del anfitrión (fishing.md § 6): picadas pendientes, tiempos y
  /// el lago del mundo. No viaja en el snapshot.
  final fishing = FishingHostState();

  /// Huerta del anfitrión (farming.md § 10): tiempos y acumuladores.
  final farming = FarmingHostState();

  /// Farm animals (animals.md): host-only XP bookkeeping.
  final animals = AnimalHostState();

  /// Mining of the host (mining_smithing.md § 1): swings, cracks, bombs.
  final mining = MiningHostState();

  SessionStep setTurnTimer(GameSession session, TurnTimer timer) {
    if (session.turnTimer == timer) return SessionStep(session, const []);
    final s = session.copy()..turnTimer = timer;
    return SessionStep(s, const []);
  }

  final BattleEngine battles;
  final ProgressionRules progression;
  final RandomSource _random;
  final SeedSource _seeds;

  /// Seed of a tournament bracket (docs/specs/tournament.md § 4).
  int tourneySeed() => _seeds();

  late final duelNpcs = DuelNpcRules(progression);

  /// Loot v2: con `true` el loot cae al piso del mapa (instanciado por
  /// jugador) y se levanta caminando encima o con E (`PickUpAction`).
  /// Con `false` (hoy, hasta que la UI dibuje el loot en el mapa) va
  /// directo al inventario y solo cae al piso si no hay lugar. Ver
  /// loot.md § 4.
  final bool groundLoot;

  GameCatalog get catalog => progression.catalog;

  final _filters = <String?, LootFilter>{};

  /// El filtro de loot de un perfil (texto → filtro, con caché).
  LootFilter filterOf(PlayerProfile p) => _filters.putIfAbsent(
      p.lootFilter,
      // Con el mismo catálogo que la vista previa del editor (`Base`).
      () => LootFilterRules(catalog: catalog).fromProfileText(p.lootFilter));

  /// Cómo ve [p] un drop según su filtro (para la UI y el auto-levantar).
  /// [wants]: el resumen del plan de build de ese jugador (condición
  /// `Build` y la ★); el host usa `SessionPlayer.buildWants`, la UI el
  /// plan local y solo para el jugador local (build_planner.md § 6).
  FilterVerdict lootVerdict(PlayerProfile p, LootDrop d, {BuildWants? wants}) =>
      LootFilterRules(catalog: catalog).evaluate(
          filterOf(p),
          d,
          FilterContext(
              level: p.level,
              attributes: p.attributes,
              classId: p.classId,
              wants: wants));

  // ---- constantes del prototipo ----
  /// Máximo de jugadores de la sala (contando compañeros). Lo fija la
  /// composition root (`FeatureFlags.maxPlayers`); por defecto
  /// [kDefaultMaxPlayers].
  final int maxPlayers;

  /// Compañeros de un jugador solo (docs/specs/solo_party.md § 2).
  static const maxCompanions = 3;

  /// Largo máximo del id de una operación del alijo.
  static const maxStashOpId = 48;

  /// Fila detrás del líder: px de camino entre cada miembro, cada cuánto
  /// se anota un punto del rastro y cuántos se guardan (§ 3.5).
  static const followGap = 18.0;
  static const trailStep = 4.0;
  static const trailMax = 96;

  /// Lo que un compañero puede hacer (solo_party.md § 3.2): pelear, su
  /// loot y, desde v0.8.3, todo lo de **su personaje** (puntos, árbol,
  /// ascensión, inventario, tiendas). Cada acción pasa por las mismas
  /// reglas que para el líder. Lo de grupo (moverse, votar, proponer,
  /// interactuar, levantar, pausa, chat, dev) sigue siendo del líder.
  static bool companionAction(SessionAction a) => switch (a) {
        BattleAction() ||
        CancelQueuedBattleAction() ||
        MoveQueuedBattleAction() ||
        ConfirmBattleQueueAction() ||
        SetBuildWantsAction() ||
        SetLootFilterAction() ||
        SetColorsAction() ||
        ClaimAchievementAction() ||
        // Personaje.
        AllocateStatsAction() ||
        RespecAction() ||
        ChangeClassAction() ||
        TakeNodeAction() ||
        TakeNodesAction() ||
        UntakeNodeAction() ||
        ChooseMilestoneAction() ||
        ResetTreeAction() ||
        ChooseAscensionAction() ||
        TakeAscensionNodeAction() ||
        ResetAscensionAction() ||
        // Inventario y tiendas.
        EquipAction() ||
        MoveInventoryAction() ||
        SortInventoryAction() ||
        SeenItemsAction() ||
        CraftAction() ||
        FuseAction() ||
        UpgradeAction() ||
        BuyWeaponAction() ||
        BuyItemAction() ||
        EcoCraftAction() ||
        EcoFuseAction() ||
        GiveItemAction() ||
        DropItemAction() =>
          true,
        _ => false,
      };
  static const missionStartGrace = 2.5;
  static const battleGrace = 3.5; // GRACE_MS

  /// Called once per distinct failure when a tick rule throws
  /// (netcode.md § "Tick a prueba de fallos"): the rule is skipped for
  /// that tick and the rest of the tick still runs. The composition root
  /// points it at the log; `null` = silent.
  static void Function(String rule, Object error, StackTrace stack)?
      onRuleError;

  /// Host diagnostics worth a line in the log (e.g. why a pick swing was
  /// refused). `null` = silent.
  static void Function(String note)? onNote;
  static final _noted = <String, double>{};

  /// [note] at most once every 10 s per [key].
  static void note(String key, double now, String note) {
    final last = _noted[key];
    if (last != null && now - last >= 0 && now - last < 10) return;
    _noted[key] = now;
    onNote?.call(note);
  }

  /// Failures already reported (`rule|error type|message`).
  static final _reported = <String>{};

  /// Runs one tick rule; an exception is reported once and swallowed so
  /// the clock and every other rule keep advancing.
  /// Perf harness (tests): microseconds spent per rule name.
  static Map<String, int>? debugRuleTime;

  static void guardRule(String rule, void Function() f) {
    final timing = debugRuleTime;
    final sw = timing == null ? null : (Stopwatch()..start());
    try {
      f();
      if (sw != null) timing![rule] = (timing[rule] ?? 0) + sw.elapsedMicroseconds;
    } catch (e, st) {
      final key = '$rule|${e.runtimeType}|$e';
      if (_reported.length < 64 && _reported.add(key)) {
        onRuleError?.call(rule, e, st);
      }
    }
  }
  static const leash = 110.0; // LEASH
  static const aggroRange = 64.0;
  static const chaseSpeed = 34.0;
  static const returnSpeed = 36.0;
  static const wanderSpeed = 18.0;
  static const contactRange = 14.0;
  static const bossContactRange = 26.0;
  static const pickupRange = 14.0;

  /// Auto-pickup reach of crops and seeds (loot.md § 4c): harvesting
  /// pops them out and they fly to their owner.
  static const magnetRange = 40.0;

  /// Probabilidad (por jugador) de que el jefe suelte además su legendario
  /// propio (`EnemyDef.legendaryId`; worldgen.md § 8.1).
  static const bossLegendaryChance = 0.10;
  static const sealRange = 30.0;
  static const calmRange = 120.0;

  /// `TURN_LIMIT` del prototipo: el tiempo de turno NORMAL. El de la
  /// sala es `GameSession.turnLimit` ([TurnTimer]).
  static const turnLimit = 30.0; // TURN_LIMIT
  static const resultSeconds = 25.0;

  /// Tocar la escalera de bajada (a menos de esto, px) baja al grupo.
  static const stairsTouch = 10.0;

  /// Distancia para levantar con E (`PickUpAction`).
  static const pickReach = 24.0;

  /// Tope de objetos en el piso (se pierden los más viejos).
  static const maxGround = 80;

  final Map<String, GameMap> _maps = {};

  /// Where each player stood before a roaming-elite duel (host memory
  /// only): the duel sends them back there (world_events.md § 3.6).
  final Map<String, (double, double)> _duelReturn = {};
  String? _duelPlace;

  // ------------------------------------------------------------------
  // API pública
  // ------------------------------------------------------------------

  /// Una sala vacía en el lobby.
  GameSession create() => GameSession();

  /// El mapa donde está la sesión (`mapFor`): el de la misión si hay
  /// una en curso (el atlas de pisos en misiones de zona), si no el mapa
  /// del mundo con el pueblo. Determinístico por semilla.
  GameMap mapFor(GameSession s) {
    final base = _baseMapFor(s);
    // v0.6: PdI usados (salas abiertas, atajos...; worldgen.md § 11.3).
    final m = s.mode == SessionMode.lobby ? null : s.mission;
    final st = ExplorationRules.stateKey(m);
    if (st.isEmpty) return base;
    final hit = _stated[base];
    if (hit != null && hit.$1 == st) return hit.$2;
    final out = ExplorationRules.withState(base, m);
    _stated[base] = (st, out);
    return out;
  }

  /// Último mapa con estado de cada mapa base (caché de [mapFor]).
  final _stated = Expando<(String, GameMap)>('mapa con estado');

  GameMap _baseMapFor(GameSession s) {
    // Biome regions come from the world seed (biome_regions.md § 1).
    BiomeRegions.bind(s.town.sky.seed);
    final m = s.mission;
    if (m == null || s.mode == SessionMode.lobby) {
      // Exterior de bioma (overworld_biomes.md § 2): el grupo viajó.
      if (biomeLayout(s.place) case final lay?) {
        return MapGenerator.biome(
            lay,
            BiomeRules.picked(s.town, lay.id, s.time),
            s.town.felled[lay.id]);
      }
      // Shop interior (player_shop.md § 6).
      if (ShopInteriorRules.isShop(s.place)) {
        return ShopInteriorRules.map(ShopInteriorRules.counterCount(s));
      }
      // Player house interior (player_house.md § 2).
      if (HomeInteriorRules.isHome(s.place)) {
        return HomeInteriorRules.map(HomeInteriorRules.layoutOf(s));
      }
      // Mine (mining_smithing.md § 1): a calm lobby map, no enemies.
      if (MiningRules.level(s.place, worldId: s.worldId) case final lvl?) {
        return MiningRules.mapOf(lvl, s.town.mine(s.place!));
      }
      return MapGenerator.townOf(s.town);
    }
    final eco = s.eco;
    if (m.missionId == EcoRules.missionId && eco != null) {
      return _ecoMap(eco);
    }
    final trial = trialDef(s.trial);
    if (m.missionId == TrialRules.missionId && trial != null) {
      return _trialMap(trial, m.seed);
    }
    final abyss = abyssRules.def(s.abyss);
    if (m.missionId == AbyssRules.missionId && abyss != null) {
      return _abyssMap(abyss, m.seed);
    }
    if (m.missionId == WorldEventRules.riftMissionId) {
      final r = WorldEventRules.riftOf(s.town.events, s.rift)?.$2 ??
          _riftBySeed[m.seed];
      if (r != null) return _riftMap(r, m.seed);
    }
    final def = catalog.mission(m.missionId);
    if (def == null) {
      // Stale mission (its eco/trial/abyss/rift is gone, or an unknown
      // id): never throw on every tick; the town map until
      // [dropStaleMission] sends the group back (early access log).
      _reportStaleMission(m.missionId);
      return MapGenerator.townOf(s.town);
    }
    return _missionMap(def, m.seed);
  }

  static final _staleReported = <String>{};
  static void _reportStaleMission(String id) {
    if (_staleReported.length < 16 && _staleReported.add(id)) {
      onRuleError?.call('staleMission', StateError('unknown mission $id'),
          StackTrace.current);
    }
  }

  /// The mission of [s] no longer resolves to a map (its eco, trial,
  /// abyss or rift is gone, or the id is unknown).
  bool staleMission(GameSession s) {
    final m = s.mission;
    if (m == null || s.mode == SessionMode.lobby) return false;
    if (missionOf(s, m.missionId) != null) return false;
    if (m.missionId == WorldEventRules.riftMissionId &&
        _riftBySeed[m.seed] != null) {
      return false;
    }
    _reportStaleMission(m.missionId);
    return true;
  }

  /// La mazmorra de un Eco: función pura de su zona, pisos y semilla.
  GameMap _ecoMap(EcoItem eco) {
    final key = 'eco:${eco.zone}:${eco.floors}:${eco.tier}:${eco.seed}';
    final hit = _maps[key];
    if (hit != null) return hit;
    if (_maps.length > 8) _maps.clear();
    return _maps[key] = MapGenerator.zone(ecoRules.zoneDef(eco), eco.seed);
  }

  GameMap _missionMap(MissionDef def, int seed) {
    final key = '${def.id}:$seed';
    final hit = _maps[key];
    if (hit != null) return hit;
    if (_maps.length > 8) _maps.clear();
    return _maps[key] = def.zone == 0
        ? MapGenerator.generate(def, seed)
        : MapGenerator.zone(catalog.zone(def.zone)!, seed);
  }

  /// `addPlayer`: entra un jugador con su perfil (se valida con
  /// `ProgressionRules.normalize`). `null` si la sala está llena o el id
  /// ya existe.
  ///
  /// [tutorialVersion]: la `tutV` de su cuenta (combat_tutorial.md § 2,
  /// llega en el `hello`). Por defecto, vigente: quien llama sin saberla
  /// (tests, herramientas) no queda bloqueado por el sello.
  SessionStep? addPlayer(GameSession session, String id, PlayerProfile profile,
      {int tutorialVersion = kTutorialVersion}) {
    if (session.players.length >= maxPlayers ||
        session.players.containsKey(id)) {
      return null;
    }
    final op = _Op(this, session.copy());
    op.addPlayer(id, profile, tutorialVersion: tutorialVersion);
    return op.result;
  }

  /// La party de un jugador solo se arma o cambia solo en el pueblo, sin
  /// votación ni preparación (solo_party.md § 2.3).
  static bool canChangeParty(GameSession s) =>
      s.mode == SessionMode.lobby && s.vote == null && s.prep == null;

  /// Entra [id] como compañero de [leaderId] (solo_party.md § 3.1).
  /// `null` si la sala está llena, el id existe, el líder no está (o es
  /// un compañero) o no se puede cambiar la party ahora.
  SessionStep? addCompanion(
      GameSession session, String id, PlayerProfile profile,
      {required String leaderId}) {
    final leader = session.players[leaderId];
    if (leader == null ||
        leader.isCompanion ||
        !canChangeParty(session) ||
        session.players.length >= maxPlayers ||
        session.players.containsKey(id) ||
        session.playerList.where((p) => p.leaderId == leaderId).length >=
            maxCompanions) {
      return null;
    }
    final op = _Op(this, session.copy());
    op.addPlayer(id, profile, leaderId: leaderId);
    return op.result;
  }

  /// Saca al compañero [id] (mismo control que [addCompanion]).
  SessionStep? removeCompanion(GameSession session, String id) {
    final p = session.players[id];
    if (p == null || !p.isCompanion || !canChangeParty(session)) return null;
    final op = _Op(this, session.copy());
    op.removePlayer(id);
    return op.result;
  }

  /// [senderId] actúa como [actorId]: él mismo o un compañero suyo
  /// (solo_party.md § 3.2). `null` si no lo controla o no es válida.
  SessionStep? applyFor(GameSession session, String senderId, String actorId,
      SessionAction action) {
    if (actorId == senderId) return apply(session, senderId, action);
    final a = session.players[actorId];
    if (a == null ||
        a.leaderId != senderId ||
        !session.players.containsKey(senderId)) {
      return null;
    }
    return apply(session, actorId, action);
  }

  /// Un jugador se va de la sala. `null` si no estaba.
  /// Travesía: la run en curso para guardar (§ 8.5), o `null` si no hay
  /// una que valga la pena (sin empezar o terminada).
  RunSave? runSaveOf(GameSession session) => _Op(this, session).runSave();

  /// Travesía: retoma [save] en una sala recién creada (en el pueblo). Los
  /// jugadores guardados que todavía no están quedan esperando: si entran
  /// con el mismo nombre y clase, recuperan su personaje de la run.
  SessionStep? resumeRun(GameSession session, RunSave save) {
    if (gameMode != GameModeKind.travesia ||
        session.mode != SessionMode.lobby) {
      return null;
    }
    final op = _Op(this, session.copy());
    op.resumeRun(save);
    return op.result;
  }

  /// Jugadores de una run retomada que todavía no volvieron (por
  /// [RunSavePlayer.key]). Solo del anfitrión: no viaja por la red.
  final runParked = <String, RunSavePlayer>{};

  /// Travesía: lo que cada jugador trae de su progreso (RunPrepAction).
  /// Solo del anfitrión.
  final runPreps = <String, RunPrep>{};

  /// Pasa a [p] (que viene de otra instancia, free_movement.md § 2) a
  /// [session]: aparece en la entrada del lugar, con la caña guardada; si
  /// se está peleando, entra como refuerzo. `null` si ya está.
  SessionStep? admit(GameSession session, SessionPlayer p, {String? text}) {
    if (session.players.containsKey(p.id)) return null;
    final op = _Op(this, session.copy());
    op.admit(p.copy(), text: text);
    return op.result;
  }

  /// Distancia (px) a la entrada del piso 1 para salir caminando.
  static const exitReach = 28.0;

  /// [id] puede salir solo de la mazmorra (free_movement.md § 2.4): en el
  /// campo (nunca en batalla ni repartiendo puntos), vivo, sin resultado;
  /// en la entrada del piso 1 o junto a una piedra de paso activada
  /// ([poiId]).
  /// [session] con su mazmorra de zona guardada en el pueblo
  /// (persistent_dungeons.md § 2). Igual si no hay nada que guardar.
  GameSession parkDungeon(GameSession session) {
    final t = DungeonRules.park(session, catalog);
    return identical(t, session.town) ? session : (session.copy()..town = t);
  }

  /// El jugador [id] puede usar el altar de la Ofrenda ahora.
  bool canOffer(GameSession s, String id) {
    final p = s.players[id];
    final m = s.mission;
    if (p == null ||
        m == null ||
        s.mode != SessionMode.field ||
        s.result != null ||
        !DungeonRules.persistent(s, zone: m.zone)) {
      return false;
    }
    final b = DungeonRules.boss(m);
    return b != null &&
        !b.alive &&
        b.floor == m.floor &&
        _Op._dist(p.x, p.y, b.homeX, b.homeY) <= DungeonRules.altarReach;
  }

  bool canLeave(GameSession s, String id, {int? poiId}) {
    final p = s.players[id];
    final m = s.mission;
    if (p == null ||
        m == null ||
        p.isCompanion ||
        !p.alive ||
        s.mode != SessionMode.field ||
        s.result != null ||
        s.run != null ||
        s.tutorial != null) {
      return false;
    }
    final map = mapFor(s);
    final f = map.floor(m.floor);
    if (poiId == null) {
      if (m.floor != 0) return false;
      final sp = f?.spawn ?? map.spawn;
      return _Op._dist(p.x, p.y, sp.x, sp.y) <= exitReach;
    }
    final poi = f?.poi(poiId);
    return f != null &&
        poi != null &&
        poi.kind == PoiKind.waystone &&
        m.poiUsed.contains(poi.id) &&
        identical(ExplorationRules.usable(f, m, p.x, p.y), poi);
  }

  /// Saca a [id] de [session] porque se va a otra instancia (sin el
  /// "salió de la sala"). `null` si no estaba.
  SessionStep? release(GameSession session, String id, {String? text}) {
    if (!session.players.containsKey(id)) return null;
    final op = _Op(this, session.copy());
    op.release(id, text: text);
    return op.result;
  }

  SessionStep? removePlayer(GameSession session, String id) {
    if (!session.players.containsKey(id)) return null;
    final op = _Op(this, session.copy());
    op.removePlayer(id);
    return op.result;
  }

  /// `onMsg`: aplica la acción de [playerId]. `null` si no es válida en
  /// este momento (el estado no cambia).
  SessionStep? apply(
      GameSession session, String playerId, SessionAction action) {
    final actor = session.players[playerId];
    if (actor == null) return null;
    // Un compañero solo pelea y maneja su personaje; el resto es del líder.
    if (actor.isCompanion && !companionAction(action)) return null;
    // Pausada: solo reanudar, chatear y lo que no toca el mundo (filtro de
    // loot, ordenar el inventario). Ver docs/specs/settings.md § "Pausa".
    if (session.paused &&
        action is! PauseAction &&
        action is! ChatAction &&
        action is! SetLootFilterAction &&
        action is! SetColorsAction &&
        action is! SetBuildWantsAction &&
        action is! MoveInventoryAction &&
        action is! SortInventoryAction &&
        action is! SeenItemsAction &&
        // El alijo no toca el mundo (characters.md § 3.2).
        action is! StashPutAction &&
        action is! StashTakeAction &&
        // Menú de pausa del TUTORIAL (combat_tutorial.md § 4.3).
        action is! TutorialControlAction) {
      return null;
    }
    final op = _Op(this, session.copy());
    // Client-supplied id: an unknown player is ignored, never thrown.
    final p = op.s.players[playerId];
    if (p == null) return null;
    final before = p.profile;
    final snap = op.snapshot();
    if (!op.apply(p, action)) return null;
    // Bolsas de oficio llenas: la compra no se hace (oficio_storage.md).
    if (OficioStorageRules.isPurchase(action) &&
        OficioStorageRules.overflows(before, p.profile)) {
      return null;
    }
    op.settleOficios(snap);
    op.learnEarnedUlts(p);
    // A duel never counts for achievements (tournament.md § 12).
    if (op.s.battle?.duel == null) {
      op.achievements(actor: p, action: action, before: before);
    }
    op.settleMaterials();
    return op.result;
  }

  /// `hostTick`: avanza [dt] segundos. Con la sala pausada no avanza
  /// nada (ni reloj, ni misión, ni campo, ni turnos).
  ///
  /// [world]: corre también el reloj del pueblo (huerta, cielo, ayudantes,
  /// habitantes). Con varias instancias (free_movement.md § 2) solo la del
  /// pueblo lo hace, una vez por tick.
  ///
  /// [away]: the humans of the other rooms (read only), so helpers and
  /// town levels count everyone in the world (v0.49.61).
  SessionStep tick(GameSession session, double dt,
      {bool world = true, List<SessionPlayer> away = const []}) {
    if (session.paused) return SessionStep(session, const []);
    final op = _Op(this, session.copy())..away = away;
    final snap = op.snapshot();
    op.tick(dt, world: world);
    // One room (no instances): the beds are checked here; with instances
    // `WorldEngine.tick` does it across rooms (player_house.md § 4).
    if (world && !(freeMovement && gameMode == GameModeKind.mundo)) {
      SessionEngine.guardRule('sleep', op.sleepCheck);
    }
    op.settleOficios(snap);
    if (op.s.battle?.duel == null) op.achievements();
    op.settleMaterials();
    return op.result;
  }

  /// Sleeps [session] forward [seconds] of world time with the normal
  /// step (player_house.md § 4) and wakes everyone up.
  SessionStep fastForward(GameSession session, double seconds,
      {List<SessionPlayer> away = const []}) {
    final op = _Op(this, session.copy())..away = away;
    final snap = op.snapshot();
    op.fastForward(seconds);
    op.settleOficios(snap);
    op.achievements();
    op.settleMaterials();
    return op.result;
  }

  /// Stall visitors of world [day] for the humans of [session], a room
  /// other than the town (player_shop.md § 3). Once a day per player.
  SessionStep stallDay(GameSession session, int day) {
    final op = _Op(this, session.copy());
    final snap = op.snapshot();
    op.stallDay(day);
    op.settleOficios(snap);
    return op.result;
  }

  /// La entrada de un jugador al `BattleEngine` (vida en el campo
  /// redondeada hacia arriba, como la muestra el HUD).
  /// [blessing]: bendición de santuario activa (worldgen.md § 11.4).
  BattlePartyMember partyMember(SessionPlayer p, {BlessingKind? blessing}) {
    final build =
        ExplorationRules.blessedBuild(progression.buildOf(p.profile), blessing);
    return BattlePartyMember(
      id: p.id,
      name: p.name,
      build: build,
      hp: p.hp.ceil(),
      mp: p.mp,
      ult: p.ult,
      potions: p.profile.potions,
      ethers: p.profile.ethers,
      aethers: p.profile.aethers,
    );
  }
}

/// Un paso de la sesión sobre una copia del estado (como `_Turn` en
/// `BattleEngine`).
class _Op {
  _Op(this.e, this.s);

  final SessionEngine e;
  final GameSession s;
  final events = <SessionEvent>[];

  SessionStep get result => SessionStep(s, List.unmodifiable(events));

  ProgressionRules get rules => e.progression;
  GameCatalog get catalog => e.catalog;
  double _rand() => e._random();
  double _ecoRand() => e._ecoRandom();
  EcoRules get ecos => e.ecoRules;

  /// El Eco que se está jugando (`null` fuera de una misión de Eco).
  EcoItem? get _eco =>
      s.mission?.missionId == EcoRules.missionId ? s.eco : null;

  /// La Prueba que se está jugando (`null` fuera de una).
  TrialDef? get _trial =>
      s.mission?.missionId == TrialRules.missionId ? trialDef(s.trial) : null;

  /// The echo rift being fought (`null` outside one; world_events.md
  /// § 3.3).
  (ActiveWorldEvent, EchoRiftBoss)? get _rift =>
      s.mission?.missionId == WorldEventRules.riftMissionId
          ? WorldEventRules.riftOf(s.town.events, s.rift)
          : null;

  /// El Jefe del Abismo que se está peleando (`null` fuera de uno).
  AbyssBossDef? get _abyss => s.mission?.missionId == AbyssRules.missionId
      ? e.abyssRules.def(s.abyss)
      : null;
  double _abyssRand() => e._abyssRandom();

  AtlasEffects get _atlas => e.atlasOf(s);
  Iterable<SessionPlayer> get players => s.players.values;

  /// Los humanos (sin compañeros): votan, se preparan y reparten puntos
  /// (solo_party.md § 3.3).
  Iterable<SessionPlayer> get humans => players.where((p) => !p.isCompanion);

  /// Humans of the other rooms of the world (read only; set by
  /// `WorldEngine`). Empty with a single room.
  List<SessionPlayer> away = const [];

  /// Every human of the world: this room's first.
  List<SessionPlayer> get worldHumans => [
        ...humans,
        for (final p in away)
          if (!p.isCompanion && !s.players.containsKey(p.id)) p
      ];

  void say(String text) => events.add(SystemMessageEvent(text));

  /// [say] with a key (`ui.battle_log.sys.<key>`) so the chat shows it in
  /// the active language; [text] is the es-AR line.
  void sayLine(String key, String text,
          [Map<String, Object?> args = const {}]) =>
      events.add(SystemMessageEvent(
          text, LogLine('ui.battle_log.sys.$key', args)));

  /// A catalog name for a [sayLine] arg: [es] in es-AR, [key] elsewhere.
  LogLine nameLine(String key, String es) => LogLine.named(key, es);

  /// " ¡Voten!" only where the vote is still used (not in the Mundo with
  /// free movement: there it goes straight in, § 2.1).
  String get _voteCall =>
      e.freeMovement && e.gameMode == GameModeKind.mundo ? '' : ' ¡Voten!';

  /// Perfiles antes del paso, para [settleOficios].
  Map<String, PlayerProfile> snapshot() =>
      {for (final p in players) p.id: p.profile};

  /// Vende solo lo nuevo que no entra en una bolsa de oficio llena
  /// (docs/specs/oficio_storage.md § 3).
  void settleOficios(Map<String, PlayerProfile> before) {
    for (final p in players) {
      final b = before[p.id];
      if (b == null || identical(b, p.profile)) continue;
      if (!OficioStorageRules.overflows(b, p.profile)) continue;
      final r = OficioStorageRules.settle(b, p.profile);
      p.profile = r.profile;
      if (r.sold.isNotEmpty) {
        say('Bolsa de oficio llena: ${p.name} vendió '
            '${r.sold.map(OficioStorageRules.name).join(', ')} '
            '(+${r.gold} de oro).');
      }
    }
  }

  /// Materials over the cap, wherever they came from, go to their
  /// owner's stash (loot.md § 14.2). Not in the Travesía (no stash).
  void settleMaterials() {
    if (s.run != null) return;
    const max = CraftMaterial.maxStack;
    for (final p in humans) {
      final over = [
        for (final e in p.profile.materials.entries)
          if (e.value > max) (StackKind.of(e.key), e.value - max)
      ];
      if (over.isEmpty) continue;
      var prof = p.profile;
      final drops = <LootDrop>[];
      for (final (k, n) in over) {
        prof = InventoryRules.withStack(prof, k, max);
        // The stash and its box hold up to this much per stack.
        for (var left = n; left > 0; left -= StashAck.maxStack) {
          drops.add(LootDrop.stack(k, math.min(left, StashAck.maxStack)));
        }
      }
      p.profile = prof;
      _recover(p, drops);
      say('${p.name}: al tope de $max, lo que sobra va al alijo '
          '(${over.map((o) => '${o.$2} ${o.$1.label}').join(', ')}).');
    }
  }

  // ---------------- ULT v2 (ultimates_v2.md § 2) ----------------

  /// Anota las ULT ganadas (hitos del árbol, Maestría y las que enseñan
  /// las armas al conseguirlas, ultimates_v2.md § 2.1) y avisa
  /// «¡Nueva ULT: <nombre>!». Quedan con la marca NUEVA hasta verlas.
  void learnEarnedUlts(SessionPlayer p) {
    final next = UltRules.absorb(p.profile);
    if (identical(next, p.profile)) return;
    final added = next.ultKnown.difference(p.profile.ultKnown);
    p.profile = next;
    for (final id in added) {
      if (!next.ultNew.contains(id)) continue;
      say('${p.name}: ¡Nueva ULT: ${_ultName(id)}!');
    }
  }

  String _ultName(String id) =>
      kWeaponUltSkills[id]?.name ??
      catalog.ultimates.values.where((u) => u.id == id).firstOrNull?.name ??
      id;

  /// [p] aprende la ULT [id] (si no la tenía) y se avisa.
  void learnUlt(SessionPlayer p, String id, String from) {
    final next = UltRules.learn(p.profile, id);
    if (identical(next, p.profile)) return;
    p.profile = next;
    say('${p.name}: ¡Nueva ULT: ${_ultName(id)}! ($from)');
  }

  /// ULT de botín del jefe vencido (§ 2.3): uno por jugador, seguro
  /// mientras no lo tenga (la primera victoria).
  void _bossFragment(SessionBattle b) {
    final type = b.state.enemies.firstOrNull?.enemyType;
    if (type == null) return;
    final base = kAbyssFragmentOf[type] ?? type;
    final u = UltRules.bySource(UltSource.boss, base);
    if (u == null) return;
    for (final p in players) {
      learnUlt(p, u.id, 'Botín de jefe');
    }
  }

  /// Eco completado: nodos notables del Atlas tomados y Eco Raro o mejor
  /// (§ 3.5).
  void _ecoUlts(EcoItem eco) {
    final nodes = s.atlas;
    for (final u in kUltV2List) {
      if (u.source != UltSource.eco) continue;
      final ok = u.ref == 'eco:raro'
          ? eco.rarity.index >= Rarity.raro.index
          : nodes.contains(u.ref);
      if (!ok) continue;
      for (final p in players) {
        learnUlt(p, u.id, 'Eco');
      }
    }
  }

  static double _dist(double ax, double ay, double bx, double by) =>
      WorldRules.distance(ax, ay, bx, by);

  // ---------------- jugadores ----------------

  WorldPoint spawnPos(int i) {
    final map = e.mapFor(s);
    final m = s.mission;
    final f = m == null ? null : map.floor(m.floor);
    return _around(f?.spawn ?? map.spawn, i);
  }

  /// Lugar de aparición del jugador [i]: los 4 primeros en un cuadro de
  /// 2×2 alrededor del punto; desde el 5.º (v0.13), anillos de 8 lugares
  /// cada vez más anchos, sin superponerse para cualquier n.
  static WorldPoint _around(WorldPoint sp, int i) {
    if (i < 4) {
      return WorldPoint(sp.x + (i % 2) * 14 - 7, sp.y + (i ~/ 2) * 14 - 7);
    }
    // Primero a los costados, con lugar para los nombres sobre las
    // cabezas (x ±30); después arriba y abajo.
    const ring = [
      (-30, -7),
      (30, -7),
      (-30, 7),
      (30, 7),
      (-7, -21),
      (7, -21),
      (-7, 21),
      (7, 21)
    ];
    final k = (i - 4) ~/ ring.length + 1;
    final (dx, dy) = ring[(i - 4) % ring.length];
    return WorldPoint(sp.x + dx * k, sp.y + dy * k);
  }

  /// `stats(p)`: recalcula máximos. Con [gain], la vida y el maná actuales
  /// suben lo que subió el máximo; siempre se recortan al máximo nuevo.
  void refresh(SessionPlayer p, {bool gain = false}) {
    // ULT v2: lo que ganó (también de las armas que tiene) entra al
    // repertorio y no se pierde (ultimates_v2.md § 2.1).
    learnEarnedUlts(p);
    final oh = p.maxHp, om = p.maxMp;
    final d = rules.derivedStats(p.profile);
    // Oren (overworld_biomes.md § 10.6): +% de vida máxima.
    p.maxHp =
        (d.maxHp * (1 + ResidentRules.frac(s.town, NpcRole.vidente))).round();
    p.maxMp = d.maxMp;
    p.hp = math.min(p.hp, p.maxHp.toDouble());
    p.mp = math.min(p.mp, d.maxMp.toDouble());
    if (gain) {
      p.hp += math.max(0, p.maxHp - oh);
      p.mp += math.max(0, d.maxMp - om);
    }
  }

  void fill(SessionPlayer p) {
    p.hp = p.maxHp.toDouble();
    p.mp = p.maxMp.toDouble();
  }

  void addPlayer(String id, PlayerProfile raw,
      {String? leaderId, int tutorialVersion = kTutorialVersion}) {
    var profile = rules.normalize(raw);
    if (profile.name.isEmpty) profile = profile.copyWith(name: 'Héroe');
    // Travesía: entra con un personaje de run (nunca el del Mundo).
    profile = runEntryProfile(profile);
    final d = rules.derivedStats(profile);
    final sp = spawnPos(s.players.length);
    final p = SessionPlayer(
      id: id,
      profile: profile,
      x: sp.x,
      y: sp.y,
      hp: d.maxHp.toDouble(),
      mp: d.maxMp.toDouble(),
      maxHp: d.maxHp,
      maxMp: d.maxMp,
      leaderId: leaderId,
      tutorialVersion: tutorialVersion,
    );
    final b = s.battle;
    if (s.mode == SessionMode.battle && b != null && b.duel == null) {
      // Refuerzo (overworld_biomes.md § 5): entra con turno demorado.
      b.state = e.battles
          .join(b.state, e.partyMember(p, blessing: s.mission?.blessing),
              delay: s.tutorial == null ? BiomeRules.reinforceDelay : 0)
          .state;
      if (s.tutorial == null) {
        sayLine('reinforcement', '${profile.name} llega como refuerzo: actúa después de una '
            'espera.', {'a': profile.name});
      }
      // En la pelea de práctica nadie cae y nadie trae su build: kit de
      // práctica (combat_tutorial.md § 3).
      if (s.tutorial case final t?) e.tutorials.applyKit(b.state, t, id);
    }
    s.players[id] = p;
    // An old world takes what its owner had open, once (worldgen.md
    // § 6.4). Guests never change it.
    if (s.town.openZone == 0 && s.run == null && leaderId == null) {
      s.town = s.town
          .copyWith(openZone: ZoneRules.worldZone(s.town, p.profile));
    }
    runClaim(p);
    events.add(PlayerJoinedEvent(id));
    leaderId == null
        ? sayLine('joined_room', '${profile.name} se unió a la sala.',
            {'a': profile.name})
        : sayLine('joined_party', '${profile.name} se unió a la party.',
            {'a': profile.name});
    if (raw.treeRefunded > 0) {
      // Migración del árbol (passive_tree_v2.md § 6): aviso único.
      sayLine(
          'tree_refund',
          '${profile.name}: el árbol de pasivas cambió; se reinició gratis '
              'y recuperaste ${raw.treeRefunded} '
              'punto${raw.treeRefunded == 1 ? '' : 's'}.',
          {'a': profile.name, 'n': raw.treeRefunded});
    }
    settleMaterials();
  }

  void admit(SessionPlayer p, {String? text}) {
    final sp = spawnPos(s.players.length);
    p
      ..x = sp.x
      ..y = sp.y
      ..epoch += 1
      ..moving = false
      ..fishLine = null
      ..levelUpPending = false
      ..trail = const [];
    refresh(p);
    if (s.mode == SessionMode.lobby || s.mode == SessionMode.prep) fill(p);
    final b = s.battle;
    // In a duel, whoever comes in watches.
    if (s.mode == SessionMode.battle && b != null && b.duel == null) {
      b.state = e.battles
          .join(b.state, e.partyMember(p, blessing: s.mission?.blessing),
              delay: s.tutorial == null ? BiomeRules.reinforceDelay : 0)
          .state;
      sayLine('reinforcement', '${p.name} llega como refuerzo: actúa después de una espera.', {'a': p.name});
    }
    s.players[p.id] = p;
    events.add(PlayerJoinedEvent(p.id));
    if (text != null) say(text);
  }

  void release(String id, {String? text}) {
    s.players.remove(id);
    if (s.townEditor == id) s.townEditor = null;
    e.fishing.newStay([id]);
    s.leaveReady.remove(id);
    final b = s.battle;
    if (b != null) b.state = e.battles.leave(b.state, id).state;
    events.add(PlayerLeftEvent(id));
    if (text != null) say(text);
  }

  void removePlayer(String id) {
    final p = s.players.remove(id)!;
    if (s.townEditor == id) s.townEditor = null;
    runPlayerLeft(id);
    // Lo suyo que quedó en el piso lo recupera su dispositivo al salir
    // (loot.md § 4b): el host lo saca para no duplicarlo.
    s.ground.removeWhere((g) => g.recoverTo == id);
    s.leaveReady.remove(id);
    final b = s.battle;
    if (b != null) b.state = e.battles.leave(b.state, id).state;
    events.add(PlayerLeftEvent(id));
    p.isCompanion
        ? sayLine('left_party', '${p.name} dejó la party.', {'a': p.name})
        : sayLine('left_room', '${p.name} salió de la sala.', {'a': p.name});
    // Se fue quien abrió el Eco antes de empezar: se cancela (no se
    // consumió nada).
    if (s.ecoOwner == id && s.mission == null) {
      if (s.vote != null || s.prep != null) {
        sayLine('eco_cancel_left', 'Se canceló el Eco: ${p.name} salió.', {'a': p.name});
      }
      _clearEcoVote();
    }
    if (s.abyssOwner == id && s.mission == null) {
      if (s.vote != null || s.prep != null) {
        sayLine('abyss_cancel_left',
            'Se canceló el Jefe del Abismo: ${p.name} salió.', {'a': p.name});
      }
      _clearAbyssVote();
    }
  }

  /// Saca la votación / preparación de un Jefe del Abismo (sin consumir).
  void _clearAbyssVote() {
    if (s.vote?.missionId == AbyssRules.missionId) s.vote = null;
    if (s.prep?.missionId == AbyssRules.missionId) {
      s.prep = null;
      if (s.mode == SessionMode.prep) s.mode = SessionMode.lobby;
    }
    s
      ..abyss = null
      ..abyssOwner = null;
  }

  /// Saca la votación / preparación del Eco (sin consumirlo).
  void _clearEcoVote() {
    if (s.vote?.missionId == EcoRules.missionId) s.vote = null;
    if (s.prep?.missionId == EcoRules.missionId) {
      s.prep = null;
      if (s.mode == SessionMode.prep) s.mode = SessionMode.lobby;
    }
    s
      ..eco = null
      ..ecoOwner = null;
  }

  /// `raft` (fishing.md § 15): board at the dock in reach, or get off
  /// at the nearest free shore tile. Both teleport (new epoch).
  bool _raft(SessionPlayer p, bool on) {
    if (s.mode != SessionMode.lobby || s.run != null || !p.alive) {
      return false;
    }
    final map = e.mapFor(s);
    final WorldPoint to;
    if (on) {
      if (p.rafting) return false;
      final d = RaftRules.nearDock(biomeLayout(s.place), p.x, p.y);
      if (d == null) return false;
      to = RaftRules.launch(d);
    } else {
      if (!p.rafting) return false;
      final l = RaftRules.landing(map, p.x, p.y);
      if (l == null) return false;
      to = l;
    }
    stopAutoFish(p, AutoFishStop.moved);
    p
      ..x = to.x
      ..y = to.y
      ..epoch += 1
      ..moving = false
      ..fishLine = null
      ..stepX = 0
      ..stepY = 0;
    p.raftEpoch = on ? p.epoch : 0;
    return true;
  }

  // ---------------- acciones (`onMsg`) ----------------

  bool apply(SessionPlayer p, SessionAction a) {
    // Travesía (roguelike.md): sus acciones y lo que acota del Mundo.
    final gate = runGate(p, a);
    if (gate != null) return gate;
    switch (a) {
      case RunStartAction() ||
            RunPrepAction() ||
            RunVoteAction() ||
            RunRewardAction() ||
            RunReadyAction() ||
            RunBuyUltAction() ||
            RunSkillAction() ||
            RunUpgradeSkillAction():
        return false;
      case MoveAction():
        if (a.epoch != p.epoch ||
            !(s.mode == SessionMode.lobby || s.mode == SessionMode.field) ||
            !p.alive) {
          return false;
        }
        // On a raft (fishing.md § 15) the center never leaves the water.
        if (p.rafting &&
            !RaftRules.onWater(e.mapFor(s), a.x.isFinite && a.x != 0 ? a.x : p.x,
                a.y.isFinite && a.y != 0 ? a.y : p.y)) {
          return false;
        }
        final ox = p.x, oy = p.y;
        // Fences block (town_editor.md § 5.1): the host refuses a step
        // into one (a player already inside may walk out).
        var nx = a.x.isFinite && a.x != 0 ? a.x : p.x;
        var ny = a.y.isFinite && a.y != 0 ? a.y : p.y;
        {
          final fm = e.mapFor(s);
          if (!TrailerCheats.noclip &&
              WorldRules.hitsFence(fm, nx, ny) &&
              !WorldRules.hitsFence(fm, ox, oy)) {
            // Slide along the fence instead of freezing in place: keep the
            // axis that stays clear (a refused move left the host behind
            // and the player slid like on jelly).
            if (!WorldRules.hitsFence(fm, nx, oy)) {
              ny = oy;
            } else if (!WorldRules.hitsFence(fm, ox, ny)) {
              nx = ox;
            } else {
              return false;
            }
          }
        }
        p.x = nx;
        p.y = ny;
        // Encounter initiative: remember the last real step.
        if (!a.moving) {
          p
            ..stepX = 0
            ..stepY = 0;
        } else if ((p.x - ox) * (p.x - ox) + (p.y - oy) * (p.y - oy) >=
            EncounterRules.minStep2) {
          // Smaller steps are the 0.1 px rounding of the position: keep the
          // last real step.
          p
            ..stepX = p.x - ox
            ..stepY = p.y - oy;
        }
        p.dir = a.dir > 0 ? 1 : -1;
        p.moving = a.moving;
        // Caminar guarda la caña (fishing.md § 4).
        // Also stops auto-fishing (§ 6).
        if (a.moving) {
          stopAutoFish(p, AutoFishStop.moved);
          p.fishLine = null;
        }
        return true;

      case ProposeMissionAction():
        final m = catalog.mission(a.missionId);
        if (s.mode != SessionMode.lobby ||
            s.vote != null ||
            m == null ||
            !ZoneRules.canPropose(
                catalog, ZoneRules.worldZone(s.town, p.profile), m.id)) {
          return false;
        }
        s.vote = MissionVote(m.id, p.name, {p.id});
        say('${p.name} propone: ${m.name}.$_voteCall');
        return true;

      case VoteMissionAction():
        final v = s.vote;
        if (s.mode != SessionMode.lobby || v == null) return false;
        if (a.yes) {
          v.yes.add(p.id);
        } else {
          sayLine('mission_rejected', '${p.name} rechazó la misión.', {'a': p.name});
          s.vote = null;
          if (v.missionId == EcoRules.missionId) _clearEcoVote();
          if (v.missionId == TrialRules.missionId) s.trial = null;
          if (v.missionId == AbyssRules.missionId) _clearAbyssVote();
        }
        return true;

      case ReadyAction():
        final prep = s.prep;
        if (s.mode != SessionMode.prep || prep == null) return false;
        prep.ready[p.id] = a.ready;
        return true;

      case CancelPrepAction():
        if (s.mode != SessionMode.prep) return false;
        s.prep = null;
        s.mode = SessionMode.lobby;
        sayLine('prep_cancelled', '${p.name} canceló la preparación.', {'a': p.name});
        _clearEcoVote();
        _clearAbyssVote();
        s.trial = null;
        return true;

      case ActivateSealAction():
        return _activateSeal(p, a.itemId);

      case ChangeClassAction():
        if (s.mode != SessionMode.lobby) return false;
        return _profileChange(p, rules.changeClass(p.profile, a.classId),
            refill: true);

      case RespecAction():
        if (!rules.canRespec(s.mode)) return false;
        // Fuera del lobby / preparación no llena vida y maná.
        return _profileChange(p, rules.resetBuild(p.profile),
            refill: s.canShop);

      case AllocateStatsAction():
        if (s.mode == SessionMode.battle) return false;
        if (!_profileChange(p, rules.allocate(p.profile, a.add), gain: true)) {
          return false;
        }
        if (p.profile.points == 0) p.levelUpPending = false;
        return true;

      case EquipAction():
        if (!s.canShop) return false;
        return _profileChange(p, rules.equip(p.profile, a.weaponId));

      case TakeNodeAction():
        if (s.mode == SessionMode.battle) return false;
        final node = rules.treeRules.catalog.nodes[a.nodeId];
        if (node == null) return false;
        if (!_profileChange(p, rules.takeNode(p.profile, a.nodeId),
            gain: true)) {
          return false;
        }
        if (node.kind == 'k') say('${p.name} tomó la keystone ${node.name}');
        return true;

      case TakeNodesAction():
        if (s.mode == SessionMode.battle) return false;
        final nodes = rules.treeRules.catalog.nodes;
        if (a.nodeIds.any((id) => nodes[id] == null)) return false;
        final r = rules.takeNodes(p.profile, a.nodeIds);
        if (r == null || !_profileChange(p, r.$1, gain: true)) return false;
        for (final id in a.nodeIds.take(r.$2)) {
          final node = nodes[id]!;
          if (node.kind == 'k') say('${p.name} tomó la keystone ${node.name}');
        }
        return true;

      case ChooseMilestoneAction():
        if (s.mode == SessionMode.battle) return false;
        final k = rules.treeRules.catalog.nodes[a.keystoneId];
        if (k == null) return false;
        final next =
            rules.chooseMilestone(p.profile, a.milestone, a.keystoneId);
        if (!_profileChange(p, next, gain: true)) return false;
        say('${p.name} juró la keystone ${k.name} (hito ${a.milestone})');
        return true;

      case UntakeNodeAction():
        if (!rules.canRespec(s.mode)) return false;
        return _profileChange(p, rules.untakeNode(p.profile, a.nodeId));

      case ResetTreeAction():
        if (!rules.canRespec(s.mode)) return false;
        return _profileChange(p, rules.resetTree(p.profile));

      case FuseAction():
        if (!s.canShop) return false;
        final skill = catalog.skills[a.skillId];
        if (skill == null) return false;
        final before = p.profile;
        if (!_profileChange(
            p,
            rules.fuse(
                p.profile, a.baseWeaponId, a.sacrificeWeaponId, a.skillId))) {
          return false;
        }
        say('${p.name} fusionó '
            '${rules.weaponDisplayName(before, a.sacrificeWeaponId)} en '
            '${rules.weaponDisplayName(before, a.baseWeaponId)}: hereda '
            '${skill.name}');
        return true;

      case UpgradeAction():
        if (!s.canShop) return false;
        if (!_profileChange(
            p,
            rules.upgrade(p.profile, a.weaponId, a.stat,
                discount: ResidentRules.forgeDiscount(p.profile, s.town)))) {
          return false;
        }
        smithXp(p, SmithRules.t.i('smithXpForge'));
        say('${p.name} mejoró ${a.stat.label} de '
            '${rules.weaponDisplayName(p.profile, a.weaponId)}');
        return true;

      case CraftAction():
        return _craft(p, a);

      case GiveItemAction():
        return _give(p, a);

      case DropItemAction():
        return _drop(p, a);

      case PickUpAction():
        return _pickUp(p, a.groundId);

      case StashPutAction():
        return _stashPut(p, a);

      case StashTakeAction():
        return _stashTake(p, a);

      case MoveInventoryAction():
        return _profileChange(p, InventoryRules.move(p.profile, a.from, a.to));

      case SortInventoryAction():
        return _profileChange(p, rules.inventory.sort(p.profile, a.key));

      case SeenItemsAction():
        // `ult:<id>` desmarca una ULT NUEVA del menú (ultimates_v2.md § 2.1).
        final seen = InventoryRules.markSeen(p.profile, a.uids);
        return _profileChange(
            p, UltRules.markSeen(seen ?? p.profile, a.uids) ?? seen);

      case SetColorsAction(:final colors):
        p.profile = p.profile.copyWith(colors: colors);
        return true;

      case SetLootFilterAction():
        final t = a.text;
        if (t != null && t.length > SetLootFilterAction.maxLength) {
          return false;
        }
        p.profile =
            p.profile.copyWith(lootFilter: t, clearLootFilter: t == null);
        return true;

      case SelectUltAction(:final ultId):
        // Fuera de combate (pueblo o campamento, ultimates_v2.md § 2.1).
        if (s.battle != null) return false;
        final prof = UltRules.absorb(p.profile);
        if (!UltRules.canSelect(prof, ultId, rules.equippedWeapon(prof),
            rules.equippedItem(prof), catalog)) {
          return false;
        }
        // La elegida se anota en el repertorio (v0.20.13): si venía de un
        // arma (o del tipo de un arma) que después se vende, se funde o va
        // al alijo, la elección no se pierde ni vuelve a la automática.
        final learned =
            ultId == null ? prof : UltRules.learn(prof, ultId, markNew: false);
        p.profile = learned.copyWith(ultSel: () => ultId);
        refresh(p);
        return true;

      case UpgradeUltAction(:final ultId):
        // Fuera de combate, como la forja.
        if (s.battle != null) return false;
        final next = UltRules.upgrade(UltRules.absorb(p.profile), ultId);
        if (next == null) return false;
        p.profile = next;
        refresh(p);
        say('${p.name} mejoró ${kWeaponUltSkills[ultId]?.name ?? ultId} a nivel '
            '${UltRules.levelOf(next, ultId)}.');
        return true;

      case TalkAction(:final npc):
        if (p.talkTo == npc) return false;
        p.talkTo = npc;
        return true;
      case WispAction(:final on):
        p.wisp = on;
        return true;

      case SleepAction(:final on):
        return sleep(p, on);

      case HomeEditAction():
        return homeEdit(p, a);

      case RaftAction(:final on):
        return _raft(p, on);

      case SetBuildWantsAction(:final wants):
        p.buildWants = wants == null || wants.isEmpty ? null : wants;
        return true;

      case FishBiteAction() ||
            FishResultAction() ||
            FishLineAction() ||
            FishAutoAction() ||
            SellFishAction() ||
            ExchangeFishAction() ||
            BuyRodAction() ||
            EquipRodAction():
        return _withEventDiscount(
            p, a is BuyRodAction, () => fishingAction(p, a));

      case GiveLifeAction():
        return _giveLife(p, a);
      case StallAction():
        return _stall(p, a);
      case FarmTileAction() ||
            FarmShopAction() ||
            TownAction() ||
            LifeTreeAction():
        return _withEventDiscount(
            p,
            a is FarmShopAction &&
                (a.op == FarmShopOp.buySeed ||
                    a.op == FarmShopOp.buyTool ||
                    a.op == FarmShopOp.buyAbono),
            () => farmingAction(p, a));

      // Salir solo de la mazmorra lo resuelve WorldEngine (free_movement.md).
      case LeaveDungeonAction():
      case JoinPlayerAction():
        return false;
      case OfferBossAction(:final eco):
        return _offerBoss(p, eco: eco);
      case CozyAction():
        return cozyAction(p, a);
      case TravelAction() ||
            ForageAction() ||
            WaystoneAction() ||
            WildLootAction():
        return biomeAction(p, a);
      case MineAction() || SmithAction():
        return miningAction(p, a);

      case BuyItemAction():
        if (!s.canShop) return false;
        return _profileChange(p, rules.buyItem(p.profile, a.item));

      case UseItemAction(:final item):
        if (ConsumableRules.blockReason(s, p, item) != null) return false;
        ConsumableRules.apply(p, item,
            bonus: ResidentRules.frac(s.town, NpcRole.herbolaria));
        return true;

      case BuyWeaponAction():
        if (!s.canShop) return false;
        final w = catalog.weapons[a.weaponId];
        if (w == null) return false;
        if (!_profileChange(p, rules.buyWeapon(p.profile, a.weaponId))) {
          return false;
        }
        say('${p.name} compró ${w.name}');
        return true;

      case BattleAction():
        if (s.battle?.duel != null) return duelCommand(p, a.command);
        return _battleCommand(p, a.command);

      case DuelSurrenderAction(:final fight):
        return duelSurrender(p, fight);

      case ArenaEnterAction() || ArenaLeaveAction() || TourneyAction():
        return false; // `WorldEngine`

      case CancelQueuedBattleAction() ||
              MoveQueuedBattleAction() ||
              ConfirmBattleQueueAction()
          when !battleAgreesOrder(s):
        return false;
      case CancelQueuedBattleAction():
        final b = s.battle;
        if (s.mode != SessionMode.battle || b == null) return false;
        final n = b.queue.length;
        b.queue.removeWhere((q) => q.playerId == p.id);
        if (b.queue.length == n) return false;
        b.queueReady.clear();
        return true;

      case MoveQueuedBattleAction():
        final b = s.battle;
        if (s.mode != SessionMode.battle || b == null) return false;
        return _moveQueued(b, p.id, a.playerId, a.to);

      case ConfirmBattleQueueAction():
        final b = s.battle;
        if (s.mode != SessionMode.battle || b == null) return false;
        return _confirmQueue(b, p.id);

      case PauseAction():
        // Pausa de grupo: cualquiera pausa, cualquiera reanuda.
        if (a.paused == s.paused) return false;
        if (a.paused) {
          s.pausedBy = p.id;
          s.pausedName = p.name;
          events.add(PausedEvent(p.id, p.name));
        } else {
          s.pausedBy = null;
          s.pausedName = null;
          events.add(ResumedEvent(p.id, p.name));
        }
        return true;

      case ChatAction():
        // `case 'chat'`: en cualquier modo; el estado no cambia.
        final text = a.text.trim();
        if (text.isEmpty) return false;
        events.add(ChatMessageEvent(
            p.id,
            p.name,
            text.length > ChatAction.maxLength
                ? text.substring(0, ChatAction.maxLength)
                : text));
        return true;

      case BackToLobbyAction():
        // Tras la victoria, VOLVER cuenta como LISTO (missions.md).
        if (s.victoryLap) return _leaveReady(p, true);
        if (s.mode != SessionMode.result) return false;
        toLobby();
        return true;

      case LeaveReadyAction():
        return _leaveReady(p, a.ready);

      case TakeLostLootAction():
        return _takeLost(p, a.lostId);

      case UseStairsAction():
        return _useStairs(p, a.down);

      case InteractPoiAction():
        return _interactPoi(p, a.poiId, toPoi: a.toPoi);

      case SlashAction(:final fx, :final fy):
        return slash(p, fx, fy);

      case ProposeEcoAction():
        return _proposeEco(p, a.uid);

      case EcoCraftAction():
        return _ecoCraft(p, a);

      case EcoFuseAction():
        return _ecoFuse(p, a);

      case DevGrantEcoAction():
        if (!e.devTools) return false;
        final eco = ecos.generate(_ecoRand,
            tier: a.tier, rarity: Rarity.raro, atlas: _atlas);
        final next = rules.grant(
            p.profile.copyWith(ecosUnlocked: true), LootDrop.eco(eco));
        if (next == null) return false;
        p.profile = next;
        say('[DEV] ${p.name} recibió ${ecos.fullName(eco)}');
        return true;

      // ---- ascensión (docs/specs/ascension.md) ----
      case ProposeTrialAction():
        return _proposeTrial(p, a.trial);

      case ChooseAscensionAction():
        if (s.mode != SessionMode.lobby &&
            s.mode != SessionMode.prep &&
            s.mode != SessionMode.result &&
            !s.victoryLap) {
          return false;
        }
        if (!_profileChange(
            p, rules.ascensions.choose(p.profile, a.ascensionId),
            gain: true)) {
          return false;
        }
        events.add(AscensionChosenEvent(p.id, a.ascensionId));
        say('¡${p.name} ascendió: '
            '${kAscensions[a.ascensionId]?.name ?? a.ascensionId}!');
        return true;

      case TakeAscensionNodeAction():
        if (s.mode == SessionMode.battle) return false;
        if (!_profileChange(p, rules.ascensions.take(p.profile, a.nodeId),
            gain: true)) {
          return false;
        }
        final node = rules.ascensions.of(p.profile)?.node(a.nodeId);
        if (node != null && node.major) {
          say('${p.name} despertó ${node.name}');
        }
        return true;

      case ResetAscensionAction():
        // Reiniciar nodos: como el árbol. Sacar la ascensión: solo pueblo.
        if (!rules.canRespec(s.mode) ||
            (a.full && !s.canShop) ||
            (p.profile.ascension.id == null)) {
          return false;
        }
        if (!a.full && p.profile.ascension.nodes.isEmpty) return false;
        _profileChange(p, rules.ascensions.reset(p.profile, full: a.full));
        if (a.full) sayLine('back_to_base_class', '${p.name} volvió a su clase base.', {'a': p.name});
        return true;

      case DevGrantTrialAction():
        if (!e.devTools) return false;
        final t = trialDef(a.trial);
        if (t == null) return false;
        var prof = p.profile;
        if (prof.level < t.level) {
          final g = rules.gainXp(
              prof,
              ProgressionRules.totalXpTo(t.level) -
                  ProgressionRules.totalXpTo(prof.level) -
                  prof.xp);
          prof = g.profile;
        }
        for (var n = 1; n <= t.number; n++) {
          prof = e.trialRules.complete(prof, n);
        }
        _profileChange(p, prof, gain: true);
        say('[DEV] ${p.name}: Pruebas hasta la ${t.roman} superadas '
            '(nivel ${prof.level}).');
        return true;

      // ---- Jefes del Abismo v0.8 (abyss_bosses.md) ----
      case ProposeAbyssAction():
        return _proposeAbyss(p, a.boss);
      case ProposeRiftAction():
        return _proposeRift(p, a.uid);
      case EventNpcActAction():
        return _eventNpcAct(p, a.uid, a.index);

      // TUTORIAL (combat_tutorial.md).
      case StartTutorialAction():
        return startTutorial(p, a);
      // World-level (`WorldEngine`, combat_tutorial.md § 1.1).
      case InviteTutorialAction() ||
            AnswerTutorialInviteAction() ||
            CancelTutorialInviteAction():
        return false;
      case TutorialAckAction():
        return ackTutorial(p);
      case TutorialControlAction():
        return controlTutorial(p, a.op);
      case TutorialChoiceAction():
        return pickTutorial(p, a.choice);

      case DevAbyssAction():
        if (!e.devTools || !s.canShop) return false;
        switch (a.kind) {
          case DevAbyssAction.fragments:
            var prof = p.profile.copyWith(ecosUnlocked: true);
            for (final f in kFragments) {
              prof = prof.copyWith(materials: {
                ...prof.materials,
                f: math.min(CraftMaterial.maxStack, prof.material(f) + 5),
              });
            }
            prof = prof.copyWith(materials: {
              ...prof.materials,
              CraftMaterial.esencia: math.min(CraftMaterial.maxStack,
                  prof.material(CraftMaterial.esencia) + 3),
            });
            _profileChange(p, prof);
            say('[DEV] ${p.name}: +5 de cada Fragmento y +3 Esencias.');
            return true;
          case DevAbyssAction.kills:
            _profileChange(
                p,
                p.profile.copyWith(
                    ecosUnlocked: true,
                    abyssKills: {...p.profile.abyssKills, 1, 2, 3, 4}));
            say('[DEV] ${p.name}: los 4 Jefes del Abismo, vencidos.');
            return true;
        }
        return false;

      // Hazañas que detecta el cliente (achievements.md § 5.2): solo las
      // de la lista y sin repetir; el pago lo hace [achievements].
      case ClaimAchievementAction(:final id):
        return kClientClaimableAchievements.contains(id) &&
            !p.profile.achievements.isDone(id);
    }
  }

  // ---------------- Hazañas (achievements.md § 5) ----------------

  /// Detecta y paga las hazañas del paso: la acción de [actor] (si hay)
  /// y los eventos de batalla / Eco / Abismo. Cada jugador gana la suya;
  /// el host paga en su perfil de sesión y avisa con
  /// [AchievementUnlockedEvent]. Una vez por cuenta: el líder y sus
  /// compañeros (la misma cuenta) comparten lo logrado.
  void achievements(
      {SessionPlayer? actor, SessionAction? action, PlayerProfile? before}) {
    if (!e.achievementsEnabled) return;
    // La Travesía no tiene hazañas (roguelike.md § 12.2).
    if (e.gameMode == GameModeKind.travesia) return;
    if (s.tutorial != null) return; // práctica guionada: no cuenta
    final rules = e.achievements;
    final hits = <String, AchievementHits>{};
    if (actor != null && action != null && before != null) {
      rules.fromAction(hits.putIfAbsent(actor.id, AchievementHits.new), action,
          before, actor.profile);
    }
    final battle = s.battle?.state;
    for (final ev in events) {
      switch (ev) {
        case BattleStartedEvent():
          e.trackerFor(s.instance).reset();
        case BattleStepEvent(events: final list):
          rules.fromBattle(hits, list, e.trackerFor(s.instance),
              isPlayer: (id) => s.players.containsKey(id),
              isBoss: (id) => battle?.byId(id)?.boss ?? false,
              skill: (id) => catalog.skills[id]);
        default:
          rules.fromSession(hits, ev);
      }
    }
    if (hits.values.every((h) => h.isEmpty)) return;
    final now = e.nowSeconds();
    for (final entry in hits.entries) {
      final p = s.players[entry.key];
      if (p == null || entry.value.isEmpty) continue;
      final root = p.leaderId ?? p.id;
      final group = [
        for (final q in players)
          if (q.id == root || q.leaderId == root) q
      ];
      var shared = p.profile.achievements;
      for (final q in group) {
        shared = shared.merge(q.profile.achievements);
      }
      final start = p.profile.copyWith(achievements: shared);
      final (next, unlocks) = rules.grant(start, entry.value, now);
      p.profile = next;
      for (final q in group) {
        if (q.id != p.id) {
          q.profile = q.profile.copyWith(achievements: next.achievements);
        }
      }
      // En batalla las pociones viven en el combatiente: se le suman ahí
      // también (al terminar, la batalla las devuelve al perfil).
      final c = battle?.byId(p.id);
      if (c != null) {
        c
          ..potions += next.potions - start.potions
          ..ethers += next.ethers - start.ethers;
      }
      for (final u in unlocks) {
        events.add(AchievementUnlockedEvent(p.id, u.id));
      }
    }
  }

  /// A purchase at the town stall while a visitor or caravan is in town
  /// (world_events.md § 3.1): `townDiscount` of the gold spent comes back.
  bool _withEventDiscount(SessionPlayer p, bool buy, bool Function() f) {
    final before = p.profile.credits;
    final ok = f();
    if (!ok || !buy) return ok;
    final disc = WorldEventRules.townDiscount(s.town.events, kWorldEvents);
    final spent = before - p.profile.credits;
    final back = (spent * disc).floor();
    if (back > 0) {
      p.profile = p.profile.copyWith(credits: p.profile.credits + back);
      sayLine('event_price', 'Precio de evento: ${p.name} ahorró $back de oro.',
          {'a': p.name, 'n': back});
    }
    return ok;
  }

  // ---------------- Grietas de eco (world_events.md § 3.3) ----------------

  /// `ProposeRiftAction`: in the lobby of the rift's biome, in front of
  /// its portal, if the player did not beat it yet.
  bool _proposeRift(SessionPlayer p, String uid) {
    final r = WorldEventRules.riftOf(s.town.events, uid);
    if (s.mode != SessionMode.lobby ||
        s.vote != null ||
        r == null ||
        p.isCompanion ||
        s.town.events.clearedBy(uid, p.id) ||
        (s.place ?? kPueblo) != r.$1.biome ||
        WorldEventRules.near(s.town, r.$1.biome, p.x, p.y, player: p.id)
                ?.uid !=
            uid) {
      return false;
    }
    s
      ..rift = uid
      ..vote = MissionVote(WorldEventRules.riftMissionId, p.name, {p.id});
    final boss = catalog.zone(r.$2.zone)?.bossName ?? r.$2.bossId;
    say('${p.name} abre la grieta de eco (jefe: $boss).$_voteCall');
    return true;
  }

  /// `EventNpcActAction` (world_events.md § 3.6): a gift (once per
  /// player) or a rumor (marks the place) of the event NPC [uid], in
  /// front of it.
  bool _eventNpcAct(SessionPlayer p, String uid, int i) {
    final ev = s.town.events;
    final a = ev.active.where((x) => x.uid == uid).firstOrNull;
    final d = a == null ? null : kWorldEvents.def(a.def);
    if (a == null ||
        d == null ||
        !d.isNpc ||
        p.isCompanion ||
        s.mode != SessionMode.lobby ||
        i < 0 ||
        i >= d.actions.length ||
        (s.place ?? kPueblo) != a.biome ||
        WorldEventRules.near(s.town, a.biome, p.x, p.y)?.uid != uid ||
        ev.doneBy(uid, i, p.id)) {
      return false;
    }
    final act = d.actions[i];
    switch (act.kind) {
      case EventActionKind.gift:
        final prof = WorldEventRules.gift(p.profile, act);
        if (prof == null) return false;
        _profileChange(p, prof);
      case EventActionKind.rumor:
        // A find in the biome's mines: one for everyone (§ 3.6.1).
        final key = WorldEventsState.doneKey(uid, i);
        if (act.param('find') > 0 && !ev.finds.containsKey(key)) {
          final r = RumorRules.pick(s.town, act, uid, s.worldId);
          if (r == null) return false;
          s.town = r.$2.copyWith(
              events: ev.copyWith(
                  finds: {...ev.finds, key: RumorRules.encode(r.$1)}));
        }
      case EventActionKind.duel || EventActionKind.trade:
        return false;
    }
    s.town =
        s.town.copyWith(events: s.town.events.markDone(uid, i, p.id));
    return true;
  }

  /// Starts the voted rift: straight into the scaled boss fight.

  void _startRift() {
    final r = WorldEventRules.riftOf(s.town.events, s.rift);
    if (r == null) {
      sayLine('echo_rift_closed', 'La grieta de eco se cerró.');
      s
        ..rift = null
        ..mode = SessionMode.lobby;
      return;
    }
    final rb = r.$2;
    final seed = e._seeds();
    final map = e._riftMap(rb, seed);
    final def = WorldEventRules.riftMission(rb);
    final z = WorldEventRules.riftZone(rb);
    final sp = map.floors.first.spawn;
    e._duelReturn.clear();
    e._duelPlace = null;
    if (rb.duel) {
      // A roaming elite: an elite fight, never the boss (bosses.md).
      e._duelPlace = s.place;
      for (final p in players) {
        e._duelReturn[p.id] = (p.x, p.y);
      }
    }
    final boss = FieldEnemy(
      id: 0,
      x: sp.x + 24,
      y: sp.y,
      homeX: sp.x + 24,
      homeY: sp.y,
      group: [rb.bossId],
      boss: !rb.duel,
      elite: rb.duel,
    );
    s.mission = MissionRun(
      missionId: def.id,
      seed: seed,
      goal: 0,
      objectives: [],
      enemies: [boss],
      items: [],
      open: true,
      zoneLevel: z.maxLevel,
      zone: def.zone,
      floors: 1,
      levels: [z.maxLevel],
    );
    _enterField(def, seed);
    final first = players.firstOrNull;
    if (first != null) {
      startBattle(boss, first, kind: EncounterKind.firstStrike);
    }
  }

  /// Rift won: the reward multiplier on the boss's gold, and the portal
  /// closes for everyone who fought it.
  void _riftCompleted(ActiveWorldEvent a, EchoRiftBoss r) {
    final gold = WorldEventRules.riftGold(r);
    for (final p in players) {
      if (p.isCompanion) continue;
      p.profile = p.profile.copyWith(credits: p.profile.credits + gold);
    }
    s.town = s.town.copyWith(
        events: WorldEventRules.riftCleared(s.town.events, a.uid,
            [for (final p in players) if (!p.isCompanion) p.id]),
        renown: RenownRules.riftWon(s.town.renown));
    sayLine('echo_rift_done', '¡Grieta de eco cerrada! +$gold de oro para cada uno.',
        {'n': gold});
  }

  // ---------------- Historias de eventos (world_events.md § 3.4) --------

  /// A won battle counts for the `defeat` lore quests.
  void _loreDefeat(BattleState b) {
    var ev = s.town.events;
    for (final (a, d) in WorldEventRules.loreOf(ev, LoreObjective.defeat)) {
      final k = b.enemies.where((x) => x.enemyType == d.target).length;
      final (next, done) = WorldEventRules.advance(ev, a, d, k);
      ev = next;
      if (done) _loreDone(d);
    }
    if (!identical(ev, s.town.events)) s.town = s.town.copyWith(events: ev);
  }

  /// A human in the place of an `explore` lore quest completes it.
  void _loreExplore() {
    final place = s.place;
    if (place == null || s.mode != SessionMode.lobby) return;
    var ev = s.town.events;
    if (ev.active.isEmpty) return;
    if (!players.any((p) => !p.isCompanion)) return;
    for (final (a, d) in WorldEventRules.loreOf(ev, LoreObjective.explore)) {
      if (d.target != place) continue;
      final (next, done) = WorldEventRules.advance(ev, a, d, d.n);
      ev = next;
      if (done) _loreDone(d);
    }
    if (!identical(ev, s.town.events)) s.town = s.town.copyWith(events: ev);
  }

  /// Lore quest done: gold for the humans here, friendship for the
  /// resident.
  void _loreDone(WorldEventDef d) {
    final q = WorldEventRules.loreQuest(d);
    if (q == null) return;
    for (final p in players) {
      if (p.isCompanion) continue;
      p.profile = p.profile.copyWith(credits: p.profile.credits + q.gold);
    }
    final r = s.town.resident(q.npc);
    s.town = s.town
        .withResident(r.copyWith(rep: r.rep + q.rep))
        .copyWith(renown: RenownRules.loreDone(s.town.renown));
    say('Historia cumplida: ${d.title.source}. +${q.gold} de oro y '
        '+${q.rep} de relación con ${biomeNpcName(q.npc)}.');
  }

  // ---------------- Jefes del Abismo (abyss_bosses.md § 1–3) ------------

  /// `ProposeAbyssAction`: en el pueblo, sin votación, con el costo.
  bool _proposeAbyss(SessionPlayer p, int n) {
    final d = e.abyssRules.def(n);
    if (s.mode != SessionMode.lobby ||
        s.vote != null ||
        d == null ||
        e.abyssRules.cannotOpen(p.profile, d) != null) {
      return false;
    }
    s
      ..abyss = n
      ..abyssOwner = p.id
      ..vote = MissionVote(AbyssRules.missionId, p.name, {p.id});
    say('${p.name} abre ${d.name} (${e.abyssRules.costText(d)}).$_voteCall');
    return true;
  }

  /// Empieza la pelea votada: consume el costo de quien la abrió y entra
  /// directo a la batalla con el jefe (sin mazmorra).
  void _startAbyss() {
    final d = e.abyssRules.def(s.abyss);
    final owner = s.players[s.abyssOwner];
    final paid = d == null || owner == null
        ? null
        : e.abyssRules.consume(owner.profile, d);
    if (d == null || owner == null || paid == null) {
      sayLine('abyss_cancel_fragments',
          'Faltan los Fragmentos: se canceló el Jefe del Abismo.');
      _clearAbyssVote();
      s.mode = SessionMode.lobby;
      return;
    }
    owner.profile = paid;
    final seed = e._seeds();
    final map = e._abyssMap(d, seed);
    final def = e.abyssRules.missionDef(d);
    final sp = map.floors.first.spawn;
    final boss = FieldEnemy(
      id: 0,
      x: sp.x + 24,
      y: sp.y,
      homeX: sp.x + 24,
      homeY: sp.y,
      group: [d.enemyId],
      boss: true,
    );
    s.mission = MissionRun(
      missionId: def.id,
      seed: seed,
      goal: 0,
      objectives: [],
      enemies: [boss],
      items: [],
      open: true,
      zoneLevel: d.level,
      zone: def.zone,
      floors: 1,
      levels: [d.level],
    );
    _enterField(def, seed);
    final first = players.firstOrNull;
    if (first != null) {
      startBattle(boss, first, kind: EncounterKind.firstStrike);
    }
  }

  /// Jefe del Abismo vencido: cada jugador recibe su exclusivo (seguro la
  /// primera vez) y sus Esencias, y queda anotado en su perfil; el
  /// evento lo anota en la cuenta de cada uno.
  void _abyssCompleted(AbyssBossDef d) {
    for (final p in players) {
      final drops = e.abyssRules.rewards(_abyssRand, d, p.profile, rules.loot);
      p.profile =
          p.profile.copyWith(abyssKills: {...p.profile.abyssKills, d.number});
      _deliver(p, drops, LootSource.mission, p.x, p.y);
    }
    events.add(AbyssDefeatedEvent(d.number, [for (final p in players) p.id]));
    say('¡${d.name} vencido!');
  }

  // ---------------- Pruebas del Tiempo (ascension.md § 1) ----------------

  /// `ProposeTrialAction`: en el pueblo, con el nivel y la anterior.
  bool _proposeTrial(SessionPlayer p, int n) {
    final t = trialDef(n);
    if (s.mode != SessionMode.lobby ||
        s.vote != null ||
        t == null ||
        e.trialRules.cannotPropose(p.profile, n) != null) {
      return false;
    }
    s
      ..trial = n
      ..vote = MissionVote(TrialRules.missionId, p.name, {p.id});
    final boss = catalog.zone(t.bossZone)?.bossName ?? '?';
    say('${p.name} propone la ${t.fullName} (jefe: $boss).$_voteCall');
    return true;
  }

  /// Empieza la Prueba votada: su mazmorra con trampas.
  void _startTrial() {
    final t = trialDef(s.trial);
    if (t == null) {
      s.mode = SessionMode.lobby;
      return;
    }
    final seed = e._seeds();
    _startZoneMission(e.trialRules.missionDef(t), e.trialRules.zoneDef(t),
        seed: seed, atlasMap: e._trialMap(t, seed));
    sayLine('trial_warning', 'Cuidado con las púas y los Pulsos del Tiempo (violeta): '
        'cuando brillan te devuelven al inicio del piso.');
  }

  /// Trampas de la Prueba bajo cada jugador (§ 1.1).
  void _traps(GameMap map, MissionRun m) {
    final t = trialDef(s.trial);
    final f = map.floor(m.floor);
    if (t == null || f == null) return;
    final active = TrialRules.pulseActive(s.time);
    var i = 0;
    for (final p in players) {
      if (!p.alive) continue;
      final tx = (p.x / WorldRules.tileSize).floor();
      final ty = (p.y / WorldRules.tileSize).floor();
      if (!map.contains(tx, ty)) continue;
      switch (TrialRules.trapAt(map.tileAt(tx, ty))) {
        case TrapKind.spikes when s.time >= p.spikeReady:
          p.spikeReady = s.time + TrialRules.spikeEvery;
          final dmg =
              math.min((p.hp - 1).floor(), jsRound(p.maxHp * t.spikeDamage));
          if (dmg <= 0) continue;
          p.hp -= dmg;
          events.add(TrapTriggeredEvent(p.id, TrapKind.spikes, dmg));
        case TrapKind.pulse when active:
          final pos = _around(f.spawn, i++);
          p
            ..x = pos.x
            ..y = pos.y
            ..epoch += 1
            ..moving = false;
          events.add(TrapTriggeredEvent(p.id, TrapKind.pulse, 0));
          sayLine('time_pulse_back', '${p.name} fue devuelto por un Pulso del Tiempo.', {'a': p.name});
        default:
          break;
      }
    }
  }

  /// Prueba completada: cada jugador que cumple gana sus puntos.
  void _trialCompleted(TrialDef t) {
    final winners = <String>[];
    for (final p in players) {
      if (!e.trialRules.earnsPoints(p.profile, t.number)) continue;
      p.profile = e.trialRules.complete(p.profile, t.number);
      winners.add(p.id);
      say('${p.name} superó la ${t.fullName}: +${TrialRules.points} puntos '
          'de ascensión.');
      if (p.profile.ascension.id == null) {
        say('${p.name}: elegí tu ascensión en la Estatua del Tiempo.');
      }
    }
    events.add(TrialCompletedEvent(t.number, winners));
  }

  // ---------------- Ecos (docs/specs/ecos_atlas.md § 4) ----------------

  /// `ProposeEcoAction`: frente al portal de Ecos de la zona del Eco (en
  /// el exterior de su bioma), con ese tier abierto y el Eco en el
  /// inventario (ecos_zone.md § 4). No se consume hasta empezar.
  bool _proposeEco(SessionPlayer p, String uid) {
    final eco = p.profile.ecoByUid(uid);
    if (s.mode != SessionMode.lobby ||
        s.vote != null ||
        eco == null ||
        EcoPortalRules.near(s.place, p.x, p.y) != eco.zone ||
        !EcoPortalRules.isUnlocked(p.profile, eco.zone, eco.tier)) {
      return false;
    }
    s
      ..eco = eco
      ..ecoOwner = p.id
      ..vote = MissionVote(EcoRules.missionId, p.name, {p.id});
    say('${p.name} abre ${ecos.fullName(eco)} (jefe: ${ecos.bossName(eco)}).'
        '$_voteCall');
    return true;
  }

  bool _ecoCraft(SessionPlayer p, EcoCraftAction a) {
    if (!s.canShop) return false;
    // El Eco que se vota o prepara no se toca.
    if (s.ecoOwner == p.id && s.eco?.uid == a.uid) return false;
    final r = ecos.craft(p.profile, a.uid, a.op, _rand);
    if (!_profileChange(p, r.profile)) return false;
    say('${p.name}: ${ecos.fullName(r.after!)} (${_ecoVerb(a.op)})');
    return true;
  }

  /// `EcoFuseAction` (ecos_atlas.md § 4.2): solo lobby / preparación,
  /// Ecos propios, distintos, del mismo tier y < 16.
  bool _ecoFuse(SessionPlayer p, EcoFuseAction a) {
    if (!s.canShop) return false;
    if (s.ecoOwner == p.id && a.uids.contains(s.eco?.uid)) return false;
    final r = ecos.fuse(p.profile, a.uids, _ecoRand);
    if (!_profileChange(p, r.profile)) return false;
    say('${p.name}: ${ecos.fullName(r.after!)} (fusión)');
    return true;
  }

  static String _ecoVerb(EcoCraftOp op) => switch (op) {
        EcoCraftOp.reroll => 'Esquirla del Eco: modificadores nuevos',
        EcoCraftOp.addMod => 'Cristal de Era: modificador nuevo',
        EcoCraftOp.rarity => 'Prisma Roto: rareza mejorada',
        EcoCraftOp.tier => 'Ancla Temporal: tier +1',
      };

  bool _profileChange(SessionPlayer p, PlayerProfile? next,
      {bool gain = false, bool refill = false}) {
    if (next == null) return false;
    p.profile = next;
    refresh(p, gain: gain);
    if (refill) fill(p);
    return true;
  }

  // ---------------- loot v2: forja, inventario y piso ----------------

  /// El Eco que [p] abrió y todavía se vota / prepara: no se suelta ni
  /// se da.
  bool _ecoLocked(SessionPlayer p, String token) =>
      s.mission == null && s.ecoOwner == p.id && s.eco?.uid == token;

  String _dropText(LootDrop d) {
    final eco = d.eco;
    if (eco != null) {
      return '${ecos.fullName(eco)} (${eco.rarity.label})';
    }
    if (d.isGoods) return GoodsRules.name(d);
    final it = d.item;
    if (it == null) return '${d.count} ${d.stack!.label}';
    return '${rules.items.displayName(it)} (${it.rarity.label})';
  }

  bool _craft(SessionPlayer p, CraftAction a) {
    if (!(a.op.destroys ? s.canDiscard : s.canShop)) return false;
    final before = p.profile;
    final r = rules.crafting.apply(before, a.op, a.targetUid,
        sourceUid: a.sourceUid,
        index: a.index,
        skillId: a.skillId,
        replaceSkillId: a.replaceSkillId,
        uids: a.uids,
        random: _rand);
    var next = r.profile;
    // Brann's apprentice (apprentices.md § 8.1): one fusion every 3 world
    // days costs no gold (materials and the sacrificed weapon still go).
    final free = _fusionOps.contains(a.op) &&
        s.run == null &&
        s.place == null &&
        _inTown(p) &&
        ApprenticeHelpRules.freeFusionReady(s.town, p.profile.name);
    if (free) {
      final got = ApprenticeHelpRules.withoutGold(
          before,
          (q) => rules.crafting
              .apply(q, a.op, a.targetUid,
                  sourceUid: a.sourceUid,
                  index: a.index,
                  skillId: a.skillId,
                  replaceSkillId: a.replaceSkillId,
                  uids: a.uids,
                  random: _rand)
              .profile);
      if (got != null) {
        next = got;
        s.town = ApprenticeHelpRules.useFreeFusion(s.town, p.profile.name);
        say('El aprendiz de Brann hizo gratis la fusión de ${p.name}.');
      }
    }
    if (!_profileChange(p, next)) return false;
    if (a.op == CraftOp.condense && s.run == null) {
      smithXp(p, SmithRules.t.i('smithXpCondense'));
    }
    events.add(CraftedEvent(p.id, a.op, a.targetUid));
    final after = r.after;
    if (after != null) {
      say('${p.name}: ${rules.items.displayName(after)} '
          '(${_craftVerb(a.op)})');
    }
    return true;
  }

  /// Craft ops that fuse one weapon into another (loot.md § 16).
  static const _fusionOps = {
    CraftOp.transferAffix,
    CraftOp.transferPassive,
    CraftOp.transferSkill,
  };

  static String _craftVerb(CraftOp op) => switch (op) {
        CraftOp.transferAffix => 'afijo trasladado',
        CraftOp.transferPassive => 'pasiva trasladada',
        CraftOp.transferSkill => 'habilidad trasladada',
        CraftOp.removeAffix => 'afijo quitado',
        CraftOp.addAffix => 'Cristal de Era: afijo nuevo',
        CraftOp.reroll => 'Esquirla del Eco: valores nuevos',
        CraftOp.upgradeRarity => 'Prisma Roto: rareza mejorada',
        CraftOp.reforge => 'base reforjada',
        CraftOp.essence => 'Esencia del Abismo: mods fijos mejorados',
        CraftOp.condense => 'materiales condensados',
        CraftOp.restoreQuebrar => 'Quebrar restaurado',
        _ => 'desarmada / vendida', // destruyen: sin `after`, no se anuncia
      };

  /// `GiveItemAction`: fuera de batalla, a otro jugador de la sala con
  /// lugar. El host valida todo; si no se puede, nada cambia.
  bool _give(SessionPlayer p, GiveItemAction a) {
    if (s.mode == SessionMode.battle) return false;
    final to = s.players[a.toPlayerId];
    if (to == null || to.id == p.id || _ecoLocked(p, a.token)) return false;
    final t = rules.inventory.take(p.profile, a.token, count: a.count);
    final drop = t.drop;
    if (drop == null) return false;
    final got = rules.grant(to.profile, drop);
    if (got == null) return false;
    _profileChange(p, t.profile);
    _profileChange(to, got);
    events.add(ItemGivenEvent(p.id, to.id, drop));
    say('${p.name} le dio ${_dropText(drop)} a ${to.name}');
    return true;
  }

  /// `GiveLifeAction` (share_materials.md § 2): both humans in town, the
  /// giver owns the amount and it fits in the recipient's bag.
  bool _giveLife(SessionPlayer p, GiveLifeAction a) {
    final to = s.players[a.toPlayerId];
    if (to == null || to.id == p.id || !_inTown(p) || !_inTown(to)) {
      return false;
    }
    final g = LifeGiveRules.give(p.profile, to.profile, a.cell, a.count);
    if (g == null) return false;
    _profileChange(p, g.$1);
    _profileChange(to, g.$2);
    say('${p.name} le dio ${a.count} × '
        '${OficioStorageRules.name(a.cell)} a ${to.name}');
    return true;
  }

  /// `StallAction` (player_shop.md § 3): the owner in town; a teammate
  /// buys only while both are in town.
  bool _stall(SessionPlayer p, StallAction a) {
    if (!_inTown(p)) return false;
    switch (a.op) {
      case StallOp.list:
        final next = StallRules.list(p.profile, a.cell, a.qty, a.price);
        if (next == null) return false;
        _profileChange(p, next);
        if (a.qty > 0) {
          say('${p.name} puso ${a.qty} × ${OficioStorageRules.name(a.cell)} '
              'en su puesto.');
        }
        return true;
      case StallOp.unlist:
        final next = StallRules.unlist(p.profile, a.cell);
        if (next == null) return false;
        _profileChange(p, next);
        return true;
      case StallOp.buy:
        final o = s.players[a.owner];
        if (o == null || o.id == p.id || o.isCompanion || !_inTown(o)) {
          return false;
        }
        final r = StallRules.buy(o.profile, p.profile, a.cell, a.qty,
            buyerName: p.name, day: s.town.sky.day);
        if (r == null) return false;
        _profileChange(o, r.$1);
        _profileChange(p, r.$2);
        say('${p.name} le compró ${a.qty} × '
            '${OficioStorageRules.name(a.cell)} a ${o.name}.');
        return true;
    }
  }

  bool get _onMap => s.mode == SessionMode.lobby || s.mode == SessionMode.field;

  /// `DropItemAction`: al piso, compartido, donde está el jugador.
  bool _drop(SessionPlayer p, DropItemAction a) {
    if (!_onMap || !p.alive || _ecoLocked(p, a.token)) return false;
    final t = rules.inventory.take(p.profile, a.token, count: a.count);
    final drop = t.drop;
    if (drop == null) return false;
    _profileChange(p, t.profile);
    _toGround(drop, p.x, p.y, by: p.id);
    say('${p.name} soltó ${_dropText(drop)}');
    return true;
  }

  /// Guardar y sacar del alijo solo en el pueblo (lobby sin misión;
  /// ux_journey.md § 4, decisión 6): en el campo es de solo lectura.
  /// Solo para humanos, con un id de operación razonable
  /// (characters.md § 3.2).
  bool _stashOpen(SessionPlayer p, String opId) =>
      s.mode == SessionMode.lobby &&
      s.mission == null &&
      !p.isCompanion &&
      opId.isNotEmpty &&
      opId.length <= SessionEngine.maxStashOpId;

  /// `StashPutAction`: cada pieza válida sale del perfil; el cliente la
  /// guarda en su alijo al ver la confirmación. Un id ya confirmado (o un
  /// lote sin ninguna pieza válida) no hace nada.
  bool _stashPut(SessionPlayer p, StashPutAction a) {
    if (!_stashOpen(p, a.opId) || p.stashAcks.containsKey(a.opId)) {
      return false;
    }
    if (a.items.isEmpty || a.items.length > StashPutAction.maxItems) {
      return false;
    }
    final out = <LootDrop?>[];
    var prof = p.profile;
    for (final i in a.items) {
      out.add(null);
      if (i.count < 1 || _ecoLocked(p, i.token)) continue;
      final st = StackKind.byToken(i.token);
      // Las pociones no van al alijo.
      if (st != null && st.material == null) continue;
      final t = rules.inventory.take(prof, i.token, count: i.count);
      if (t.drop == null || t.profile == null) continue;
      prof = t.profile!;
      out[out.length - 1] = t.drop;
    }
    if (out.every((d) => d == null)) return false;
    _profileChange(p, prof);
    p.addStashAck(a.opId, StashAck(put: true, drops: out));
    return true;
  }

  /// `StashTakeAction`: entra al perfil cada pieza que el cliente saca de
  /// su alijo (saneada; cada una tiene que entrar entera).
  bool _stashTake(SessionPlayer p, StashTakeAction a) {
    if (!_stashOpen(p, a.opId) || p.stashAcks.containsKey(a.opId)) {
      return false;
    }
    if (a.drops.isEmpty || a.drops.length > StashPutAction.maxItems) {
      return false;
    }
    final out = <LootDrop?>[];
    var prof = p.profile;
    for (final d in a.drops) {
      out.add(null);
      LootDrop? drop;
      if (d.item case final it?) {
        final ok = rules.items.sanitize(it);
        if (ok != null) drop = LootDrop.item(ok);
      } else if (d.eco case final eco?) {
        drop = LootDrop.eco(EcoRules.sanitize(eco));
      } else if (d.stack?.material != null && d.count >= 1) {
        drop = d;
      }
      if (drop == null) continue;
      final next = InventoryRules.receive(prof, drop, markNew: false);
      if (next == null) continue;
      prof = next;
      out[out.length - 1] = drop;
    }
    if (out.every((d) => d == null)) return false;
    _profileChange(p, prof);
    p.addStashAck(a.opId, StashAck(put: false, drops: out));
    return true;
  }

  /// `PickUpAction` (E): propio o compartido, del piso actual, cerca y
  /// con lugar.
  bool _pickUp(SessionPlayer p, int groundId) {
    if (!_onMap || !p.alive) return false;
    final g = s.groundHere.where((x) => x.id == groundId).firstOrNull;
    if (g == null ||
        !g.visibleTo(p.id) ||
        _dist(p.x, p.y, g.x, g.y) > SessionEngine.pickReach) {
      return false;
    }
    return _take(p, g);
  }

  /// Loot propio: como `grant`, pero un material con la pila al tope se
  /// toma igual y lo que sobra se descarta (loot.md § 14.2), así no
  /// quedan pilas imposibles de levantar en el piso.
  PlayerProfile? _grantLoot(PlayerProfile p, LootDrop d) {
    final next = rules.grant(p, d);
    if (next != null) return next;
    final st = d.stack;
    if (st == null || st.material == null) return null;
    final max = InventoryRules.stackMax(st);
    final have = InventoryRules.stackCount(p, st);
    return have >= max ? p : InventoryRules.withStack(p, st, max);
  }

  bool _take(SessionPlayer p, GroundLoot g) {
    // Lo que otro soltó (compartido) no se descarta: si no entra, queda.
    final next = g.ownerId == p.id
        ? _grantLoot(p.profile, g.drop)
        : rules.grant(p.profile, g.drop);
    if (next == null) return false;
    _profileChange(p, next);
    s.ground.remove(g);
    events.add(LootPickedEvent(p.id, g.id, g.drop, quiet: _quietLoot));
    return true;
  }

  /// Deja [d] en el piso actual cerca de ([x], [y]); [owner] = loot
  /// instanciado.
  GroundLoot _toGround(LootDrop d, double x, double y,
      {String? owner, String? by}) {
    final id = ++s.groundSeq;
    // Desparramado en espiral, sin azar (determinístico).
    final ang = id * 2.4;
    final r = 6.0 + (id % 3) * 4;
    var at = WorldPoint(x + math.cos(ang) * r, y + math.sin(ang) * r);
    // Where whoever it is for can walk to (§ 4c): never inside a wall.
    final to = s.players[owner ?? by];
    if (to != null && s.run == null) {
      at = WorldRules.dropSpot(
          e.mapFor(s), at.x, at.y, WorldPoint(to.x, to.y),
          gateOpen: s.gateOpen);
    }
    final g = GroundLoot(
      id: id,
      drop: d,
      x: at.x,
      y: at.y,
      ownerId: owner,
      floor: s.groundFloor,
      byId: owner == null ? by : null,
    );
    s.ground.add(g);
    if (s.ground.length > SessionEngine.maxGround) {
      // Lo más viejo sale del piso, pero si era de alguien vuelve a él.
      _recoverGround([s.ground.removeAt(0)]);
    }
    return g;
  }

  /// Manda [drops] al alijo de [p] (o a Objetos sin recoger si está
  /// lleno): una confirmación `rec:N` que su dispositivo guarda en la
  /// cuenta (loot.md § 4b). La Travesía no tiene alijo: no hace nada.
  void _recover(SessionPlayer p, List<LootDrop> drops, {bool box = false}) {
    if (drops.isEmpty || s.run != null) return;
    // Above every one the player already has: each room counts on its
    // own, and a repeated id would be taken as already stored.
    for (final id in p.stashAcks.keys) {
      if (!StashAck.isRecover(id)) continue;
      final n = int.tryParse(id.substring(StashAck.recoverPrefix.length)) ?? 0;
      if (n > s.groundSeq) s.groundSeq = n;
    }
    p.addStashAck('${StashAck.recoverPrefix}${++s.groundSeq}',
        StashAck(put: true, drops: drops, box: box));
  }

  /// Saca del piso [items] (por defecto todo) y devuelve a cada jugador
  /// lo suyo (lo propio, o lo compartido que soltó él). Lo que su filtro
  /// oculta también vuelve, pero directo a Objetos sin recoger. Solo se
  /// descarta lo de alguien que ya no está (su dispositivo ya lo guardó
  /// al salir). Se llama al cerrarse el mapa (fin de misión, vuelta al
  /// pueblo) antes de vaciar el piso.
  void _recoverGround([List<GroundLoot>? items]) {
    final list = items ?? [...s.ground];
    if (list.isEmpty) return;
    final byPlayer = <String, List<LootDrop>>{};
    final hidden = <String, List<LootDrop>>{};
    for (final g in list) {
      s.ground.remove(g);
      final to = g.recoverTo == null ? null : s.players[g.recoverTo];
      if (to == null) continue;
      // Goods have no stash slot: they go straight to their bags.
      if (g.drop.isGoods) {
        _giveGoods(to, g.drop);
        continue;
      }
      if (g.ownerId != null &&
          !e.lootVerdict(to.profile, g.drop, wants: to.buildWants).visible) {
        (hidden[to.id] ??= []).add(g.drop);
        continue;
      }
      (byPlayer[to.id] ??= []).add(g.drop);
    }
    for (final MapEntry(key: id, value: drops) in hidden.entries) {
      _recover(s.players[id]!, drops, box: true);
    }
    for (final MapEntry(key: id, value: drops) in byPlayer.entries) {
      final p = s.players[id]!;
      _recover(p, drops);
      say('${p.name}: ${drops.length == 1 ? 'lo que quedó' : '${drops.length} '
              'cosas que quedaron'} en el piso ${drops.length == 1 ? 'va' : 'van'} '
          'al alijo');
    }
  }

  /// True while the host grants what farming yields (planting and
  /// harvesting): it all goes straight in, with no ground loot and no
  /// loot-filter toast (loot.md § 4c / 4d, farming.md § 3).
  bool _farming = false;

  /// Runs [grant] as farming output (see [_farming]).
  void _asFarming(void Function() grant) {
    final was = _farming;
    _farming = true;
    try {
      grant();
    } finally {
      _farming = was;
    }
  }

  /// Host flag for loot events: log line only (`GoodsRules.quiet`).
  bool get _quietLoot => GoodsRules.quiet(
      town: s.mode == SessionMode.lobby &&
          s.run == null &&
          (s.place == null || s.place == ShopInteriorRules.place),
      farming: _farming);

  /// Goods left on the floor when the map closes (loot.md § 4c).
  void _giveGoods(SessionPlayer p, LootDrop d) {
    final next = GoodsRules.give(p.profile, d);
    if (next != null) _profileChange(p, next);
  }

  /// Spills [drops] of [p] on the floor around ([x], [y]) like a dungeon
  /// chest (loot.md § 4c): instanced, picked up walking over or with E,
  /// each pickup with its notice. Weapons and stacks go through
  /// [_deliver] (filter, caps); goods land as they are. A companion (or
  /// an engine without ground loot) gets them straight away.
  void _spill(SessionPlayer p, List<LootDrop> drops, double x, double y,
      {LootSource src = LootSource.chest}) {
    final rest = <LootDrop>[];
    for (final d in drops) {
      if (!d.isGoods) {
        rest.add(d);
        continue;
      }
      if (!e.groundLoot || p.isCompanion || _farming) {
        _giveGoods(p, d);
        events.add(LootDropEvent(p.id, d, src, quiet: _quietLoot));
        continue;
      }
      final g = _toGround(d, x, y, owner: p.id);
      events.add(
          LootDropEvent(p.id, d, src, groundId: g.id, quiet: _quietLoot));
    }
    _deliver(p, rest, src, x, y);
  }

  /// Botín valioso que nunca cae al piso con el inventario lleno: Épico
  /// o Legendario de un jefe o un élite (loot.md § 14.3).
  static bool _keepsOffFloor(LootDrop d, LootSource src) {
    if (src != LootSource.boss && src != LootSource.elite) return false;
    final r = d.item?.rarity ?? d.eco?.rarity;
    return r == Rarity.legendario || r == Rarity.epico;
  }

  /// Entrega el loot de [p] (instanciado). Con `groundLoot` todo cae al
  /// piso; sin él va al inventario lo que su filtro muestra (lo oculto
  /// queda en el piso, invisible, y se pierde al cambiar de mapa) y lo
  /// que no entra cae al piso. El de fin de misión va siempre al
  /// inventario (el mapa se cierra). Un mensaje por jugador con lo visible.
  void _deliver(
      SessionPlayer p, List<LootDrop> drops, LootSource src, double x, double y,
      {bool stashOverflow = false}) {
    if (drops.isEmpty) return;
    var full = false;
    final capped = <String>{};
    final shown = <LootDrop>[];
    final saved = <LootDrop>[];
    for (final d in drops) {
      final mission = src == LootSource.mission;
      final visible =
          mission || e.lootVerdict(p.profile, d, wants: p.buildWants).visible;
      if (visible) shown.add(d);
      // Material con la pila llena: nunca al piso (loot.md § 14.2).
      final st = d.stack;
      final atCap = st?.material != null && rules.grant(p.profile, d) == null;
      if (atCap && !visible) continue; // oculto por el filtro: se descarta
      if (atCap) capped.add(st!.label);
      // Un compañero no camina el piso: lo suyo va directo al inventario
      // (solo_party.md § 3.6).
      if (((!e.groundLoot || mission || p.isCompanion) && visible) || atCap) {
        final next = _grantLoot(p.profile, d);
        if (next != null) {
          p.profile = next;
          events.add(LootDropEvent(p.id, d, src,
              uid: d.isItem
                  ? next.items.last.uid
                  : d.isEco
                      ? next.ecos.last.uid
                      : null,
              quiet: _quietLoot));
          continue;
        }
        // Botín del agua en el pueblo (fishing.md § 8.4): el equipo que no
        // entra va al alijo, no al piso. Lo del cultivo nunca cae al piso
        // (loot.md § 4c): al alijo y, si no entra, a Objetos sin recoger.
        if ((_keepsOffFloor(d, src) ||
                _farming ||
                (stashOverflow && st?.material == null)) &&
            s.run == null) {
          saved.add(d);
          continue;
        }
        full = true;
      }
      final g = _toGround(d, x, y, owner: p.id);
      events.add(
          LootDropEvent(p.id, d, src, groundId: g.id, quiet: _quietLoot));
    }
    _recover(p, saved);
    if (shown.isEmpty) return;
    say('${p.name} obtuvo: ${shown.map(_dropText).join(', ')}'
        '${saved.isEmpty ? '' : ' (inventario lleno: '
            '${saved.map(_dropText).join(', ')} se guardó en el alijo)'}'
        '${full ? ' (inventario lleno: quedó en el piso)' : ''}'
        '${capped.isEmpty ? '' : ' (${capped.join(', ')} al tope de '
            '${CraftMaterial.maxStack}: lo que sobra se descarta)'}');
  }

  /// Tira y entrega el loot de [src] a cada jugador (loot por jugador),
  /// en ([x], [y]) o, sin posición, donde está cada uno. Devuelve la
  /// primera arma de cada uno (para los resultados).
  Map<String, LootDrop> _lootAll(LootSource src, double? x, double? y,
      {double? chance, double extraBonus = 0, int? level}) {
    final firsts = <String, LootDrop>{};
    final zone = level ?? s.mission?.zoneLevel ?? 1;
    for (final p in players) {
      final drops =
          _rollFor(p, src, zone, chance: chance, extraBonus: extraBonus);
      final w = drops.where((d) => d.isItem).firstOrNull;
      if (w != null) firsts[p.id] = w;
      _deliver(p, drops, src, x ?? p.x, y ?? p.y);
    }
    return firsts;
  }

  /// Las tiradas de loot de [p] para [src] a nivel [zone]. Dentro de un
  /// Eco cada tirada se repite según la cantidad y suma la rareza de los
  /// mods y del Atlas (ecos_atlas.md § 2.2); desde nivel 45 pueden caer
  /// Ecos (§ 3).
  List<LootDrop> _rollFor(SessionPlayer p, LootSource src, int zone,
      {double? chance, double extraBonus = 0}) {
    final eco = _eco;
    final atlas = _atlas;
    final bonus = eco == null
        ? null
        : EcoRules.lootBonus(eco, atlas: atlas, players: s.players.length);
    final drops = <LootDrop>[];
    var repeats =
        bonus == null ? 1 : EcoRules.rollRepeats(_rand, bonus.quantity);
    // Bendición de Fortuna (worldgen.md § 11.4).
    final fortune = s.mission?.blessing == BlessingKind.fortuna;
    if (fortune && _rand() < kFortuneExtraRoll) repeats++;
    for (var i = 0; i < repeats; i++) {
      drops.addAll(rules.loot.rollDrops(_rand,
          zoneLevel: zone,
          source: src,
          family: p.profile.classId,
          chance: chance,
          extraBonus: extraBonus +
              (bonus?.rarity ?? 0) +
              (fortune ? kFortuneRarity : 0),
          legendaryMult: eco == null ? 1 : 1 + atlas.legendary,
          eco: eco != null,
          levelCap: _lootCap()));
    }
    if (eco != null) drops.addAll(_ecoExtras(p, src, zone, bonus!, atlas));
    // Fragmentos del Abismo: Ecos de tier 10+ (abyss_bosses.md § 1.1).
    if (eco != null) {
      final f = e.abyssRules.rollFragment(_abyssRand, eco, src);
      if (f != null) drops.add(LootDrop.stack(StackKind.of(f), 1));
    }
    final ecoDrop = ecos.rollDrop(_ecoRand,
        level: zone, source: src, current: eco, atlas: atlas);
    if (ecoDrop != null) drops.add(LootDrop.eco(ecoDrop));
    return drops;
  }

  /// Lo extra de una fuente dentro de un Eco: armas del Atlas (Trofeo,
  /// Élites Codiciosas), Eco del Jefe y Ancla Temporal.
  List<LootDrop> _ecoExtras(SessionPlayer p, LootSource src, int zone,
      EcoBonus bonus, AtlasEffects atlas) {
    final out = <LootDrop>[];
    final weapons = switch (src) {
      LootSource.boss => atlas.bossWeapons,
      LootSource.elite => atlas.eliteWeapons,
      _ => 0,
    };
    for (var i = 0; i < weapons; i++) {
      out.add(LootDrop.item(rules.loot.generate(_rand,
          itemLevel: LootRules.itemLevelFor(zone, src, cap: _lootCap()),
          family: p.profile.classId,
          source: src,
          extraBonus: bonus.rarity,
          legendaryMult: 1 + atlas.legendary,
          eco: true)));
    }
    if (src == LootSource.boss) {
      for (var i = 0; i < atlas.bossEcos; i++) {
        out.add(LootDrop.eco(ecos.generate(_ecoRand,
            tier: EcoRules.dropTier(_ecoRand, _eco),
            source: src,
            atlas: atlas)));
      }
    }
    if (EcoRules.rollAnchor(_ecoRand, src, atlas: atlas)) {
      out.add(const LootDrop.stack(StackKind.ancla, 1));
    }
    return out;
  }

  /// El legendario propio del jefe de [b] (si tiene): a cada jugador con
  /// `SessionEngine.bossLegendaryChance`, al nivel de la batalla.
  void _bossLegendary(SessionBattle b, double x, double y, int? level,
      {bool eco = false}) {
    final type = b.state.enemies.firstOrNull?.enemyType;
    final id = type == null ? null : catalog.enemies[type]?.legendaryId;
    final u = id == null ? null : kUniques[id];
    if (u == null || !catalog.weapons.containsKey(u.baseId)) return;
    final cap = _lootCap();
    final lv = level ?? s.mission?.zoneLevel ?? 1;
    final il = cap == null ? lv : math.min(lv, cap);
    final chance = BossRules.legendaryChance(
        SessionEngine.bossLegendaryChance +
            (_eco == null ? 0 : _atlas.bossUnique),
        eco: eco);
    for (final p in players) {
      if (_rand() >= chance) continue;
      final item = rules.loot.generateUnique(_rand, u, il);
      _deliver(p, [LootDrop.item(item)], LootSource.boss, x, y);
    }
  }

  /// Auto-levantar: cada jugador levanta su loot (no el compartido) al
  /// pasar encima, si su filtro lo muestra y tiene lugar (solo el del
  /// piso actual).
  void _autoPickup() {
    if (s.ground.isEmpty) return;
    for (final g in [...s.groundHere]) {
      final owner = g.ownerId == null ? null : s.players[g.ownerId];
      // Lo de un compañero lo levanta también su líder al pasar.
      final lead = owner?.leaderId == null ? null : s.players[owner!.leaderId];
      // Crops and seeds have a short magnet (loot.md § 4c).
      final reach = GoodsRules.magnet(g.drop)
          ? SessionEngine.magnetRange
          : SessionEngine.pickupRange;
      if (owner == null ||
          !owner.alive ||
          (_dist(owner.x, owner.y, g.x, g.y) >= reach &&
              (lead == null ||
                  _dist(lead.x, lead.y, g.x, g.y) >=
                      SessionEngine.pickupRange)) ||
          !e
              .lootVerdict(owner.profile, g.drop, wants: owner.buildWants)
              .visible) {
        continue;
      }
      _take(owner, g);
    }
  }

  bool _activateSeal(SessionPlayer p, int itemId) {
    final m = s.mission;
    if (s.mode != SessionMode.field || m == null) return false;
    final it = m.items
        .where((i) => i.id == itemId && i.kind == MissionItemKind.seal)
        .firstOrNull;
    if (it == null ||
        it.done ||
        _dist(p.x, p.y, it.x, it.y) >= SessionEngine.sealRange) {
      return false;
    }
    it.done = true;
    final o = _bump(ObjectiveKind.seals);
    sayLine('seal', '${p.name} activó un sello (${o?.count ?? 0}/2)',
        {'a': p.name, 'n': o?.count ?? 0});
    updateOpen();
    return true;
  }

  // ---------------- pisos (worldgen.md § 6.7) ----------------

  bool _useStairs(SessionPlayer p, bool down) {
    final m = s.mission;
    if (s.mode != SessionMode.field || m == null || !p.alive) return false;
    final f = e.mapFor(s).floor(m.floor);
    final at = f == null ? null : (down ? f.stairsDown : f.stairsUp);
    if (at == null || _dist(p.x, p.y, at.x, at.y) >= WorldRules.stairsRange) {
      return false;
    }
    changeFloor(m.floor + (down ? 1 : -1), down: down);
    return true;
  }

  /// Todo el grupo pasa al piso [to].
  void changeFloor(int to, {required bool down}) {
    final m = s.mission!;
    final f = e.mapFor(s).floor(to);
    if (f == null) return;
    final from = m.floor;
    final left = _unclaimedHere();
    m.floor = to;
    if (to < m.levels.length) m.zoneLevel = m.levels[to];
    final base = down ? f.spawn : (f.returnPoint ?? f.spawn);
    var i = 0;
    for (final p in players) {
      final pos = _around(base, i++);
      p
        ..x = pos.x
        ..y = pos.y
        ..epoch += 1
        ..moving = false;
      if (p.hp <= 0) p.hp = 1;
    }
    s.graceUntil = s.time + SessionEngine.missionStartGrace;
    events.add(FloorChangedEvent(to, down: down));
    final verb = down ? 'Bajaron' : 'Subieron';
    final boss = to == m.floors - 1 ? ' El jefe espera tras la barrera.' : '';
    say('$verb al piso ${to + 1}/${m.floors}.$boss');
    // El loot no viaja: queda en su piso (loot.md § 14.1). Aviso por
    // jugador de lo que su filtro muestra y dejó atrás.
    final solo = s.players.length == 1;
    for (final MapEntry(key: p, value: n) in left.entries) {
      final what = n == 1 ? 'Queda 1 objeto' : 'Quedan $n objetos';
      final whose = solo ? '' : ' de $p';
      say('$what$whose en el piso ${from + 1}.');
    }
    // Misión opcional `guardian`: bajar con la élite viva la falla.
    if (down) _guardianEscaped(from);
  }

  /// Por jugador (nombre): cuánto loot del piso actual que ve (suyo o
  /// compartido) muestra su filtro. Solo los que tienen algo.
  Map<String, int> _unclaimedHere() {
    final out = <String, int>{};
    if (s.ground.isEmpty) return out;
    for (final p in players) {
      final n = s
          .groundFor(p.id)
          .where((g) =>
              e.lootVerdict(p.profile, g.drop, wants: p.buildWants).visible)
          .length;
      if (n > 0) out[p.name] = n;
    }
    return out;
  }

  /// Nivel tope del loot de la misión actual (combo_balance.md § 2): el
  /// nivel máximo de su zona (o el del Abismo). `null` = sin zona.
  int? _lootCap() {
    final abyss = _abyss;
    if (abyss != null) return abyss.level;
    if (_rift case final r?) return WorldEventRules.riftZone(r.$2).maxLevel;
    return _zoneDef()?.maxLevel;
  }

  ZoneDef? _zoneDef() {
    final m = s.mission;
    final eco = _eco;
    final trial = _trial;
    return eco != null
        ? ecos.zoneDef(eco)
        : trial != null
            ? e.trialRules.zoneDef(trial)
            : m == null || m.zone == 0
                ? null
                : catalog.zone(m.zone);
  }

  /// Nivel de los enemigos de [en] (0 = misión sin zona).
  int _levelFor(FieldEnemy en) {
    final abyss = _abyss;
    if (abyss != null) return abyss.level;
    if (_rift case final r?) return WorldEventRules.riftZone(r.$2).maxLevel;
    final z = _zoneDef();
    if (z == null) return 0;
    if (en.boss) return ZoneRules.bossLevel(z);
    if (en.elite) return ZoneRules.eliteLevel(z, en.floor);
    return ZoneRules.floorLevel(z, en.floor);
  }

  MissionObjective? _bump(ObjectiveKind k) {
    final o = s.mission?.objective(k);
    if (o != null) {
      o.count++;
      events.add(ObjectiveProgressEvent(k, o.count, o.goal));
    }
    return o;
  }

  // ---------------- tick (`hostTick`) ----------------

  void tick(double dt, {bool world = true}) {
    s.time += dt;
    // Each rule is guarded (netcode.md § "Tick a prueba de fallos"): one
    // that throws must never stop the clock, the grace timers or the
    // rules after it (v0.49.32: a helper round froze the whole room).
    const g = SessionEngine.guardRule;
    // A stale mission goes back to the lobby so the room recovers.
    g('staleMission', () {
      if (e.staleMission(s)) toLobby();
    });
    g('townLock', releaseTownLock);
    g('beds', leaveBedsOutside);
    // Mudanzas (overworld_biomes.md § 10.1): quien ya llegó al borde.
    g('departures',
        () => s.town = ResidentRules.settleDepartures(s.town, s.time));
    if (world) g('farm', () => farmTick(dt));
    if (world) g('props', townPropsTick);
    if (s.mode == SessionMode.lobby) g('mine', () => mineTick(dt, world));
    g('autoFish', autoFishTick);
    if (s.mode == SessionMode.lobby) g('raftNet', () => raftNetTick(dt));
    g('lore', _loreExplore);
    if (s.mode == SessionMode.lobby) g('glow', () => glowSeeTick(dt));
    if (world && s.mode == SessionMode.lobby) g('trade', tradeTick);
    final m = s.mission;
    if (m != null &&
        s.result == null &&
        (s.mode == SessionMode.field || s.mode == SessionMode.battle)) {
      m.elapsed += dt;
    }
    switch (s.mode) {
      case SessionMode.field:
        g('field', () => fieldTick(dt));
      case SessionMode.battle:
        if (s.battle?.duel != null) {
          g('duel', () => duelTick(dt));
        } else if (s.tutorial != null) {
          g('tutorial', () => tutorialTick(dt));
        } else {
          g('battle', () => battleTick(dt));
        }
      case SessionMode.run:
        g('run', runTick);
      case SessionMode.result:
        final r = s.result!;
        r.timeLeft -= dt;
        if (r.timeLeft <= 0) toLobby();
      case SessionMode.lobby:
        final v = s.vote;
        _followLeaders();
        forageHoldTick();
        _autoPickup();
        if (v != null &&
            humans.isNotEmpty &&
            humans.every((p) => v.yes.contains(p.id))) {
          s.prep = MissionPrep(v.missionId);
          s.vote = null;
          s.mode = SessionMode.prep;
          sayLine('mission_accepted', '¡Misión aceptada! Fase de preparación: compren, mejoren y '
              'equípense. Empieza cuando todos estén listos.');
        }
      case SessionMode.prep:
        final prep = s.prep!;
        if (humans.isNotEmpty &&
            humans.every((p) => prep.ready[p.id] ?? false)) {
          s.prep = null;
          startMission(prep.missionId);
        }
      case SessionMode.levelUp:
        if (humans.every((p) => !p.levelUpPending || p.profile.points <= 0)) {
          for (final p in players) {
            p.levelUpPending = false;
          }
          if (s.afterLevelUp == AfterLevelUp.result) {
            missionEnd(true);
          } else {
            _fieldOrDuelEnd();
          }
        }
    }
  }

  void _backToField() {
    s.mode = SessionMode.field;
    s.graceUntil = s.time + SessionEngine.battleGrace;
    calmEnemies();
  }

  // ---------------- misiones ----------------

  void startMission(String missionId) {
    s.vote = null;
    if (missionId == EcoRules.missionId) {
      _startEco();
      return;
    }
    if (missionId == TrialRules.missionId) {
      _startTrial();
      return;
    }
    if (missionId == AbyssRules.missionId) {
      _startAbyss();
      return;
    }
    if (missionId == WorldEventRules.riftMissionId) {
      _startRift();
      return;
    }
    final m = catalog.mission(missionId);
    if (m == null) return;
    final z = m.zone == 0 ? null : catalog.zone(m.zone);
    if (z != null) {
      // persistent_dungeons.md: la mazmorra de zona es del mundo.
      if (DungeonRules.persistent(s, zone: m.zone)) {
        if (DungeonRules.restore(s.town, m.id, catalog)
            case (final run, final n)?) {
          s.mission = run;
          _enterField(m, run.seed);
          if (n > 0) {
            sayLine('dungeon_respawn', 'Pasaron días: los enemigos de la mazmorra volvieron.');
          }
          return;
        }
        _startZoneMission(m, z, seed: DungeonRules.seedFor(s.worldId!, m.id));
        return;
      }
      _startZoneMission(m, z);
      return;
    }
    final seed = e._seeds();
    final map = e._missionMap(m, seed);
    final r = mulberry32(seed + 7);
    int pick(int n) => (r() * n).floor();
    bool solid(int tx, int ty) => WorldRules.isSolid(map, tx, ty);
    final spots = map.spots;

    final enemies = <FieldEnemy>[];
    var id = 0;
    for (var i = 0; i < m.goal + 9; i++) {
      for (var tries = 0; tries < 90; tries++) {
        if (spots.isEmpty) break;
        final (tx, ty) = spots[pick(spots.length)];
        final x = tx * 16 + 8.0, y = ty * 16 + 8.0;
        final minD = tries < 40
            ? 96
            : tries < 70
                ? 64
                : 40;
        if (!solid(tx, ty) &&
            !solid(tx, ty + 1) &&
            !solid(tx + 1, ty) &&
            !solid(tx - 1, ty) &&
            !enemies.any((o) => _dist(o.x, o.y, x, y) < minD)) {
          enemies.add(FieldEnemy(
            id: id++,
            x: x,
            y: y,
            homeX: x,
            homeY: y,
            group: m.groups[pick(m.groups.length)],
          ));
          break;
        }
      }
    }
    final goal = math.min(m.goal, enemies.length);
    final boss = map.boss!;
    enemies.add(FieldEnemy(
      id: id++,
      x: boss.x,
      y: boss.y,
      homeX: boss.x,
      homeY: boss.y,
      group: m.boss,
      boss: true,
    ));

    final pool = ['frag', 'seal', 'elite'];
    final extras = <String>[];
    while (extras.length < m.extra) {
      extras.add(pool.removeAt(pick(pool.length)));
    }

    final items = <MissionItem>[];
    final sp = map.spawn;
    WorldPoint freeSpot(double minD) {
      for (var t = 0; t < 200; t++) {
        final (tx, ty) = spots[pick(spots.length)];
        final x = tx * 16 + 8.0, y = ty * 16 + 8.0;
        if (solid(tx, ty) || _dist(x, y, sp.x, sp.y) < 120) continue;
        if (items.any((it) => _dist(it.x, it.y, x, y) < minD) ||
            enemies.any((o) => _dist(o.x, o.y, x, y) < 40)) {
          continue;
        }
        return WorldPoint(x, y);
      }
      final (tx, ty) = spots[pick(spots.length)];
      return WorldPoint(tx * 16 + 8.0, ty * 16 + 8.0);
    }

    var iid = 0;
    void place(MissionItemKind k, int n, double minD) {
      for (var i = 0; i < n; i++) {
        final q = freeSpot(minD);
        items.add(MissionItem(id: iid++, kind: k, x: q.x, y: q.y));
      }
    }

    final objectives = [MissionObjective(ObjectiveKind.kills, goal)];
    if (extras.contains('frag')) {
      place(MissionItemKind.fragment, 3, 90);
      objectives.add(MissionObjective(ObjectiveKind.fragments, 3));
    }
    if (extras.contains('seal')) {
      place(MissionItemKind.seal, 2, 140);
      objectives.add(MissionObjective(ObjectiveKind.seals, 2));
    }
    final nElite = extras.contains('elite') ? 2 : 1;
    for (var i = 0; i < nElite; i++) {
      final q = freeSpot(80);
      enemies.add(FieldEnemy(
        id: id++,
        x: q.x,
        y: q.y,
        homeX: q.x,
        homeY: q.y,
        group: [m.elite, m.groups[pick(m.groups.length)].first],
        elite: true,
      ));
    }
    if (extras.contains('elite')) {
      objectives.add(MissionObjective(ObjectiveKind.elite, 1));
    }
    place(MissionItemKind.chest, 2 + pick(3), 70);

    s.mission = MissionRun(
      missionId: m.id,
      seed: seed,
      goal: goal,
      objectives: objectives,
      enemies: enemies,
      items: items,
      zoneLevel:
          LootRules.zoneLevel(m, [for (final p in players) p.profile.level]),
    );
    _enterField(m, seed);
  }

  /// `startMission` de una misión de zona: todos los pisos del atlas se
  /// pueblan al empezar (worldgen.md § 6.7).
  /// Tiles reachable on foot from [from] (4-neighbour flood fill);
  /// closed gates and breakable walls count as open.
  static Set<(int, int)> _reachableFrom(GameMap map, WorldPoint from) {
    bool open(int x, int y) {
      if (!map.contains(x, y)) return false;
      final c = map.tileAt(x, y);
      if (c == Tile.cracked || c == Tile.secretFloor) return true;
      return !WorldRules.isSolid(map, x, y, gateOpen: true, blockVoid: true);
    }

    final start = ((from.x / 16).floor(), (from.y / 16).floor());
    final seen = <(int, int)>{start};
    final queue = <(int, int)>[start];
    for (var i = 0; i < queue.length; i++) {
      final (x, y) = queue[i];
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final n = (x + dx, y + dy);
        if (seen.contains(n) || !open(n.$1, n.$2)) continue;
        seen.add(n);
        queue.add(n);
      }
    }
    return seen;
  }

  void _startZoneMission(MissionDef m, ZoneDef z,
      {int? seed, GameMap? atlasMap, int extraChests = 0}) {
    seed ??= e._seeds();
    final map = atlasMap ?? e._missionMap(m, seed);
    final r = mulberry32(seed + 7);
    int pick(int n) => (r() * n).floor();
    bool solid(int tx, int ty) =>
        WorldRules.isSolid(map, tx, ty, blockVoid: true);
    List<String> res(List<String> g) => ZoneRules.resolveGroup(g, catalog);
    WorldPoint px((int, int) t) => WorldPoint(t.$1 * 16 + 8.0, t.$2 * 16 + 8.0);
    // Tiles the party can walk to from each floor's spawn (gates and
    // breakable walls count as open): no group, elite or item lands in a
    // pocket closed by trees / rocks where nobody can reach it
    // (worldgen.md § 6.9, playtest v0.49.95).
    final reachCache = <int, Set<(int, int)>>{};
    Set<(int, int)> reachOf(MapFloor fl) =>
        reachCache[fl.index] ??= _reachableFrom(map, fl.spawn);
    bool reachable(MapFloor fl, int tx, int ty) =>
        reachOf(fl).contains((tx, ty));

    final enemies = <FieldEnemy>[];
    final goals = <int>[];
    var id = 0;
    // v0.20.22 (worldgen.md § 6.8): con el tope de pisos, cada piso
    // jugado usa los grupos de un piso de la definición (el último, los
    // del último) y hay menos grupos normales por piso.
    List<List<String>> groupsOf(int f) =>
        m.groupsFor(ZoneRules.sourceFloor(f, map.floors.length, m.floors));
    final perFloor = ZoneRules.groupsPerFloor(m.floorGoal);
    for (final fl in map.floors) {
      final spots = fl.spots;
      final groups = groupsOf(fl.index);
      var placed = 0;
      for (var i = 0; i < perFloor; i++) {
        for (var tries = 0; tries < 90; tries++) {
          if (spots.isEmpty) break;
          final (tx, ty) = spots[pick(spots.length)];
          final x = tx * 16 + 8.0, y = ty * 16 + 8.0;
          final minD = tries < 40
              ? 96
              : tries < 70
                  ? 64
                  : 40;
          if (!solid(tx, ty) &&
              !solid(tx, ty + 1) &&
              !solid(tx + 1, ty) &&
              !solid(tx - 1, ty) &&
              reachable(fl, tx, ty) &&
              !enemies.any((o) => _dist(o.x, o.y, x, y) < minD)) {
            enemies.add(FieldEnemy(
              id: id++,
              x: x,
              y: y,
              homeX: x,
              homeY: y,
              group: res(groups[pick(groups.length)]),
              floor: fl.index,
            ));
            placed++;
            break;
          }
        }
      }
      goals.add(math.min(m.floorGoal, placed));
    }
    final last = map.floors.last;
    final boss = last.boss!;
    enemies.add(FieldEnemy(
      id: id++,
      x: boss.x,
      y: boss.y,
      homeX: boss.x,
      homeY: boss.y,
      group: res(m.boss),
      boss: true,
      floor: last.index,
    ));

    final pool = ['frag', 'seal', 'elite'];
    final extras = <String>[];
    while (extras.length < m.extra) {
      extras.add(pool.removeAt(pick(pool.length)));
    }

    final items = <MissionItem>[];
    WorldPoint freeSpot(MapFloor fl, double minD) {
      final spots =
          fl.spots.isEmpty ? [(fl.bounds.cx, fl.bounds.cy)] : fl.spots;
      final sp = fl.spawn;
      for (var t = 0; t < 200; t++) {
        final q = px(spots[pick(spots.length)]);
        final (qx, qy) = ((q.x / 16).floor(), (q.y / 16).floor());
        if (solid(qx, qy) ||
            !reachable(fl, qx, qy) ||
            _dist(q.x, q.y, sp.x, sp.y) < 120) {
          continue;
        }
        if (items.any((it) => _dist(it.x, it.y, q.x, q.y) < minD) ||
            enemies.any((o) => _dist(o.x, o.y, q.x, q.y) < 40)) {
          continue;
        }
        return q;
      }
      return px(spots[pick(spots.length)]);
    }

    var iid = 0;
    void place(MissionItemKind k, int n, double minD) {
      for (var i = 0; i < n; i++) {
        final fl = map.floors[i % map.floors.length];
        final q = freeSpot(fl, minD);
        items.add(
            MissionItem(id: iid++, kind: k, x: q.x, y: q.y, floor: fl.index));
      }
    }

    final goal = goals.fold(0, (a, b) => a + b);
    final objectives = [MissionObjective(ObjectiveKind.kills, goal)];
    if (extras.contains('frag')) {
      place(MissionItemKind.fragment, 3, 90);
      objectives.add(MissionObjective(ObjectiveKind.fragments, 3));
    }
    if (extras.contains('seal')) {
      place(MissionItemKind.seal, 2, 140);
      objectives.add(MissionObjective(ObjectiveKind.seals, 2));
    }
    // Élites: uno opcional por piso (en la marca `e` de un vault si hay)
    // y otro en el último piso si salió el objetivo `elite`.
    FieldEnemy elite(MapFloor fl, int mark) {
      final q = mark < fl.eliteMarks.length &&
              reachable(fl, fl.eliteMarks[mark].$1, fl.eliteMarks[mark].$2)
          ? px(fl.eliteMarks[mark])
          : freeSpot(fl, 80);
      final groups = groupsOf(fl.index);
      final en = FieldEnemy(
        id: id++,
        x: q.x,
        y: q.y,
        homeX: q.x,
        homeY: q.y,
        group: res([m.elite, groups[pick(groups.length)].first]),
        elite: true,
        floor: fl.index,
      );
      enemies.add(en);
      return en;
    }

    final guards = [for (final fl in map.floors) elite(fl, 0)];
    if (extras.contains('elite')) {
      elite(last, 1);
      objectives.add(MissionObjective(ObjectiveKind.elite, 1));
    }
    // Zonas C (combo_balance.md § 1): más élites, 1 de cada `eliteEveryC`
    // grupos. Azar propio para no mover las tiradas de siempre; no
    // reemplaza comunes (el objetivo de bajas no cambia).
    final curve = catalog.curve;
    final er = mulberry32(seed + 29);
    for (final fl in map.floors) {
      if (m.elite.isEmpty ||
          !curve.isZoneC(ZoneRules.floorLevel(z, fl.index))) {
        continue;
      }
      final commons = enemies
          .where((x) => x.floor == fl.index && !x.elite && !x.boss)
          .length;
      final have = enemies.where((x) => x.floor == fl.index && x.elite).length;
      final want = curve.eliteEveryC <= 1
          ? commons
          : (commons / (curve.eliteEveryC - 1)).ceil();
      final spots = fl.spots;
      if (spots.isEmpty) continue;
      final groups = groupsOf(fl.index);
      for (var k = have; k < want; k++) {
        WorldPoint? q;
        for (var t = 0; t < 120 && q == null; t++) {
          final c = px(spots[(er() * spots.length).floor() % spots.length]);
          if (solid((c.x / 16).floor(), (c.y / 16).floor()) ||
              _dist(c.x, c.y, fl.spawn.x, fl.spawn.y) < 120 ||
              enemies.any((o) => _dist(o.x, o.y, c.x, c.y) < 64)) {
            continue;
          }
          q = c;
        }
        if (q == null) break;
        enemies.add(FieldEnemy(
          id: id++,
          x: q.x,
          y: q.y,
          homeX: q.x,
          homeY: q.y,
          group: res([
            m.elite,
            groups[(er() * groups.length).floor() % groups.length].first,
          ]),
          elite: true,
          floor: fl.index,
        ));
      }
    }
    // Cofres (worldgen.md § 11.2 y § 11.5, loot.md § 23): calidad con
    // su propio azar para no mover las tiradas de siempre.
    final cr = mulberry32(seed + 13);
    ChestTier tierRoll() {
      final total = kChestTiers.values.fold(0.0, (a, d) => a + d.weight);
      var x = cr() * total;
      for (final d in kChestTiers.values) {
        x -= d.weight;
        if (x < 0) return d.tier;
      }
      return ChestTier.madera;
    }

    void chest(MapFloor fl, WorldPoint q,
        {ChestTier tier = ChestTier.madera, int? guard, int? secret}) {
      items.add(MissionItem(
          id: iid++,
          kind: MissionItemKind.chest,
          x: q.x,
          y: q.y,
          floor: fl.index,
          tier: tier,
          guard: guard,
          secret: secret));
    }

    for (final fl in map.floors) {
      final g = guards[fl.index];
      final gt = (
        (g.homeX / 16).floor(),
        (g.homeY / 16).floor(),
      );
      final gv = fl.eliteMarks.isEmpty
          ? null
          : fl.vaults
              .where((v) =>
                  gt.$1 >= v.x &&
                  gt.$2 >= v.y &&
                  gt.$1 < v.x + v.w &&
                  gt.$2 < v.y + v.h)
              .firstOrNull;
      var guarded = false;
      for (final c in fl.chestMarks) {
        final inGuardVault = gv != null &&
            c.$1 >= gv.x &&
            c.$2 >= gv.y &&
            c.$1 < gv.x + gv.w &&
            c.$2 < gv.y + gv.h;
        guarded |= inGuardVault;
        chest(fl, px(c),
            tier: inGuardVault ? ChestTier.oro : ChestTier.plata,
            guard: inGuardVault ? g.id : null);
      }
      if (!guarded) {
        // Tesoro del guardián: un cofre dorado a 1–2 tiles de su lugar.
        WorldPoint? at;
        for (final (dx, dy) in const [
          (1, 0),
          (-1, 0),
          (0, 1),
          (0, -1),
          (2, 0),
          (-2, 0),
          (0, 2),
          (0, -2),
          (1, 1),
          (-1, 1),
          (1, -1),
          (-1, -1),
        ]) {
          final tx = gt.$1 + dx, ty = gt.$2 + dy;
          if (solid(tx, ty) || !fl.containsTile(tx, ty)) continue;
          at = px((tx, ty));
          break;
        }
        if (at != null) chest(fl, at, tier: ChestTier.oro, guard: g.id);
      }
      for (final c in fl.chestSpots) {
        chest(fl, px(c), tier: tierRoll());
      }
      for (var i = 0; i < extraChests; i++) {
        chest(fl, freeSpot(fl, 70), tier: tierRoll());
      }
      for (final poi in fl.pois) {
        final c = poi.chest;
        if (poi.kind != PoiKind.secret || c == null) continue;
        chest(fl, px(c),
            tier: cr() < kSecretGoldChance ? ChestTier.oro : ChestTier.plata,
            secret: poi.id);
      }
    }

    s.mission = MissionRun(
      missionId: m.id,
      seed: seed,
      goal: goal,
      objectives: objectives,
      enemies: enemies,
      items: items,
      zoneLevel: map.floors.first.level,
      zone: z.index,
      floors: map.floors.length,
      floorGoals: goals,
      levels: [for (final fl in map.floors) fl.level],
    );
    _enterField(m, seed);
  }

  /// Empieza el Eco votado: se consume del inventario de quien lo abrió,
  /// se le suman los mods gratis del Atlas y se arma su mazmorra
  /// (ecos_atlas.md § 4).
  void _startEco() {
    final eco = s.eco;
    final owner = s.players[s.ecoOwner];
    final have = eco == null ? null : owner?.profile.ecoByUid(eco.uid);
    if (have == null || owner == null) {
      sayLine('eco_missing', 'El Eco ya no está en el inventario: se canceló.');
      _clearEcoVote();
      s.mode = SessionMode.lobby;
      return;
    }
    owner.profile = InventoryRules.removeEco(owner.profile, have.uid);
    final run = EcoRules.withFreeMods(_ecoRand, have, _atlas.freeMods);
    s.eco = run;
    _startZoneMission(ecos.missionDef(run), ecos.zoneDef(run),
        seed: run.seed, atlasMap: e._ecoMap(run), extraChests: _atlas.chests);
    _placeRift();
    if (run.mods.length > have.mods.length) {
      say('Atlas: +${run.mods.length - have.mods.length} modificador'
          '${run.mods.length - have.mods.length == 1 ? '' : 'es'} gratis.');
    }
  }

  /// Time Rift of the Atlas (ecos_atlas.md § 5.4): with its chance the
  /// Echo brings one, at the home of a normal group of a random floor.
  void _placeRift() {
    final m = s.mission;
    final atlas = _atlas;
    if (m == null || !RiftRules.appears(atlas, _ecoRand())) return;
    final homes = [
      for (final en in m.enemies)
        if (!en.boss && !en.elite) en
    ];
    if (homes.isEmpty) return;
    final at = homes[(_ecoRand() * homes.length).floor() % homes.length];
    final id = m.items.fold(-1, (a, i) => math.max(a, i.id)) + 1;
    m.items.add(MissionItem(
        id: id,
        kind: MissionItemKind.rift,
        x: at.homeX,
        y: at.homeY,
        floor: at.floor,
        tier: atlas.riftMajor ? ChestTier.oro : ChestTier.madera));
    say(atlas.riftMajor
        ? 'Atlas: una Grieta Mayor se abrió en el piso ${at.floor + 1}.'
        : 'Atlas: una Grieta del Tiempo se abrió en el piso ${at.floor + 1}.');
  }

  /// Touching a rift starts its waves; the clock runs on its floor and
  /// each wave comes by time; clearing them drops its chests (§ 5.4).
  void _riftTick(MissionRun m, double dt) {
    final active = m.rift;
    if (active == null) {
      for (final it in m.items) {
        if (it.done || it.kind != MissionItemKind.rift || it.floor != m.floor) {
          continue;
        }
        final pl = _touching(it.x, it.y, SessionEngine.pickupRange);
        if (pl == null) continue;
        m.rift = RiftEvent(itemId: it.id, major: it.tier == ChestTier.oro);
        sayLine('rift_waves', '${pl.name} activó la Grieta: ¡llegan oleadas!', {'a': pl.name});
        _riftWaves(m, m.rift!, it);
        return;
      }
      return;
    }
    MissionItem? item;
    for (final it in m.items) {
      if (it.id == active.itemId) item = it;
    }
    if (item == null || item.done) {
      m.rift = null;
      return;
    }
    if (!RiftRules.clockRuns(
        field: true, partyFloor: m.floor, riftFloor: item.floor)) {
      return;
    }
    active.clock += dt;
    _riftWaves(m, active, item);
    final spec = RiftRules.specOf(major: active.major);
    if (!RiftRules.cleared(
        active, spec, (id) => m.enemy(id)?.alive ?? false)) {
      return;
    }
    item.done = true;
    m.rift = null;
    var id = m.items.fold(-1, (a, i) => math.max(a, i.id)) + 1;
    for (var i = 0; i < spec.chests.length; i++) {
      m.items.add(MissionItem(
          id: id++,
          kind: MissionItemKind.chest,
          x: item.x + (i - (spec.chests.length - 1) / 2) * 14,
          y: item.y,
          floor: item.floor,
          tier: spec.chests[i]));
    }
    sayLine('rift_closed_chests',
        '¡La Grieta se cerró! Dejó ${spec.chests.length} cofres.',
        {'n': spec.chests.length});
  }

  /// Spawns the waves due at the rift's clock: groups copied from the
  /// normal (and elite) groups of its floor, already chasing the party.
  void _riftWaves(MissionRun m, RiftEvent r, MissionItem it) {
    final spec = RiftRules.specOf(major: r.major);
    final due = RiftRules.wavesDue(spec, r.clock);
    final normals = [
      for (final en in m.enemies)
        if (en.floor == it.floor && !en.boss && !en.elite) en.group
    ];
    final elites = [
      for (final en in m.enemies)
        if (en.floor == it.floor && en.elite && !en.boss) en.group
    ];
    if (normals.isEmpty) return;
    var id = m.enemies.fold(-1, (a, en) => math.max(a, en.id)) + 1;
    while (r.wave < due) {
      final w = RiftRules.waveOf(spec, r.wave);
      final groups = [
        for (var i = 0; i < w.normal; i++)
          (normals[(_ecoRand() * normals.length).floor() % normals.length],
              false),
        if (w.elite && elites.isNotEmpty)
          (elites[(_ecoRand() * elites.length).floor() % elites.length], true),
      ];
      for (final (g, elite) in groups) {
        m.enemies.add(FieldEnemy(
          id: id,
          x: it.x,
          y: it.y,
          homeX: it.x,
          homeY: it.y,
          group: [...g],
          elite: elite,
          aggro: true,
          floor: it.floor,
        ));
        r.enemyIds.add(id++);
      }
      r.wave++;
      sayLine('rift_wave', 'Grieta: oleada ${r.wave}/${spec.waves}.',
          {'n': r.wave, 'of': spec.waves});
    }
  }

  /// Fin común de `startMission`: jugadores al spawn, gracia y avisos.
  void _enterField(MissionDef m, int seed) {
    _recoverGround();
    s.ground.clear();
    // El pozo Loot perdido se borra al empezar la misión siguiente.
    if (s.lostLoot.isNotEmpty) {
      s.lostLoot.clear();
      sayLine('lost_loot_cleared', 'Se borró el Loot perdido del pueblo.');
    }
    s.mode = SessionMode.field;
    var i = 0;
    for (final p in players) {
      final pos = spawnPos(i++);
      p
        ..x = pos.x
        ..y = pos.y
        ..epoch += 1
        ..ult = 0
        ..moving = false;
      fill(p);
    }
    s.graceUntil = s.time + SessionEngine.missionStartGrace;
    events.add(MissionStartedEvent(m.id, seed));
    say('¡Todos listos! Misión: ${m.name} [${m.type}]');
  }

  /// `updateOpen`: abre la barrera de cada piso despejado (escalera) y la
  /// del jefe cuando se cumplen todos los objetivos.
  void updateOpen() {
    final m = s.mission;
    if (m == null) return;
    for (var f = 0; f < m.floors - 1; f++) {
      if (m.opened.contains(f) || !m.floorCleared(f)) continue;
      m.opened.add(f);
      events
        ..add(StairsOpenedEvent(f))
        ..add(const GateOpenedEvent());
      sayLine('floor_cleared',
          '¡Piso ${f + 1} despejado! Se abrió el paso a la escalera.',
          {'n': f + 1});
    }
    if (m.open) return;
    final k = m.objective(ObjectiveKind.kills);
    if (k != null) k.count = m.kills;
    if (m.objectives.every((o) => o.done)) {
      m.open = true;
      events.add(const GateOpenedEvent());
      sayLine('boss_gate_open',
          '¡Objetivos cumplidos! La barrera del jefe se abrió.');
    }
  }

  MissionDef get _missionDef => e.missionOf(s, s.mission!.missionId)!;

  /// `openChest` (v0.6, loot.md § 23): lo abre [p] y **cada jugador**
  /// recibe su propia tirada según la calidad del cofre: créditos,
  /// consumible a veces, armas (dorado: Rara o mejor segura, a veces de
  /// una base temática de la zona), materiales y, en el endgame, Ecos.
  void openChest(SessionPlayer p, MissionItem chest) {
    final def = kChestTiers[chest.tier]!;
    final zone = s.mission!.zoneLevel;
    final mtier = _missionDef.chestTier;
    say('${p.name} abrió ${def.name}.');
    for (final q in players) {
      final cr =
          ((20 + (_rand() * 31).floor() + mtier * 10) * def.creditMult).round();
      var prof = q.profile.copyWith(credits: q.profile.credits + cr);
      var msg = '${q.name}: +$cr créditos';
      BattleItem? item;
      if (_rand() < def.consumableChance) {
        // Una sola tirada: la cola alta (aetherChestChance) es Éter,
        // así no cambia la secuencia del RNG (loot.md § 17.6).
        final r = _rand();
        final aether = tuning(TuningId.consumables).d('aetherChestChance');
        if (r < 0.6) {
          prof = prof.copyWith(
              potions: math.min(ProgressionRules.maxItems, prof.potions + 1));
          item = BattleItem.potion;
        } else if (r >= 1 - aether) {
          prof = prof.copyWith(
              aethers: math.min(ProgressionRules.maxItems, prof.aethers + 1));
          item = BattleItem.aether;
        } else {
          prof = prof.copyWith(
              ethers: math.min(ProgressionRules.maxItems, prof.ethers + 1));
          item = BattleItem.ether;
        }
      }
      if (item != null) msg += ' · +1 ${kItems[item]!.name}';
      q.profile = InventoryRules.relayout(prof);
      final drops = _chestDrops(q, def, zone);
      if (q.id == p.id) {
        final weapon = drops.where((d) => d.isItem).firstOrNull?.item;
        events.add(ChestOpenedEvent(p.id, cr,
            item: item, weaponId: weapon?.baseId, tier: chest.tier));
      }
      say(msg);
      _deliver(q, drops, LootSource.chest, chest.x, chest.y);
    }
  }

  /// Las tiradas de un cofre de calidad [def] para [q].
  List<LootDrop> _chestDrops(SessionPlayer q, ChestTierDef def, int zone) {
    final drops = <LootDrop>[];
    final il = LootRules.itemLevelFor(zone, LootSource.chest, cap: _lootCap());
    if (def.guaranteedRare) {
      drops.add(LootDrop.item(_rareWeapon(q, il,
          source: LootSource.chest,
          extraBonus: def.rarityBonus,
          themeChance: def.themeChance)));
    } else if (def.themeChance > 0 &&
        _rand() < def.themeChance * def.weaponChance) {
      drops.add(LootDrop.item(_themed(q, il,
          extraBonus: def.rarityBonus, source: LootSource.chest)));
    }
    drops.addAll(_rollFor(q, LootSource.chest, zone,
        // Dorado: la segura + `weaponChance` de otra. Reforzado: la mitad
        // de su chance va a la base temática (arriba) y la otra mitad acá.
        chance: !def.guaranteedRare && def.themeChance > 0
            ? def.weaponChance * (1 - def.themeChance)
            : def.weaponChance,
        extraBonus: def.rarityBonus));
    final mats = <CraftMaterial, int>{};
    for (var i = 0; i < def.extraMaterialRolls; i++) {
      for (final e
          in rules.loot.rollMaterials(_rand, zone, LootSource.chest).entries) {
        mats[e.key] = (mats[e.key] ?? 0) + e.value;
      }
    }
    if (def.esquirlas > 0) {
      mats[CraftMaterial.esquirla] =
          (mats[CraftMaterial.esquirla] ?? 0) + def.esquirlas;
    }
    for (final e in mats.entries) {
      drops.add(LootDrop.stack(StackKind.of(e.key), e.value));
    }
    if (zone >= kChestEcoMinLevel && _ecoRand() < def.ecoChance) {
      drops.add(LootDrop.eco(ecos.generate(_ecoRand,
          tier: EcoRules.dropTier(_ecoRand, _eco),
          source: LootSource.chest,
          atlas: _eco == null ? AtlasEffects.none : _atlas)));
    }
    if (_eco != null && _ecoRand() < def.anchorChance) {
      drops.add(const LootDrop.stack(StackKind.ancla, 1));
    }
    return drops;
  }

  /// Un arma de [q] a nivel [il] con base temática de la zona si hay
  /// (worldgen.md § 11, `kThemeBaseWords`).
  ItemInstance _themed(SessionPlayer q, int il,
      {Rarity? rarity,
      double extraBonus = 0,
      LootSource source = LootSource.chest}) {
    final r = rarity ??
        rules.loot.rollRarity(_rand, il, source,
            extraBonus: extraBonus, eco: _eco != null);
    String? base;
    if (r != Rarity.legendario) {
      final gen = _zoneGen;
      final words = gen == null ? const <String>[] : kThemeBaseWords[gen]!;
      final pool = [
        for (final w in catalog.weapons.values)
          if (w.level <= il && words.any(w.id.contains)) w,
      ];
      base = LootRules.pickWeighted(
          _rand,
          pool,
          (w) =>
              (w.level >= il - 10 ? 3.0 : 1.0) *
              (w.family == q.profile.classId ? 2.0 : 1.0))?.id;
    }
    return rules.loot.generate(_rand,
        itemLevel: il,
        rarity: r,
        baseId: base,
        family: q.profile.classId,
        source: source,
        extraBonus: extraBonus,
        eco: _eco != null);
  }

  /// Un arma Rara o mejor (cofre dorado).
  ItemInstance _rareWeapon(SessionPlayer q, int il,
      {required LootSource source,
      double extraBonus = 0,
      double themeChance = 0}) {
    var r = rules.loot.rollRarity(_rand, il, source,
        extraBonus: extraBonus, eco: _eco != null);
    if (r.index < Rarity.raro.index) r = Rarity.raro;
    if (_rand() < themeChance) {
      return _themed(q, il, rarity: r, source: source);
    }
    return rules.loot.generate(_rand,
        itemLevel: il, rarity: r, family: q.profile.classId, source: source);
  }

  /// Generador de la zona de la misión (o del Eco / la Prueba).
  ZoneGen? get _zoneGen {
    final eco = _eco, trial = _trial, m = s.mission;
    if (eco != null) return ecos.zoneDef(eco).gen;
    if (trial != null) return e.trialRules.zoneDef(trial).gen;
    return m == null ? null : catalog.zone(m.zone)?.gen;
  }

  // ---------------- exploración v0.6 (worldgen.md § 11) ----------------

  /// `InteractPoiAction`: E frente a un punto de interés del piso.
  bool _interactPoi(SessionPlayer p, int poiId, {int? toPoi}) {
    final m = s.mission;
    if (s.mode != SessionMode.field || m == null || !p.alive) return false;
    final f = e.mapFor(s).floor(m.floor);
    final poi = f?.poi(poiId);
    if (f == null || poi == null) return false;
    if (!identical(ExplorationRules.usable(f, m, p.x, p.y), poi)) {
      return false;
    }
    switch (poi.kind) {
      case PoiKind.secret:
        m.poiUsed.add(poi.id);
        sayLine('secret_room', '¡${p.name} encontró una sala secreta!', {'a': p.name});
      case PoiKind.shortcut:
        m.poiUsed.add(poi.id);
        sayLine('shortcut', '${p.name} abrió un atajo.', {'a': p.name});
      case PoiKind.brazier:
        m.poiUsed.add(poi.id);
        final q = f.quests.where((q) => q.id == poi.quest).firstOrNull;
        final (a, b) =
            q == null ? (0, 0) : ExplorationRules.questProgress(q, m, f);
        sayLine('brazier', '${p.name} encendió un brasero ($a/$b).',
            {'a': p.name, 'n': a, 'of': b});
      case PoiKind.lantern:
        m.poiUsed.add(poi.id);
        sayLine('lantern', '${p.name} encendió un farol.', {'a': p.name});
      case PoiKind.ore:
        if (p.isCompanion) return false;
        m.poiUsed.add(poi.id);
        _mineDungeonVein(p, m.zone);
      case PoiKind.shrine:
        m.poiUsed.add(poi.id);
        _bless(BlessingKind.values[poi.variant % BlessingKind.values.length],
            by: p.name);
      case PoiKind.wind:
        m.windUntil = s.time + kWindSeconds;
        sayLine(
            'echo_wind',
            '${p.name} invocó el Viento del Eco: '
                '+${((kWindSpeed - 1) * 100).round()}% de velocidad por '
                '${kWindSeconds.round()} s.',
            {
              'a': p.name,
              'pct': ((kWindSpeed - 1) * 100).round(),
              's': kWindSeconds.round()
            });
      case PoiKind.waystone:
        if (!m.poiUsed.contains(poi.id)) {
          m.poiUsed.add(poi.id);
          sayLine('waystone', '${p.name} activó una piedra de paso.', {'a': p.name});
        } else {
          final MapPoi? to;
          if (toPoi == null) {
            to = ExplorationRules.nextWaystone(f, m, poi);
          } else {
            // Destino elegido en el mapa: otra piedra activada del piso.
            to = ExplorationRules.waystoneDestinations(f, m, poi)
                .where((q) => q.id == toPoi)
                .firstOrNull;
          }
          if (to == null) return false;
          // Viaje rápido: solo quien la usa (worldgen.md § 11.3).
          final pos = _besideTile(e.mapFor(s), to.tx, to.ty);
          p
            ..x = pos.x
            ..y = pos.y
            ..epoch += 1
            ..moving = false;
          events.add(PoiUsedEvent(p.id, poi.id, poi.kind, toPoi: to.id));
          return true;
        }
      case PoiKind.relic:
        return false;
    }
    events.add(PoiUsedEvent(p.id, poi.id, poi.kind,
        blessing: poi.kind == PoiKind.shrine ? m.blessing : null));
    _checkQuests();
    return true;
  }

  /// El centro de un tile caminable junto a ([tx], [ty]) (abajo primero).
  WorldPoint _besideTile(GameMap map, int tx, int ty) {
    for (final (dx, dy) in const [(0, 1), (1, 0), (-1, 0), (0, -1)]) {
      final x = (tx + dx) * 16 + 8.0, y = (ty + dy) * 16 + 8.0;
      if (!WorldRules.collides(map, x, y, blockVoid: true)) {
        return WorldPoint(x, y);
      }
    }
    return WorldPoint(tx * 16 + 8.0, (ty + 1) * 16 + 8.0);
  }

  /// Activa la bendición [k] para el grupo (reemplaza la anterior).
  void _bless(BlessingKind k, {String? by}) {
    final m = s.mission!;
    m.blessing = k;
    final def = kBlessings[k]!;
    if (k == BlessingKind.vigor) {
      for (final q in players) {
        if (!q.alive) continue;
        q
          ..hp = q.maxHp.toDouble()
          ..mp = q.maxMp.toDouble();
      }
    }
    say(by == null
        ? '${def.name}: ${def.effect} hasta el final de la misión.'
        : '$by activó un santuario. ${def.name}: ${def.effect} '
            'hasta el final de la misión.');
  }

  /// Cada tick de campo: descubrir PdI, levantar reliquias, cofres
  /// custodiados y misiones opcionales.
  void _explorationTick(GameMap map, MissionRun m) {
    // The party draws the dungeon map by walking (biome_exploration.md
    // § 11.8): host-authoritative, shared in the snapshot.
    DungeonDiscoveryRules.reveal(m, map, [
      for (final q in players)
        if (!q.isCompanion) (q.x, q.y)
    ]);
    final f = map.floor(m.floor);
    if (f == null) return;
    for (final poi in f.pois) {
      final c = poi.center;
      if (!m.poiSeen.contains(poi.id) &&
          _touching(c.x, c.y, ExplorationRules.discoverRange) != null) {
        m.poiSeen.add(poi.id);
      }
    }
    // Velda (overworld_biomes.md § 10.6): los primeros N PdI de cada piso
    // se ven en el mapa desde que se entra.
    final reveal = ResidentRules.bonus(s.town, NpcRole.archivista).round();
    for (final poi in f.pois.take(reveal)) {
      m.poiSeen.add(poi.id);
    }
    // Velda's apprentice (apprentices.md § 8.3): the secret rooms of the
    // floor are marked on the map from the start.
    if (ApprenticeHelpRules.marksSecrets(s.town, s.town.sky.day)) {
      for (final poi in f.pois) {
        if (poi.kind == PoiKind.secret) m.poiSeen.add(poi.id);
      }
    }
    for (final poi in f.pois) {
      final c = poi.center;
      if (poi.kind == PoiKind.relic && !m.poiUsed.contains(poi.id)) {
        final pl = _touching(c.x, c.y, ExplorationRules.relicRange);
        if (pl != null) {
          m.poiUsed.add(poi.id);
          events.add(PoiUsedEvent(pl.id, poi.id, poi.kind));
          sayLine('lost_relic', '${pl.name} encontró la reliquia perdida.', {'a': pl.name});
        }
      }
    }
    _checkQuests();
  }

  /// Cumple las misiones opcionales del piso actual que llegaron a su
  /// meta y entrega los premios (cada jugador el suyo).
  void _checkQuests() {
    final m = s.mission;
    final f = m == null ? null : e.mapFor(s).floor(m.floor);
    if (m == null || f == null) return;
    for (final q in f.quests) {
      if (m.questsDone.contains(q.id) || m.questsFailed.contains(q.id)) {
        continue;
      }
      if (!ExplorationRules.questComplete(q, m, f)) continue;
      m.questsDone.add(q.id);
      events.add(QuestDoneEvent(q.id, f.index, q.kind));
      say('¡Misión opcional cumplida: ${questText(q.kind)}!');
      _questReward(q, f);
    }
  }

  /// La misión `guardian` del piso [floor] falla si se baja con la élite
  /// viva.
  void _guardianEscaped(int floor) {
    final m = s.mission!;
    final f = e.mapFor(s).floor(floor);
    if (f == null) return;
    for (final q in f.quests) {
      if (q.kind != QuestKind.guardian ||
          m.questsDone.contains(q.id) ||
          m.questsFailed.contains(q.id)) {
        continue;
      }
      if (ExplorationRules.questComplete(q, m, f)) continue;
      m.questsFailed.add(q.id);
      say('Misión opcional fallida: ${questText(q.kind)}.');
    }
  }

  /// Premio de una misión opcional (loot.md § 23.3): para cada jugador,
  /// el premio principal (arma Rara/Épica sesgada a su plan de build, un
  /// Eco o una bendición), un paquete de materiales y créditos.
  void _questReward(FloorQuest q, MapFloor f) {
    final m = s.mission!;
    final level = f.level;
    var reward = q.reward;
    if (reward == QuestReward.eco && level < kQuestEcoMinLevel) {
      reward = QuestReward.arma;
    }
    if (reward == QuestReward.bendicion) {
      final others = [
        for (final k in BlessingKind.values)
          if (k != m.blessing) k,
      ];
      _bless(others[(_rand() * others.length).floor() % others.length]);
    }
    final il = LootRules.itemLevelFor(level, LootSource.elite, cap: _lootCap());
    for (final p in players) {
      final drops = <LootDrop>[];
      if (reward == QuestReward.arma || reward == QuestReward.bendicion) {
        if (reward == QuestReward.arma) {
          drops.add(LootDrop.item(_questWeapon(p, il)));
        }
      }
      if (reward == QuestReward.eco) {
        drops.add(LootDrop.eco(ecos.generate(_ecoRand,
            tier: EcoRules.dropTier(_ecoRand, _eco),
            source: LootSource.elite,
            atlas: _eco == null ? AtlasEffects.none : _atlas)));
      }
      drops
        ..add(const LootDrop.stack(StackKind.esquirla, kQuestEsquirlas))
        ..add(const LootDrop.stack(StackKind.cristal, kQuestCristales));
      if (level >= kQuestPrismaLevel && _rand() < kQuestPrismaChance) {
        drops.add(const LootDrop.stack(StackKind.prisma, 1));
      }
      if (_eco != null) drops.add(const LootDrop.stack(StackKind.ancla, 1));
      final cr = kQuestCreditsBase + kQuestCreditsPerLevel * level;
      p.profile = p.profile.copyWith(credits: p.profile.credits + cr);
      sayLine('optional_credits', '${p.name}: +$cr créditos (misión opcional)',
          {'a': p.name, 'n': cr});
      // Siempre al inventario: es un premio, no algo que se deja en el piso.
      _deliver(p, drops, LootSource.mission, p.x, p.y);
    }
  }

  /// Arma de premio: Rara (o Épica), con 60% de una base o tipo del plan
  /// de build del jugador si tiene uno.
  ItemInstance _questWeapon(SessionPlayer p, int il) {
    final r = _rand() < kQuestEpicChance ? Rarity.epico : Rarity.raro;
    final wants = p.buildWants;
    String? base;
    if (wants != null && _rand() < kQuestBuildChance) {
      final pool = [
        for (final w in catalog.weapons.values)
          if (w.level <= il &&
              (wants.weaponBases.contains(w.id) ||
                  wants.weaponTypes.contains(w.type)))
            w,
      ];
      base = LootRules.pickWeighted(
          _rand, pool, (w) => wants.weaponBases.contains(w.id) ? 3.0 : 1.0)?.id;
    }
    if (base == null) {
      return _themed(p, il, rarity: r, source: LootSource.elite);
    }
    return rules.loot.generate(_rand,
        itemLevel: il,
        rarity: r,
        baseId: base,
        family: p.profile.classId,
        source: LootSource.elite);
  }

  /// `calmEnemies`.
  void calmEnemies() {
    final m = s.mission;
    if (m == null) return;
    for (final en in m.enemies) {
      if (!en.alive || en.boss || en.floor != m.floor) continue;
      if (players
          .any((p) => _dist(p.x, p.y, en.x, en.y) < SessionEngine.calmRange)) {
        en
          ..x = en.homeX
          ..y = en.homeY
          ..vx = 0
          ..vy = 0
          ..timer = 1.5;
      }
    }
  }

  // ---------------- campo (`fieldTick`) ----------------

  /// El primer jugador vivo a menos de [range]. Las interacciones
  /// (objetos, escaleras, PdI) son del líder: los compañeros no cuentan
  /// salvo con [any] (contacto con enemigos; solo_party.md § 3.5).
  SessionPlayer? _touching(double x, double y, double range,
          {bool any = false}) =>
      players
          .where((p) =>
              p.alive &&
              (any || !p.isCompanion) &&
              _dist(p.x, p.y, x, y) < range)
          .firstOrNull;

  /// Fila detrás del líder (solo_party.md § 3.5): el host anota el rastro
  /// del líder y pone a cada compañero k a `k × followGap` px de camino.
  void _followLeaders() {
    for (final l in players) {
      if (l.isCompanion) continue;
      final crew = [
        for (final c in players)
          if (c.leaderId == l.id) c
      ];
      if (crew.isEmpty) continue;
      if (l.trailEpoch != l.epoch) {
        l
          ..trail = const []
          ..trailEpoch = l.epoch;
      }
      final head = l.trail.firstOrNull;
      if (head == null ||
          _dist(head.x, head.y, l.x, l.y) >= SessionEngine.trailStep) {
        l.trail = List.unmodifiable([
          WorldPoint(l.x, l.y),
          ...l.trail.take(SessionEngine.trailMax - 1),
        ]);
      }
      for (var k = 0; k < crew.length; k++) {
        final c = crew[k];
        final at = _alongTrail(l, (k + 1) * SessionEngine.followGap);
        if (at == null) {
          c.moving = false;
          continue;
        }
        final dx = at.x - c.x, dy = at.y - c.y;
        c.moving = dx.abs() > 0.01 || dy.abs() > 0.01;
        c
          ..stepX = c.moving ? dx : 0
          ..stepY = c.moving ? dy : 0;
        if (dx.abs() > 0.5) c.dir = dx > 0 ? 1 : -1;
        c
          ..x = at.x
          ..y = at.y;
      }
    }
  }

  /// El punto a [d] px de camino detrás de [l] por su rastro (`null` si
  /// el rastro es más corto).
  static WorldPoint? _alongTrail(SessionPlayer l, double d) {
    var px = l.x, py = l.y, left = d;
    for (final q in l.trail) {
      final seg = _dist(px, py, q.x, q.y);
      if (seg > 0 && seg >= left) {
        final t = left / seg;
        return WorldPoint(px + (q.x - px) * t, py + (q.y - py) * t);
      }
      left -= seg;
      px = q.x;
      py = q.y;
    }
    return null;
  }

  void fieldTick(double dt) {
    final m = s.mission!;
    _followLeaders();
    for (final it in m.items) {
      if (it.done ||
          it.kind != MissionItemKind.fragment ||
          it.floor != m.floor) {
        continue;
      }
      final pl = _touching(it.x, it.y, SessionEngine.pickupRange);
      if (pl == null) continue;
      it.done = true;
      final o = _bump(ObjectiveKind.fragments);
      sayLine('time_fragment',
          '${pl.name} recogió un Fragmento de tiempo (${o?.count ?? 0}/3)',
          {'a': pl.name, 'n': o?.count ?? 0});
      updateOpen();
    }
    for (final it in m.items) {
      if (it.done || it.kind != MissionItemKind.chest || it.floor != m.floor) {
        continue;
      }
      // Custodiado: no se abre mientras su guardián viva (§ 11.5).
      if (it.guard case final g? when m.enemy(g)?.alive ?? false) continue;
      final pl = _touching(it.x, it.y, SessionEngine.pickupRange);
      if (pl == null) continue;
      it.done = true;
      openChest(pl, it);
    }
    if (s.result == null) _riftTick(m, dt);
    _autoPickup();
    // Tras la victoria: sin peleas, escaleras ni reloj; se espera el LISTO
    // de todos (quien se desconectó ya no cuenta).
    if (s.result != null) {
      _checkLeave();
      return;
    }

    final map = e.mapFor(s);
    _explorationTick(map, m);
    _voidFalls(map, m);
    if (_trial != null) _traps(map, m);
    // Escalera de bajada: tocarla baja a todo el grupo.
    final down = map.floor(m.floor)?.stairsDown;
    if (down != null &&
        _touching(down.x, down.y, SessionEngine.stairsTouch) != null) {
      changeFloor(m.floor + 1, down: true);
      return;
    }
    // Modificador `sequia` del Eco: sin regeneración en el campo.
    final regen = !(_eco != null && EcoRules.noRegen(_eco!));
    // Bendición de Vigor: regeneración ×3 (worldgen.md § 11.4).
    final rk = m.blessing == BlessingKind.vigor ? kVigorFieldRegen : 1.0;
    for (final p in regen ? players : const <SessionPlayer>[]) {
      p.mp = math.min(p.maxMp.toDouble(), p.mp + dt * 0.4 * rk);
      p.hp = math.min(p.maxHp.toDouble(), p.hp + p.maxHp * 0.008 * dt * rk);
    }
    for (final en in m.enemies) {
      if (!en.alive || en.floor != m.floor) continue;
      if (!en.boss) _enemyAi(en, map, dt);
      if (s.time > s.graceUntil) {
        final range = en.boss
            ? SessionEngine.bossContactRange
            : SessionEngine.contactRange;
        final p = _touching(en.x, en.y, range, any: true);
        if (p != null) {
          startBattle(en, p);
          return;
        }
      }
    }
  }

  /// Abismo (worldgen.md § 9.3): quien pisa el vacío vuelve al spawn del
  /// piso actual, sin daño.
  void _voidFalls(GameMap map, MissionRun m) {
    final f = map.floor(m.floor);
    if (f == null) return;
    var i = 0;
    for (final p in players) {
      if (!p.alive || !WorldRules.overVoid(map, p.x, p.y)) continue;
      final pos = _around(f.spawn, i++);
      p
        ..x = pos.x
        ..y = pos.y
        ..epoch += 1
        ..moving = false;
      events.add(FellIntoVoidEvent(p.id, m.floor));
      say('${p.name} cayó al vacío.');
    }
  }

  void _enemyAi(FieldEnemy en, GameMap map, double dt) {
    final calm = s.time < s.graceUntil;
    final dh = _dist(en.x, en.y, en.homeX, en.homeY);
    // Llama errante (lighting.md § 3.1.1): prendida a mano en una
    // mazmorra oscura se la ve de lejos; al aire libre no castiga.
    final dark = LightRules.isDark(map.theme, floor: s.mission?.floor ?? 0);
    final outdoor = SkyRules.outdoor(map.theme, town: map.lobby);
    SessionPlayer? near;
    var nd = double.infinity;
    for (final p in players) {
      if (!p.alive) continue;
      // Distancia relativa a su radio: el que más llama la atención gana.
      final d = _dist(p.x, p.y, en.x, en.y) /
          LightRules.aggroFactor(wisp: p.wisp, dark: dark, outdoor: outdoor);
      if (d < nd) {
        nd = d;
        near = p;
      }
    }
    // Chase along walkable tiles (playtest v0.49.95): a straight line
    // left an alerted elite pushing against a row of trees. Behind an
    // obstacle with no short way round, it does not get alerted.
    final chase = !calm &&
            near != null &&
            nd < SessionEngine.aggroRange &&
            _dist(near.x, near.y, en.homeX, en.homeY) < SessionEngine.leash
        ? WorldRules.chaseAngle(map, en.x, en.y, near.x, near.y)
        : null;
    en.aggro = chase != null;
    if (chase != null) {
      en.vx = math.cos(chase) * SessionEngine.chaseSpeed;
      en.vy = math.sin(chase) * SessionEngine.chaseSpeed;
    } else if (dh > SessionEngine.leash * 0.6) {
      final a = WorldRules.chaseAngle(map, en.x, en.y, en.homeX, en.homeY,
              depth: SessionEngine.leash ~/ 8) ??
          math.atan2(en.homeY - en.y, en.homeX - en.x);
      en.vx = math.cos(a) * SessionEngine.returnSpeed;
      en.vy = math.sin(a) * SessionEngine.returnSpeed;
    } else {
      en.timer -= dt;
      if (en.timer <= 0) {
        en.timer = 1 + _rand() * 1.5;
        if (_rand() < 0.4) {
          en.vx = 0;
          en.vy = 0;
        } else {
          final a = _rand() * math.pi * 2;
          en.vx = math.cos(a) * SessionEngine.wanderSpeed;
          en.vy = math.sin(a) * SessionEngine.wanderSpeed;
        }
      }
    }
    final pos = WorldRules.move(map, en.x, en.y, en.vx * dt, en.vy * dt,
        blockVoid: true);
    en
      ..x = pos.x
      ..y = pos.y;
    if (en.vx.abs() > 1) en.dir = en.vx > 0 ? 1 : -1;
  }

  // ---------------- batalla ----------------

  /// The field slash (slash.md): the action button with nothing to use in
  /// front. Hits the nearest enemy in the front arc and opens the battle
  /// with a FIRST STRIKE; a miss does nothing (no cost, no penalty).
  bool slash(SessionPlayer p, double fx, double fy) {
    final m = s.mission;
    if (s.mode != SessionMode.field || m == null || s.battle != null) {
      return false;
    }
    if (s.result != null || s.time <= s.graceUntil) return false;
    FieldEnemy? hit;
    var best = double.infinity;
    for (final en in m.enemies) {
      if (!en.alive || en.floor != m.floor) continue;
      if (!EncounterRules.slashHits(
          px: p.x,
          py: p.y,
          fx: fx,
          fy: fy,
          ex: en.x,
          ey: en.y,
          radius: en.boss
              ? SessionEngine.bossContactRange
              : SessionEngine.contactRange)) {
        continue;
      }
      final d = (en.x - p.x) * (en.x - p.x) + (en.y - p.y) * (en.y - p.y);
      if (d < best) {
        best = d;
        hit = en;
      }
    }
    if (hit == null) return false;
    startBattle(hit, p, kind: EncounterKind.firstStrike);
    return true;
  }

  void startBattle(FieldEnemy en, SessionPlayer trigger,
      {EncounterKind? kind}) {
    // Contact without a slash is always an ambush (slash.md § 2).
    final encounter = kind ?? EncounterKind.ambush;
    s.seq++;
    final step = e.battles.start(
      townPotion: ResidentRules.frac(s.town, NpcRole.herbolaria),
      townHp: ResidentRules.frac(s.town, NpcRole.vidente),
      party: [
        for (final p in players) e.partyMember(p, blessing: s.mission?.blessing)
      ],
      enemyTypes: en.group,
      elite: en.elite,
      triggeredBy: trigger.id,
      encounter: encounter,
      turnRule: s.effectiveCombatMode.turnRule,
    );
    final level = _levelFor(en);
    ZoneRules.scaleBattle(step.state, level, curve: catalog.curve);
    final eco = _eco;
    if (eco != null) {
      EcoRules.applyBattle(step.state, eco, atlas: _atlas, boss: en.boss);
    }
    if (_rift case final r?) WorldEventRules.applyRiftBattle(step.state, r.$2);
    // Zone bosses (bosses.md § v0.50): party size and the Eco re-fight.
    if (en.boss && eco == null && s.run == null && (s.mission?.zone ?? 0) > 0) {
      BossRules.applyBattle(step.state,
          players: players.length, eco: s.mission?.bossEco ?? false);
    }
    // Zone / Eco scaling may move enemy turns: keep the opener first.
    EncounterRules.applyTimelineOpener(
        step.state,
        encounter == EncounterKind.ambush
            ? EncounterRules.strongest(step.state)
            : trigger.id);
    s.battle = SessionBattle(
      id: s.seq,
      state: step.state,
      fieldEnemyId: en.id,
      boss: en.boss,
      elite: en.elite,
      level: level,
    );
    for (final p in players) {
      p
        ..epoch += 1
        ..moving = false;
    }
    s.mode = SessionMode.battle;
    events
        .add(BattleStartedEvent(s.seq, en.id, boss: en.boss, elite: en.elite));
  }

  bool _battleCommand(SessionPlayer p, BattleCommand cmd) {
    final b = s.battle;
    if (s.mode != SessionMode.battle || b == null || b.endTimer != null) {
      return false;
    }
    // Action queue (turn_modes.md § 3.1): only in the party phase of Por
    // fases / porBando, or the front party block of a Por rondas round, with
    // 2+ humans. Every command of the block waits in the queue (arrival
    // order) until the block agrees the order (ConfirmBattleQueueAction);
    // nobody's action fires on its own. Timeline and solo never queue: the
    // command runs now or is refused.
    if (queueOpen(b, p.id)) return _enqueue(b, p.id, cmd);
    if (b.wait > 0) return false;
    return _runBattleCommand(p, cmd);
  }

  /// The battle uses the action queue at all: Por fases / porBando / Por
  /// rondas (party blocks; not timeline) with 2+ human players in it (solo-party
  /// companions don't count), outside the TUTORIAL.
  bool queueEnabled(SessionBattle b) => battleQueueEnabled(s);

  /// [playerId] may put a command in the action queue now: queue-enabled
  /// battle ([queueEnabled]), party phase, still pending.
  bool queueOpen(SessionBattle b, String playerId) {
    if (b.endTimer != null || b.state.ended || !queueEnabled(b)) {
      return false;
    }
    final st = b.state;
    // Por rondas: pendingGroup is the round's front block of players (no
    // enemy between them); a player behind an enemy is not in it.
    // A player holding the turn after an INSTANT keeps the block open:
    // its follow-up and its partners' entries stay queued (the holder's
    // entry resolves first, see _nextQueued).
    final holder = st.current;
    return st.grouped &&
        (st.awaitingGroup || holder != null && holder.isPlayer) &&
        st.pendingGroup.any((c) => c.id == playerId);
  }

  /// Next entry of the queue to resolve now, or -1: the current actor's
  /// entry if a player holds the turn (e.g. after an INSTANT), else the
  /// first entry whose player is still pending in the party phase.
  int _nextQueued(SessionBattle b) {
    final st = b.state;
    final cur = st.current;
    if (cur != null && cur.isPlayer) {
      return b.queue.indexWhere((q) => q.playerId == cur.id);
    }
    if (!st.awaitingGroup || !queueAgreed(b)) return -1;
    final block = {for (final c in st.pendingGroup) c.id};
    return b.queue.indexWhere((q) => block.contains(q.playerId));
  }

  /// Humans of the block still to act (turn_modes.md § 3.1): who must
  /// agree the queue order.
  Iterable<String> _blockHumans(SessionBattle b) sync* {
    for (final c in b.state.pendingGroup) {
      if (!c.isPlayer || c.isSummon) continue;
      final p = s.players[c.id];
      if (p != null && !p.isCompanion) yield c.id;
    }
  }

  /// Every pending human of the block agreed the queue order.
  /// In the Mundo nobody has to (§ 3.0).
  bool queueAgreed(SessionBattle b) =>
      b.queue.isNotEmpty &&
      (!battleAgreesOrder(s) ||
          _blockHumans(b).every(b.queueReady.contains));

  /// [playerId] agrees the queue order (`qok`).
  bool _confirmQueue(SessionBattle b, String playerId) {
    if (b.queue.isEmpty || !queueOpen(b, playerId)) return false;
    return b.queueReady.add(playerId);
  }

  /// Moves [playerId]'s entry to [to] (`qmv`): any block member may.
  bool _moveQueued(SessionBattle b, String by, String playerId, int to) {
    if (!queueOpen(b, by)) return false;
    final i = b.queue.indexWhere((q) => q.playerId == playerId);
    if (i < 0) return false;
    final t = to.clamp(0, b.queue.length - 1);
    if (t == i) return false;
    b.queue.insert(t, b.queue.removeAt(i));
    b.queueReady.clear();
    return true;
  }

  /// Adds (or replaces in place) [playerId]'s queued command. A duo needs
  /// its partner free: not acted and not queued (nor queued as someone
  /// else's duo partner).
  bool _enqueue(SessionBattle b, String playerId, BattleCommand cmd) {
    if (cmd is WaitCommand) return false;
    bool busy(String id) => b.queue.any((q) {
          if (q.playerId == playerId) return false;
          final c = q.command;
          return q.playerId == id || (c is DualCommand && c.partnerId == id);
        });
    if (busy(playerId)) return false;
    if (cmd is DualCommand &&
        (!queueOpen(b, cmd.partnerId) ||
            busy(cmd.partnerId))) {
      return false;
    }
    final entry = QueuedBattleCommand(playerId, cmd);
    final i = b.queue.indexWhere((q) => q.playerId == playerId);
    if (i >= 0) {
      b.queue[i] = entry;
    } else {
      b.queue.add(entry);
    }
    // The queue changed: the block agrees again.
    b.queueReady.clear();
    return true;
  }

  /// Resolves the head of the action queue (one per step, each with its
  /// own pause). A command that is no longer valid is skipped with a log
  /// line; dead enemy targets retarget in the engine (first living foe).
  void _drainQueue(SessionBattle b, int i) {
    final q = b.queue.removeAt(i);
    final p = players.where((x) => x.id == q.playerId).firstOrNull;
    if (p != null && _runBattleCommand(p, q.command)) {
      // INSTANT or extra action: the block stays open for everybody
      // (§ 3.0); who used it is still pending.
      final st = b.state;
      if (!battleAgreesOrder(s) &&
          !st.ended &&
          st.currentId == q.playerId &&
          st.pendingGroup.any((c) => c.id == q.playerId)) {
        b.state = st.copy()..currentId = null;
      }
      return;
    }
    final name = b.state.byId(q.playerId)?.name ?? q.playerId;
    b.state = b.state.copy()
      ..logLine = LogLine('ui.battle_log.queue_skipped', {'a': name});
  }

  bool _runBattleCommand(SessionPlayer p, BattleCommand cmd) {
    final b = s.battle!;
    // TUTORIAL: el host valida contra el paso (combat_tutorial.md § 6).
    if (tutorialAllows(p, cmd) == false) return false;
    final before = b.state;
    final step = e.battles.command(b.state, p.id, cmd);
    if (step == null) return false;
    // porBando: cada jugador que actúa le deja el reloj entero al resto.
    // Por rondas / Por fases también (y corta la pausa de planificación).
    if (step.state.grouped) b.turnTime = 0;
    if (s.tutorial != null) {
      _applyTutorialStep(b, step);
      afterTutorialCommand(p, cmd, before, step.events);
    } else {
      _applyBattleStep(b, step);
    }
    // Dúo (v0.8.3): su cinemática dura ~1.6 s (battle_presentation.md
    // § "Dúos"); el próximo paso espera a que termine la descarga.
    if (b.endTimer == null) {
      b.wait = cmd is UltimateCommand
          ? 2.3
          : cmd is DualCommand
              ? 1.5
              : 0.8;
    }
    return true;
  }

  /// Guarda el paso del motor, cuenta K.O. y detecta el fin.
  void _applyBattleStep(SessionBattle b, BattleStep step) {
    var evs = step.events;
    final won = step.state.outcome;
    if (b.level > 0 &&
        s.run == null &&
        won != null &&
        won.victory &&
        b.endTimer == null) {
      // XP por nivel de zona (worldgen.md § 6.3).
      // Maestro del Eco (Atlas): +XP dentro de los Ecos.
      final xpBonus = _eco == null ? 0.0 : _atlas.xp;
      final xp = jsRound(ZoneRules.battleXp(won.xp, b.level) * (1 + xpBonus));
      step.state
        ..outcome = BattleOutcome(victory: true, xp: xp, credits: won.credits)
        ..logLine = LogLine(
            'ui.battle_log.victory_credits', {'x': xp, 'c': won.credits});
      evs = [
        for (final ev in evs)
          ev is BattleEndedEvent && ev.victory
              ? BattleEndedEvent(true, xp, won.credits)
              : ev,
      ];
    }
    b.state = step.state;
    if (evs.isNotEmpty) events.add(BattleStepEvent(evs));
    var tally = e.fightTally;
    if (tally == null || tally.battleId != b.id) {
      tally = e.fightTally = FightTally(b.id);
    }
    tally.add(step.events, {
      for (final c in step.state.party)
        if (s.players.containsKey(c.id)) c.id
    });
    final m = s.mission;
    final partyIds = {for (final c in step.state.party) c.id};
    for (final ev in step.events) {
      if (ev is KnockedOutEvent &&
          partyIds.contains(ev.targetId) &&
          m != null) {
        m.kos++;
      }
    }
    final outcome = step.state.outcome;
    if (outcome != null && b.endTimer == null) {
      _onBattleOver(b, outcome);
      // Golpe final con cinemática: la pausa final se alarga lo que dura
      // y la presentación no muestra el desenlace hasta que termine
      // (battle_presentation.md § "Fin de batalla").
      final hold = battleCinematicHold(step.events, e.cinematics);
      b
        ..endHold = hold
        ..endTimer = b.endTimer! + hold;
    }
  }

  /// `checkEnd`: reparto inmediato de XP/créditos y subida de nivel.
  void _onBattleOver(SessionBattle b, BattleOutcome outcome) {
    b.endTimer = outcome.victory ? 2.0 : 2.2;
    // Lo que cambió en la batalla vuelve a cada jugador.
    for (final p in players) {
      final c = b.state.party.where((c) => c.id == p.id).firstOrNull;
      if (c == null) continue;
      p
        ..hp = c.hp.toDouble()
        ..mp = c.mp
        ..ult = c.ult
        ..profile = p.profile
            .copyWith(potions: c.potions, ethers: c.ethers, aethers: c.aethers);
    }
    if (!outcome.victory) return;
    // Travesía: sin XP ni créditos de batalla (las recompensas los
    // reemplazan; roguelike.md § 4).
    if (s.run != null) return;
    _loreDefeat(b.state);
    final m = s.mission;
    // Kael (overworld_biomes.md § 10.6): +% de XP para toda la sala.
    final xp =
        (outcome.xp * (1 + ResidentRules.frac(s.town, NpcRole.instructor)))
            .round();
    if (m != null) {
      m.xp += xp;
      m.credits += outcome.credits;
      if (b.state.elite && m.zone > 0) residentWin(m.zone, elite: true);
    }
    for (final p in players) {
      final g = rules.gainXp(
          p.profile.copyWith(credits: p.profile.credits + outcome.credits), xp);
      final oldLevel = p.profile.level;
      p.profile = g.profile;
      if (g.levelsGained > 0) {
        p.levelUpPending = true;
        refresh(p, gain: true);
        for (var l = oldLevel + 1; l <= g.profile.level; l++) {
          events.add(LevelUpEvent(p.id, l));
          if (PassiveTreeRules.milestonePoints.containsKey(l)) {
            say('${p.name}: ¡hito del nivel $l! Elegí una keystone de '
                'entrada en ÁRBOL.');
          }
        }
      }
      // Maestría (ecos_atlas.md § 6): +1 punto de árbol (progresión v2), sin pausar.
      if (g.masteryGained > 0) {
        final m = g.profile.mastery;
        for (var k = m - g.masteryGained + 1; k <= m; k++) {
          events.add(MasteryUpEvent(p.id, k));
        }
        say('${p.name} alcanzó Maestría $m: +${g.masteryGained} punto'
            '${g.masteryGained == 1 ? '' : 's'} de árbol.');
        learnEarnedUlts(p);
      }
    }
  }

  /// `battleTick`.
  void battleTick(double dt) {
    final b = s.battle!;
    final end = b.endTimer;
    if (end != null) {
      b.endTimer = end - dt;
      if (b.endHold > 0) b.endHold = math.max(0, b.endHold - dt);
      if (b.endTimer! <= 0) finishBattle();
      return;
    }
    if (b.wait > 0) {
      b.wait -= dt;
      return;
    }
    if (b.queue.isNotEmpty) {
      // Entries whose player can no longer act (phase / round closed,
      // timeout, K.O.) drop out; the rest wait their turn.
      b.queue.removeWhere((q) =>
          !queueOpen(b, q.playerId) && b.state.currentId != q.playerId);
      final i = _nextQueued(b);
      if (i >= 0) {
        _drainQueue(b, i);
        if (b.queue.isEmpty) b.queueReady.clear();
        return;
      }
    }
    if (b.queue.isEmpty) b.queueReady.clear();
    final cur = b.state.current;
    if (cur != null && cur.isPlayer && !cur.alive) b.state.currentId = null;

    if (b.state.currentId == null && !b.state.awaitingGroup) {
      final wasGroup = b.state.groupPhase;
      final step = e.battles.nextTurn(b.state);
      _applyBattleStep(b, step);
      if (b.endTimer != null) return;
      b.turnTime = 0;
      // Por fases: pausa de planificación al abrir la fase de jugadores
      // (turn_modes.md § 3); el reloj de turno arranca después y el primer
      // comando la corta.
      if (b.state.porFases && !wasGroup && b.state.awaitingGroup) {
        b.turnTime = -CombatMode.planPause;
      }
      final statusText = step.events.any((ev) =>
          (ev is DamageEvent && ev.fromStatus) ||
          ev is HealEvent ||
          ev is TurnSkippedEvent);
      if (statusText) b.wait = 0.9;
      final next = b.state.current;
      if (step.events.isNotEmpty && next == null) b.wait = 1.1;
      if (next != null && !next.isPlayer) b.wait = math.max(b.wait, 0.35);
      return;
    }

    // porBando (roguelike.md § 6): el grupo manda en el orden que quiera;
    // el reloj de turno corre para todos los que faltan.
    final cur2 = b.state.current;
    if (cur2 != null && !cur2.isPlayer) {
      final step = e.battles.enemyTurn(b.state);
      if (step != null) _applyBattleStep(b, step);
      // ULT enemiga: la pausa de una ULT (cinemática); aviso: tiempo para
      // leer el cartel (docs/specs/break_and_enemy_ults.md § 2).
      final evs = step?.events ?? const <BattleEvent>[];
      if (b.endTimer == null) {
        b.wait = evs.any((ev) => ev is EnemyUltEvent)
            ? 2.3
            : evs.any((ev) => ev is EnemyUltWarningEvent)
                ? 1.4
                : 0.8;
      }
      return;
    }

    b.turnTime += dt;
    final limit = s.turnLimit;
    if (limit != null && b.turnTime > limit) {
      // Time's up with chosen actions waiting: they resolve in the
      // current order first; whoever is left then defends (§ 3.1).
      if (b.queue.isNotEmpty && !queueAgreed(b)) {
        b.queueReady.addAll(_blockHumans(b));
        return;
      }
      final step = e.battles.timeout(b.state);
      if (step != null) _applyBattleStep(b, step);
      if (b.endTimer == null) b.wait = 0.8;
    }
  }

  /// `finishBattle`.
  void finishBattle() {
    final b = s.battle!;
    final victory = b.state.outcome?.victory ?? false;
    events.add(BattleFinishedEvent(victory));
    if (s.run != null) {
      runBattleFinished(victory);
      return;
    }
    if (!victory) {
      if (_rift?.$2.duel ?? false) {
        _duelLeave(won: false);
        return;
      }
      missionEnd(false);
      return;
    }
    final m = s.mission!;
    final fe = m.enemy(b.fieldEnemyId);
    fe?.alive = false;
    final lx = fe?.x ?? 0, ly = fe?.y ?? 0;
    final lootLevel = b.level > 0 ? b.level : null;
    if (b.elite) {
      m.elites++;
      _bump(ObjectiveKind.elite);
      final firsts = _lootAll(LootSource.elite, lx, ly, level: lootLevel);
      for (final d in firsts.entries) {
        final it = d.value.item!;
        m.eliteDrops.add(WeaponDrop(d.key, it.baseId, rarity: it.rarity));
        events.add(WeaponDropEvent(d.key, it.baseId, 'elite'));
      }
    } else if (b.boss) {
      final bossEco = m.bossEco;
      m.bossEco = false;
      _lootAll(LootSource.boss, lx, ly, level: lootLevel);
      // Eco re-fight (bosses.md § v0.50): extra boss loot rolls.
      for (var i = 0; i < BossRules.extraRolls(eco: bossEco); i++) {
        _lootAll(LootSource.boss, lx, ly, level: lootLevel);
      }
      _bossLegendary(b, lx, ly, lootLevel, eco: bossEco);
      if (s.tutorial == null) _bossFragment(b);
      _bossCores();
      _bossMaterial(b, eco: bossEco);
    } else {
      m.kills++;
      final k = m.objective(ObjectiveKind.kills);
      if (k != null) {
        events
            .add(ObjectiveProgressEvent(ObjectiveKind.kills, m.kills, k.goal));
      }
      _lootAll(LootSource.battle, lx, ly, level: lootLevel);
    }
    updateOpen();
    for (final p in players) {
      p.epoch++;
      if (p.hp <= 0) p.hp = 1;
      refresh(p);
    }
    s.battle = null;

    final pending =
        humans.where((p) => p.levelUpPending && p.profile.points > 0).toList();
    if (pending.isNotEmpty) {
      s.mode = SessionMode.levelUp;
      s.afterLevelUp = b.boss ? AfterLevelUp.result : AfterLevelUp.field;
      say('¡Subida de nivel! Esperando a: '
          '${pending.map((p) => p.name).join(', ')}');
      return;
    }
    for (final p in players) {
      p.levelUpPending = false;
    }
    if (b.boss) {
      missionEnd(true);
      return;
    }
    _fieldOrDuelEnd();
  }

  /// After a won non-boss fight: back to the field, or, if it was a
  /// roaming-elite duel, out of its arena to the same spot.
  void _fieldOrDuelEnd() {
    if (_rift?.$2.duel ?? false) {
      _duelLeave(won: true);
      return;
    }
    _backToField();
  }

  /// A roaming-elite duel is over (world_events.md § 3.6): an elite
  /// victory, never a mission end. The win pays the duel gold and marks
  /// it cleared; loot left on the arena floor goes to the stash; the group
  /// returns to the biome where each player stood. No [MissionResult], no
  /// boss-defeated, no zone unlock, no barrier, no Ofrenda.
  void _duelLeave({required bool won}) {
    final r = _rift;
    if (won && r != null) _riftCompleted(r.$1, r.$2);
    if (!won) say('El élite errante ganó el duelo. Vuelven al camino.');
    _recoverGround();
    final back = Map.of(e._duelReturn);
    final place = e._duelPlace;
    e._duelReturn.clear();
    e._duelPlace = null;
    toLobby();
    if (place == null) return;
    s.place = place;
    var i = 0;
    for (final p in players) {
      final pos = back[p.id];
      final sp = spawnPos(i++);
      p
        ..x = pos?.$1 ?? sp.x
        ..y = pos?.$2 ?? sp.y;
    }
  }

  /// `missionEnd`.
  void missionEnd(bool ok) {
    final def = _missionDef;
    final m = s.mission!;
    final t = m.elapsed;
    var rank = MissionRank.d;
    // v0.20.22: el tiempo S se achica con la misión (worldgen.md § 6.8).
    final sTime = ZoneRules.sTimeFor(def, m.floors);
    if (ok) {
      rank = t <= sTime && m.kos == 0
          ? MissionRank.s
          : t <= sTime * 1.5
              ? MissionRank.a
              : MissionRank.b;
    }
    const bonusPct = {
      MissionRank.s: 0.5,
      MissionRank.a: 0.25,
      MissionRank.b: 0.0,
      MissionRank.d: 0.0,
    };
    const dropChance = {
      MissionRank.s: 0.9,
      MissionRank.a: 0.7,
      MissionRank.b: 0.5
    };
    // Bonus de rareza del arma de fin de misión según el rango.
    const rankBonus = {MissionRank.s: 1.0, MissionRank.a: 0.5};
    final pct = bonusPct[rank]!;
    final bonus = jsRound(m.credits * pct);
    final drops = <String, String>{};
    for (final p in players) {
      p.profile = p.profile.copyWith(credits: p.profile.credits + bonus);
      // Comida (farming.md § 17): cada misión, ganada o no, gasta una.
      if (s.run == null &&
          s.tutorial == null &&
          p.profile.life.farm.meal != null) {
        p.profile = CookingRules.afterMission(p.profile);
        refresh(p);
      }
      if (p.hp <= 0) p.hp = 1;
      // Oren: vida llena al volver de la misión.
      if (ResidentRules.bonus(s.town, NpcRole.vidente) > 0) {
        p.hp = p.maxHp.toDouble();
      }
    }
    final eco = _eco;
    final trial = _trial;
    final abyss = _abyss;
    final rift = _rift;
    // Un Eco, una Prueba, un Jefe del Abismo o una grieta usan
    // el tipo de zona solo para el mapa: no desbloquean zonas.
    final zone = eco != null ||
            trial != null ||
            abyss != null ||
            rift != null ||
            def.zone == 0
        ? null
        : catalog.zone(def.zone);
    final unlocked = <String, int>{};
    final openBefore =
        ZoneRules.worldZone(s.town, humans.firstOrNull?.profile);
    if (ok) {
      final firsts = _lootAll(LootSource.mission, null, null,
          chance: dropChance[rank] ?? 0,
          extraBonus: (rankBonus[rank] ?? 0) +
              (rift == null ? 0 : math.max(0.0, rift.$2.rewardMult - 1)),
          level: eco?.monsterLevel ??
              trial?.monsterLevel ??
              abyss?.level ??
              (rift == null
                  ? null
                  : WorldEventRules.riftZone(rift.$2).maxLevel) ??
              zone?.maxLevel);
      if (eco != null) _ecoCompleted(eco);
      if (trial != null) _trialCompleted(trial);
      if (abyss != null) _abyssCompleted(abyss);
      if (rift != null) _riftCompleted(rift.$1, rift.$2);
      // El jefe final activa el Portal del Eco (ecos_atlas.md § 1).
      if (zone != null && zone.index == ZoneRules.maxZone) _unlockEcos();
      if (zone != null) _endOfEra(zone.index);
      if (zone != null) residentWin(zone.index);
      // Renown (renown_town_growth.md § 1): the zone and its boss.
      if (zone != null) {
        s.town = s.town
            .copyWith(renown: RenownRules.zoneWon(s.town.renown, zone.index));
      }
      for (final d in firsts.entries) {
        drops[d.key] = d.value.item!.baseId;
        events.add(WeaponDropEvent(d.key, d.value.item!.baseId, 'mission'));
      }
      // Desbloqueo de la zona siguiente (worldgen.md § 6.4).
      if (zone != null && zone.index < ZoneRules.maxZone) {
        final next = catalog.zone(zone.index + 1);
        // The record of each character (§ 6.4.1).
        for (final p in players) {
          if (ZoneRules.unlockedZone(p.profile) != zone.index) continue;
          p.profile = p.profile.copyWith(unlockedZone: zone.index + 1);
        }
        // The world opens it for everybody.
        if (openBefore == zone.index) {
          s.town = s.town.copyWith(openZone: zone.index + 1);
          for (final p in players) {
            if (p.isCompanion) continue;
            unlocked[p.id] = zone.index + 1;
            events.add(ZoneUnlockedEvent(p.id, zone.index + 1));
          }
          if (next != null) {
            final soon = next.playable ? '' : ' · Próximamente';
            say('Este mundo abrió ${next.name} (${next.levelText})$soon');
          }
        }
      }
    }
    s.seq++;
    final result = MissionResult(
      id: s.seq,
      missionId: def.id,
      missionName: def.name,
      success: ok,
      rank: rank,
      time: t,
      xp: m.xp,
      credits: m.credits,
      bonus: bonus,
      bonusPercent: pct,
      kos: m.kos,
      elites: m.elites,
      eliteDrops: List.unmodifiable(m.eliteDrops),
      drops: Map.unmodifiable(drops),
      timeLeft: SessionEngine.resultSeconds,
      zone: def.zone,
      unlocked: Map.unmodifiable(unlocked),
    );
    // v0.20.22: la victoria deja al grupo en el área del jefe con el
    // botín en el piso hasta que todos tocan LISTO (missions.md).
    final lap = ok && s.tutorial == null && s.run == null;
    s
      ..result = result
      ..battle = null
      ..mode = lap ? SessionMode.field : SessionMode.result;
    s.leaveReady.clear();
    if (lap) s.graceUntil = s.time + SessionEngine.missionStartGrace;
    events.add(MissionEndedEvent(result));
    if (ok && s.run == null && s.tutorial == null) farmMissionWon();
    if (lap) {
      sayLine('victory_loot',
          '¡Victoria! Junten el botín y toquen LISTO para volver al pueblo.');
    }
  }

  /// The end of the era (docs/specs/ending.md § 2.1): the first win
  /// over the Devorador of this world records its heroes and raises the
  /// statue in the plaza. Once per world; the save goes on.
  void _endOfEra(int zone) {
    if (!EndingRules.due(s.town, zone, won: true)) return;
    final ending = EndingRules.record(
        s.town.sky.day,
        [
          for (final p in players)
            (
              id: p.id,
              name: p.name,
              classId: p.profile.classId,
              level: p.profile.level,
              ascensionId: p.profile.ascension.id,
            ),
        ],
        tally: e.fightTally);
    var town = EndingRules.apply(s.town, ending);
    final l = TownPlan.landmarkOf(town, TownSpot.heroes);
    town = town.copyWith(
        marks: {...town.marks, EndingRules.statueId: (l.x, l.y)});
    s.town = town;
    events.add(EraEndedEvent(ending));
  }

  /// LISTO para volver tras la victoria ([ready] `false` lo saca).
  bool _leaveReady(SessionPlayer p, bool ready) {
    if (!s.victoryLap || p.isCompanion) return false;
    final changed = ready ? s.leaveReady.add(p.id) : s.leaveReady.remove(p.id);
    if (!changed) return false;
    if (ready) {
      final n = humans.where((h) => s.leaveReady.contains(h.id)).length;
      say('${p.name} está listo para volver ($n/${humans.length}).');
    }
    _checkLeave();
    return true;
  }

  /// Todos los humanos que siguen en la sala tocaron LISTO: al pueblo.
  void _checkLeave() {
    if (!s.victoryLap) return;
    final hs = humans.toList();
    if (hs.isEmpty || !hs.every((h) => s.leaveReady.contains(h.id))) return;
    toLobby();
  }

  /// `TakeLostLootAction`: del pozo Loot perdido al inventario de [p]
  /// (en el pueblo; entero o nada).
  bool _takeLost(SessionPlayer p, int id) {
    if (s.mode != SessionMode.lobby && s.mode != SessionMode.prep) {
      return false;
    }
    final g = s.lostLoot.where((x) => x.id == id).firstOrNull;
    if (g == null) return false;
    final next = rules.grant(p.profile, g.drop);
    if (next == null) return false;
    _profileChange(p, next);
    s.lostLoot.remove(g);
    say('${p.name} tomó ${_dropText(g.drop)} del Loot perdido.');
    return true;
  }

  /// Al volver al pueblo, todo lo del piso (de cualquiera, de todos los
  /// pisos, también lo que oculta el filtro) va al pozo Loot perdido.
  void _groundToLostPool() {
    if (s.run != null) {
      _recoverGround();
      return;
    }
    final n = s.ground.length;
    for (final g in s.ground) {
      if (g.drop.isGoods) {
        final to = g.recoverTo == null ? null : s.players[g.recoverTo];
        if (to != null) _giveGoods(to, g.drop);
        continue;
      }
      s.lostLoot.add(GroundLoot(id: g.id, drop: g.drop, x: 0, y: 0));
    }
    s.ground.clear();
    if (n > 0) {
      say('${n == 1 ? 'Un objeto quedó' : '$n objetos quedaron'} en el Loot '
          'perdido del pueblo (se borra al empezar la próxima misión).');
    }
  }

  /// Eco completado: evento para el Atlas de cada jugador y el loot de
  /// fin (1 Eco por jugador y, con Resonancia, chance de otro).
  void _ecoCompleted(EcoItem eco) {
    events.add(EcoCompletedEvent([for (final p in players) p.id],
        tier: eco.tier, zone: eco.zone, boss: eco.boss));
    for (final p in players) {
      p.profile = EcoPortalRules.recordCompleted(p.profile, eco.zone, eco.tier);
    }
    say('¡Eco completado! ${ecos.fullName(eco)}');
    _ecoUlts(eco);
    for (final p in players) {
      final drops = ecos.completionDrops(_ecoRand, eco, atlas: _atlas);
      _deliver(p, [for (final d in drops) LootDrop.eco(d)], LootSource.mission,
          p.x, p.y);
    }
  }

  /// Activa el Portal del Eco de quien no lo tenía y le da un Eco de
  /// tier 1 (Mágico) para empezar.
  void _unlockEcos() {
    for (final p in players) {
      if (p.profile.ecosUnlocked) continue;
      p.profile = p.profile.copyWith(ecosUnlocked: true);
      events.add(EcosUnlockedEvent(p.id));
      say('${p.name} activó el Portal del Eco en el pueblo.');
      final first = ecos.generate(_ecoRand,
          tier: 1, rarity: Rarity.magico, atlas: _atlas);
      _deliver(p, [LootDrop.eco(first)], LootSource.mission, p.x, p.y);
    }
  }

  /// `OfferBossAction` (persistent_dungeons.md § 4): paga la Ofrenda en el
  /// altar del jefe vencido y lo revive en su sala.
  bool _offerBoss(SessionPlayer p, {bool eco = false}) {
    final m = s.mission;
    if (m == null ||
        s.mode != SessionMode.field ||
        s.result != null ||
        p.isCompanion ||
        !p.alive ||
        !DungeonRules.persistent(s, zone: m.zone)) {
      return false;
    }
    final b = DungeonRules.boss(m);
    if (b == null ||
        b.alive ||
        b.floor != m.floor ||
        _dist(p.x, p.y, b.homeX, b.homeY) > DungeonRules.altarReach) {
      return false;
    }
    final paid = DungeonRules.pay(p.profile, m.zone, eco: eco);
    if (paid == null) return false;
    p.profile = paid;
    m.bossEco = eco;
    b
      ..alive = true
      ..x = b.homeX
      ..y = b.homeY
      ..aggro = false;
    s.graceUntil = s.time + SessionEngine.missionStartGrace;
    say(eco
        ? '${p.name} hizo la Ofrenda del Eco: el jefe volvió más fuerte.'
        : '${p.name} hizo la Ofrenda: el jefe volvió a su sala.');
    return true;
  }

  /// `toLobby`.
  void toLobby() {
    // La mazmorra de zona queda guardada tal cual (persistent_dungeons.md).
    s.town = DungeonRules.park(s, catalog);
    final ids = [for (final p in players) p.id];
    e.fishing.newStay(ids);
    e.farming.newStay(ids);
    s
      ..eco = null
      ..ecoOwner = null
      ..trial = null
      ..abyss = null
      ..abyssOwner = null
      ..rift = null
      ..mode = SessionMode.lobby
      // De una mazmorra se vuelve siempre al pueblo (overworld_biomes.md
      // § 4): ahí está el comerciante.
      ..place = null
      ..mission = null
      ..result = null
      ..battle = null
      ..vote = null
      ..prep = null
      ..afterLevelUp = null;
    s.leaveReady.clear();
    _groundToLostPool();
    s.ground.clear();
    var i = 0;
    for (final p in players) {
      final pos = spawnPos(i++);
      p
        ..levelUpPending = false
        ..x = pos.x
        ..y = pos.y
        ..epoch += 1;
      fill(p);
    }
    events.add(const ReturnedToLobbyEvent());
  }
}

/// The players agree the order of the action queue (turn_modes.md
/// § 3.1): only in Travesía. In the Mundo each action goes out as it
/// arrives (§ 3.0).
bool battleAgreesOrder(GameSession s) => s.run != null;

/// The battle of [s] uses the action queue (turn_modes.md section 3.1):
/// Por fases / porBando, or Por rondas for the party block at the front
/// of the round (never timeline), with 2+ human players in it (solo-party companions don't count), outside the
/// TUTORIAL. Clients mirror it in `SessionView.canQueue`.
bool battleQueueEnabled(GameSession s) {
  final st = s.battle?.state;
  if (st == null || s.tutorial != null || !st.grouped) {
    return false;
  }
  var humans = 0;
  for (final c in st.party) {
    if (!c.isPlayer || c.isSummon) continue;
    final p = s.players[c.id];
    if (p != null && !p.isCompanion) humans++;
  }
  return humans >= 2;
}