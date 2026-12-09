import 'mine_catalog.dart' show MineTile;
import '../models/game_map.dart';

/// Una clase de luz (docs/specs/lighting.md § 3). El color no vive acá:
/// [tint] es una clave que la capa de dibujo resuelve en su paleta
/// (`LightPalette`), así el motor queda sin colores.
class LightDef {
  const LightDef({
    required this.radius,
    required this.intensity,
    required this.tint,
    this.flicker = 0,
    this.nightOnly = true,
  });

  /// Alcance en tiles (la luz llega a 0 en este radio).
  final double radius;

  /// Brillo en el centro (0–1; las luces se suman y se recortan a 1).
  final double intensity;

  /// Clave de color en la paleta de luces.
  final String tint;

  /// Cuánto titila (0 = fija; 0.1 = ±10 % de brillo), solo las llamas.
  final double flicker;

  /// Solo se prende cuando está oscuro (en mazmorras oscuras siempre).
  final bool nightOnly;
}

/// Claves de luz del catálogo.
abstract final class LightId {
  static const faro = 'faro';
  static const forja = 'forja';
  static const fuente = 'fuente';
  static const portal = 'portal';
  static const ventana = 'ventana';
  static const brasero = 'brasero';
  static const farol = 'farol';
  static const antorcha = 'antorcha';
  static const luciernaga = 'luciernaga';
  static const flora = 'flora';
  static const pesca = 'pesca';
  static const botin = 'botin';
  static const jugadorPueblo = 'jugador_pueblo';
  static const jugadorOscuro = 'jugador_oscuro';
  // Luz natural de los lugares oscuros (lighting.md § 3.3, v0.36.2).
  static const hongo = 'hongo';
  static const cristal = 'cristal';
  static const magitec = 'magitec';
  static const fatuo = 'fatuo';
  static const ascua = 'ascua';
  static const enjambre = 'enjambre';
  static const guia = 'guia';
  // Biome resident camps (overworld_biomes.md § 9.2).
  static const campfire = 'campfire';
  // Light shafts from ceiling openings (biome_regions.md § 7).
  static const shaft = 'shaft';
  // Mines v2: the small light a miner carries.
  static const minero = 'minero';

  /// Faint glow of an ore vein in a mine wall (mining_smithing.md § 1.2):
  /// the player sees where to tunnel.
  static const veta = 'veta';

  /// Soft glow of a deep mine mouth in a biome (mining_smithing.md § 1.2),
  /// so it is found from a distance, also inside a dark cavern.
  static const bocaMina = 'boca_mina';

  /// Waystone inside a mine, activated or not (mining_smithing.md § 1.1.1).
  static const piedraMina = 'piedraMina';

  /// A torch placed in a mine: brighter than a dungeon wall torch.
  static const antorchaMina = 'antorcha_mina';

  /// Wall lamp inside the players' shop (player_shop.md § 6.1).
  static const lamparaTienda = 'lampara_tienda';

  /// Ember of an unlit dark-floor lantern (lighting.md § 5.5): just
  /// enough to find it in the dark.
  static const farolApagado = 'farol_apagado';

  /// Glowing flora along the edges of the walkable shape of an open-air
  /// dungeon at night (lighting.md § 3.3.1).
  static const sendero = 'sendero';
}

/// Ceiling openings of an indoor place (biome_regions.md § 7): light
/// shafts fall on open floor tiles chosen by hash, one in [every]. A theme
/// that is not in [kLightShaftThemes] has no openings and stays dark.
class ShaftDef {
  const ShaftDef({required this.every});
  final int every;
}

/// Indoor themes with openings above (dungeon floors, mine levels and
/// sheltered biome exteriors). Edit here to open or close a ceiling.
const kLightShaftThemes = <String, ShaftDef>{
  'cavernas_ext': ShaftDef(every: 23),
  'cavernas': ShaftDef(every: 41),
  'ruinas': ShaftDef(every: 37),
  'fortaleza': ShaftDef(every: 47),
  'mina_bosque': ShaftDef(every: 29),
  'mina_ruinas': ShaftDef(every: 31),
  'mina_grieta': ShaftDef(every: 43),
};

/// Catálogo de luces con sus números (lighting.md § 3). Se ajusta acá,
/// nunca en los pintores.
const Map<String, LightDef> kLightDefs = {
  // Town decorations (cozy_life.md § 2.0): keys of `FarmDecoDef.light`.
  'farolito':
      LightDef(radius: 5, intensity: 0.9, tint: 'calida', flicker: 0.04),
  'hongo_pueblo': LightDef(radius: 4, intensity: 0.7, tint: 'hongo'),
  'cristal_pueblo': LightDef(radius: 4.5, intensity: 0.75, tint: 'runa'),
  'planta_pueblo': LightDef(radius: 3.5, intensity: 0.6, tint: 'flora'),
  'magitec_pueblo': LightDef(radius: 5, intensity: 0.8, tint: 'eco'),
  LightId.faro:
      LightDef(radius: 11, intensity: 1.4, tint: 'calida', flicker: 0.05),
  LightId.forja:
      LightDef(radius: 5, intensity: 0.9, tint: 'brasa', flicker: 0.12),
  LightId.fuente: LightDef(radius: 4, intensity: 0.6, tint: 'runa'),
  LightId.portal: LightDef(radius: 5, intensity: 0.75, tint: 'eco'),
  LightId.ventana:
      LightDef(radius: 3, intensity: 0.55, tint: 'calida', flicker: 0.03),
  LightId.brasero:
      LightDef(radius: 6, intensity: 1, tint: 'brasa', flicker: 0.12),
  LightId.farol:
      LightDef(radius: 13, intensity: 1, tint: 'calida', flicker: 0.04),
  LightId.antorcha:
      LightDef(radius: 4.5, intensity: 0.85, tint: 'brasa', flicker: 0.14),
  LightId.luciernaga: LightDef(radius: 3, intensity: 0.6, tint: 'luciernaga'),
  LightId.flora: LightDef(radius: 2.2, intensity: 0.35, tint: 'flora'),
  // Daylight through an opening (biome_regions.md § 7): lights dark
  // places by day too.
  LightId.shaft: LightDef(
      radius: 3.2, intensity: 0.7, tint: 'shaft', nightOnly: false),
  LightId.pesca: LightDef(radius: 2, intensity: 0.3, tint: 'agua'),
  LightId.botin: LightDef(radius: 2.5, intensity: 0.5, tint: 'botin'),
  LightId.jugadorPueblo: LightDef(radius: 4.5, intensity: 0.6, tint: 'calida'),
  LightId.jugadorOscuro:
      LightDef(radius: 5.5, intensity: 1, tint: 'calida', flicker: 0.04),
  LightId.hongo: LightDef(radius: 4, intensity: 0.6, tint: 'hongo'),
  LightId.cristal: LightDef(radius: 4.5, intensity: 0.65, tint: 'runa'),
  LightId.magitec: LightDef(radius: 5, intensity: 0.7, tint: 'eco'),
  LightId.fatuo: LightDef(radius: 4, intensity: 0.55, tint: 'runa'),
  LightId.ascua:
      LightDef(radius: 4.5, intensity: 0.7, tint: 'brasa', flicker: 0.1),
  LightId.enjambre: LightDef(radius: 4, intensity: 0.55, tint: 'luciernaga'),
  LightId.guia:
      LightDef(radius: 6, intensity: 0.9, tint: 'calida', flicker: 0.05),
  LightId.minero:
      LightDef(radius: 4.5, intensity: 0.9, tint: 'calida', flicker: 0.04),
  LightId.antorchaMina:
      LightDef(radius: 6.5, intensity: 1, tint: 'brasa', flicker: 0.12),
  LightId.veta: LightDef(radius: 1.7, intensity: 0.55, tint: 'botin'),
  LightId.bocaMina: LightDef(
      radius: 2.6, intensity: 0.45, tint: 'botin', flicker: 0.05, nightOnly: false),
  LightId.piedraMina: LightDef(radius: 2.6, intensity: 0.6, tint: 'runa'),
  LightId.campfire:
      LightDef(radius: 5, intensity: 0.9, tint: 'brasa', flicker: 0.12),
  LightId.lamparaTienda:
      LightDef(radius: 5, intensity: 0.85, tint: 'calida', flicker: 0.04),
  LightId.farolApagado:
      LightDef(radius: 1.8, intensity: 0.32, tint: 'brasa', flicker: 0.1),
  LightId.sendero: LightDef(radius: 2.4, intensity: 0.4, tint: 'flora'),
};

/// Glowing flora on the path edges of an open-air dungeon at night
/// (lighting.md § 3.3.1): theme → one glow every [PathGlow.every] edge
/// tiles (walkable tiles next to a tree or wall), chosen by hash, and the
/// sprite drawn there. Only mission maps whose theme has a night sky.
class PathGlow {
  const PathGlow(this.every, this.sprite);
  final int every;

  /// Life-icon id of the drawn plant (sprite manifest `vida_<id>`).
  final String sprite;
}

const Map<String, PathGlow> kPathGlows = {
  'pradera': PathGlow(7, 'decor_glow_plant'),
  'bosque': PathGlow(8, 'decor_glow_mushroom'),
};

/// Lowest night ambient of an open-air dungeon (lighting.md § 5.1.1):
/// paths and tree walls stay distinguishable. Rain darkens it at most
/// [kOpenDungeonOvercast] (a slight tint).
const double kOpenDungeonMinAmbient = 0.20;
const double kOpenDungeonOvercast = 0.12;

/// Luz natural de un tema (lighting.md § 3.3): una luz [light] en los
/// tiles caminables elegidos por hash de la posición (uno cada [every]).
/// No cambia el mapa ni corta el paso: es solo luz (y el brillo propio).
class AmbientLight {
  const AmbientLight(this.light, this.every);
  final String light;
  final int every;
}

/// Tema → luz natural. Todo lugar que puede quedar a oscuras (exteriores
/// y mazmorras de noche, pisos oscuros) tiene la suya; el pueblo no (tiene
/// faros).
const Map<String, AmbientLight> kAmbientLights = {
  'pradera': AmbientLight(LightId.enjambre, 26),
  'mundo': AmbientLight(LightId.enjambre, 30),
  'bosque': AmbientLight(LightId.hongo, 16),
  'bosque_ext': AmbientLight(LightId.hongo, 14),
  'ruinas': AmbientLight(LightId.magitec, 24),
  'ruinas_ext': AmbientLight(LightId.magitec, 24),
  'cavernas': AmbientLight(LightId.cristal, 22),
  'cavernas_ext': AmbientLight(LightId.cristal, 22),
  'fortaleza': AmbientLight(LightId.ascua, 24),
  'laberinto': AmbientLight(LightId.magitec, 24),
  'grieta': AmbientLight(LightId.ascua, 22),
  'grieta_ext': AmbientLight(LightId.ascua, 22),
  'cementerio': AmbientLight(LightId.fatuo, 10),
  'abismo': AmbientLight(LightId.cristal, 18),
  'abismo_ext': AmbientLight(LightId.cristal, 22),
  'corazon': AmbientLight(LightId.magitec, 20),
  // Minas (mining_smithing.md § 1.2, v2): sin luz natural; solo antorchas,
  // cristales y hongos (kTileLights).
};

/// Tile que emite luz → clave del catálogo.
const Map<String, String> kTileLights = {
  Tile.brazierLit: LightId.brasero,
  Tile.lanternLit: LightId.farol,
  Tile.lantern: LightId.farolApagado,
  Tile.fountain: LightId.fuente,
  Tile.portal: LightId.portal,
  Tile.house: LightId.ventana,
  Tile.armory: LightId.forja,
  Tile.fishing: LightId.pesca,
  Tile.forage: LightId.flora,
  Tile.glowPlant: LightId.flora,
  Tile.ore: LightId.flora,
  Tile.mineEntrance: LightId.bocaMina,
  // Mines v2 (mining_smithing.md § 1.6): placed torches, crystals,
  // mushroom patches and the magitech relic.
  MineTile.torch: LightId.antorchaMina,
  MineTile.wallTorch: LightId.antorchaMina,
  MineTile.crystal: LightId.cristal,
  MineTile.mushroom: LightId.hongo,
  MineTile.relic: LightId.magitec,
};

/// Tiles que cortan la luz del todo (la luz los ilumina pero no pasa;
/// lighting.md § 2.1): muros y rocas de mazmorra, y desde v0.36.2 los
/// edificios y estructuras sólidas del pueblo y los biomas (casas, forja,
/// armería, taller, tablero, puesto, fuente, estatua, portal, torre del
/// loot). Árboles y lápidas siguen atenuando ([kAttenuatingTiles]).
const Set<String> kOpaqueTiles = {
  // Mine rock (mining_smithing.md § 1.2): veins and crystals are rock too.
  MineTile.bedrock,
  MineTile.rich,
  MineTile.deep,
  MineTile.gem,
  MineTile.crystal,
  MineTile.wallTorch,
  Tile.wall,
  Tile.rock,
  Tile.cracked,
  Tile.secretFloor,
  Tile.shortcut,
  Tile.gear,
  Tile.gate,
  Tile.house,
  Tile.armory,
  Tile.shop,
  Tile.workshop,
  Tile.counter,
  Tile.merchant,
  Tile.fountain,
  Tile.statue,
  Tile.portal,
  Tile.lostTower,
};

/// Tiles que atenúan (la luz pasa, pero cuesta [kAttenuationCost] tiles
/// extra de recorrido): árboles y lápidas.
const Set<String> kAttenuatingTiles = {Tile.tree, Tile.tombstone};
const double kAttenuationCost = 2.5;

/// Temas siempre oscuros (lighting.md § 5).
const Set<String> kDarkThemes = {
  'cavernas',
  // Minas (mining_smithing.md § 1.2).
  'mina_bosque', 'mina_ruinas', 'mina_cavernas', 'mina_grieta', 'mina_abismo',
};

/// Temas con pisos oscuros alternados (los pisos impares, 0-based).
const Set<String> kDarkFloorThemes = {'abismo'};

/// Antorchas de pared en mazmorras oscuras: una cada tanto (hash % n).
const int kTorchEvery = 29;
