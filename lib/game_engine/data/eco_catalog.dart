import '../models/atlas.dart';
import '../models/eco.dart';
import '../models/exploration.dart';
import '../models/item.dart';

// Datos de los Ecos y del Atlas (docs/specs/ecos_atlas.md § 2.1 y § 5.3).

/// Modificadores de dificultad de los Ecos, en orden de tirada.
const Map<String, EcoModDef> kEcoMods = {
  'vida': EcoModDef(
      id: 'vida',
      name: 'Enemigos con +X% de vida',
      min: 20,
      max: 40,
      quantity: 8,
      rarity: 4),
  'furia': EcoModDef(
      id: 'furia',
      name: 'Enemigos con +X% de ATQ',
      min: 10,
      max: 25,
      quantity: 8,
      rarity: 4),
  'prisa': EcoModDef(
      id: 'prisa',
      name: 'Enemigos X% más rápidos',
      min: 10,
      max: 20,
      quantity: 6,
      rarity: 6),
  'coraza': EcoModDef(
      id: 'coraza',
      name: 'Barra de quiebre +X%',
      min: 25,
      max: 50,
      quantity: 5,
      rarity: 5),
  'brasas': EcoModDef(
      id: 'brasas',
      name: 'Los enemigos aplican X de Quemadura',
      min: 1,
      max: 2,
      quantity: 6,
      rarity: 6),
  'herida': EcoModDef(
      id: 'herida',
      name: 'Jugadores con −X% de curación',
      min: 20,
      max: 40,
      quantity: 5,
      rarity: 8),
  'sequia': EcoModDef(
      id: 'sequia',
      name: 'Sin regeneración fuera de batalla',
      min: 1,
      max: 1,
      quantity: 4,
      rarity: 6),
  'horda': EcoModDef(
      id: 'horda',
      name: '+X grupos por piso',
      min: 1,
      max: 2,
      quantity: 10,
      rarity: 2),
  'tirano': EcoModDef(
      id: 'tirano',
      name: 'El jefe tiene +X% de vida',
      min: 25,
      max: 50,
      quantity: 4,
      rarity: 8),
};

/// Mods de un Eco por rareza: (al generarse, tope con Cristal de Era).
(int, int) ecoModRange(Rarity r) => switch (r) {
      Rarity.comun => (0, 0),
      Rarity.magico => (1, 2),
      Rarity.raro => (2, 3),
      Rarity.epico => (3, 4),
      Rarity.legendario => (4, 5),
    };

/// Nodos del Atlas del Tiempo. Grilla 9 × 7 (x −4..4, y −3..3).
const List<AtlasNodeDef> kAtlasNodes = [
  AtlasNodeDef(
      id: 'origen',
      name: 'Origen del Atlas',
      branch: AtlasBranch.origen,
      cost: 0,
      x: 0,
      y: 0,
      text: 'Inicio del Atlas. Ganás puntos completando Ecos nuevos.'),
  // ---- Cartografía (arriba): qué Ecos caen ----
  AtlasNodeDef(
      id: 'rutas',
      name: 'Rutas del Eco',
      branch: AtlasBranch.cartografia,
      cost: 2,
      x: 0,
      y: -1,
      links: ['origen'],
      text: '+25% de chance de que caigan Ecos.',
      effects: {'ecoDrop': 0.25}),
  AtlasNodeDef(
      id: 'verde',
      name: 'Tierras Verdes',
      branch: AtlasBranch.cartografia,
      cost: 2,
      x: -2,
      y: -2,
      links: ['rutas'],
      text: 'Ecos de Pradera y Bosque ×3 más frecuentes.',
      effects: {'zone1': 1, 'zone2': 1}),
  AtlasNodeDef(
      id: 'piedra',
      name: 'Piedra Antigua',
      branch: AtlasBranch.cartografia,
      cost: 2,
      x: -1,
      y: -2,
      links: ['rutas'],
      text: 'Ecos de Ruinas y Fortaleza ×3 más frecuentes.',
      effects: {'zone3': 1, 'zone5': 1}),
  AtlasNodeDef(
      id: 'helada',
      name: 'Hielo y Fuego',
      branch: AtlasBranch.cartografia,
      cost: 2,
      x: 0,
      y: -2,
      links: ['rutas'],
      text: 'Ecos de Cavernas y Grieta Ígnea ×3 más frecuentes.',
      effects: {'zone4': 1, 'zone7': 1}),
  AtlasNodeDef(
      id: 'tiempo',
      name: 'Tiempo Roto',
      branch: AtlasBranch.cartografia,
      cost: 2,
      x: 1,
      y: -2,
      links: ['rutas'],
      text: 'Ecos de Laberinto y Corazón ×3 más frecuentes.',
      effects: {'zone6': 1, 'zone10': 1}),
  AtlasNodeDef(
      id: 'vacio',
      name: 'Orillas del Vacío',
      branch: AtlasBranch.cartografia,
      cost: 2,
      x: 2,
      y: -2,
      links: ['rutas'],
      text: 'Ecos de Cementerio y Abismo ×3 más frecuentes.',
      effects: {'zone8': 1, 'zone9': 1}),
  AtlasNodeDef(
      id: 'resonancia',
      name: 'Resonancia',
      branch: AtlasBranch.cartografia,
      cost: 3,
      x: 0,
      y: -3,
      notable: true,
      links: ['verde', 'piedra', 'helada', 'tiempo', 'vacio'],
      text: 'Al completar un Eco: +30% de soltar otro Eco y +15% de que '
          'suba de tier.',
      effects: {'extraEco': 0.30, 'tierUp': 0.15}),
  // ---- Tesoro (derecha): cantidad y rareza ----
  AtlasNodeDef(
      id: 'brillo',
      name: 'Brillo',
      branch: AtlasBranch.tesoro,
      cost: 2,
      x: 1,
      y: 0,
      links: ['origen'],
      text: '+8% de rareza de loot en Ecos.',
      effects: {'rarity': 0.08}),
  AtlasNodeDef(
      id: 'abundancia',
      name: 'Abundancia',
      branch: AtlasBranch.tesoro,
      cost: 2,
      x: 2,
      y: 0,
      links: ['brillo'],
      text: '+10% de cantidad de loot en Ecos.',
      effects: {'quantity': 0.10}),
  AtlasNodeDef(
      id: 'cofres',
      name: 'Cofres Olvidados',
      branch: AtlasBranch.tesoro,
      cost: 2,
      x: 2,
      y: 1,
      links: ['abundancia'],
      text: '+1 cofre por piso en Ecos.',
      effects: {'chests': 1}),
  AtlasNodeDef(
      id: 'destello',
      name: 'Destello',
      branch: AtlasBranch.tesoro,
      cost: 2,
      x: 3,
      y: 0,
      links: ['abundancia'],
      text: '+8% de rareza de loot en Ecos.',
      effects: {'rarity': 0.08}),
  AtlasNodeDef(
      id: 'cornucopia',
      name: 'Cornucopia',
      branch: AtlasBranch.tesoro,
      cost: 2,
      x: 3,
      y: 1,
      links: ['destello', 'cofres'],
      text: '+10% de cantidad de loot en Ecos.',
      effects: {'quantity': 0.10}),
  AtlasNodeDef(
      id: 'fortuna',
      name: 'Fortuna de Eras',
      branch: AtlasBranch.tesoro,
      cost: 3,
      x: 4,
      y: 0,
      notable: true,
      links: ['destello'],
      text: '+50% de chance de Legendario en Ecos.',
      effects: {'legendary': 0.5}),
  // ---- Caza (abajo): jefes y élites ----
  AtlasNodeDef(
      id: 'trofeo',
      name: 'Trofeo',
      branch: AtlasBranch.caza,
      cost: 2,
      x: 0,
      y: 1,
      links: ['origen'],
      text: 'El jefe del Eco suelta 1 arma extra.',
      effects: {'bossWeapons': 1}),
  AtlasNodeDef(
      id: 'codicia',
      name: 'Élites Codiciosas',
      branch: AtlasBranch.caza,
      cost: 2,
      x: -1,
      y: 2,
      links: ['trofeo'],
      text: 'Los élites del Eco sueltan 1 arma extra.',
      effects: {'eliteWeapons': 1}),
  AtlasNodeDef(
      id: 'corona',
      name: 'Corona del Jefe',
      branch: AtlasBranch.caza,
      cost: 2,
      x: 0,
      y: 2,
      links: ['trofeo'],
      text: '+10% de chance del legendario propio del jefe.',
      effects: {'bossUnique': 0.10}),
  AtlasNodeDef(
      id: 'anclas',
      name: 'Anclas',
      branch: AtlasBranch.caza,
      cost: 2,
      x: 1,
      y: 2,
      links: ['trofeo'],
      text: '+50% de chance de Ancla Temporal.',
      effects: {'anchor': 0.5}),
  AtlasNodeDef(
      id: 'ecojefe',
      name: 'Eco del Jefe',
      branch: AtlasBranch.caza,
      cost: 3,
      x: 0,
      y: 3,
      notable: true,
      links: ['corona'],
      text: 'El jefe del Eco suelta 1 Eco extra.',
      effects: {'bossEcos': 1}),
  // ---- Dominio (izquierda): modificadores ----
  AtlasNodeDef(
      id: 'gratis',
      name: 'Modificador Gratis',
      branch: AtlasBranch.dominio,
      cost: 2,
      x: -1,
      y: 0,
      links: ['origen'],
      text: 'Los Ecos que abrís ganan 1 modificador al azar (con su bonus '
          'de loot).',
      effects: {'freeMods': 1}),
  AtlasNodeDef(
      id: 'potencia',
      name: 'Potencia',
      branch: AtlasBranch.dominio,
      cost: 2,
      x: -2,
      y: 0,
      links: ['gratis'],
      text: 'Los modificadores dan +20% de bonus de loot.',
      effects: {'modPower': 0.20}),
  AtlasNodeDef(
      id: 'templado',
      name: 'Templado',
      branch: AtlasBranch.dominio,
      cost: 2,
      x: -2,
      y: 1,
      links: ['potencia'],
      text: 'La dificultad de los modificadores baja 25%.',
      effects: {'tempered': 0.25}),
  AtlasNodeDef(
      id: 'gratis2',
      name: 'Otro Modificador',
      branch: AtlasBranch.dominio,
      cost: 3,
      x: -3,
      y: 0,
      notable: true,
      links: ['potencia'],
      text: 'Los Ecos que abrís ganan 1 modificador más.',
      effects: {'freeMods': 1}),
  AtlasNodeDef(
      id: 'maestro',
      name: 'Maestro del Eco',
      branch: AtlasBranch.dominio,
      cost: 3,
      x: -4,
      y: 0,
      notable: true,
      links: ['gratis2'],
      text: '+20% de XP en Ecos.',
      effects: {'xp': 0.20}),
  // ---- Grietas (ecos_atlas.md § 5.4) ----
  AtlasNodeDef(
      id: 'grieta',
      name: 'Grieta del Tiempo',
      branch: AtlasBranch.grieta,
      cost: 2,
      x: -3,
      y: 2,
      links: ['templado'],
      text: '50% de que el Eco tenga una Grieta: oleadas por tiempo y '
          'cofres extra al cerrarla.',
      effects: {'rift': 0.5}),
  AtlasNodeDef(
      id: 'grietamayor',
      name: 'Grieta Mayor',
      branch: AtlasBranch.grieta,
      cost: 3,
      x: -4,
      y: 2,
      notable: true,
      links: ['grieta'],
      text: '+25% de chance de Grieta; las Grietas son Mayores: más '
          'oleadas, un élite al final y 3 cofres de oro.',
      effects: {'rift': 0.25, 'riftMajor': 1}),
];

/// Nodos por id.
final Map<String, AtlasNodeDef> kAtlasById = {
  for (final n in kAtlasNodes) n.id: n,
};

/// Nombres generados de los Ecos raros o mejores (`<A> <B>`).
const kEcoNamesA = [
  'Eco Hueco',
  'Eco Roto',
  'Eco Callado',
  'Eco Ardiente',
  'Eco Helado',
  'Eco Eterno',
  'Eco Torcido',
  'Eco Sombrío',
];
const kEcoNamesB = [
  'del Olvido',
  'de la Ceniza',
  'del Reloj',
  'de las Eras',
  'del Vacío',
  'sin Fin',
  'del Ocaso',
  'de Cristal',
];

/// Numbers of a Time Rift (ecos_atlas.md § 5.4).
class RiftSpec {
  const RiftSpec({
    required this.waves,
    required this.interval,
    required this.groups,
    required this.eliteLast,
    required this.chests,
  });

  /// Waves of the event.
  final int waves;

  /// Seconds of event clock between waves.
  final double interval;

  /// Normal groups per wave.
  final int groups;

  /// The last wave also brings an elite group.
  final bool eliteLast;

  /// Chests dropped when it closes.
  final List<ChestTier> chests;
}

/// Rift of the `grieta` node.
const kRiftNormal = RiftSpec(
    waves: 3,
    interval: 12,
    groups: 1,
    eliteLast: false,
    chests: [ChestTier.plata, ChestTier.oro]);

/// Greater Rift (`grietamayor`).
const kRiftMajor = RiftSpec(
    waves: 5,
    interval: 10,
    groups: 2,
    eliteLast: true,
    chests: [ChestTier.oro, ChestTier.oro, ChestTier.oro]);
