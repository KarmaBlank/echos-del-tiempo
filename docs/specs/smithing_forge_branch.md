# Spec: la rama Forja decide qué rareza forjás (v0.49.63)

Pedido del dueño (P22 / P23 "A"). Reemplaza el tope por nivel de Herrería
de mining_smithing.md § 4 para la forja **propia** (banco y forja por
partes).

## 1. Tope por nodos
- Cuentan solo los nodos tomados de la rama **Forja** (rama `a` del árbol
  de Herrería, incluidos sus sub-caminos). Veta, Pico y las demás ramas no
  cuentan.
- Nodos necesarios (Balance → `forjaComun`…`forjaLegend`):

  | Rareza | Nodos |
  |---|---|
  | Común | 1 |
  | Mágica | 2 |
  | Rara | 4 |
  | Épica | 6 |
  | Legendaria | 9 |

- Sin ningún nodo de Forja el banco propio no forja (`SmithBlock.noForja`,
  `PartsBlock.noForja`). En la forja por partes la rareza se recorta al
  tope.
- **Brann** forja siempre, con la rareza de su encargo (sin cambios). Un
  jugador con la rama completa lo supera; Brann conserva sus legendarias
  únicas.
- Los pedidos de forja de los vecinos siguen usando el nivel de Herrería
  (`maxRarity(lv)`).

## 2. Devolución única
- `kLifeTreeVersion` = 3. Al cargar un perfil con `life.tv` < 3 se vacía
  el árbol de Herrería: **vuelven todos sus puntos** una sola vez y
  `life.rf` muestra el aviso en OFICIOS hasta tomar un nodo.
- Las entregas ya cobradas no se repiten. Pesca y Granjero no cambian.
