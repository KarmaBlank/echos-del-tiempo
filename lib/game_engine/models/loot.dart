import 'eco.dart';
import 'item.dart';

/// De dónde sale un drop (cambia la rareza, el nivel y los materiales).
enum LootSource { battle, elite, boss, chest, mission }

/// Lo que se apila en el inventario (1 casilla por tipo): pociones y
/// materiales de crafteo. `token` es la clave en la grilla y en la red.
enum StackKind {
  potion('pot', 'Poción de vida', 9),
  ether('eter', 'Poción de maná', 9),
  aether('eterV', 'Éter', 9),
  esquirla('mat:esquirla', 'Esquirla del Eco', CraftMaterial.maxStack),
  cristal('mat:cristal', 'Cristal de Era', CraftMaterial.maxStack),
  prisma('mat:prisma', 'Prisma Roto', CraftMaterial.maxStack),
  ancla('mat:ancla', 'Ancla Temporal', CraftMaterial.maxStack),
  // Jefes del Abismo v0.8 (docs/specs/abyss_bosses.md § 1).
  fragReloj('mat:fragReloj', 'Fragmento del Reloj', CraftMaterial.maxStack),
  fragEco('mat:fragEco', 'Fragmento del Eco', CraftMaterial.maxStack),
  fragCorona('mat:fragCorona', 'Fragmento de la Corona', CraftMaterial.maxStack),
  fragEras('mat:fragEras', 'Fragmento de las Eras', CraftMaterial.maxStack),
  esencia('mat:esencia', 'Esencia del Abismo', CraftMaterial.maxStack);

  const StackKind(this.token, this.label, this.maxStack);

  final String token;
  final String label;
  final int maxStack;

  CraftMaterial? get material => switch (this) {
        StackKind.esquirla => CraftMaterial.esquirla,
        StackKind.cristal => CraftMaterial.cristal,
        StackKind.prisma => CraftMaterial.prisma,
        StackKind.ancla => CraftMaterial.ancla,
        StackKind.fragReloj => CraftMaterial.fragReloj,
        StackKind.fragEco => CraftMaterial.fragEco,
        StackKind.fragCorona => CraftMaterial.fragCorona,
        StackKind.fragEras => CraftMaterial.fragEras,
        StackKind.esencia => CraftMaterial.esencia,
        _ => null,
      };

  static StackKind of(CraftMaterial m) => switch (m) {
        CraftMaterial.esquirla => StackKind.esquirla,
        CraftMaterial.cristal => StackKind.cristal,
        CraftMaterial.prisma => StackKind.prisma,
        CraftMaterial.ancla => StackKind.ancla,
        CraftMaterial.fragReloj => StackKind.fragReloj,
        CraftMaterial.fragEco => StackKind.fragEco,
        CraftMaterial.fragCorona => StackKind.fragCorona,
        CraftMaterial.fragEras => StackKind.fragEras,
        CraftMaterial.esencia => StackKind.esencia,
      };

  static StackKind? byToken(String token) {
    for (final k in values) {
      if (k.token == token) return k;
    }
    return null;
  }
}

/// Un drop: un arma, un Eco o una pila (pociones / materiales).
class LootDrop {
  const LootDrop.item(ItemInstance this.item)
      : stack = null,
        eco = null,
        goods = null,
        count = 1;
  const LootDrop.stack(StackKind this.stack, this.count)
      : item = null,
        eco = null,
        goods = null;
  const LootDrop.eco(EcoItem this.eco)
      : item = null,
        stack = null,
        goods = null,
        count = 1;

  /// Overworld goods (loot.md § 4c): gold, ore, crops, seeds… that land
  /// in the profile's life bags, not in the inventory grid. [goods] is
  /// `kind:id` (`gold`, `ore:ore_copper`, `crop:nabo_claro@0`…), see
  /// `GoodsRules`.
  const LootDrop.goods(String this.goods, this.count)
      : item = null,
        stack = null,
        eco = null;

  final ItemInstance? item;
  final StackKind? stack;

  /// Eco (docs/specs/ecos_atlas.md § 2).
  final EcoItem? eco;
  final String? goods;
  final int count;

  bool get isItem => item != null;
  bool get isEco => eco != null;
  bool get isGoods => goods != null;

  /// Has an inventory cell (weapon, Eco or stack): the drops the
  /// mission results list. Goods go to the life bags.
  bool get inGrid => item != null || eco != null || stack != null;

  Map<String, Object?> toJson() => item != null
      ? {'it': item!.toJson()}
      : eco != null
          ? {'eco': eco!.toJson()}
          : goods != null
              ? {'gd': goods, 'n': count}
              : {'st': stack!.token, 'n': count};

  /// `null` si no tiene la forma esperada.
  static LootDrop? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final it = ItemInstance.fromJson(raw['it']);
    if (it != null) return LootDrop.item(it);
    final eco = EcoItem.fromJson(raw['eco']);
    if (eco != null) return LootDrop.eco(eco);
    final gd = raw['gd'], gn = raw['n'];
    if (gd is String && gd.isNotEmpty && gn is num && gn > 0) {
      return LootDrop.goods(gd, gn.toInt());
    }
    final st = raw['st'], n = raw['n'];
    final k = st is String ? StackKind.byToken(st) : null;
    if (k == null || n is! num || n <= 0) return null;
    return LootDrop.stack(k, n.toInt());
  }
}

/// Un drop en el piso del mapa. [ownerId] = jugador dueño (loot
/// instanciado: solo él lo ve y lo levanta); `null` = soltado por un
/// jugador, compartido (lo levanta cualquiera). [floor] = piso de la
/// misión donde cayó (0 en el pueblo y en mapas de un solo piso): solo
/// se ve y se levanta estando en ese piso. Ver loot.md § 4.
class GroundLoot {
  const GroundLoot({
    required this.id,
    required this.drop,
    required this.x,
    required this.y,
    this.ownerId,
    this.floor = 0,
    this.byId,
  });

  final int id;
  final LootDrop drop;
  final double x, y;
  final String? ownerId;
  final int floor;

  /// Quién lo soltó (loot compartido): al cerrarse el mapa vuelve a su
  /// alijo si no lo levantó nadie (loot.md § 4b).
  final String? byId;

  /// A quién vuelve si nadie lo levanta: el dueño o quien lo soltó.
  String? get recoverTo => ownerId ?? byId;

  bool visibleTo(String playerId) => ownerId == null || ownerId == playerId;
}
