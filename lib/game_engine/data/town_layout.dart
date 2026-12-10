import '../models/game_map.dart';

/// Qué hace un lugar del pueblo con E (town_loop.md § 2.1).
enum TownSpot {
  /// Tablero de encargos: elegir zona / misión (el mapa de viaje).
  board,

  /// FORJA: mejorar, condensar y fusionar armas (v0.32.3).
  forge,

  /// ARMERÍA: comprar y vender armas (v0.32.3; panels.md § "Armería").
  armory,

  /// Portal del Eco (ecos_atlas.md § 1).
  portal,

  /// Estatua del Tiempo (ascension.md § 1).
  statue,

  /// Torre del Loot perdido (missions.md § "Loot perdido").
  lostLoot,

  /// Fuente rúnica: punto de reunión; abre el tablero.
  fountain,

  /// Puesto del agropecuario: compra pescado, vende cañas (fishing.md § 5).
  trader,

  /// Cartel del lago: qué especies hay y tu nivel de Pesca.
  sign,

  /// Punto de pesca del lago: abre la pesca (fishing.md § 4).
  fishing,

  /// Camino del borde sur: abre el mapa de viaje (overworld_biomes.md
  /// § 1). En el pueblo y en cada exterior.
  travel,

  /// TALLER DE OFICIOS: condensar y fabricar lo de los oficios (cultivo,
  /// pesca); town_loop.md § 2.1, v0.32.3.
  workshop,

  /// Mata recolectable de un exterior de bioma (overworld_biomes.md § 3.2).
  forage,

  /// Mine entrance of a biome exterior, or the exit inside a mine
  /// (mining_smithing.md § 1.1).
  mine,

  /// Ore vein inside a mine (mining_smithing.md § 1.3).
  ore,

  /// Cart station next to the town exit (mining_smithing.md § 1.8):
  /// carts from the mines arrive here; E unloads one.
  carts,

  /// A counter inside the players' shop (player_shop.md § 6): E at your
  /// own opens MI PUESTO, at a teammate's their stall to buy.
  stall,

  /// The players' shop house in town, or its exit door inside
  /// (player_shop.md § 6): E enters / leaves the interior.
  shop,

  /// The player house door in town, or its exit door inside
  /// (player_house.md § 1): E enters / leaves the interior.
  home,

  /// A bed inside the player house (player_house.md § 3): E offers DORMIR.
  bed,

  /// The STASH CHEST of the house (player_house.md § 8.2): opens the stash.
  homeStash,

  /// The kitchen station of the house: opens the cooking.
  homeKitchen,

  /// A weapon rack of the house: pick the weapons it shows.
  homeRack,

  /// The heroes statue (docs/specs/ending.md § 3): only in a world whose
  /// era ended; movable with EDITAR PUEBLO, never deleted.
  heroes,
}

/// Un lugar del pueblo: rectángulo de tiles, el tile que lo dibuja y su
/// nombre (etiqueta sobre el mapa).
class TownLandmark {
  const TownLandmark(this.spot, this.name, this.tile, this.x, this.y,
      {this.w = 1, this.h = 1});

  final TownSpot spot;
  final String name;
  final String tile;
  final int x, y, w, h;

  /// Id del lugar para la edición del pueblo (town_editor.md § 3.3):
  /// `@` + el nombre del [TownSpot] (no choca con los ids de las
  /// construcciones, que son `l<n>` / `h<n>`).
  String get id => '@${spot.name}';

  /// El mismo lugar con su esquina en (nx, ny) del pueblo base.
  TownLandmark at(int nx, int ny) =>
      TownLandmark(spot, name, tile, nx, ny, w: w, h: h);

  /// Centro en px.
  WorldPoint get center => WorldPoint((x + w / 2) * 16, (y + h / 2) * 16);
}

/// El layout del pueblo (town_loop.md § 2.1, v0.21.0). Datos puros: el
/// mapa lo arma `MapGenerator.town()`; la UI solo dibuja los tiles que
/// salen de acá (sprites vía `sprite_manifest.yaml`).
///
/// Las posiciones de los edificios de 3 tiles respetan el tile del medio
/// que dibuja el detalle (`tx % 3`) del pintor de tiles.
abstract final class TownLayout {
  static const width = 34;
  static const height = 22;
  static const theme = 'pueblo';

  /// Aparición: en el camino, al sur de la fuente.
  static const spawn = WorldPoint(17.0 * 16, 14.5 * 16);

  /// Aparición relativa a la esquina de la fuente (town_editor.md § 3.3):
  /// donde esté la fuente, en el eje al sur de su anillo.
  static WorldPoint spawnFor(int fx, int fy) =>
      WorldPoint((fx + 1.0) * 16, (fy + 4.5) * 16);

  static const landmarks = <TownLandmark>[
    TownLandmark(TownSpot.portal, 'PORTAL', Tile.portal, 3, 3, w: 3),
    TownLandmark(TownSpot.board, 'TABLERO DE ENCARGOS', Tile.counter, 10, 3,
        w: 6),
    TownLandmark(TownSpot.forge, 'FORJA', Tile.armory, 19, 3, w: 5),
    TownLandmark(TownSpot.statue, 'ESTATUA DEL TIEMPO', Tile.statue, 28, 3,
        w: 3),
    TownLandmark(TownSpot.fountain, 'FUENTE RÚNICA', Tile.fountain, 16, 10,
        w: 2, h: 2),
    TownLandmark(TownSpot.trader, 'AGROPECUARIO', Tile.merchant, 12, 17, w: 2),
    TownLandmark(TownSpot.lostLoot, 'LOOT PERDIDO', Tile.lostTower, 24, 15,
        w: 3),
    TownLandmark(TownSpot.workshop, 'TALLER DE OFICIOS', Tile.workshop, 6, 6,
        w: 3, h: 3),
    TownLandmark(TownSpot.armory, 'ARMERÍA', Tile.shop, 26, 6, w: 3, h: 3),
    // Where `CartStationRules` puts it in a new town.
    TownLandmark(TownSpot.carts, 'VAGONETAS', Tile.cartYard, 10, 10,
        w: 4, h: 3),
    // The players' shop house, just north of the south road (player_shop.md
    // § 6); its interior is a separate map (`ShopInteriorRules`).
    TownLandmark(TownSpot.shop, 'TIENDA', Tile.shop, 20, 13, w: 3, h: 3),
  ];

  /// The heroes statue (ending.md § 3). Not in [landmarks]: `TownPlan`
  /// adds it once the world has an ending, next to the fountain. This
  /// corner is only its fallback.
  static const heroStatue = TownLandmark(
      TownSpot.heroes, 'ESTATUA DE LOS HÉROES', Tile.heroStatue, 15, 7,
      w: 3);

  /// The 2 × 1 station of towns before the 4 × 3 one
  /// (mining_smithing.md § 1.8).
  static const oldCarts =
      TownLandmark(TownSpot.carts, 'VAGONETAS', Tile.cartYard, 14, 19, w: 2);

  /// Lugares que llegaron después del editor (v0.32.3): en un pueblo
  /// guardado antes van al hueco libre más cercano si el suyo está
  /// ocupado (`TownPlan.landmarksOf`).
  static const lateSpots = [
    TownSpot.workshop,
    TownSpot.armory,
    TownSpot.carts,
    TownSpot.shop,
  ];

  /// Muelles del lago base sin mover (los arma `TownPlan`).
  static const fishingSpots = [(10, 15), (10, 18), (6, 14)];

  /// Árboles sueltos dentro del claro (decorado, sólidos).
  static const trees = [
    (3, 8),
    (4, 8),
    (3, 9),
    (29, 8),
    (30, 9),
    (29, 10),
    (23, 20),
    (27, 19),
    (12, 9),
    (21, 12),
    (6, 11),
    (26, 11),
    (9, 7),
    (24, 8),
  ];

  // ---- huerta y lago base (town_editor.md § 7) ----

  /// Huerta del pueblo base sin mover (la construcción `h0`).
  static const baseFarm = (x: 19, y: 18, w: 4, h: 3);

  /// Cartel del lago base sin mover (la construcción `l0`).
  static const baseSign = (12, 15);

  /// El lugar cuyo id de edición es [id] (`@forge`, …), o `null`.
  static TownLandmark? byId(String id) =>
      landmarks.where((l) => l.id == id).firstOrNull ??
      (id == heroStatue.id ? heroStatue : null);

  static TownLandmark landmark(TownSpot s) =>
      landmarks.firstWhere((l) => l.spot == s);
}
