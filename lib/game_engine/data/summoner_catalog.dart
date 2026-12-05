import '../models/attributes.dart';
import '../models/elements.dart';
import '../models/item.dart';
import '../models/passive_mechanic.dart';
import '../models/skill.dart';
import '../models/status.dart';
import '../models/weapon.dart';

// Invocador de la Maga v0.8.1 (docs/specs/summoner.md): invocaciones
// (aliados de la IA en la línea de tiempo), sus habilidades, los tomos
// que las dan, la ULT del Libro de los Cuatro y las mecánicas del
// cluster "Invocador" del árbol. Datos puros: las reglas están en
// rules/summon_rules.dart y el motor en rules/battle_engine_summons.dart.

/// Las 6 invocaciones.
enum SummonKind { fuego, agua, electro, hielo, golem, espiritu }

/// Qué hace en su turno (IA por tipo, § 3 del spec).
enum SummonRole {
  /// Pega a un enemigo (prefiere el que reacciona con su elemento).
  elemental,

  /// Provoca (atrae golpes), escuda al aliado más herido y pega flojo.
  golem,

  /// Cura al aliado más herido o marca a un enemigo.
  espiritu,
}

class SummonDef {
  const SummonDef({
    required this.kind,
    required this.name,
    required this.role,
    required this.element,
    required this.hp,
    required this.atk,
    required this.speed,
    this.status,
  });
  final SummonKind kind;
  final String name;
  final SummonRole role;
  final GameElement element;

  /// Multiplicadores sobre la base (§ 2 del spec).
  final double hp, atk, speed;

  /// Estado que deja cada golpe.
  final StatusApplication? status;
}

const Map<SummonKind, SummonDef> kSummons = {
  SummonKind.fuego: SummonDef(kind: SummonKind.fuego, name: 'Elemental de Fuego', role: SummonRole.elemental, element: GameElement.fuego, hp: 0.8, atk: 0.9, speed: 1.0, status: StatusApplication(StatusKind.burn, 2)),
  SummonKind.agua: SummonDef(kind: SummonKind.agua, name: 'Elemental de Agua', role: SummonRole.elemental, element: GameElement.agua, hp: 0.9, atk: 0.7, speed: 1.0, status: StatusApplication(StatusKind.wet, 1)),
  SummonKind.electro: SummonDef(kind: SummonKind.electro, name: 'Elemental de Electro', role: SummonRole.elemental, element: GameElement.electro, hp: 0.7, atk: 0.8, speed: 1.2, status: StatusApplication(StatusKind.charged, 1)),
  SummonKind.hielo: SummonDef(kind: SummonKind.hielo, name: 'Elemental de Hielo', role: SummonRole.elemental, element: GameElement.hielo, hp: 0.9, atk: 0.7, speed: 0.9, status: StatusApplication(StatusKind.freeze, 1)),
  SummonKind.golem: SummonDef(kind: SummonKind.golem, name: 'Gólem', role: SummonRole.golem, element: GameElement.fisico, hp: 2.2, atk: 0.5, speed: 0.8),
  SummonKind.espiritu: SummonDef(kind: SummonKind.espiritu, name: 'Espíritu', role: SummonRole.espiritu, element: GameElement.sagrado, hp: 0.8, atk: 0.4, speed: 1.1),
};

// ---------------- números (summoner.md § 2) ----------------

/// Máximo de invocaciones activas por invocador (Legión: 6).
const kSummonMax = 4;
const kSummonMaxLegion = 6;

/// Turnos propios que dura una invocación.
const kSummonTurns = 4;

/// Bono de stats de las invocaciones por rareza del tomo.
const Map<Rarity, double> kSummonRarityBonus = {
  Rarity.comun: 0,
  Rarity.magico: 0.05,
  Rarity.raro: 0.10,
  Rarity.epico: 0.15,
  Rarity.legendario: 0.25,
};

/// Bono por nivel de forja "Poder" del arma.
const kSummonForgePerPow = 0.04;

/// Gólem: escudo (MAG × esto) al aliado más herido; probabilidad de
/// atraer un golpe enemigo de un solo objetivo.
const kGolemShield = 0.8;
const kGolemTaunt = 0.5;

/// Sin Gólem: cada invocación atrae un golpe con esta probabilidad (tope
/// 40%).
const kSummonDrawChance = 0.12;

/// Espíritu: cura MAG × esto si alguien está debajo del 80%; si no,
/// Marca (+12% daño recibido, 2 turnos).
const kSpiritHeal = 0.9;
const kSpiritMark = 0.12;

/// Sacrificio: MAG × esto con el elemento de la invocación a todos.
const kSacrificePower = 1.6;

/// Portal de los Cuatro: golpe inmediato × 1.5 y, al terminar, cada
/// elemental detona MAG × 0.8 de su elemento a todos.
const kPortalStrike = 1.5;
const kPortalBurst = 0.8;

/// Pacto: −2,5% de vida máx. por invocación al empezar tu turno
/// (v0.49.79; antes 5%).
const kPactCost = 0.025;

/// Legión: cada invocación −20% de stats (v0.49.79; antes 30%).
const kLegionPenalty = 0.20;

/// Vida de una invocación: MAG × esto (+ nivel × 6 + 15% de la vida
/// máx. del invocador), por su multiplicador y la escala (v0.49.79;
/// antes 1.5).
const kSummonHpPerMagic = 2.2;

/// Fracción de los bonos de daño del invocador (pasivas de daño, buffs,
/// Aura y bono de reacción) que heredan los golpes de sus invocaciones.
const kSummonInheritDamage = 0.5;

/// Fracción de la defensa del invocador que tiene cada invocación.
const kSummonInheritDefense = 0.5;

/// Duelos: los golpes de las invocaciones al duelista rival hacen esta
/// fracción (summoner.md § 8: sin esto el Invocador era la Maga más
/// fuerte en duelo).
const kSummonDuelDamage = 0.4;

/// Duelos: fracción propia de algunos tomos, en lugar de
/// [kSummonDuelDamage] (summoner.md § 9.6). En duelo todos pelean al
/// mismo nivel, así que la curva del Invocador se ajusta por el tomo que
/// lleva: más con el Grimorio de Aprendiz y el Tomo del Invocador
/// (temprano), menos con los tomos de nivel 30 en adelante.
const Map<String, double> kSummonDuelDamageByWeapon = {
  'grimorio_aprendiz': 0.7,
  'tomo_invocador': 0.45,
  'codice_enjambre': 0.15,
  'libro_cuatro': 0.35,
};

/// Fracción del daño de invocaciones al duelista rival para quien lleva
/// el arma [weaponId].
double summonDuelDamage(String? weaponId) =>
    kSummonDuelDamageByWeapon[weaponId] ?? kSummonDuelDamage;

/// Duelos: probabilidad de que el golpe de una invocación deje su estado
/// en el duelista rival.
const kSummonDuelStatusChance = 0.1;

/// Duelos: el escudo del Gólem al duelista es esta fracción.
const kSummonDuelShield = 0.5;

// ---------------- recorrido desde nivel 1 (summoner.md § 9) ----------------

/// Base inicial del Invocador (4.ª opción de la Maga al crear).
const kSummonerStarterWeapon = 'grimorio_aprendiz';

/// Vínculo Protector: el escudo del Gólem es esta fracción más grande.
const kGolemGuardShield = 0.25;

/// Resonancia Elemental en duelos: probabilidad de que el estado del otro
/// elemental entre en el duelista rival.
const kResonanceDuelChance = 0.25;

/// Habilidad que da cada nodo de Senda (hito del nivel 10).
const Map<String, String> kSummonerNodeSkill = {
  'sendaEspiritu': 'invEspiritu',
  'sendaSacrificio': 'sacrificio',
};

// ---------------- habilidades ----------------

const _sup = SkillKind.support;

/// Habilidades del Invocador, por id (se suman a `kSkills`).
const Map<String, SkillDef> kSummonerSkills = {
  'invFuego': SkillDef(id: 'invFuego', name: 'Invocar Elemental de Fuego', mp: 6, kind: _sup),
  'invAgua': SkillDef(id: 'invAgua', name: 'Invocar Elemental de Agua', mp: 6, kind: _sup),
  'invElectro': SkillDef(id: 'invElectro', name: 'Invocar Elemental de Electro', mp: 6, kind: _sup),
  'invHielo': SkillDef(id: 'invHielo', name: 'Invocar Elemental de Hielo', mp: 6, kind: _sup),
  'invGolem': SkillDef(id: 'invGolem', name: 'Invocar Gólem', mp: 8, kind: _sup),
  'invEspiritu': SkillDef(id: 'invEspiritu', name: 'Invocar Espíritu', mp: 7, kind: _sup),
  'sacrificio': SkillDef(id: 'sacrificio', name: 'Sacrificio', mp: 4, kind: _sup),
  'enjambre': SkillDef(id: 'enjambre', name: 'Llamado del Enjambre', mp: 14, kind: _sup),
  'comandar': SkillDef(id: 'comandar', name: 'Comandar', mp: 5, kind: _sup),
};

/// La invocación de cada habilidad de invocar.
const Map<String, SummonKind> kSummonSkillKind = {
  'invFuego': SummonKind.fuego,
  'invAgua': SummonKind.agua,
  'invElectro': SummonKind.electro,
  'invHielo': SummonKind.hielo,
  'invGolem': SummonKind.golem,
  'invEspiritu': SummonKind.espiritu,
};

/// Los 4 elementales (Enjambre y Portal).
const kElementalSummons = [
  SummonKind.fuego,
  SummonKind.agua,
  SummonKind.electro,
  SummonKind.hielo,
];

/// ULT del Libro de los Cuatro.
const kPortalUltimate = SkillDef(id: 'ult_portal', name: 'Portal de los Cuatro', kind: _sup);

/// Las 3 ULT del Invocador: ULT de arma de los tomos (summoner.md § 7).
/// Ids estables: también las puede dar un mod "ULT: X" de arma.
const kAvatarUltimate = SkillDef(id: 'ult_avatar', name: 'Avatar del Pacto', kind: _sup);
const kMareaUltimate = SkillDef(id: 'ult_marea', name: 'Marea de Espíritus', kind: _sup);
const Map<String, SkillDef> kSummonerUltimates = {
  'ult_portal': kPortalUltimate,
  'ult_avatar': kAvatarUltimate,
  'ult_marea': kMareaUltimate,
};

/// Avatar del Pacto: dura 3 turnos; +15% de daño por invocación
/// absorbida y sus estados en cada golpe.
const kAvatarTurns = 3;
const kAvatarPower = 0.15;

/// Marea de Espíritus: escudo al grupo (15% de tu vida máx.) y las
/// invocaciones provocan 2 golpes.
const kMareaShield = 0.15;
const kMareaTaunt = 2;

/// ULT propia de cada tomo (reemplaza a la del tipo `tomo`).
const Map<String, String> kWeaponUltOf = {
  'libro_cuatro': 'ult_portal',
  'codice_enjambre': 'ult_marea',
  'tomo_pacto': 'ult_avatar',
};

/// Solo armas de lanzador (báculo, varita, tomo) las reciben por fusión.
const Map<String, SkillDelivery> kSummonerSkillDelivery = {
  'invFuego': SkillDelivery.caster,
  'invAgua': SkillDelivery.caster,
  'invElectro': SkillDelivery.caster,
  'invHielo': SkillDelivery.caster,
  'invGolem': SkillDelivery.caster,
  'invEspiritu': SkillDelivery.caster,
  'sacrificio': SkillDelivery.caster,
  'enjambre': SkillDelivery.caster,
  'comandar': SkillDelivery.caster,
};

/// Elemento de cada habilidad (para `kSkillElement`).
const Map<String, GameElement> kSummonerSkillElement = {
  'invFuego': GameElement.fuego,
  'invAgua': GameElement.agua,
  'invElectro': GameElement.electro,
  'invHielo': GameElement.hielo,
  'invGolem': GameElement.fisico,
  'invEspiritu': GameElement.sagrado,
  'sacrificio': GameElement.fisico,
  'enjambre': GameElement.fisico,
  'comandar': GameElement.fisico,
  'ult_portal': GameElement.fisico,
  'ult_avatar': GameElement.fisico,
  'ult_marea': GameElement.fisico,
};

/// Se ven y suenan como una existente (como `kSkillLooks`).
const Map<String, String> kSummonerSkillLooks = {
  'invFuego': 'llamarada',
  'invAgua': 'niebla',
  'invElectro': 'descarga',
  'invHielo': 'ventisca',
  'invGolem': 'fortaleza',
  'invEspiritu': 'bendicion',
  'sacrificio': 'infierno',
  'enjambre': 'chispa',
  'comandar': 'prisa',
};

// ---------------- tomos (loot.md § 8) ----------------

const _esp = Attribute.esp;
const _fue = Attribute.fue;

const Map<String, WeaponDef> kSummonerWeapons = {
  'tomo_invocador': WeaponDef(id: 'tomo_invocador', name: 'Tomo del Invocador', classId: 'maga', type: 'tomo', tier: 2, level: 6, price: 1100, weight: 0.4,
      requirements: {_esp: 18}, atk: PowerFormula(base: 4, coefficients: {_fue: 0.3}), mag: PowerFormula(base: 12, coefficients: {_esp: 0.8}),
      skillIds: ['invFuego', 'invGolem', 'sacrificio'], implicit: [ItemMod(ModStat.summonDamage, 6)]),
  'grimorio_mareas_vivas': WeaponDef(id: 'grimorio_mareas_vivas', name: 'Grimorio de las Mareas Vivas', classId: 'maga', type: 'tomo', tier: 3, level: 18, price: 3000, weight: 0.4,
      requirements: {_esp: 27}, atk: PowerFormula(base: 5, coefficients: {_fue: 0.3}), mag: PowerFormula(base: 22, coefficients: {_esp: 0.9}),
      skillIds: ['invAgua', 'invHielo', 'comandar'], implicit: [ItemMod(ModStat.summonDamage, 10)]),
  'codice_enjambre': WeaponDef(id: 'codice_enjambre', name: 'Códice del Enjambre', classId: 'maga', type: 'tomo', tier: 3, level: 30, price: 6600, weight: 0.4,
      requirements: {_esp: 40}, atk: PowerFormula(base: 6, coefficients: {_fue: 0.3}), mag: PowerFormula(base: 36, coefficients: {_esp: 1.04}),
      skillIds: ['invElectro', 'enjambre', 'sacrificio'], implicit: [ItemMod(ModStat.summonTurns, 1)]),
  'libro_cuatro': WeaponDef(id: 'libro_cuatro', name: 'Libro de los Cuatro', classId: 'maga', type: 'tomo', tier: 3, level: 44, price: 12000, weight: 0.5,
      requirements: {_esp: 54}, atk: PowerFormula(base: 7, coefficients: {_fue: 0.3}), mag: PowerFormula(base: 46, coefficients: {_esp: 1.15}),
      skillIds: ['invEspiritu', 'enjambre', 'comandar'], implicit: [ItemMod(ModStat.summonDamage, 15)]),
  'tomo_pacto': WeaponDef(id: 'tomo_pacto', name: 'Tomo del Pacto', classId: 'maga', type: 'tomo', tier: 3, level: 36, price: 8800, weight: 0.4,
      requirements: {_esp: 46}, atk: PowerFormula(base: 6, coefficients: {_fue: 0.3}), mag: PowerFormula(base: 40, coefficients: {_esp: 1.08}),
      skillIds: ['invFuego', 'invHielo', 'sacrificio'], implicit: [ItemMod(ModStat.summonTurns, 1)]),
};

// ---------------- árbol: cluster Invocador (summoner.md § 5) ----------------

/// Qué modifica cada mecánica del cluster (las lee el motor de
/// invocaciones; el resto del motor las ignora).
enum SummonMod {
  /// +fracción de vida y daño de tus invocaciones.
  stats,

  /// +fracción de daño solo de los 4 elementales.
  elementalDamage,

  /// +fracción del escudo del Gólem.
  golemShield,

  /// Heredan esta fracción de tu crítico.
  critInherit,

  /// Al morir explotan: MAG × valor de su elemento a todos.
  deathBurst,

  /// Sacrificio deja el estado de la invocación en todos.
  sacrificeStatus,

  /// +ULT al invocar.
  invokeUlt,

  /// +turnos de duración.
  turns,

  /// +fracción de daño propio por invocación activa.
  danceDamage,

  /// +fracción de daño por enemigo que matan (tope 5 muertes).
  killGrowth,

  /// Legión: máx. 6, −20% de stats.
  legion,

  /// Pacto: duran para siempre; −2,5% de vida por invocación por turno.
  pact,

  /// Vínculo Protector: escudo del Gólem +[kGolemGuardShield] y, al
  /// irse el Gólem, cura MAG × valor a tu grupo.
  golemGuard,

  /// Senda: da una habilidad ([kSummonerNodeSkill]).
  grantSkill,

  /// Resonancia Elemental: con otro elemental tuyo de otro elemento
  /// activo, el golpe deja antes su estado y detona la reacción
  /// (probabilidad = valor).
  resonance,
}

const _sm = ProcEffectKind.summon;
const _al = ProcTrigger.always;

PassiveMechanic _m(String id, String name, double v, String text) =>
    PassiveMechanic(
        id: id,
        name: name,
        trigger: _al,
        effects: [ProcEffect(_sm, value: v)],
        description: text);

/// Mecánicas del cluster (chicos con el id de su nodo, notables y las
/// 2 keystones), en el orden de [kSummonerTreeNodes].
final List<PassiveMechanic> kSummonerTreeMechanics = [
  _m('invocador_s1', 'Vínculo', 0.10, 'Tus invocaciones tienen +10% de vida y daño.'),
  _m('invocador_s2', 'Chispa Elemental', 0.08, 'Tus elementales (Fuego, Agua, Electro, Hielo) hacen +8% de daño.'),
  _m('invocador_s4', 'Piedra Viva', 0.15, 'El escudo de tu Gólem es 15% más grande.'),
  _m('invocador_s6', 'Conjuro Amplio', 0.10, 'Tus invocaciones tienen +10% de vida y daño.'),
  _m('herenciaArcana', 'Herencia Arcana', 0.30, 'Tus invocaciones heredan el 30% de tu probabilidad de crítico.'),
  _m('ofrendaVolatil', 'Ofrenda Volátil', 0.8, 'Al morir (o sacrificarse), una invocación explota con su elemento: MAG × 0.8 a todos los enemigos (puede detonar reacciones).'),
  _m('sacrificioRitual', 'Sacrificio Ritual', 1, 'Sacrificio deja además el estado de la invocación en todos los enemigos.'),
  _m('llamadoResonante', 'Llamado Resonante', 10, 'Invocar te da +10 de carga de ULT.'),
  _m('festinArcano', 'Festín Arcano', 0.10, 'Tus invocaciones ganan +10% de daño por cada enemigo que matan (hasta +50%).'),
  _m('pactoDuradero', 'Pacto Duradero', 2, 'Tus invocaciones duran 2 turnos más.'),
  _m('coroEcos', 'Coro de Ecos', 0.05, 'Por cada invocación activa hacés +5% de daño.'),
  _m('legion', 'Legión', 0.20, 'Hasta 6 invocaciones a la vez, pero cada una tiene −20% de vida y daño.'),
  _m('llamadoAprendiz', 'Llamado del Aprendiz', 0.05, 'Tus invocaciones tienen +5% de vida y daño.'),
  for (var i = 1; i <= 10; i++)
    _m('lazoEco$i', 'Lazo de Eco', 0.01, 'Tus invocaciones tienen +1% de vida y daño.'),
  _m('vinculoBatalla', 'Vínculo de Batalla', 0.15, 'Tus elementales (Fuego, Agua, Electro, Hielo) hacen +15% de daño.'),
  _m('vinculoProtector', 'Vínculo Protector', 0.5, 'El escudo de tu Gólem es 25% más grande y, al irse, el Gólem cura MAG × 0.5 a tu grupo.'),
  _m('sendaEspiritu', 'Senda del Espíritu', 1, 'Aprendés Invocar Espíritu (con cualquier arma).'),
  _m('sendaSacrificio', 'Senda del Sacrificio', 1, 'Aprendés Sacrificio (con cualquier arma).'),
  _m('resonanciaElemental', 'Resonancia Elemental', 0.35, 'Si tenés dos elementales de distinto elemento activos, cada golpe de uno tiene 35% de dejar antes el estado del otro y detonar su reacción.'),
  _m('pacto', 'Pacto Eterno', 0.025, 'Tus invocaciones duran hasta que caen, pero al empezar tu turno perdés 2,5% de tu vida máx. por cada una (nunca te deja en menos de 1).'),
];

/// Modificador de cada mecánica del cluster.
final Map<String, SummonMod> kSummonerModOf = {
  'invocador_s1': SummonMod.stats,
  'invocador_s2': SummonMod.elementalDamage,
  'invocador_s4': SummonMod.golemShield,
  'invocador_s6': SummonMod.stats,
  'herenciaArcana': SummonMod.critInherit,
  'ofrendaVolatil': SummonMod.deathBurst,
  'sacrificioRitual': SummonMod.sacrificeStatus,
  'llamadoResonante': SummonMod.invokeUlt,
  'festinArcano': SummonMod.killGrowth,
  'pactoDuradero': SummonMod.turns,
  'coroEcos': SummonMod.danceDamage,
  'legion': SummonMod.legion,
  'pacto': SummonMod.pact,
  'llamadoAprendiz': SummonMod.stats,
  for (var i = 1; i <= 10; i++) 'lazoEco$i': SummonMod.stats,
  'vinculoBatalla': SummonMod.elementalDamage,
  'vinculoProtector': SummonMod.golemGuard,
  'sendaEspiritu': SummonMod.grantSkill,
  'sendaSacrificio': SummonMod.grantSkill,
  'resonanciaElemental': SummonMod.resonance,
};

/// Valor de cada mecánica del cluster.
final Map<String, double> kSummonerModValue = {
  for (final m in kSummonerTreeMechanics) m.id: m.effects.first.value,
};

/// Recorrido desde nivel 1 (summoner.md § 9): costo en puntos = nivel
/// mínimo − 1. Entrada `invocador_e1` desde el inicio de la Maga (nivel
/// 2), hito de Vínculo (nivel 5), de Senda (nivel 10) y Resonancia
/// (nivel 15); el resto son Lazos de Eco. Todos notables, en el hueco
/// entre Prisma, Runas y Alquimia.
const List<(String, double, double, String, String)> kSummonerJourneyNodes = [
  ('invocador_e1', 3.75, 1.1, 'n', 'llamadoAprendiz'),
  ('invocador_h1', 11.0, 6.5, 'n', 'lazoEco1'),
  ('invocador_h2', 11.85, 6.5, 'n', 'lazoEco2'),
  ('invocador_v1', 12.7, 6.05, 'n', 'vinculoBatalla'),
  ('invocador_v2', 12.7, 6.95, 'n', 'vinculoProtector'),
  ('invocador_j1', 13.55, 6.5, 'n', 'lazoEco3'),
  ('invocador_j2', 14.4, 6.5, 'n', 'lazoEco4'),
  ('invocador_j3', 14.4, 7.4, 'n', 'lazoEco5'),
  ('invocador_j4', 13.55, 7.4, 'n', 'lazoEco6'),
  ('invocador_sp', 12.7, 7.95, 'n', 'sendaEspiritu'),
  ('invocador_sc', 13.55, 8.3, 'n', 'sendaSacrificio'),
  ('invocador_k1', 12.7, 8.85, 'n', 'lazoEco7'),
  ('invocador_k2', 11.85, 8.4, 'n', 'lazoEco8'),
  ('invocador_k3', 11.0, 8.1, 'n', 'lazoEco9'),
  ('invocador_k4', 10.95, 7.3, 'n', 'lazoEco10'),
  ('invocador_rs', 11.85, 7.5, 'n', 'resonanciaElemental'),
];

const List<(String, String)> kSummonerJourneyLinks = [
  ('s_mag', 'invocador_e1'),
  ('invocador_e1', 'invocador_h1'),
  ('invocador_h1', 'invocador_h2'),
  ('invocador_h2', 'invocador_v1'),
  ('invocador_h2', 'invocador_v2'),
  ('invocador_v1', 'invocador_j1'),
  ('invocador_v2', 'invocador_j1'),
  ('invocador_j1', 'invocador_j2'),
  ('invocador_j2', 'invocador_j3'),
  ('invocador_j3', 'invocador_j4'),
  ('invocador_j4', 'invocador_sp'),
  ('invocador_j4', 'invocador_sc'),
  ('invocador_sp', 'invocador_k1'),
  ('invocador_sc', 'invocador_k1'),
  ('invocador_k1', 'invocador_k2'),
  ('invocador_k2', 'invocador_k3'),
  ('invocador_k3', 'invocador_k4'),
  ('invocador_k4', 'invocador_rs'),
];

/// Hitos del recorrido: se elige uno de cada par (exclusiones del árbol).
const Map<String, String> kSummonerJourneyExclusions = {
  'invocador_v1': 'invocador_v2',
  'invocador_v2': 'invocador_v1',
  'invocador_sp': 'invocador_sc',
  'invocador_sc': 'invocador_sp',
};

/// Nodos del cluster (geometría en unidades de árbol, en el hueco entre
/// Alquimia y el puente Galvánica): id, x, y, tipo (`s`/`n`/`k`) y
/// mecánica. Entrada desde `galvanica_a1`.
const List<(String, double, double, String, String)> kSummonerTreeNodes = [
  ('invocador_s1', 17.4, 7.6, 's', 'invocador_s1'),
  ('invocador_n1', 18.3, 8.2, 'n', 'herenciaArcana'),
  ('invocador_s2', 19.3, 7.6, 's', 'invocador_s2'),
  ('invocador_na', 20.3, 7.9, 'n', 'ofrendaVolatil'),
  ('invocador_nr', 18.0, 9.2, 'n', 'sacrificioRitual'),
  ('invocador_nb', 18.0, 10.2, 'n', 'llamadoResonante'),
  ('invocador_s4', 20.6, 8.9, 's', 'invocador_s4'),
  ('invocador_nk', 18.8, 10.9, 'n', 'festinArcano'),
  ('invocador_nc', 19.9, 10.2, 'n', 'pactoDuradero'),
  ('invocador_s6', 20.6, 11.0, 's', 'invocador_s6'),
  ('invocador_nd', 20.2, 12.0, 'n', 'coroEcos'),
  ('invocador_kl', 19.5, 12.8, 'k', 'legion'),
  ('invocador_kp', 21.0, 12.3, 'k', 'pacto'),
];

const List<(String, String)> kSummonerTreeLinks = [
  ('galvanica_a1', 'invocador_s1'),
  ('invocador_s1', 'invocador_n1'),
  ('invocador_n1', 'invocador_s2'),
  ('invocador_s2', 'invocador_na'),
  ('invocador_n1', 'invocador_nr'),
  ('invocador_nr', 'invocador_nb'),
  ('invocador_na', 'invocador_s4'),
  ('invocador_s4', 'invocador_nc'),
  ('invocador_nb', 'invocador_nk'),
  ('invocador_nk', 'invocador_nc'),
  ('invocador_nc', 'invocador_s6'),
  ('invocador_s6', 'invocador_nd'),
  ('invocador_nd', 'invocador_kl'),
  ('invocador_nd', 'invocador_kp'),
];

/// Stats de afijo que tocan a las invocaciones.
const kSummonModStats = {ModStat.summonDamage, ModStat.summonTurns};

/// La ULT de la base [w]: la propia del tomo (Invocador) o la de su tipo.
SkillDef? weaponBaseUlt(WeaponDef w, Map<String, SkillDef> ultimates) =>
    kSummonerUltimates[kWeaponUltOf[w.id]] ?? ultimates[w.type];
