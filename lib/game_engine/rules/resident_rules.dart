import 'dart:math' as math;

import '../data/biomes_catalog.dart';
import '../data/cooking_catalog.dart'
    show kMeals, MealDef, mealKey, parseMealKey;
import '../data/animals_catalog.dart' show kAnimalProducts;
import '../data/farming_catalog.dart';
import '../data/fishing_catalog.dart';
import '../data/smithing_catalog.dart';
import '../data/weapons_catalog.dart' show kWeapons;
import '../models/item.dart' show ItemInstance, Rarity;
import 'craft_rules.dart' show CraftRules;
import 'inventory_rules.dart' show InventoryRules;
import 'mining_rules.dart' show MiningRules, SmithCraftRules;
import '../data/tuning_catalog.dart';
import '../models/player_profile.dart';
import '../models/world_save.dart';
import '../data/town_layout.dart';
import 'helper_rules.dart';
import 'biome_route_rules.dart';
import 'npc_camp_rules.dart';
import '../models/game_map.dart' show WorldPoint;
import 'life_tree_rules.dart';
import 'town_plan.dart';

export '../models/resident.dart';

/// Etapa de un habitante en el pueblo (overworld_biomes.md § 10.3).
enum ResidentStage {
  recienLlegado('Recién llegado'),
  asentado('Asentado'),
  arraigado('Arraigado');

  const ResidentStage(this.label);
  final String label;
}

/// Tipo de paso de una cadena de encargos (§ 10.2).
enum QuestKind {
  recolectar('Recolectar'),
  pescar('Pescar'),
  cultivar('Cultivar'),
  mazmorra('Mazmorra'),
  elite('Élite');

  const QuestKind(this.label);
  final String label;

  /// Se entrega con cosas de la bolsa (los otros los cuenta el anfitrión
  /// al ganar).
  bool get delivered =>
      this == recolectar || this == pescar || this == cultivar;
}

/// Un paso de la cadena de encargos de un habitante.
class QuestStepDef {
  const QuestStepDef(this.kind, this.target, this.n, this.text,
      {this.gold = 0, this.rep = 1, this.reward});
  final QuestKind kind;

  /// Producto, pez, cultivo o zona (según [kind]).
  final String target;
  final int n;
  final String text;
  final int gold;

  /// Relación que suma al cumplirlo.
  final int rep;

  /// Objeto único al final de la cadena ([kResidentRelics]).
  final String? reward;
}

/// Objeto único del final de una cadena (§ 10.2): un recuerdo del
/// habitante. Mientras viva en el pueblo, su beneficio sube un nivel.
class ResidentRelicDef {
  const ResidentRelicDef(this.id, this.name, this.lore);
  final String id;
  final String name;
  final String lore;
}

const kResidentRelics = <String, ResidentRelicDef>{
  'frasco_ilda': ResidentRelicDef('frasco_ilda', 'Frasco de Ilda',
      'Agua del río con hojas que todavía no crecieron.'),
  'placa_velda': ResidentRelicDef('placa_velda', 'Placa de Velda',
      'Un mapa del pasado magitec que se dibuja solo.'),
  'silbato_kael': ResidentRelicDef('silbato_kael', 'Silbato de Kael',
      'Su eco vuelve antes de que lo soples.'),
  'martillo_brann': ResidentRelicDef('martillo_brann', 'Martillo de Brann',
      'Lo movía un mecanismo viejo; ahora lo mueve él.'),
  'reloj_oren': ResidentRelicDef('reloj_oren', 'Reloj de Oren',
      'Marca la hora de algo que ya tiene que pasar.'),
};

/// Cadenas de encargos (§ 10.2), de 3 a 4 pasos por habitante.
const kResidentQuestsDefaults = <String, List<QuestStepDef>>{
  'ilda': [
    QuestStepDef(QuestKind.recolectar, 'hierba_rocio', 3,
        'Traeme tres hierbas de rocío: las de esta mañana, no las de ayer.',
        gold: 60),
    QuestStepDef(QuestKind.pescar, 'trucha_musgo', 1,
        'Una trucha musgosa. Dicen que guarda el agua de un río más viejo.',
        gold: 120),
    QuestStepDef(QuestKind.cultivar, 'helecho_dulce', 2,
        'Plantá helecho dulce en tu huerta y traeme dos.', gold: 150),
    QuestStepDef(QuestKind.mazmorra, '2', 1,
        'Bajá al Bosque Hondo. Algo de allá abajo me cambia las moras.',
        gold: 300, rep: 2, reward: 'frasco_ilda'),
  ],
  'velda': [
    QuestStepDef(QuestKind.recolectar, 'musgo_cobre', 3,
        'El musgo de cobre crece sobre los mecanismos. Traeme tres.',
        gold: 80),
    QuestStepDef(QuestKind.pescar, 'pez_pinon', 1,
        'Un pez piñón del estanque: tiene dientes de engranaje.',
        gold: 160),
    QuestStepDef(QuestKind.mazmorra, '3', 1,
        'Entrá a las Ruinas Cronales. Quiero saber qué orden esperan los '
            'autómatas.',
        gold: 400, rep: 2, reward: 'placa_velda'),
  ],
  'kael': [
    QuestStepDef(QuestKind.recolectar, 'cristal_escarcha', 3,
        'Tres cristales de escarcha. Entrenar con frío enseña rápido.',
        gold: 100),
    QuestStepDef(QuestKind.pescar, 'trucha_hielo', 1,
        'Una trucha de hielo. Hay que tener paciencia: es la lección.',
        gold: 180),
    QuestStepDef(QuestKind.elite, '6', 1,
        'En el Laberinto Temporal hay un guardián que pelea antes de que '
            'llegues. Vencelo.',
        gold: 500, rep: 2, reward: 'silbato_kael'),
  ],
  'brann': [
    QuestStepDef(QuestKind.recolectar, 'raiz_ignea', 3,
        'Raíces ígneas: arden lento, como la fragua que encontré abajo.',
        gold: 140),
    QuestStepDef(QuestKind.cultivar, 'chile_volcan', 2,
        'Dos chiles de volcán de tu huerta. El calor también se cultiva.',
        gold: 220),
    QuestStepDef(QuestKind.mazmorra, '7', 1,
        'Bajá a la Grieta Ígnea. Ese mecanismo viejo sigue andando y '
            'quiero saber por qué.',
        gold: 600, rep: 2, reward: 'martillo_brann'),
  ],
  'oren': [
    QuestStepDef(QuestKind.recolectar, 'polvo_eco', 3,
        'Polvo de eco: lo que deja el futuro cuando pasa.', gold: 180),
    QuestStepDef(QuestKind.pescar, 'pez_eco', 1,
        'Un pez eco. Ya lo pescaste; todavía no lo sabés.', gold: 260),
    QuestStepDef(QuestKind.cultivar, 'trigo_eco', 2,
        'Dos espigas de trigo del eco. Tienen que crecer en tu pueblo.',
        gold: 320),
    QuestStepDef(QuestKind.mazmorra, '9', 1,
        'Entrá al Abismo. Lo que tiene que pasar, pasa allá abajo.',
        gold: 800, rep: 2, reward: 'reloj_oren'),
  ],
};

/// Lo que lee el juego (código + `assets/data/npcs/npcs.json`).
final Map<String, List<QuestStepDef>> kResidentQuests =
    Map.of(kResidentQuestsDefaults);

/// Resultado de entregar un encargo: perfil y pueblo nuevos y el paso de
/// la cadena cumplido (si hubo).
typedef ResidentResult = ({
  PlayerProfile profile,
  TownState town,
  QuestStepDef? done,
});

/// Reglas de los habitantes del pueblo (overworld_biomes.md § 10). Puras;
/// los números en `kTuning[TuningId.town]` (`res*`).
abstract final class ResidentRules {
  static TuningDef get t => tuning(TuningId.town);

  /// Relación suficiente para invitarlo (`resInviteRep`).
  static bool canInvite(int rep) => rep >= t.i('resInviteRep');

  /// Por qué no se puede invitar a [npc] (o `null`).
  static String? cannotInvite(TownState s, String npc) {
    final r = s.resident(npc);
    if (biomeNpc(npc) == null) return 'No existe';
    if (r.invited) return 'Ya vive en el pueblo';
    if (!canInvite(r.rep)) {
      return 'Relación ${r.rep}/${t.i('resInviteRep')}';
    }
    return null;
  }

  /// Etapa por relación (`settledRep`, `rootedRep`).
  static ResidentStage stage(ResidentState r) => r.rep >= t.i('resRootedRep')
      ? ResidentStage.arraigado
      : r.rep >= t.i('resSettledRep')
          ? ResidentStage.asentado
          : ResidentStage.recienLlegado;

  /// Nivel del beneficio: etapa + nivel del edificio − 1, +1 con su
  /// objeto único, −1 si está descontento (nunca debajo de la base, 0).
  /// Sin casa no hay beneficio (−1).
  static int tier(ResidentState r) {
    if (r.house <= 0) return -1;
    var raw = stage(r).index + r.house - 1 + (r.relic ? 1 : 0);
    if (r.unhappy) raw -= 1;
    return raw.clamp(0, t.i('resMaxTier'));
  }

  /// Nivel con la casa un nivel más arriba (o con su primera casa);
  /// `null` si ya no sube.
  static int? nextTier(ResidentState r) {
    if (r.house >= t.i('resMaxHouse')) return null;
    final up = tier(r.copyWith(house: r.house + 1));
    return up > tier(r) ? up : null;
  }

  /// Valor del beneficio permanente del rol en el nivel [tier] (≥ 0).
  static double benefit(NpcRole role, int tier) {
    if (tier < 0) return 0;
    final k = role.name;
    return t.d('res${k}Base') + t.d('res${k}Step') * tier;
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

  /// "Beneficio: …" con el valor del nivel [tier].
  static String benefitText(BiomeNpcDef n, int tier) =>
      n.benefit.replaceAll('{v}', _fmt(benefit(n.role, tier < 0 ? 0 : tier)));

  /// Beneficio activo del rol [role] en el pueblo [s] (0 = nadie con ese
  /// rol vive en una casa). Lo aplica el anfitrión para toda la sala.
  static double bonus(TownState s, NpcRole role) {
    var best = 0.0;
    for (final r in s.residents.values) {
      if (!r.invited) continue;
      if (biomeNpc(r.npc)?.role != role) continue;
      best = math.max(best, benefit(role, tier(r)));
    }
    return best;
  }

  /// Fracción (0,1 = 10 %) de un beneficio en porcentaje.
  static double frac(TownState s, NpcRole role) => bonus(s, role) / 100;

  /// Descuento de la forja de estadísticas: Brann con casa más el árbol
  /// de Herrería de [p] (roles.md § 6). Lo usan el anfitrión y la UI.
  static double forgeDiscount(PlayerProfile p, TownState s) =>
      (frac(s, NpcRole.forjador) + SmithRules.forgeDiscount(p))
          .clamp(0.0, 0.75)
          .toDouble();

  /// Los habitantes que viven en el pueblo, en el orden de los biomas.
  static List<BiomeNpcDef> living(TownState s) => [
        for (final n in kBiomeNpcs)
          if (s.resident(n.id).invited) n
      ];

  // ---------------- casa ----------------

  /// Costo de poner una CASA (town_editor.md § 3.4): oro y tablas.
  static HelperCost placeCost() => (
        gold: t.i('resHouseGold'),
        mats: {'tabla': t.i('resHouseMat')}..removeWhere((_, v) => v <= 0),
        level: 1,
      );

  /// Producto silvestre del bioma de [n] que pide para subir su casa.
  static String lootOf(BiomeNpcDef n) {
    final b = kBiomeBases[n.biome]!;
    return kForageKinds[b.forageKinds.first].item;
  }

  /// Costo de subir la casa de [n] al nivel [next]: oro × nivel, tablas
  /// × nivel y botín de su bioma (`resHouseLoot` × nivel).
  static ({HelperCost cost, String loot, int lootN}) investCost(
          BiomeNpcDef n, int next) =>
      (
        cost: (
          gold: houseCost(next),
          mats: {'tabla': t.i('resHouseMat') * next}
            ..removeWhere((_, v) => v <= 0),
          level: 1,
        ),
        loot: lootOf(n),
        lootN: t.i('resHouseLoot') * next,
      );

  /// Costo en oro del nivel [next] del edificio (`houseGold` × nivel).
  static int houseCost(int next) => t.i('resHouseGold') * next;

  /// Cuántos de [crop] (cualquier calidad) tiene [p] en la bolsa.
  static int cropHave(PlayerProfile p, String crop) {
    var n = 0;
    for (final e in p.life.farm.crops.entries) {
      if (parseCropKey(e.key)?.$1.id == crop) n += e.value;
    }
    return n;
  }

  /// [p] sin [n] de [crop] (las de menor calidad primero), o `null`.
  static PlayerProfile? takeCrop(PlayerProfile p, String crop, int n) {
    if (cropHave(p, crop) < n) return null;
    final crops = {...p.life.farm.crops};
    var left = n;
    for (final q in CropQuality.values) {
      if (left <= 0) break;
      final k = cropKey(crop, q);
      final have = crops[k] ?? 0;
      final use = math.min(have, left);
      if (use <= 0) continue;
      left -= use;
      if (have - use <= 0) {
        crops.remove(k);
      } else {
        crops[k] = have - use;
      }
    }
    return p.copyWith(
        life: p.life.copyWith(farm: p.life.farm.copyWith(crops: crops)));
  }

  static PlayerProfile? takeFish(PlayerProfile p, String sp, int n) {
    final have = p.life.count(sp);
    if (have < n) return null;
    final bag = {...p.life.bag};
    if (have - n <= 0) {
      bag.remove(sp);
    } else {
      bag[sp] = have - n;
    }
    return p.copyWith(life: p.life.copyWith(bag: bag));
  }

  /// Por qué no se puede subir la casa de [npc] (o `null`).
  static String? cannotInvest(PlayerProfile p, TownState s, String npc) {
    final n = biomeNpc(npc);
    final h = s.houseOf(npc);
    if (n == null || h == null) return 'Necesita una casa';
    if (h.level >= t.i('resMaxHouse')) return 'Casa al máximo';
    final c = investCost(n, h.level + 1);
    final why = HelperRules.cannotPay(p, c.cost);
    if (why != null) return why;
    final have = cropHave(p, c.loot);
    if (have < c.lootN) {
      return 'Falta ${kCrops[c.loot]?.name ?? c.loot} ($have/${c.lootN})';
    }
    return null;
  }

  /// Sube la casa de [npc] un nivel. Si su pedido era la casa, se cumple.
  static (PlayerProfile, TownState)? invest(
      PlayerProfile p, TownState s, String npc) {
    if (cannotInvest(p, s, npc) != null) return null;
    final n = biomeNpc(npc)!;
    final h = s.houseOf(npc)!;
    final c = investCost(n, h.level + 1);
    var prof = HelperRules.pay(p, c.cost);
    prof = prof == null ? null : takeCrop(prof, c.loot, c.lootN);
    if (prof == null) return null;
    var town = sync(s.withBuild(h.copyWith(level: h.level + 1)));
    final r = town.resident(npc);
    if (r.request == ResidentRequest.casa) {
      town = town.withResident(fulfill(r, s.sky.day));
    }
    return (prof, town);
  }

  /// Copia el nivel de la casa de cada habitante en su estado y saca de
  /// las casas a quien ya no vive en el pueblo.
  static TownState sync(TownState s) {
    bool stray(TownBuild b) =>
        b.kind == BuildKind.casa &&
        b.resident != null &&
        !s.resident(b.resident!).invited;
    final next = s.builds.any(stray)
        ? s.copyWith(builds: [
            for (final b in s.builds)
              stray(b) ? b.copyWith(clearResident: true) : b
          ])
        : s;
    Map<String, ResidentState>? res;
    for (final r in next.residents.values) {
      final lv = next.houseOf(r.npc)?.level ?? 0;
      if (lv == r.house) continue;
      (res ??= {...next.residents})[r.npc] = r.copyWith(house: lv);
    }
    return res == null ? next : next.copyWith(residents: res);
  }

  /// Asigna la casa [houseId] a [npc] (si vivía en otra, se muda; si en
  /// esa vivía otro, queda sin casa).
  static TownState? assign(TownState s, String npc, String houseId) {
    final h = s.build(houseId);
    if (h == null || h.kind != BuildKind.casa) return null;
    if (!s.resident(npc).invited || h.resident == npc) return null;
    final builds = [
      for (final b in s.builds)
        if (b.id == houseId)
          b.copyWith(resident: npc)
        else if (b.kind == BuildKind.casa && b.resident == npc)
          b.copyWith(clearResident: true)
        else
          b
    ];
    return sync(s.copyWith(builds: builds));
  }

  /// Invita a [npc] a vivir en el pueblo. [time] = reloj de la sala: desde
  /// ahí sale caminando de su bioma hacia el camino del sur (§ 10.1).
  static TownState? invite(TownState s, String npc, {double time = 0}) {
    if (cannotInvite(s, npc) != null) return null;
    final r = s.resident(npc);
    return sync(s.withResident(r.copyWith(
        invited: true,
        requestDay: math.max(1, s.sky.day),
        leftAt: time.isFinite && time > 0 ? time : 0.001)));
  }

  // ---------------- mudanza y rutina (§ 10.1) ----------------

  /// Casas (CASA) sin habitante.
  static List<TownBuild> freeHouses(TownState s) => [
        for (final b in s.builds)
          if (b.kind == BuildKind.casa && b.resident == null) b
      ];

  /// Por qué no se le puede asignar una casa a [npc] desde el diálogo
  /// (o `null`): tiene que vivir en el pueblo, no tener casa y haber una
  /// libre.
  static String? cannotAssignFree(TownState s, String npc) {
    final r = s.resident(npc);
    if (!r.invited) return 'No vive en el pueblo';
    if (s.houseOf(npc) != null) return 'Ya tiene casa';
    if (freeHouses(s).isEmpty) return 'No hay casas libres';
    return null;
  }

  /// Residents who live in town but have no house yet, in biome order
  /// (town_editor.md § 1.1, ASIGNAR CASAS in the rune fountain).
  static List<BiomeNpcDef> awaitingHouse(TownState s) => [
        for (final n in living(s))
          if (s.houseOf(n.id) == null) n
      ];

  /// Sin casa: le falta algo (marca de pendiente sobre la cabeza).
  static bool homeless(TownState s, String npc) =>
      s.resident(npc).invited && s.houseOf(npc) == null;

  /// Dónde va [n] mientras sale de su bioma (§ 10.1.1): del punto de su
  /// paseo al salir, por la ruta A* de [BiomeRouteRules.toTown] (sobre
  /// tiles caminables, prefiriendo el sendero; nunca agua ni lava) hasta
  /// el cartel "CAMINO AL PUEBLO", y de ahí baja por el borde sur, donde
  /// se desvanece ([alpha] baja en los últimos 24 px). `null` = no está
  /// saliendo (ya llegó o nunca salió).
  static ({double x, double y, double alpha})? departure(
      BiomeNpcDef n, ResidentState r, double time) {
    if (!r.invited || r.leftAt <= 0) return null;
    final dt = time - r.leftAt;
    if (dt < 0) return null;
    final pts = departureRoute(n, r);
    final d = dt * t.d('resWalkSpeed');
    var total = 0.0;
    double len(int i) => math.sqrt(math.pow(pts[i].x - pts[i - 1].x, 2) +
        math.pow(pts[i].y - pts[i - 1].y, 2));
    for (var i = 1; i < pts.length; i++) {
      total += len(i);
    }
    if (d >= total) return null;
    var left = d;
    for (var i = 1; i < pts.length; i++) {
      final seg = len(i);
      if (left <= seg && seg > 0) {
        final k = left / seg, a = pts[i - 1], b = pts[i];
        return (
          x: a.x + (b.x - a.x) * k,
          y: a.y + (b.y - a.y) * k,
          alpha: ((total - d) / 24).clamp(0.0, 1.0).toDouble()
        );
      }
      left -= seg;
    }
    return null;
  }

  /// Los puntos (px) que recorre [n] al mudarse: su lugar al salir, los
  /// centros de los tiles de la ruta al cartel del pueblo y el borde sur.
  /// Sin ruta (layout raro), va derecho al cartel.
  static List<WorldPoint> departureRoute(BiomeNpcDef n, ResidentState r) {
    final start = NpcCampRules.state(n, r.leftAt);
    final from = WorldPoint(start.x, start.y);
    final lay = biomeLayout(n.biome);
    if (lay == null) {
      return [from, WorldPoint(start.x, BiomeLayout.height * 16.0 + 8)];
    }
    final exit = BiomeRouteRules.townExit(lay);
    final route = BiomeRouteRules.toTown(
            lay, ((start.x / 16).floor(), (start.y / 16).floor())) ??
        [exit];
    return [
      from,
      for (final (x, y) in route) WorldPoint(x * 16 + 8.0, y * 16 + 8.0),
      WorldPoint(exit.$1 * 16 + 8.0, BiomeLayout.height * 16.0 + 8),
    ];
  }

  /// Limpia [ResidentState.leftAt] de quien ya llegó al borde (o si el
  /// reloj volvió atrás: otra sesión). Lo corre el anfitrión cada tick.
  static TownState settleDepartures(TownState s, double time) {
    Map<String, ResidentState>? res;
    for (final r in s.residents.values) {
      if (r.leftAt <= 0) continue;
      final n = biomeNpc(r.npc);
      if (n != null && time >= r.leftAt && departure(n, r, time) != null) {
        continue;
      }
      (res ??= {...s.residents})[r.npc] = r.copyWith(leftAt: 0);
    }
    return res == null ? s : s.copyWith(residents: res);
  }

  /// Chance por noche de que [npc] salga (§ 10.1.1): su clave
  /// `resNightOut<Id>` o, si no tiene, `resNightOutBase`.
  static double nightOutChance(String npc) {
    final key = npc.isEmpty
        ? ''
        : 'resNightOut${npc[0].toUpperCase()}${npc.substring(1)}';
    return t.values.containsKey(key)
        ? t.d(key)
        : t.d('resNightOutBase');
  }

  /// Por qué sale [npc] esta noche (`null` = se queda en su casa).
  /// Determinista por habitante y día del mundo: todos ven lo mismo.
  static NightOuting? nightOuting(TownState s, String npc) {
    final outs = biomeNpc(npc)?.nightOutings ?? const <NightOuting>[];
    if (outs.isEmpty) return null;
    final seed = npc.codeUnits.fold<int>(0, (a, c) => a * 31 + c) +
        s.sky.day * 7919;
    final rng = math.Random(seed & 0x7fffffff);
    if (rng.nextDouble() >= nightOutChance(npc)) return null;
    return outs[rng.nextInt(outs.length)];
  }

  /// ¿[npc] sale esta noche? (§ 10.1.1).
  static bool nightOut(TownState s, String npc) =>
      nightOuting(s, npc) != null;

  // ---------------- relación ----------------

  /// Lo que [n] acepta de regalo: productos silvestres, cultivos y peces
  /// de su bioma.
  static List<String> giftables(BiomeNpcDef n) {
    final lay = biomeLayout(n.biome);
    if (lay == null) return const [];
    return [
      for (final f in lay.base.forageKinds) kForageKinds[f].item,
      ...lay.seeds.keys,
      ...lay.fish,
    ];
  }

  /// Regala uno de [item] a [npc]: +1 de relación una vez por día del
  /// mundo (los demás regalos se aceptan pero no suman). El `bool` dice
  /// si sumó.
  static (PlayerProfile, TownState, bool)? gift(
      PlayerProfile p, TownState s, String npc, String item) {
    final n = biomeNpc(npc);
    if (n == null || !giftables(n).contains(item)) return null;
    final prof =
        kFish.containsKey(item) ? takeFish(p, item, 1) : takeCrop(p, item, 1);
    if (prof == null) return null;
    final r = s.resident(npc);
    final day = math.max(1, s.sky.day);
    final counts = r.giftDay != day;
    return (
      prof,
      s.withResident(counts ? r.copyWith(rep: r.rep + 1, giftDay: day) : r),
      counts
    );
  }

  /// Cuántos tiene [p] de lo que pide el paso [q].
  static int questHave(PlayerProfile p, QuestStepDef q) => switch (q.kind) {
        QuestKind.pescar => p.life.count(q.target),
        QuestKind.recolectar || QuestKind.cultivar => cropHave(p, q.target),
        _ => 0,
      };

  /// Entrega lo que pide el paso actual de la cadena de [npc] (lo que
  /// tenga, hasta completarlo). Paga el oro del paso al cumplirlo.
  static ResidentResult? turnIn(PlayerProfile p, TownState s, String npc) {
    final r = s.resident(npc);
    final q = currentQuest(r);
    if (q == null || !q.kind.delivered) return null;
    final give = math.min(q.n - r.progress, questHave(p, q));
    if (give <= 0) return null;
    final prof = q.kind == QuestKind.pescar
        ? takeFish(p, q.target, give)
        : takeCrop(p, q.target, give);
    if (prof == null) return null;
    final (next, done) = advance(r, q.kind, q.target, give);
    return (
      profile: done == null
          ? prof
          : prof.copyWith(credits: prof.credits + done.gold),
      town: s.withResident(next),
      done: done,
    );
  }

  /// Una mazmorra ganada de la zona [zone] (o un élite vencido en ella,
  /// con [elite]): avanza los pasos que la piden. Devuelve los pasos
  /// cumplidos (para pagar el oro a la party).
  static (TownState, List<(String, QuestStepDef)>) onWin(
      TownState s, int zone, {bool elite = false}) {
    var town = s;
    final out = <(String, QuestStepDef)>[];
    final kind = elite ? QuestKind.elite : QuestKind.mazmorra;
    for (final n in kBiomeNpcs) {
      final r = town.resident(n.id);
      final (next, done) = advance(r, kind, '$zone');
      if (identical(next, r)) continue;
      town = town.withResident(next);
      if (done != null) out.add((n.id, done));
    }
    return (town, out);
  }

  /// Paso actual de la cadena (`null` = terminada o sin cadena).
  static QuestStepDef? currentQuest(ResidentState r) {
    final c = kResidentQuests[r.npc];
    if (c == null || r.quest >= c.length) return null;
    return c[r.quest];
  }

  /// Avanza la cadena con [n] del tipo [kind] / [target]. Devuelve el
  /// nuevo estado y el paso completado (para pagar oro y objeto).
  static (ResidentState, QuestStepDef?) advance(
      ResidentState r, QuestKind kind, String target, [int n = 1]) {
    final q = currentQuest(r);
    if (q == null || q.kind != kind || q.target != target || n <= 0) {
      return (r, null);
    }
    final p = r.progress + n;
    if (p < q.n) return (r.copyWith(progress: p), null);
    return (
      r.copyWith(
          quest: r.quest + 1,
          progress: 0,
          rep: r.rep + q.rep,
          relic: r.relic || q.reward != null),
      q
    );
  }

  // ---------------- pedidos y ánimo ----------------

  /// Un día nuevo del mundo ([day]): si no tiene pedido, pide la próxima
  /// mejora cada `requestEveryDays`; si lo ignoran `unhappyDays`, queda
  /// descontento.
  static ResidentState onDay(ResidentState r, int day, {TownState? town}) {
    final req = r.request;
    if (req == null) {
      if (day - r.requestDay < t.i('resRequestEveryDays')) return r;
      final next = nextRequest(r, town: town);
      if (next == null) return r;
      return r.copyWith(request: next, requestDay: day);
    }
    if (day - r.requestDay >= t.i('resUnhappyDays') && !r.unhappy) {
      return r.copyWith(unhappy: true);
    }
    return r;
  }

  /// [onDay] y [newOrder] para todos los que viven en el pueblo.
  /// [fishLv] / [farmLv]: el oficio más alto de la sala (roles.md § 3).
  static TownState onDayAll(TownState s, int day,
      {int fishLv = 1, int farmLv = 1, int smithLv = 0}) {
    Map<String, ResidentState>? res;
    for (final r in s.residents.values) {
      if (!r.invited) continue;
      // Los NPC hechos con datos no piden nada (npc_editor.md § 6.3).
      if (biomeNpc(r.npc) == null) continue;
      final next = newOrder(onDay(r, day, town: s), day,
          fishLv: fishLv, farmLv: farmLv, smithLv: smithLv);
      if (next == r) continue;
      (res ??= {...s.residents})[r.npc] = next;
    }
    return res == null ? s : s.copyWith(residents: res);
  }

  /// What it asks for next: the house first, then an improvement that
  /// never paid ([ResidentState.met]) and that [town] does not have yet.
  /// `null`: it needs nothing (§ 10.4).
  static ResidentRequest? nextRequest(ResidentState r, {TownState? town}) {
    if (r.house < t.i('resMaxHouse')) return ResidentRequest.casa;
    final open = [
      for (final q in ResidentRequest.values)
        if (q != ResidentRequest.casa &&
            !r.met.contains(q) &&
            !(town != null && hasRequested(town, r.npc, q)))
          q
    ];
    return open.isEmpty ? null : open[r.rep % open.length];
  }

  /// Whether [npc]'s house in [s] already has [req] near it.
  static bool hasRequested(TownState s, String npc, ResidentRequest req) {
    final h = s.houseOf(npc);
    if (h == null) return false;
    final hb = h.bounds.inflate(t.i('resNearTiles'));
    bool near(TownRect o) => o.overlaps(hb);
    return switch (req) {
      ResidentRequest.camino => !TownPlan.of(s).unreached.contains(h.id),
      ResidentRequest.faro =>
        s.lights.any((l) => near(TownRect(l.$1, l.$2, 1, 1))),
      ResidentRequest.huerta => s.farms.any((f) => f.parts.any(near)),
      ResidentRequest.muelle => s.lakes.any((f) => f.parts.any(near)),
      ResidentRequest.casa => false,
    };
  }

  /// Por qué el pueblo todavía no tiene lo que pide [npc] (o `null` = ya
  /// está; town_editor.md § 3.4: a menos de `resNearTiles` de su casa).
  /// La casa se cumple sola al subirla.
  static String? requestUnmet(TownState s, String npc) {
    final r = s.resident(npc);
    final req = r.request;
    if (req == null) return 'No pidió nada';
    if (req == ResidentRequest.casa) return 'Se cumple al subir la casa';
    if (s.houseOf(npc) == null) return 'Necesita una casa';
    return hasRequested(s, npc, req) ? null : 'Todavía no está';
  }

  /// Pedido cumplido: suma relación, se le pasa el descontento.
  static ResidentState fulfill(ResidentState r, int day) => r.request == null
      ? r
      : r.copyWith(
          clearRequest: true,
          met: r.request == ResidentRequest.casa
              ? r.met
              : {...r.met, r.request!},
          requestDay: day,
          unhappy: false,
          rep: r.rep + t.i('resRequestRep'));

  // ---------------- órdenes de entrega (§ 10.5) ----------------

  /// Si no tiene orden y pasaron `orderEveryDays`, pide algo de su bioma
  /// (determinista por día): 2 a 4 unidades; los cultivos de vez en
  /// cuando de calidad rara o mejor.
  static ResidentState newOrder(ResidentState r, int day,
      {int fishLv = 1, int farmLv = 1, int smithLv = 0}) {
    if (r.order != null) return r;
    if (day - r.orderDay < t.i('orderEveryDays')) return r;
    final n = biomeNpc(r.npc);
    if (n == null) return r;
    final h = day * 31 + r.npc.codeUnits.fold<int>(0, (a, c) => a + c);
    // Forged weapon order (mining_smithing.md § 2.2): a weapon the room's
    // smiths can forge; checked first, then the ingot batch.
    if (forgeOrder(r.npc, day, smithLv) case (final id, final q)?) {
      return r.copyWith(order: id, orderN: 1, orderQ: q, orderDay: day);
    }
    // Smithing order (mining_smithing.md § 2.2): a batch of ingots the
    // room's smiths can make, paid well.
    if (smithOrder(r.npc, day, smithLv) case (final ingot, final count)?) {
      return r.copyWith(
          order: ingot, orderN: count, orderQ: 0, orderDay: day);
    }
    // Meal order (farming.md § 19.1): a cooked recipe, paid above its
    // raw ingredients.
    if (mealOrder(r.npc, day, farmLv) case (final meal, final count, final q)?) {
      return r.copyWith(order: meal, orderN: count, orderQ: q, orderDay: day);
    }
    final fish = h % 2 == 0;
    var items = orderPool(n, fish: fish, lv: fish ? fishLv : farmLv);
    if (items.isEmpty) items = giftables(n);
    if (items.isEmpty) return r;
    final item = items[(h ~/ 2) % items.length];
    final isFish = kFish.containsKey(item);
    // Cultivos: calidad rara o mejor; pescados (v0.31.0): un tamaño
    // mínimo (`orderCm`) desde `orderSizeLevel` de Pesca.
    final q = !isFish && farmLv >= t.i('orderQualityLevel') && h % 3 == 0
        ? CropQuality.raro.index
        : isFish && fishLv >= t.i('orderSizeLevel') && h % 3 != 1
            ? 1 + (fishLv ~/ math.max(1, t.i('orderSizeLevel')) + h) % 3
            : 0;
    return r.copyWith(
        order: item,
        orderN: isFish ? 1 + h % 2 : 2 + h % 3,
        orderQ: q,
        orderDay: day);
  }

  /// Lo que puede pedir con el oficio de la sala en [lv] (roles.md § 3):
  /// rarezas hasta `lv / orderRarityLevels`; desde `orderAnyBiomeLevel`,
  /// de cualquier bioma (si no, del suyo).
  static List<String> orderPool(BiomeNpcDef n,
      {required bool fish, required int lv}) {
    final maxR = (lv ~/ math.max(1, t.i('orderRarityLevels')))
        .clamp(0, FishRarity.values.length - 1);
    final any = lv >= t.i('orderAnyBiomeLevel');
    final lays = any ? kBiomeLayouts.values : [biomeLayout(n.biome)!];
    final ids = <String>{
      for (final l in lays)
        if (fish)
          ...l.fish
        else ...[
          for (final f in l.base.forageKinds) kForageKinds[f].item,
          ...l.seeds.keys,
        ],
    };
    return [
      for (final id in ids)
        if ((fish ? kFish[id]?.rarity : kCrops[id]?.rarity)
            case final rr? when rr.index <= maxR)
          id
    ];
  }

  // ---------------- encargos de forja (roles.md § 4) ----------------

  /// Costo del encargo de forja de Brann: oro por nivel del personaje,
  /// materiales condensados y botín de su bioma.
  static ({HelperCost cost, String loot, int lootN}) commissionCost(
          int charLevel) =>
      (
        cost: (
          gold: t.i('comGold') * charLevel,
          mats: {
            'tabla': t.i('comMat'),
            'fibra': t.i('comMat'),
            'cebo': t.i('comMat'),
          }..removeWhere((_, v) => v <= 0),
          level: 1,
        ),
        loot: lootOf(biomeNpc('brann')!),
        lootN: t.i('comLoot'),
      );

  /// Rareza del arma del encargo (índice de `Rarity`: 1 mágico a 4
  /// legendario): sube con el oficio más alto y la relación con Brann.
  /// Legendaria solo arraigado, con su objeto único y el oficio en
  /// `comLegendLevel`.
  static int commissionRarity(ResidentState brann,
      {required int fishLv, required int farmLv, int smithLv = 1}) {
    final lv = math.max(math.max(fishLv, farmLv), smithLv);
    final score = lv + brann.rep * 2;
    if (brann.relic &&
        stage(brann) == ResidentStage.arraigado &&
        lv >= t.i('comLegendLevel')) {
      return 4;
    }
    if (score >= t.i('comEpicScore')) return 3;
    if (score >= t.i('comRareScore')) return 2;
    return 1;
  }

  /// Nivel de objeto del encargo: el del personaje menos `comIlGap` (las
  /// mejores armas siguen saliendo de las mazmorras).
  static int commissionItemLevel(int charLevel) =>
      math.max(1, charLevel - t.i('comIlGap'));

  /// Por qué [p] no puede pedir el encargo (o `null`): Brann tiene que
  /// vivir en una casa del pueblo.
  static String? cannotCommission(PlayerProfile p, TownState s) {
    final b = s.resident('brann');
    if (!b.invited || b.house <= 0) return 'Brann tiene que vivir en una casa';
    final c = commissionCost(p.level);
    final why = HelperRules.cannotPay(p, c.cost);
    if (why != null) return why;
    final have = cropHave(p, c.loot);
    if (have < c.lootN) {
      return 'Falta ${kCrops[c.loot]?.name ?? c.loot} ($have/${c.lootN})';
    }
    return null;
  }

  /// [p] con el encargo pagado (el arma la genera el motor), o `null`.
  static PlayerProfile? payCommission(PlayerProfile p, TownState s) {
    if (cannotCommission(p, s) != null) return null;
    final c = commissionCost(p.level);
    final paid = HelperRules.pay(p, c.cost);
    return paid == null ? null : takeCrop(paid, c.loot, c.lootN);
  }

  /// Valor en oro de una unidad de [item] (precio de venta).
  static int unitValue(String item) => isForgeOrder(item)
      ? forgeOrderValue(item)
      : kSmithMaterials.containsKey(item)
      ? (SmithCraftRules.sellPrice(item) * MiningRules.t.d('smithOrderPay'))
          .round()
      : kMeals.containsKey(item)
          ? (mealRawValue(kMeals[item]!) * t.d('mealOrderPay')).round()
          : kFish[item]?.price ?? kCrops[item]?.price ?? 10;

  /// The smithing order of [npc] on [day] with the room's best Smithing
  /// level [smithLv]: (ingot, count), or `null` (deterministic by day;
  /// chance `smithOrderChance`, ingots up to tier 1 + lv / 5).
  static (String, int)? smithOrder(String npc, int day, int smithLv) {
    if (smithLv <= 0) return null;
    final st = MiningRules.t;
    final h = (day * 7919 + npc.codeUnits.fold<int>(0, (a, c) => a * 31 + c))
        .abs();
    if ((h % 1000) / 1000 >= st.d('smithOrderChance')) return null;
    final maxTier = 1 + smithLv ~/ 5;
    final ingots = [
      for (final b in kBiomeOres.values)
        if (b.tier <= maxTier) b.ingot
    ];
    if (ingots.isEmpty) return null;
    final lo = st.i('smithOrderMin');
    final hi = math.max(lo, st.i('smithOrderMax'));
    return (ingots[(h ~/ 1000) % ingots.length], lo + (h ~/ 7) % (hi - lo + 1));
  }

  // ---------------- forged weapon orders (mining_smithing.md § 2.2) ----

  static const forgeOrderPrefix = 'wpn:';

  static bool isForgeOrder(String id) => id.startsWith(forgeOrderPrefix);

  /// `wpn:<type>:<minIl>` → (weapon type, min item level), or `null`.
  static (String, int)? parseForgeOrder(String id) {
    if (!isForgeOrder(id)) return null;
    final rest = id.substring(forgeOrderPrefix.length);
    final i = rest.lastIndexOf(':');
    if (i <= 0) return null;
    final il = int.tryParse(rest.substring(i + 1));
    return il == null ? null : (rest.substring(0, i), il);
  }

  static String forgeOrderId(String type, int minIl) =>
      '$forgeOrderPrefix$type:$minIl';

  /// Weapon types of the catalog, sorted (stable for the daily roll).
  static List<String> forgeTypes() =>
      ({for (final w in kWeapons.values) w.type}.toList()..sort());

  /// The forged weapon order of [npc] on [day] with the room's best
  /// Smithing level [smithLv]: (order id, min rarity index), or `null`
  /// (deterministic by day; from `forgeOrderLevel`, chance
  /// `forgeOrderChance`, rarity up to what the smith forges capped at
  /// `forgeOrderMaxRarity`, item level from an ingot tier ≤ 1 + lv / 5).
  static (String, int)? forgeOrder(String npc, int day, int smithLv) {
    final st = MiningRules.t;
    if (smithLv <= 0 || smithLv < st.i('forgeOrderLevel')) return null;
    final h = (day * 4483 + npc.codeUnits.fold<int>(0, (a, c) => a * 13 + c))
        .abs();
    if ((h % 1000) / 1000 >= st.d('forgeOrderChance')) return null;
    final types = forgeTypes();
    if (types.isEmpty) return null;
    final maxQ = math.min(SmithCraftRules.maxRarity(smithLv).index,
        st.i('forgeOrderMaxRarity').clamp(0, Rarity.values.length - 1));
    final q = (h ~/ 7) % (maxQ + 1);
    final tier = 1 + (h ~/ 13) % (1 + smithLv ~/ 5);
    final il = math.max(1, st.i('ingotIlPerTier') * (tier - 1));
    return (forgeOrderId(types[(h ~/ 1000) % types.length], il), q);
  }

  /// Gold value of a forged weapon order [id] at its min rarity [q]
  /// (the forged sell price of that rarity × `forgeOrderPay`).
  static int forgeOrderValue(String id, [int q = 0]) {
    final o = parseForgeOrder(id);
    if (o == null) return 0;
    final st = MiningRules.t;
    final r = Rarity.values[q.clamp(0, Rarity.values.length - 1)];
    final mult = st.d('forgedSellMult') + st.d('forgedSellPerRarity') * q;
    return (CraftRules.itemValue(o.$2) *
            CraftRules.sellFraction(r) *
            mult *
            st.d('forgeOrderPay'))
        .round();
  }

  /// Forged weapons of [p] that fill [id] at min rarity [q]: forged at
  /// the HERRERÍA, of the type, rarity and item level asked; never the
  /// equipped one.
  static List<ItemInstance> forgeOrderMatches(
      PlayerProfile p, String id, int q) {
    final o = parseForgeOrder(id);
    if (o == null) return const [];
    return [
      for (final i in p.items)
        if (i.uid.startsWith(CraftRules.forgedPrefix) &&
            i.uid != p.equippedUid &&
            kWeapons[i.baseId]?.type == o.$1 &&
            i.rarity.index >= q &&
            i.itemLevel >= o.$2)
          i
    ];
  }

  /// Smithing XP for delivering a forged weapon order at rarity [q].
  static int forgeOrderXp(int q) =>
      MiningRules.t.i('forgeOrderXp') * (q + 1);

  /// The meal order of [npc] on [day] with the room's best Cultivo level
  /// [farmLv]: (recipe, count, min quality), or `null` (deterministic by
  /// day; farming.md § 19.1).
  static (String, int, int)? mealOrder(String npc, int day, int farmLv) {
    if (farmLv < t.i('mealOrderLevel')) return null;
    final h = (day * 6007 + npc.codeUnits.fold<int>(0, (a, c) => a * 17 + c))
        .abs();
    if ((h % 1000) / 1000 >= t.d('mealOrderChance')) return null;
    final maxR = (farmLv ~/ math.max(1, t.i('orderRarityLevels')))
        .clamp(0, FishRarity.values.length - 1);
    final meals = [
      // Animal recipes stay out of the orders (animals.md § 8): a resident
      // never asks for what the town may not have built.
      for (final m in kMeals.values)
        if (m.rarity.index <= maxR && m.goods.isEmpty) m.id
    ];
    if (meals.isEmpty) return null;
    final lo = math.max(1, t.i('mealOrderMin'));
    final hi = math.max(lo, t.i('mealOrderMax'));
    final q = farmLv >= t.i('orderQualityLevel') && (h ~/ 7) % 3 == 0
        ? CropQuality.raro.index
        : 0;
    return (
      meals[(h ~/ 1000) % meals.length],
      lo + (h ~/ 11) % (hi - lo + 1),
      q
    );
  }

  /// Raw value of one [m]: the sell price of its crops and fish.
  static int mealRawValue(MealDef m) {
    var v = 0;
    for (final e in m.crops.entries) {
      v += (kCrops[e.key]?.price ?? 10) * e.value;
    }
    for (final e in m.fish.entries) {
      v += (kFish[e.key]?.price ?? 10) * e.value;
    }
    for (final e in m.goods.entries) {
      v += (kAnimalProducts[e.key]?.price ?? 10) * e.value;
    }
    return v;
  }

  /// Tamaño mínimo (cm) de un pescado pedido con [q] (1..3), o 0: un
  /// cuarto, la mitad o tres cuartos del rango de la especie.
  static int orderCm(String item, int q) {
    final d = kFish[item];
    if (d == null || q <= 0) return 0;
    return d.minCm + ((d.maxCm - d.minCm) * q / 4).round();
  }

  /// Cuántos tiene [p] de [item] con calidad ≥ [q]. Pescados con tamaño:
  /// la bolsa no guarda tamaños, así que vale el récord del bestiario
  /// (fishing.md § 10): con uno así de grande pescado, cuentan los que
  /// tenga de esa especie.
  static int orderHave(PlayerProfile p, String item, int q) {
    if (isForgeOrder(item)) return forgeOrderMatches(p, item, q).length;
    if (kSmithMaterials.containsKey(item)) return p.life.ore(item);
    if (kMeals.containsKey(item)) {
      var n = 0;
      for (final e in p.life.farm.meals.entries) {
        final m = parseMealKey(e.key);
        if (m != null && m.$1.id == item && m.$2.index >= q) n += e.value;
      }
      return n;
    }
    if (kFish.containsKey(item)) {
      final cm = orderCm(item, q);
      if (cm > 0 && (p.life.log[item] ?? 0) < cm) return 0;
      return p.life.count(item);
    }
    var n = 0;
    for (final e in p.life.farm.crops.entries) {
      final c = parseCropKey(e.key);
      if (c != null && c.$1.id == item && c.$2.index >= q) n += e.value;
    }
    return n;
  }

  /// Recompensa de la orden de [r]: XP de personaje (antes del tope
  /// diario), oro, relación y si da un punto de árbol.
  static ({int xp, int gold, int rep, bool point}) orderReward(
      ResidentState r) {
    final o = r.order;
    if (o == null) return (xp: 0, gold: 0, rep: 0, point: false);
    final v = isForgeOrder(o)
        ? forgeOrderValue(o, r.orderQ) * r.orderN
        : unitValue(o) * r.orderN * (1 + r.orderQ);
    final every = math.max(1, t.i('orderSkillEvery'));
    return (
      xp: (v * t.d('orderXpPerValue')).round(),
      gold: (v * t.d('orderGoldPerValue')).round(),
      rep: t.i('orderRep'),
      point: (r.orders + 1) % every == 0,
    );
  }

  /// Entrega la orden de [npc]. [xpLeft]: lo que le queda a [p] del tope
  /// diario de XP por órdenes. Devuelve perfil (con oro, punto de árbol;
  /// la XP la suma el motor), pueblo y la XP a dar. [pick]: uid of the
  /// forged weapon to hand over (a weapon order; else the first match).
  static (PlayerProfile, TownState, int)? deliverOrder(
      PlayerProfile p, TownState s, String npc, int xpLeft,
      {String? pick}) {
    final r = s.resident(npc);
    final o = r.order;
    if (o == null || orderHave(p, o, r.orderQ) < r.orderN) return null;
    PlayerProfile? prof;
    if (isForgeOrder(o)) {
      final m = forgeOrderMatches(p, o, r.orderQ);
      final w = pick == null
          ? m.first
          : m.where((i) => i.uid == pick).firstOrNull;
      if (w == null) return null;
      prof = InventoryRules.removeItem(p, w.uid);
    } else if (kSmithMaterials.containsKey(o)) {
      prof = MiningRules.give(p, {o: -r.orderN});
    } else if (kMeals.containsKey(o)) {
      final meals = {...p.life.farm.meals};
      var left = r.orderN;
      for (final q in CropQuality.values) {
        if (q.index < r.orderQ || left <= 0) continue;
        final k = mealKey(o, q);
        final use = math.min(meals[k] ?? 0, left);
        if (use <= 0) continue;
        left -= use;
        meals[k] = meals[k]! - use;
        if (meals[k]! <= 0) meals.remove(k);
      }
      prof = p.copyWith(
          life: p.life.copyWith(farm: p.life.farm.copyWith(meals: meals)));
    } else if (kFish.containsKey(o)) {
      prof = takeFish(p, o, r.orderN);
    } else {
      final crops = {...p.life.farm.crops};
      var left = r.orderN;
      for (final q in CropQuality.values) {
        if (q.index < r.orderQ || left <= 0) continue;
        final k = cropKey(o, q);
        final use = math.min(crops[k] ?? 0, left);
        if (use <= 0) continue;
        left -= use;
        crops[k] = crops[k]! - use;
        if (crops[k]! <= 0) crops.remove(k);
      }
      prof = p.copyWith(
          life: p.life.copyWith(farm: p.life.farm.copyWith(crops: crops)));
    }
    if (prof == null) return null;
    final w = orderReward(r);
    prof = prof.copyWith(
        credits: prof.credits + w.gold,
        treeBonus: prof.treeBonus + (w.point ? 1 : 0));
    final day = math.max(1, s.sky.day);
    return (
      prof,
      s.withResident(r.copyWith(
          clearOrder: true,
          orderDay: day,
          orders: r.orders + 1,
          rep: r.rep + w.rep)),
      math.min(w.xp, math.max(0, xpLeft)),
    );
  }

  // ---------------- comercio ----------------

  /// Semillas que vende [n] (§ 9.1) con su beneficio en el nivel [tier]:
  /// la común siempre; la rara en su bioma ([home]) o desde
  /// `resStockRare`; la legendaria del bioma desde `resStockLegend` (al
  /// triple de la rara).
  static Map<String, int> stock(BiomeNpcDef n, int tier, {bool home = false}) {
    final lay = biomeLayout(n.biome);
    final keys = n.seeds.keys.toList();
    final out = <String, int>{};
    if (keys.isNotEmpty) out[keys.first] = n.seeds[keys.first]!;
    if (keys.length > 1 && (home || tier >= t.i('resStockRare'))) {
      out[keys[1]] = n.seeds[keys[1]]!;
    }
    final legend =
        lay?.seeds.keys.where((k) => !n.seeds.containsKey(k)).firstOrNull;
    if (legend != null && tier >= t.i('resStockLegend')) {
      out[legend] = n.seeds.values.fold<int>(0, math.max) * 3;
    }
    for (final w in n.wares) {
      if (!(tier >= w.tier || (home && w.home))) continue;
      final p = warePrice(w.id);
      if (p > 0) out[w.id] = p;
    }
    return out;
  }

  /// Resident price of a trade good (§ 9.1.1): mine supplies and tools at
  /// the trader's price; materials at the trader's buying price times
  /// `resWareMarkup`.
  static int warePrice(String id) {
    final d = kSmithMaterials[id];
    if (d == null) return 0;
    if (d.kind == SmithMatKind.supply || d.kind == SmithMatKind.tool) {
      return MiningRules.price(id);
    }
    return (SmithCraftRules.sellPrice(id) * t.d('resWareMarkup')).ceil();
  }

  /// [p] after buying [n] of the trade good [id] at [price] each, into
  /// `life.ores`; `null` if it is not a ware, gold is short or the stack
  /// would overflow `stackCap`.
  static PlayerProfile? buyWare(
      PlayerProfile p, String id, int n, int? price) {
    if (!kSmithMaterials.containsKey(id) || price == null || price <= 0) {
      return null;
    }
    if (n <= 0 || p.credits < price * n) return null;
    if (p.life.ore(id) + n > math.max(1, MiningRules.t.i('stackCap'))) {
      return null;
    }
    return MiningRules.give(p, {id: n})
        .copyWith(credits: p.credits - price * n);
  }

  /// Precio de la semilla [crop] en el pueblo [s] (la vende algún
  /// habitante con casa), o `null`.
  static int? townSeedPrice(TownState s, String crop) {
    for (final n in living(s)) {
      final tr = tier(s.resident(n.id));
      if (tr < 0) continue;
      if (stock(n, tr)[crop] case final p?) return p;
    }
    return null;
  }

  // ---------------- en el pueblo ----------------

  /// Dónde está [npc] en el mapa (px) en el segundo [time] de la sala: de
  /// día camina frente a su casa, ida y vuelta; de noche está adentro
  /// (`null`). Igual en todos (sale del reloj de la sala).
  static (double, double)? position(TownState s, String npc, double time,
      {required bool night}) {
    if (!s.resident(npc).invited) return null;
    final h = s.houseOf(npc);
    // Sin casa: da vueltas por la plaza de la fuente, de día y de noche.
    if (h == null) return _plaza(s, npc, time);
    // De noche entra a su casa (no se ve), salvo que salga (§ 10.1.1):
    // entonces se queda cerca del lugar de su motivo.
    if (night) {
      final o = nightOuting(s, npc);
      if (o == null) return null;
      return _nightSpot(s, npc, o, time);
    }
    final (ox, oy) = s.origin;
    final b = h.bounds;
    final span = (b.w + 1) * 16.0;
    final seed = npc.codeUnits.fold<int>(0, (a, c) => a + c) % 7;
    final k = (time / 6 + seed) % 2;
    final f = k < 1 ? k : 2 - k;
    final x = (b.x + ox) * 16.0 - 8 + span * f;
    final y = (b.bottom + oy) * 16.0 + 8;
    return (x, y);
  }

  /// Centro (px) del lugar al que va [o]: el lugar del pueblo, la HUERTA
  /// más cercana a la casa de [npc] o, si no hay, la fuente rúnica.
  static (double, double) nightTarget(TownState s, String npc, NightOuting o) {
    final (ox, oy) = s.origin;
    if (o.build case final kind?) {
      final h = s.houseOf(npc)?.bounds;
      TownBuild? best;
      var bd = double.infinity;
      for (final b in s.builds) {
        if (b.kind != kind) continue;
        final d = h == null
            ? 0.0
            : ((b.bounds.x - h.x).abs() + (b.bounds.y - h.y).abs())
                .toDouble();
        if (d < bd) (bd, best) = (d, b);
      }
      if (best != null) {
        final r = best.bounds;
        return ((r.x + ox + r.w / 2) * 16.0, (r.bottom + oy) * 16.0 + 8);
      }
    }
    final spot = o.spot ?? TownSpot.fountain;
    final l = TownPlan.landmarksOf(s).where((l) => l.spot == spot).firstOrNull ??
        TownPlan.landmarkOf(s, TownSpot.fountain);
    return ((l.x + ox + l.w / 2) * 16.0, (l.y + oy + l.h) * 16.0 + 8);
  }

  /// De noche, fuera: va y viene despacio frente a su lugar (± 12 px).
  static (double, double) _nightSpot(
      TownState s, String npc, NightOuting o, double time) {
    final (cx, cy) = nightTarget(s, npc, o);
    final seed = npc.codeUnits.fold<int>(0, (a, c) => a + c) % 7;
    final k = (time / 8 + seed) % 2;
    final f = k < 1 ? k : 2 - k;
    return (cx - 12 + 24 * f, cy);
  }

  /// Paseo de quien todavía no tiene casa: un círculo alrededor de la
  /// fuente rúnica (dentro de la plaza, siempre despejada).
  static (double, double) _plaza(TownState s, String npc, double time) {
    final f = TownPlan.landmarkOf(s, TownSpot.fountain);
    final (ox, oy) = s.origin;
    final cx = (f.x + ox + f.w / 2) * 16.0, cy = (f.y + oy + f.h / 2) * 16.0;
    final seed = npc.codeUnits.fold<int>(0, (a, c) => a + c) % 7;
    final a = time * 0.15 + seed;
    return (cx + 40 * math.cos(a), cy + 40 * math.sin(a));
  }
}
