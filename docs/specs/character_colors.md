# Colores del personaje (v0.49.90)

El jugador cambia los colores de su personaje por partes. Vale para la
clase base y para sus ascensiones, y los demás jugadores del grupo lo ven
igual.

## 1. Partes

Siete partes, siempre en este orden: **pelo** (`hair`), **piel** (`skin`),
**ojos** (`eyes`), **camisa** (`shirt`), **brazos** (`arms`), **pantalón**
(`pants`) y **zapatos** (`shoes`).

## 2. Datos (sin colores en el código)

`assets/sprites/character_palettes.yaml` (hermano del manifiesto; solo lo
lee `SpriteCatalog`) tiene dos bloques:

- `swatches`: por parte, la fila de 10 colores que se ofrecen
  (`#rrggbb`).
- `sprites`: por id de sprite del manifiesto (`guerrero`,
  `guerrero_berserker`, …), qué color de origen del PNG es qué parte
  (`'#6b3a1e': hair`). Un color que no figura (el contorno, brillos,
  adornos) no cambia nunca. Una parte puede tener varios colores de
  origen (luz y sombra).

Cambiar qué colores son de qué parte, o los colores ofrecidos, es editar
el YAML: el Dart no cambia.

## 3. Elección guardada

- `PlayerProfile.colors` (`CharacterColors`): parte → color elegido
  (ARGB). Vacío = los colores originales del sprite.
- JSON del perfil: clave opcional `col`, `{"hair": 4281545523, …}`. Sin
  la clave (perfiles viejos) = original. Partes o valores desconocidos se
  ignoran al leer.
- Viaja con el perfil (`SessionJson`, `p`) y en el combate dentro de
  `PlayerBuild` (`buildToJson`, clave opcional `col`): un par que no la
  conoce la ignora, así que el protocolo sigue compatible (no sube
  `kProtocolVersion`).

## 4. Cómo se pinta

- `CharacterPalette.remap(sprite, colors)` (puro, `game_engine`): para
  cada color de origen mapeado a una parte elegida da el color destino.
  Con un solo color de origen en la parte, es el elegido tal cual; con
  varios, se conserva el sombreado: el más claro recibe el elegido y los
  demás, el elegido oscurecido en la misma proporción de luminancia.
- `CharacterPalette.recolor(rgba, remap)`: cambia los píxeles RGBA (el
  alfa no se toca).
- `GameSprites.heroFor(clase, ascensión, colors: …)`: con colores
  devuelve la imagen recoloreada, precalculada una vez y guardada en
  caché por sprite + colores. La primera vez se arma en segundo plano y
  mientras tanto se dibuja la original (un cuadro); `GameSprites.recolored`
  avisa cuando hay una nueva para que las pantallas quietas se redibujen.
- Se aplica en el mundo (`ActorPainter`), el combate (`BattlePainter`,
  retratos del HUD de combate), la banda de la party y la elección de
  personaje.

## 5. Pantalla COLORES

Botón COLORES en el detalle del personaje (elegir personaje, title_screen
§ 1.1) y, dentro del juego, un botón chico `PERSONALIZAR`
(`ui.characters.customize`) arriba del panel PERSONAJE, al lado del
título y siempre visible (slot `char.colors` en la región `title` del
layout, editable en el editor de layouts). Dentro del juego GUARDAR manda
`SetColorsAction` (JSON `{"t": "colors", "col": {...}}`): el anfitrión lo
aplica al perfil (vale en pausa y para compañeros, es cosmético) y el
perfil se difunde a todo el grupo.

- Migas `PERSONAJE › {nombre} › COLORES` y a la derecha "Se ve igual para
  todo el grupo".
- Izquierda: el sprite en grande y abajo las tres poses (base y las dos
  ascensiones de la clase), la actual resaltada.
- Derecha: PARTES, una fila por parte con su nombre y los 10 colores
  (`DsSwatch`; el elegido con borde dorado). Debajo AL AZAR (un color al
  azar por parte) y ORIGINAL (borra la elección).
- Abajo: CANCELAR (sin cambios) y GUARDAR (guarda en la cuenta).
