import 'dart:ui' as ui;

import '../../game_engine/models/exploration.dart';

/// Where a chest stands. Every kind draws the same chest sprite
/// (docs/specs/loot.md § 23): `items.chest_<tier>[_open]` of the manifest.
enum ChestKind {
  /// Mission chest of a dungeon (wood, silver or gold).
  dungeon,

  /// Chest of the wilds on the overworld (biome_exploration.md § 3.3).
  wilds,

  /// Chest found in a mine (mining_smithing.md).
  mine,

  /// Craft chest of the town (`vida_cofre_oficio`, same wooden chest).
  town,
}

/// The one chest sprite of the game, loaded by GameSprites through
/// SpriteCatalog (never a file name here). Painters ask for the image of
/// a chest; while it is missing they draw nothing over the floor.
abstract final class ChestSprites {
  /// Padlock drawn over a guarded chest.
  static const padlockId = 'chest_padlock';

  /// Time Rift (ecos_atlas.md § 5.4): the Echo item sprite, tinted.
  static const riftId = 'eco';

  static String _tierKey(ChestTier tier) => switch (tier) {
        ChestTier.madera => 'wood',
        ChestTier.plata => 'silver',
        ChestTier.oro => 'gold',
      };

  /// Manifest id (`items.<id>`) of a chest of [kind]. Only dungeon chests
  /// have a quality tier; the others are wooden.
  static String id(ChestKind kind,
      {ChestTier tier = ChestTier.madera, bool open = false}) {
    final t = kind == ChestKind.dungeon ? tier : ChestTier.madera;
    return 'chest_${_tierKey(t)}${open ? '_open' : ''}';
  }

  /// Every manifest id of the chest sprite.
  static List<String> get ids => [
        for (final t in ChestTier.values) ...[
          id(ChestKind.dungeon, tier: t),
          id(ChestKind.dungeon, tier: t, open: true),
        ],
        padlockId,
        riftId,
      ];

  static final _images = <String, ui.Image>{};

  /// Registers the image of manifest id [id].
  static void put(String id, ui.Image img) => _images[id] = img;

  /// Image of manifest id [id], or `null` while not loaded.
  static ui.Image? image(String id) => _images[id];

  /// The chest of [kind], or `null` while not loaded.
  static ui.Image? of(ChestKind kind,
          {ChestTier tier = ChestTier.madera, bool open = false}) =>
      _images[id(kind, tier: tier, open: open)];

  static void clear() => _images.clear();
}
