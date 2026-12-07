import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'package:flame/components.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/design/ds_ui_icon.dart';
import '../../../core/procedural/chest_sprites.dart';
import '../../../core/procedural/item_icons.dart';
import '../../../core/procedural/vegetation_atlas.dart';
import '../../../game_engine/models/character_colors.dart';
import 'sprite_catalog.dart';

/// Los sprites del juego, cargados una vez por app (los tests lo pisan
/// con sprites ya decodificados dentro de `tester.runAsync`).
final gameSpritesProvider = FutureProvider<GameSprites>(
    (ref) async => GameSprites.load(await SpriteCatalog.load()));

/// Todos los sprites del manifest ya decodificados, para dibujar sin
/// `await` (el mapa Flame y los widgets de batalla los piden en cada
/// frame). Se arma una sola vez con [load] a partir de [SpriteCatalog],
/// que sigue siendo el único que sabe dónde están los archivos.
class GameSprites {
  GameSprites._(this._heroes, this._enemies, this._scales, this._floats,
      [this._life = const {}, this.palette = CharacterPalette.empty]);

  /// Character colour map (character_colors.md § 2).
  final CharacterPalette palette;

  /// Recoloured heroes by `sprite|colors` (character_colors.md § 4).
  final Map<String, ui.Image> _tinted = {};
  final Set<String> _pending = {};
  final Map<String, Uint8List> _rgba = {};

  /// Ticks when a recoloured hero becomes ready: still screens listen to
  /// redraw (the map and combat repaint every frame anyway).
  final ValueNotifier<int> recolored = ValueNotifier(0);

  final Map<String, Sprite> _heroes;
  final Map<String, Sprite> _enemies;
  final Map<String, double> _scales;
  final Set<String> _floats;
  final Map<String, ui.Image> _life;

  /// Cached procedural vegetation, or `null` (fallback drawing).
  VegetationAtlas? vegetation;

  static Future<GameSprites> load(SpriteCatalog catalog) async {
    final heroes = <String, Sprite>{};
    final enemies = <String, Sprite>{};
    final scales = <String, double>{};
    final floats = <String>{};
    // Los sprites de las ascensiones y sus auras son opcionales: si el
    // archivo falla, se dibuja la clase base (docs/specs/ascension.md § 5).
    Future<void> hero(String c) async {
      try {
        heroes[c] = await catalog.character(c, 'idle');
      } catch (_) {
        if (!c.contains('_')) rethrow;
      }
    }

    await Future.wait([
      for (final c in catalog.characterIds) hero(c),
      for (final e in catalog.enemyIds)
        catalog.enemy(e).then((s) => enemies[e] = s),
    ]);
    for (final e in catalog.enemyIds) {
      scales[e] = catalog.enemyScale(e);
      if (catalog.enemyFloats(e)) floats.add(e);
    }
    // Íconos de oficio (`items.vida_*`): opcionales, si uno falla se usa
    // el de su categoría.
    final life = <String, ui.Image>{};
    await Future.wait([
      for (final e in catalog.entries)
        if (e.section == 'items' && e.key.startsWith('vida_'))
          catalog.image(e).then((img) {
            if (img == null) return;
            life[e.key.substring(5)] = img;
            // Profession weapons draw their own icon (profession_gear.md).
            if (e.key.startsWith('vida_gear_')) {
              ItemIconImages.putGear(e.key.substring(5), img);
            }
          }),
    ]);
    // Variantes procedurales de NPC (npc_variants.md): generadas una vez
    // y guardadas como un ícono `vida_<id>` más. Pisan el sprite de
    // respaldo del manifest salvo que el Editor tenga un override de él.
    try {
      for (final MapEntry(:key, :value)
          in (await catalog.npcVariantImages()).entries) {
        if (!catalog.hasOverride('items.vida_$key.idle')) life[key] = value;
      }
    } catch (_) {}
    // Íconos de armas e ítems (`items.<forma>` y `<forma>_acento`): si
    // falta un PNG, PixelIcon usa el dibujo procedural.
    await Future.wait([
      for (final e in catalog.entries)
        if (e.section == 'items' &&
            kItemIconRows.containsKey(e.key.replaceAll('_acento', '')
                .replaceAll('baculo', 'báculo')))
          catalog.image(e).then((img) {
            if (img != null) ItemIconImages.put(e.key, img);
          }),
      // Recolour layers (profession_gear_v2.md § 6): kept as pixels.
      for (final e in catalog.entries)
        if (e.section == 'items' &&
            (e.key.endsWith('_head') || e.key.endsWith('_grip')))
          catalog.image(e).then((img) async {
            final b =
                await img?.toByteData(format: ui.ImageByteFormat.rawRgba);
            if (b != null) {
              ItemIconImages.putLayer(e.key, b.buffer.asUint8List());
            }
          }),
    ]);
    // The one chest sprite (loot.md § 23): every chest of the game.
    await Future.wait([
      for (final e in catalog.entries)
        if (e.section == 'items' && ChestSprites.ids.contains(e.key))
          catalog.image(e).then((img) {
            if (img != null) ChestSprites.put(e.key, img);
          }),
    ]);
    // UI icons (ui-reform part 8): `ui.icon_*`.
    await Future.wait([
      for (final e in catalog.entries)
        if (e.section == 'ui' && e.key.startsWith('icon_'))
          catalog.image(e).then((img) {
            if (img != null) DsIconImages.put(e.key, img);
          }),
    ]);
    // Procedural trees and bushes (procedural_vegetation.md § 4): cached
    // once; on failure the map keeps its fallback drawing.
    VegetationAtlas? vegetation;
    try {
      vegetation = await catalog.vegetationAtlas();
    } catch (_) {}
    final palette = await catalog.characterPalette();
    return GameSprites._(heroes, enemies, scales, floats, life, palette)
      ..vegetation = vegetation;
  }

  /// Frame `idle` de una clase, o `null` si el manifest no la tiene.
  ui.Image? hero(String classId) => _heroes[classId]?.image;

  /// El héroe de [classId] con su ascensión: `<clase>_<ascensión>` si el
  /// manifest lo tiene, si no la clase base (docs/specs/ascension.md § 5).
  /// The hero of [classId] (its [ascensionId] sprite if there is one),
  /// recoloured with [colors] when given (character_colors.md § 4): the
  /// first call builds it in the background and returns the original.
  ui.Image? heroFor(String? classId, String? ascensionId,
      {CharacterColors? colors}) {
    if (classId == null) return null;
    var id = classId;
    if (ascensionId != null && _heroes['${classId}_$ascensionId'] != null) {
      id = '${classId}_$ascensionId';
    }
    final base = _heroes[id]?.image;
    if (base == null || colors == null || colors.isEmpty) return base;
    final key = '$id|${colors.cacheKey}';
    final hit = _tinted[key];
    if (hit != null) return hit;
    if (_pending.add(key)) unawaited(_tint(key, id, base, colors));
    return base;
  }

  Future<void> _tint(
      String key, String id, ui.Image base, CharacterColors colors) async {
    try {
      final remap = palette.remap(id, colors);
      if (remap.isEmpty) {
        _tinted[key] = base;
        return;
      }
      var raw = _rgba[id];
      if (raw == null) {
        final b = await base.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (b == null) return;
        raw = _rgba[id] = b.buffer.asUint8List();
      }
      final px = CharacterPalette.recolor(raw, remap);
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
          px, base.width, base.height, ui.PixelFormat.rgba8888, done.complete);
      _tinted[key] = await done.future;
      recolored.value++;
    } catch (_) {
      // Recolouring is cosmetic: on failure the original stays.
    } finally {
      _pending.remove(key);
    }
  }

  /// El aura de una ascensión (`aura_<ascensión>`, 24 × 26), o `null`
  /// (quien dibuja usa entonces el aura pintada).
  ui.Image? aura(String? ascensionId) =>
      ascensionId == null ? null : _heroes['aura_$ascensionId']?.image;

  /// Ícono de oficio de [id] (`items.vida_<id>` del manifest), o el de
  /// [category] (`vida_cat_<categoría>`), o `null`.
  ui.Image? lifeIcon(String id, String category) {
    for (final k in lifeIconKeys(id)) {
      final img = _life[k];
      if (img != null) return img;
    }
    return _life['cat_$category'];
  }

  /// Manifest keys (without `vida_`) tried for a life icon id, in order:
  /// the id itself, then for `mat_<id>` (shared material cells) the
  /// smithing sprite of that ore, ingot, rare or tool.
  static List<String> lifeIconKeys(String id) =>
      [id, if (id.startsWith('mat_')) id.substring(4)];

  /// Frame `idle` de un tipo de enemigo, o `null`.
  ui.Image? enemy(String enemyType) => _enemies[enemyType]?.image;

  /// `sc` del prototipo (sin el ×1.45 de élite).
  double enemyScale(String enemyType) => _scales[enemyType] ?? 1;

  bool enemyFloats(String enemyType) => _floats.contains(enemyType);
}

/// Sprite de un enemigo según su fase (docs/specs/bosses.md § "v0.3"): el
/// Devorador transformado usa `<tipo>Fase2` si el manifest lo tiene.
extension EnemySpriteId on GameSprites? {
  String enemySpriteId(String enemyType, int phase) {
    final s = this;
    // Phased zone bosses (bosses.md § v0.50): `<tipo>Fase3` in phase 3.
    if (phase >= 3 && s != null && s.enemy('${enemyType}Fase3') != null) {
      return '${enemyType}Fase3';
    }
    if (phase >= 2 && s != null && s.enemy('${enemyType}Fase2') != null) {
      return '${enemyType}Fase2';
    }
    return enemyType;
  }
}
