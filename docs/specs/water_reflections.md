# Reflejos en el agua (v0.50.0)

Reflejos pixel art en el agua del mapa (pueblo, exteriores de bioma,
mazmorras con agua). Diseñados desde cero para el presupuesto de cuadro:
muchos actores, árboles, nubes y luces a la vez sin bajar FPS.

Código: reglas puras en `lib/game_engine/rules/reflection_rules.dart`
(qué se refleja, ondas, pasos de alfa, estela, tope de actores, tipo de
agua); dibujo en `lib/features/world/presentation/map/water_reflection_layer.dart`;
números en `kTuning[TuningId.regions]` (claves `refl*`, editables en
Balance › Regiones de bioma); ajuste del jugador en Opciones › Pantalla ›
REFLEJOS (`ReflectionLevel`: NO / BAJA / ALTA).

Estilo: 8-bit minimalista. Sin desenfoque, sin degradés suaves: todo
desplazamiento es de píxeles enteros y todo desvanecido es en 2-3 pasos
discretos.

## 1. Qué se refleja

1. **Actores** (jugadores, enemigos, PNJ, balsa): sprite volteado en
   vertical **sobre sus propios pies**, estén donde estén (v0.49.53), y
   dibujado solo donde hay agua. La tierra entre los pies y la orilla
   tapa esa misma altura del cuerpo: lejos del agua asoma solo la cabeza
   en la orilla y, al acercarse, se ve cada vez más cuerpo hasta los
   pies. Refleja hasta `reflActorLen` px de altura; más lejos no llega
   nada. Sobre el agua (balsa, v0.49.14) la línea es el borde inferior de la
   balsa (+ `reflFloatDrop`, 0 por defecto): balsa y jinete se espejan
   enteros justo debajo, opacidad plena (sin fundido por orilla), corto
   (`reflMaxLen`) y con las mismas ondas, en cualquier punto del lago. Se
   reflejan como mucho `reflActorsHigh` (ALTA) o `reflActorsLow` (BAJA),
   los más cercanos al centro de la vista.
   No hay fundido por distancia al pie: el reflejo entra y sale por la
   orilla de a un píxel, nunca aparece de golpe. La línea de agua
   (`ReflectionRules.actorLine`, la más cercana bajo el ancho del cuerpo)
   solo ubica los pasos de desvanecido de § 1.5.
2. **Orilla**: los tiles de tierra de las `reflRows` filas sobre el agua
   (árboles y matas procedurales, casas, faroles, piedras de paso,
   rocas, y la propia orilla) y, en el pueblo, **todo lo puesto por los
   jugadores** (faroles, árboles, vallas y demás decoraciones, tengan luz
   o no, v0.49.53), volteados respecto de la línea del agua
   de su columna. Cada columna se recorta a sí misma (con sus vecinas
   dibujadas para que las copas que sobresalen también aparezcan).
3. **Cielo**: un velo del color del cielo y las nubes como manchas más
   claras: son LAS MISMAS nubes que dan sombra en tierra
   (`RegionLightLayer.cloudCells`, una sola generación): misma forma,
   posición, deriva y velocidad. Sobre tierra la celda es sombra; sobre
   agua que refleja el cielo, la misma celda es un reflejo claro (y no
   hay sombra): la nube pasa de sombra a reflejo justo en la orilla.
   Color según
   la hora: día celeste, atardecer/amanecer rosa anaranjado, noche azul
   oscuro. Al atardecer la superficie del agua además se tiñe de rosa
   cálido (`reflDuskTint`, encima de la luz, sin multiplicar).
4. **Noche**: cada luz (faroles, braseros, hogueras, la luz que lleva el
   jugador / el fuego errante) a ≤ `reflActorReach` tiles del agua deja
   un brillo compacto justo bajo su punto espejado (además del farol
   volteado de la orilla): un núcleo de 2 px y 2-4 trazos horizontales
   cortos, rotos por la onda, en 3 pasos duros de opacidad
   (`reflGlowAlpha`), de `reflGlowLen` px como mucho (≤ 1 tile). Sobre
   agua abierta, destellos de estrellas (`reflStars`) y un brillo de luna.
5. **Onda**: el reflejo se corta en tiras horizontales de 1 px (ALTA) o
   2 px (BAJA); cada tira se corre de costado un número entero de píxeles
   según una onda lenta (`reflWaveAmp`, `reflWaveSpeed`, `reflWaveRows`).
   Se tiñe hacia el color del agua del tema (`reflTint`) y se desvanece
   con la distancia a su línea de agua en 3 pasos (`reflFade1`,
   `reflFade2` px). Alrededor de un actor que se mueve sobre o junto al
   agua (o de la balsa) las tiras se rompen: más desplazamiento
   (`reflWakeAmp`) dentro de `reflWakeRadius` px, más espuma de 1 px en
   la estela de la balsa.

### 1.6 Anclaje a la orilla (v0.49.9)

- Solo se reflejan **props** cuya base está JUSTO sobre el agua
  (`reflRows` = 1): un árbol a 2 tiles del agua no se refleja (antes
  aparecía "flotando" en el medio del lago). Los actores: § 1.1.
- El reflejo de un prop se voltea sobre la base y la base reflejada cae en la
  primera fila de agua de esa columna: sin hueco. Largo máximo
  `reflMaxLen` (24 px = 1.5 tiles), desvanecido rápido.
- Los desvanecidos de cada actor solo tocan píxeles del actor: la
  textura de la orilla se dibuja detrás (`dstOver`), así no queda un
  rectángulo de agua más clara alrededor del actor. El borde de la
  orilla lisa es de `reflBankLip` = 2 px.
- **Muelle de pesca** (`Tile.fishing`, v0.49.47): su tile es agua como
  la del resto del lago (misma base, ondita, velo del cielo, nubes,
  orilla, actores, luces y estrellas). Solo las tablas
  (`TilePainter.dockPlanks`, el rectángulo exacto de la madera) quedan
  fuera: toda la pasada de reflejos y la de luces se recortan ahí, así
  nada se refleja sobre la madera. La línea de agua es la de la columna
  (la orilla sobre el muelle): el reflejo sigue por debajo de las tablas
  y vuelve a verse en el agua, sin cortes. Quien está parado en un
  muelle se refleja desde sus pies, tapado por la madera.
- Muelles y puentes no se espejan como props
  (`ReflectionRules.mirrorsAsProp`).

## 2. Tipos de agua

| Tipo | Dónde | Reflejo |
|---|---|---|
| agua | `~` / `f` al aire libre | todo, alfa `reflAlpha` |
| pantano | temas de `ReflectionRules.murkyThemes` | todo, alfa `reflMurkyAlpha` (más débil) |
| cueva | agua bajo techo de región, minas, mazmorras oscuras | estelas de luz y personajes (v0.49.14: misma regla de los pies (§ 1.1), alfa `reflCaveAlpha` 0.5, sin cielo ni orilla) |
| lava | `%` | nada (se queda su brillo) |

## 3. Arquitectura de rendimiento

- **Solo lo visible.** Una *ventana* alineada a 8 tiles alrededor de la
  vista (+ margen). La máscara de agua (segmentos horizontales de agua
  contigua por fila, tipo por segmento, línea de agua por columna) se
  arma solo cuando la ventana cambia (como la caché de niebla del cielo)
  o cambia el mapa. Sin agua en la ventana: costo cero.
- **Orilla en textura.** Los reflejos estáticos de la orilla se graban
  una vez por ventana en una imagen (ya volteados, desvanecidos y
  teñidos); cada cuadro solo se vuelven a ondular.
- **Un solo offscreen por cuadro.** Cada cuadro se graba UN `Picture`
  del tamaño del agua visible (la caja de los segmentos dentro de la
  vista, no la vista entera): la parte visible de la textura de la
  orilla (un `drawImageRect`), los actores volteados, el desvanecido por
  pasos (rects `srcATop` del ancho del actor) y el cielo y las nubes
  detrás (`dstOver`, un `drawRawPoints` por paso). Se convierte en
  imagen (`toImageSync`) y se dibuja con UN `drawRawAtlas` por tipo de
  agua: una entrada por tira de cada segmento de agua, con el origen
  corrido por la onda. El tinte hacia el color del agua es el
  `ColorFilter` de esa pintura (sin otra pasada). El recorte al agua
  sale gratis (las tiras solo cubren agua); no hay `saveLayer` ni
  `clipPath` por sprite.
- **Brillos de luz, destellos y el tinte del atardecer** se dibujan después del mapa de luz (si
  no, la noche las apaga), como rects sueltos con el mismo
  desplazamiento de onda (un `drawRawPoints` por paso).
- **Tope de actores** (`reflActorsHigh` / `reflActorsLow`).
- **Calidad automática**: con ALTA, si la media de los últimos 60
  cuadros pasa de `reflAutoLowMs` ms, se dibuja como BAJA hasta que baje.
- `reduceMotion`: la onda queda quieta (t = 0).

## 4. Orden de dibujo

Después de los tiles, el viento y las marcas del suelo, el loot y las
sombras de peces; antes de los actores (los reflejos quedan debajo de
todo lo que está parado). Los brillos de luz van después de la capa de
luz y antes del cielo (lluvia, niebla).

## 5. Rendimiento medido

`test/perf/reflection_perf_test.dart`: lago de 48 × 26 tiles que llena
una vista de 720 × 405 px, 24 actores (tope 16, uno en balsa), orilla
con árboles, rocas, faroles y piedras de paso, nubes al máximo y 12
luces de noche. Imprime el costo por cuadro sin y con reflejos,
separado en hilo de UI (grabar) e imagen (en los tests es raster por
software; en el juego es trabajo de GPU en el hilo de raster), y el de
armar una ventana nueva. Presupuesto igual que `light_perf`: < 4 ms por
cuadro de UI (medido: ~0.6-0.7 ms en ALTA, ~0.55 ms en BAJA; ventana
nueva ~10 ms, una vez cada 8 tiles de cámara).

## 6. Ajuste del jugador

`game.json` → `"reflections": "off" | "low" | "high"` (por defecto
`high`). NO: no se dibuja nada ni se arma ninguna caché.
BAJA: tiras de 2 px, `reflActorsLow` actores, sin estrellas.

## 7. Tests

- `test/game_engine/reflection_rules_test.dart`: onda entera y acotada,
  pasos de alfa, tipo de agua, ancla de actores, tope, estela.
- `test/features/world/water_reflection_layer_test.dart`: la máscara se
  arma una vez por ventana, sin agua no graba nada, NO no dibuja; una
  nube sobre la orilla es sombra en tierra y reflejo en el agua con las
  mismas celdas; sin costuras de tinte al cruzar el borde de una ventana.
- `test/perf/reflection_perf_test.dart`: presupuesto de cuadro.
- `test/features/world/water_reflection_preview_test.dart` con
  `REFLECT_PREVIEW=1`: `docs/preview/reflections/*.png` (día con
  actores, árboles y nubes; atardecer; noche con luces; estela de la
  balsa).
