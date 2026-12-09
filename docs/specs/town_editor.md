# Spec: Edición del pueblo (v0.24.0; herramientas: protocolo 103; caminos: protocolo 113)

El dueño del mundo arma su pueblo a mano: amplía hacia cualquier lado,
pone lagos y huertas donde quiere, los mueve, funde lagos y suelta
peces en cada uno. Reemplaza a las franjas al este con espacios LAGO /
HUERTA de v0.23 (`farming.md` § 6). Código: `TownState` (modelo),
`TownRules` (reglas), `TownPlan` (el mapa), `ConstructionDef`
(catálogo), `TownEdit` + `TownEditOverlay` + `TownEditLayer` (UI).

## 1. Modo edición

### 1.1 Entrar y salir
- FUENTE RÚNICA (v0.25.7): panel chico con una grilla de acciones
  grandes (`DsButton` con una línea de detalle cada una; bloqueada = gris
  con el motivo en esa línea): EDITAR PUEBLO, CONTRATAR GRANJERO,
  CONTRATAR PESCADOR (farming.md § 8.1), TABLERO DE ENCARGOS, y CERRAR
  abajo. Sin contador de ampliaciones.
- HABITANTES (§ 1.2, v0.49.53): subpantalla de la fuente; reemplaza la
  línea que los nombraba a todos. Grilla con páginas
  (`LifeItemGrid.paged`) con el retrato de cada habitante
  (`ResidentRules.living`), borde morado si no tiene casa. Detalle:
  CASA NIVEL n / SIN CASA, oficio, relación y beneficio; sin casa,
  botón ASIGNAR CASAS (gris si no hay casas libres).
- ASIGNAR CASAS: subpantalla de la fuente. Grilla con las casas sin
  habitante (`ResidentRules.freeHouses`); al elegir una, a la derecha la
  lista de quienes pueden vivir ahí (`ResidentRules.awaitingHouse`:
  invitados al pueblo sin casa) y el botón ASIGNAR, que manda la misma
  acción del diálogo (`TownOp.assign`, validada por el anfitrión; sin
  protocolo nuevo). Si el jugador no tiene el candado lo toma solo para
  esa acción. ASIGNAR gris sin habitante elegido (tooltip
  `ui.town.houses.pick_resident`) o si otro edita (tooltip con el
  motivo). Desde v0.49.33 la grilla es la de INVENTARIO
  (`DsGridDetailLayout`, prefijo `houses`): casilla con el sprite de la
  casa por nivel (`vida_casa_<nivel>`), sin texto en ni debajo de la
  casilla (CASA n y su nivel en la ficha del mouse); el detalle ocupa
  el resto del ancho. Sin
  nadie para asignar: "No hay nadie para asignar"; sin casas libres:
  "No hay casas libres".
- EDITAR PUEBLO (v0.28.0): cualquiera de la sala, de a uno (§ 1.3).
  Mientras otro edita, el botón (y CONTRATAR GRANJERO / PESCADOR) sale
  gris con "Está editando <nombre>" en su línea y en el tooltip.
- El personaje se queda donde está (no camina, no pesca, E no hace
  nada). La cámara queda libre: WASD / flechas, arrastrar con el mouse,
  rueda para zoom (1×, 1,5×, 2×). Puede salirse del mapa hasta una
  franja por lado para ver las ampliaciones fantasma.
- Esc vuelve un paso, en este orden: suelta la pieza elegida, cierra el
  menú o cancela lo que se mueve; en MOVER, BORRAR o CAMINOS vuelve a
  CONSTRUIR (§ 1.7); en CONSTRUIR cierra el panel y después sale.
  LISTO [ESC] sale siempre.
  Con FPS Y PING prendido en una esquina de arriba, la barra deja una
  franja del alto de esa línea (`PerfTopGap`) para que LISTO [ESC] nunca
  quede debajo (playtest v0.49.95). Las pestañas de CONSTRUIR van ajustadas
  (`DsTabBar(dense: true)`, medio aire por lado) para que entren todas.
- Los demás siguen jugando. Cada cambio es una acción al anfitrión, que
  lo valida y lo manda en el estado: todos ven el pueblo nuevo al toque.

### 1.3 Candado de edición (v0.28.0, protocolo 50)
- El anfitrión guarda quién edita (`GameSession.townEditor`, `ted`).
  Entrar manda `town lock`: lo da si está libre (o ya es tuyo). Salir
  (LISTO / Esc) manda `unlock`.
- Se suelta solo si quien lo tiene se va de la sala, deja el pueblo
  (mazmorra, viaje) o deja de estar en la sala del pueblo (lo revisa el
  tick del anfitrión).
- `expand`, `place`, `move`, `remove` y las acciones de ayudantes se
  validan contra quien tiene el candado; sin candado, contra el dueño.
  Si el candado es de otro, la edición local se cierra.

### 1.2 Pasos (clic sin arrastrar)

**Panel al costado (v0.49.45; manda sobre lo que siga diciendo
"ventana").** La pestaña `CONSTRUIR [1]` de la barra de herramientas
(o la tecla 1) abre o cierra un panel; no hay otro botón aparte. Abre un
panel pegado a la IZQUIERDA (`TownEditOverlay.dockWidth`); al entrar está
cerrado. No oscurece ni bloquea el mapa: se sigue moviendo la cámara,
poniendo y eligiendo cosas con el panel abierto. El menú y la info de lo
ya puesto salen a la derecha, sin superponerse, y el panel sigue abierto
también con esos menús y al mover.
- Filtros arriba, la grilla de INVENTARIO (6 columnas) en el medio y la
  ficha abajo, de alto fijo (`TownBuildPalette.detailHeight`): pasar el
  mouse nunca mueve la grilla.
- **Un clic en una pieza la toma** y el fantasma sigue al mouse; cada clic
  válido en el mapa pone una. El panel queda abierto. Otro clic en la
  misma casilla, o Esc, la suelta y queda el cursor libre: un clic en
  algo puesto abre sus opciones (mover, borrar, subir de nivel). Una que
  no se puede pagar solo muestra su ficha con el motivo. No hay botón
  COLOCAR, doble clic, flechas ni Enter: las flechas mueven la cámara.
- Se cierra con CERRAR o con Esc sin pieza en la mano. Cerrarlo con
  CERRAR no suelta la pieza (el botón muestra cuál es).
- La cámara descuenta el panel para poder ver la franja oeste, igual
  que la columna derecha para la este.

v0.40.1: primero se elige QUÉ poner y después DÓNDE (antes era al
revés: clic en un tile libre y después la lista).

- Al entrar se abre la ventana CONSTRUIR (v0.42.7): una ventana GRANDE
  centrada en la pantalla, como el INVENTARIO, con la PALETA
  (`TownBuildPalette`): todo lo que se puede poner (`kConstructions` +
  el faro) en la grilla de INVENTARIO (v0.49.33, `DsGridDetailLayout`,
  prefijo `town-build`): 6 casillas `DsItemCell` del tamaño de
  INVENTARIO arriba a la izquierda, solo con la miniatura (sin nombre ni
  etiqueta de tamaño; nombre, tamaño, costo con `₵` y motivo van en la
  ficha de tamaño fijo del mouse) y el detalle (`DsDetailPane`)
  ocupando todo el ancho que sobra. Siempre hay una pieza elegida (la
  primera visible al abrir y al cambiar de filtro): el detalle nunca es
  un bloque vacío. Con ancho de sobra, el detalle pone la miniatura
  grande a la izquierda (40 % del ancho, entre 128 y 280 px, como se ve
  en el mapa) y los datos a la derecha. Flechas: ±1 y ±6. COLOCAR gris con
  el motivo (`TownPiece.why`) en el tooltip. El
  detalle usa la tipografía del sistema: nombre en Título, tamaño y costo
  en Detalle, descripción en Cuerpo; entra sin scroll desde 1280×720 a
  escala 1.0 (el scroll queda solo de reserva para escalas enormes).
  Cada pieza tiene UNA fuente de verdad (v0.49.39): id del catálogo →
  sprite del manifest → texto i18n. Miniatura: huertas, lagos y faro con
  los pintores del mapa; casa, cocina, gallinero, establo y decoraciones
  con su sprite (`items.vida_casa_1`, `vida_cocina`, `vida_gallinero`, `vida_establo`,
  `vida_decor_<id>`); nunca la tierra arada fuera de una huerta. Nombre
  y descripción: `ui.town.build.<id>.*`, `ui.town.ranch.<id>.*`,
  `ui.town.decor.<id>.*`. Tamaño: la huella del catálogo (deco y faro
  1×1). Costo: solo el precio, `ui.town.edit.gold` (`₵{cost}`, con
  `DsGoldText`). Rasgos (`TownPiece.flags`), solo los que aplican:
  "Alumbra de noche" (faro y farolito), "Bloquea el paso" (cerco), "Se
  puede cruzar" (tranquera), "Se camina encima" (caminito); la COCINA
  (farming.md § 17, ₵ `kitchenCost`) "Abre la pantalla de cocina", "Una
  por pueblo" y "Bloquea el paso". Test:
  `test/features/world/town_build_palette_entries_test.dart`.
  Categorías con filtros arriba (TODO · CULTIVO · AGUA · HOGAR · LUZ),
  nunca secciones apiladas. Tamaño: ancho de la pantalla − 64
  (320–1100) por alto − 48 (240–680).
- Elegir → detalle → acción fija (v0.46.1, design_system.md § "Grilla +
  detalle"): un clic ELIGE la pieza (casilla marcada) y NO cierra la
  ventana; el detalle muestra la elegida y queda fijo (mover el mouse a
  otras casillas o a la barra del detalle no lo cambia). El hover solo
  previsualiza mientras no hay nada elegido. Se coloca con el botón
  primario COLOCAR fijo abajo del detalle; atajos: doble clic en la
  casilla o Enter. Flechas mueven la elección, Esc cierra. Si no se
  puede pagar, COLOCAR queda gris y el motivo va en el detalle.
- Miniaturas (`TownPiecePreview`): nunca dibujan fuera de su caja
  (recorte), con margen, sin deformar y a escala entera si es ≥ 1; el
  faro (brasero + resplandor 11 px sobre su tile) se achica para entrar.
- COLOCAR CIERRA la ventana: el mapa queda libre para poner la pieza.
  La pestaña `CONSTRUIR [1]` (o la tecla 1) la vuelve a abrir sin
  soltar la pieza en curso. El jugador la abre o cierra cuando quiere:
  la pestaña, CERRAR, un clic
  fuera de la ventana o Esc (Esc cierra primero la ventana; con la
  ventana cerrada vuelve un paso o sale, como siempre).
- El menú del paso y el panel de info van en la columna de la derecha.
  LISTO sigue en la barra; contratar y elegir casa no muestran ni
  ventana ni pestañas. Poniendo, la columna no muestra menú (la ayuda y el motivo
  del rojo van en la barra; se suelta con Esc o clic en la casilla).
- Cada casilla muestra la MINIATURA de la pieza (v0.42.9,
  `TownPiecePreview`) con el mismo arte del mapa: la casa es su sprite
  del manifest (`items.vida_casa_1`); huertas y lagos se dibujan con los
  pintores del mapa (`TilePainter`: tierra con parcelas aradas, agua con
  las esquinas de pasto) y el faro con `TilePainter.faro`, todo escalado
  a la casilla. Sin poder pagar, la miniatura va atenuada. El tamaño
  (p. ej. `6×4`) es una etiqueta chica en la esquina de arriba a la
  derecha. El detalle muestra arriba la misma miniatura en grande
  (96 px) de la pieza bajo el mouse o elegida.
- Debajo de la casilla va el nombre completo
  en hasta dos renglones, cortando solo entre palabras; si no entra se
  acorta con "…" y el nombre va en un tooltip (ancho y letra fijos del
  DS) que no recibe el mouse.
- Sin parpadeo (v0.42.6): casillas y grilla + detalle tienen tamaño
  FIJO; pasar el mouse cambia solo el contenido del detalle, nunca el
  tamaño de la ventana ni la posición de una casilla, así el clic
  siempre elige la pieza.
- Casilla que no se puede pagar: gris (sin tooltip: el motivo es común
  y el detalle ya muestra el costo en rojo).
- Clic en una casilla habilitada → paso `placing`: el fantasma sigue al
  mouse, verde si entra y rojo (con el motivo en la barra y en el
  detalle) si no. Clic en el mapa donde es válido lo pone; donde no,
  no hace nada. La pieza SIGUE elegida para poner otra igual; se suelta
  con Esc o un clic en la misma casilla. Elegir otra casilla
  cambia la pieza.
- Sin pieza elegida, el clic en el mapa elige lo que ya está puesto:

| Clic en | Abre |
|---|---|
| Franja fantasma de un lado | AMPLIAR AL <LADO> con el costo (pasar el mouse ya lo muestra en el panel de info) |
| Lago (o su cartel) | AGREGAR ESPECIES · MOVER · BORRAR LAGO |
| Huerta (o su cartel) | MOVER · BORRAR |
| Faro | MOVER · BORRAR |
| Lugar fijo (fuente, portal, tablero, forja, estatua, comerciante, loot perdido, taller de oficios, armería) | MOVER (no se borran; § 3.3) |
| Tile libre | nada (la paleta sigue a la derecha) |

MOVER deja un fantasma que sigue al mouse (verde si entra, rojo con el
motivo en la barra si no); un clic lo deja ahí (esa es la confirmación)
y CANCELAR / Esc lo descarta. La esquina superior izquierda del
fantasma va en el tile del mouse.

### 1.3 Dibujo (legible desde v0.24.2)
- Mientras se edita se oculta el HUD normal (TITULO, MENÚ, ALIJO,
  pociones, chat, ficha del personaje, barra de herramientas y los
  tooltips flotantes de los carteles). Solo queda la barra de edición
  arriba, a todo el ancho y con fondo opaco: EDICIÓN DEL PUEBLO, una
  ayuda corta de una línea (se corta con "…") y LISTO [ESC].
- Franjas fantasma celestes. Encima, en px de pantalla
  (`TownStripCards`), una tarjeta centrada en la parte visible de cada
  franja (debajo de la barra y a la izquierda de la columna derecha):
  AMPLIAR y el costo de a un recurso por renglón, "Oro 1500 (tenés
  60000)", verde si alcanza y rojo si no (`TownRules.costLines`). Se
  achica para entrar en la franja; si la parte visible es muy chica no
  se muestra. Borde dorado con el mouse encima o elegida.
- Lado al tope (v0.25.7, `TownRules.sideFull`): la franja sale gris y su
  tarjeta dice AMPLIAR en gris con "Límite de ampliación alcanzado" (tope
  total) o "Límite de este lado" (tope por lado), sin costo; el clic no
  hace nada. Ningún contador "n/6" (ni en la fuente ni en AMPLIAR AL
  <LADO>).
- Contorno de cada construcción (dorado la elegida) y fantasma verde /
  rojo. Colores en `TownEditPalette`.
- Debajo de la barra, a la derecha, una sola columna (30 % del ancho,
  entre 240 y 320 px): arriba el botón CONSTRUIR (§ 1.2) si la ventana
  está cerrada, el menú del paso y, debajo, el panel de info de la construcción bajo
  el mouse (su cartel). Con otro menú abierto no aparece. La barra: ayuda corta en hasta dos renglones, sin "…".
- Validación de MOVER (§ 3.2): el borde del pueblo es de un tile (la
  fila de árboles), así cada construcción puede volver a su propio lugar
  o correrse pisando el que deja.

### 1.4 Etiquetas del mapa
- Con zoom las etiquetas se achican con el mapa (la unidad de letra sale
  de la escala dividida por el zoom).
- Lugares del pueblo y carteles de construcciones tienen prioridad
  (lugares primero, en el orden de `TownLayout.landmarks`) y no se pisan
  entre sí, también jugando: cada una, en orden, prueba quedarse, subir
  uno o dos renglones o bajar uno, con un margen a los costados; si no
  entra, se oculta (`placeLabels`, función pura). Nunca se cortan en el
  borde de la pantalla: se corren hacia adentro. Nombres de jugadores y
  avisos no participan.

### 1.5 Aviso de la fuente rúnica (v0.49.26, protocolo 99)

Los jugadores no sabían que EDITAR PUEBLO, CONTRATAR y el resto viven en
la fuente rúnica. Hasta que un jugador abre su panel por primera vez, el
pueblo dibuja el "!" dorado de novedades (`drawNpcMark`, mismo estilo que
`DsMark`) sobre la fuente. Anclaje (v0.49.39): centrado en x sobre la
huella del lugar y con la línea base 2 px arriba de su borde superior
(`footprintMarkAnchor`), así la caja del "!" toca la pileta, igual que
la marca de un habitante sobre su cabeza; mientras se muestra, el nombre
FUENTE RÚNICA sube por encima de la marca. Antes iba fija 20 px arriba
del borde, con el nombre en el medio, y flotaba suelta. Al abrirlo, el cliente manda
`TownAction(TownOp.seen, id: '~fountain')`; el anfitrión guarda
`npcSeen['~fountain']` en el perfil del jugador (JSON `seen`, ya
existente: una partida vieja no lo trae y ve el aviso una vez). Es por
jugador: en co-op cada uno lo apaga al abrir su propio panel. El
minimapa no dibuja lugares del pueblo, así que no lleva marca.

### 1.6 Botones bloqueados de la fuente (v0.49.26)

Toda acción que el jugador todavía no puede hacer va en gris, con el
motivo en su línea y en el tooltip. Contratar pide el nivel de OFICIO
(`HelperRules.hireCost(kind).level`) y muestra el nivel actual, sin
ambigüedad con niveles de semillas o cultivos:

- es-AR: "Necesitás subir tu oficio de Cultivo a nivel 5 (ahora: nivel 2)"
- en: "Raise your Farming profession to level 5 (now: level 2)"

Orden de motivos al contratar: otro edita el pueblo → nivel de oficio →
no hay huertas / lagos. Editar pueblo solo se bloquea por el candado
(§ 1.3). Tablero, viaje, casas y encargos no tienen requisitos.

### 1.7 Herramientas

Antes había que cerrar la ventana CONSTRUIR para hacer clic en algo y
moverlo o borrarlo, y nadie lo entendía. Ahora, debajo de la barra de
arriba y siempre a la vista (también con la ventana abierta), una fila de
cuatro botones con su tecla (`TownEditMode`, la elegida en primario):

| Botón | Tecla | Clic en el mapa | Cursor |
|---|---|---|---|
| CONSTRUIR [1] | 1 | lo de siempre (§ 1.2): abre la ventana; con una pieza elegida la pone; sin pieza, opciones de lo puesto | fantasma verde / rojo |
| MOVER [2] | 2 | levanta lo que está bajo el mouse (construcción, cartel, lugar, faro, decoración); otro clic lo deja | contorno dorado sobre lo que se levantaría; levantado, el fantasma verde / rojo |
| BORRAR [3] | 3 | decoraciones (también las del nivel del pueblo), árboles sueltos originales, faros y caminos dibujados se borran al toque, sin confirmar; una construcción pide la confirmación chica de siempre (devuelve lo de § 5.3); los lugares no se borran | relleno y borde en el color de peligro (`DsColors.danger`) |
| CAMINOS [4] | 4 | pinta caminos (§ 4.6) arrastrando; Shift o el botón derecho borran | el tile del pincel en verde (se puede) o rojo (no, con el motivo en la barra) |

- Cada herramienta tiene su línea de ayuda en la barra (`ui.town.mode.hint_*`)
  y el panel de info de la derecha dice qué hace el clic con esa
  herramienta ("Clic para levantarlo", "Clic para borrarlo", "Los lugares
  del pueblo no se borran").
- Las teclas 1–4 (fila de números o teclado numérico) cambian de
  herramienta en cualquier paso; cambiar suelta lo que estaba en curso.
  CONSTRUIR abre su ventana; las otras la cierran.
- Esc: dentro de un paso (levantado, confirmación) vuelve al paso base
  de la herramienta; en el paso base de MOVER / BORRAR / CAMINOS vuelve a
  CONSTRUIR (con la ventana cerrada) y en CONSTRUIR sale.
- Contratar y elegir la casa de un habitante (§ 1.1) no muestran la
  fila: ahí solo se elige.

## 2. Ampliaciones por lado
- Cada ampliación suma una franja de `kTownStrip` (8) tiles al norte,
  sur, este u oeste. Tope total `maxExpansions` (6) y por lado
  `maxPerSide` (3), Editor → Balance → Pueblo. Costo de la n-ésima (en
  total, sin importar el lado): el de `farming.md` § 6.
- La franja es terreno libre: no trae nada puesto.
- 2.2 Coordenadas: todo se guarda en coordenadas del pueblo base. El
  mapa pone el origen del pueblo base en (8 × oeste, 8 × norte)
  (`GameMap.townOrigin`). Al ampliar al norte o al oeste, el anfitrión
  corre a todos los del pueblo y les sube el `epoch` (así el cliente
  toma la posición nueva) y la cámara de la edición acompaña.

## 3. Construcciones
### 3.1 Catálogo (`kConstructions`)
| id | Tipo | Huella |
|---|---|---|
| `huerta` | HUERTA | 6 × 4 (24 parcelas) |
| `huerta_chica` | HUERTA | 4 × 3 (12) |
| `lago` | LAGO | 6 × 6 |
| `lago_chico` | LAGO | 4 × 4 |

Para sumar un tipo: valor en `BuildKind`, entrada en el catálogo y cómo
se dibuja en `TownPlan`. Poner es gratis: lo que se paga es el terreno.

### 3.2 Validación (anfitrión, `TownRules.place` / `move`)
- Dentro del pueblo (sin tocar los dos tiles de bosque del borde), con
  su cartel adentro.
- Sin pisar los lugares con un tile de margen ni lo siempre despejado
  (`TownPlan.plaza`): la plaza (6 × 6 alrededor de la fuente), donde
  aparecen todos (2 × 2 debajo) y la salida sur (§ 4.1).
- Sin pisar otra construcción ni un cartel. Huertas pegadas sí. Un lago
  que toca o pisa otro lago se funde (§ 4.2).
- Alcanzable: el cambio no deja nada sin llegada a pie (§ 4.1). No hace
  falta ningún camino.
- Los árboles sueltos debajo de una construcción desaparecen.

### 3.3 Lugares fijos (v0.25.2)
Todos los lugares de `TownLayout.landmarks` (FUENTE RÚNICA, PORTAL,
TABLERO DE ENCARGOS, FORJA, ESTATUA DEL TIEMPO, el puesto del
comerciante, LOOT PERDIDO y, desde v0.32.3, TALLER DE OFICIOS y ARMERÍA; luego TIENDA) se pueden
mover; nunca borrar. Id de
edición: `@` + el `TownSpot` (`@forge`, `@fountain`, …). Mismo fantasma
verde / rojo; la esquina va en el tile del mouse.
- Posición: `TownPlan.landmarksOf(town)` (los movidos donde quedaron,
  el resto en su lugar de siempre). Pueblos guardados antes de v0.32.3:
  el TALLER DE OFICIOS sin marca va a (6, 6) y la ARMERÍA a (26, 6)
  (`TownLayout.lateSpots`, en ese orden; también la TIENDA en (20, 13);
  VAGONETAS, de 4 × 3, tiene sus propias reglas y su propia marca,
  mining_smithing.md § 1.8); si ahí ya hay algo (una
  construcción a menos de 2 tiles, un faro, un árbol, el trazado viejo u
  otro lugar movido a menos de 1), va al hueco libre más cercano
  (distancia Manhattan) sin guardar marca, hasta que el dueño lo mueva. De ahí salen el dibujo, las
  etiquetas, los E (`WorldRules.townSpot` con `GameMap.townMarks`), los
  lugares reservados para construir y la aparición. El minimapa sale de
  los tiles, así que acompaña solo.
- La FUENTE es la plaza: la aparición y la salida sur van con ella.
- Aparición: 4,5 tiles debajo de la esquina de la fuente
  (`TownLayout.spawnFor`; la de siempre es (17, 14,5)). Quien queda
  dentro de algo sólido tras mover un lugar vuelve ahí.
- Validación (`TownRules.moveLandmark`, revisa todo el pueblo porque la
  plaza y la salida se mueven con la fuente): dentro del pueblo (sin la fila de árboles);
  sin pisar otro lugar con un tile de margen; ningún lugar sobre
  la plaza, la aparición o la salida; la fuente necesita su plaza y el
  tile de aparición adentro; ninguna construcción ni cartel sobre un
  lugar ni sobre lo despejado; todo alcanzable (lugares y construcciones). Lo que
  deja el propio lugar no lo bloquea (se valida el pueblo ya movido).
- Volver un lugar a su posición de siempre lo saca de `marks`; con
  todos en su lugar el plano vuelve a ser el de siempre.

### 3.4 Casas de habitantes (v0.30.0)

- Construcción CASA (`resHouseGold` de oro + `resHouseMat` tablas;
  gris con el motivo si no alcanza), 3 × 3 de tile sólido (`Tile.house`,
  pasto debajo y el sprite encima), con 3 niveles (el sprite cambia por
  nivel). Se pone, mueve y borra como lagos y huertas, con el candado de
  § 1.3; no se funde con otras ni tiene cofre. Sus opciones: ASIGNAR A
  <habitante> (los invitados), MOVER, BORRAR (quien vivía queda sin
  casa). Subir de nivel la casa (con clic en ella o desde la
  pantalla del habitante) es el
  pedido más común del habitante y abre mejores servicios.
  JSON de la construcción: `k: casa`, `lv`, `rs` (habitante).
- v0.42.6: también se asigna desde el diálogo del habitante sin casa
  (ASIGNAR CASA, overworld_biomes.md § 10.1.1): modo de elegir con la
  cámara de la edición, sin paleta ni franjas; las CASAS libres en
  verde, las ocupadas en gris; clic elige y el panel de la derecha
  confirma "Asignar casa a <NPC>" (Esc deselecciona / sale). Una CASA
  habitada muestra junto a la puerta el prop del campamento del oficio
  de quien vive ahí.
- Los pedidos de camino, faro, huerta o muelle se cumplen construyendo
  eso a menos de 6 tiles de su casa.
- Arte (v0.49.26): casa de frontón con tejas, en el estilo de la ARMERÍA
  y la TIENDA (`tool/export_house_sprites.dart`). Nivel 1: una ventana,
  farol y leña; nivel 2: dos ventanas con jardineras, chimenea y ojo de
  buey en el frontón; nivel 3: además ojo de buey iluminado, alero sobre
  la puerta, barril y macetero. Tres variantes de color: v0 tejas
  terracota sobre entramado de yeso (`items.vida_casa_<nivel>`), v1
  pizarra sobre tablas y v2 musgo sobre piedra
  (`items.vida_casa_<nivel>_v<1|2>`). La variante sale de la esquina de
  la casa (`MapFarmLayer.houseVariant`: `(7x + 13y) mod 3`), así que no
  se guarda nada; si falta la variante en el manifest se usa la v0.
  Mismo tamaño (48 × 48) y puerta abajo al medio. Capturas:
  `docs/preview/town_houses_v2.png` y `town_houses_before_after.png`
  (`shop_interior_art_test.dart` con `PREVIEW=1`).

## 4. Mapa (`TownPlan`, determinista)
### 4.1 Sin caminos del pueblo (protocolo 113)
- El pueblo no traza ningún camino, ni fijo ni automático, y poner o
  mover nunca crea uno. Los únicos son los que pintan los jugadores
  (§ 4.6). En un mundo guardado, los del pueblo desaparecen al cargarlo
  y los pintados quedan como estaban.
- **Llegar es a pie, también por el pasto** (`TownPlan.walkable`, desde
  donde aparecen todos). Un lugar o casa con libre el tile de su puerta
  (`TownPlan.doorOf`) necesita que se llegue a ese tile; lo demás,
  cualquier tile a su lado. Los cercos no cuentan. Lo que no llega queda
  en `TownPlan.unreached` (la salida es `@exit`).
- `TownAccess.cutsOff`: no se puede poner ni mover algo que deje sin
  llegada a un lugar, una construcción o la salida ("Así no se puede
  llegar a algo del pueblo"). Lo que una partida vieja ya tenía cortado
  no traba la edición, salvo que sea lo que se pone o mueve.
- **Salida sur** (`TownPlan.exitOf`): un claro de 2 × 3 entre los árboles
  del borde, en la columna de la fuente. Se viaja desde ahí con o sin
  camino pintado (`WorldRules.isTravelTile`); en los biomas sigue siendo
  el tile de camino.
- El trazado viejo (`TownPlan._lanes`) no se dibuja ni reserva: solo
  evita que carteles, cofres, árboles sueltos y lugares tardíos cambien
  de lugar en los mundos guardados.
- El plano se cachea por lados, lugares, construcciones y caminos
  pintados.

### 4.2 Lagos que se funden
Un lago puede tener varias partes (rectángulos). Al poner o mover un
lago (o huerta) que pisa otro del mismo tipo o comparte un lado con él
(tiles ortogonalmente vecinos), quedan uno solo; tocarse solo por una
esquina (diagonal) o dejar un hueco de 1 tile o más los deja separados.
El resultado conserva el id (y con él el cartel) del más grande (empate:
el que estaba antes en la lista), todas las partes y la suma de peces,
cofre, semillas y ayudantes (v0.31.2). El editor dibuja el contorno de la
unión (no de cada parte) y, en el fantasma, el contorno del resultado
fundido antes de confirmar. Orilla: las
esquinas exteriores de cada parte son pasto; en un lago fundido, la
mitad de esas esquinas (según un hash del tile) muerde también los dos
tiles vecinos. Muelles: en cada parte, (derecha, fila 2), (derecha,
anteúltima fila) y (columna 4, arriba) si quedan en la orilla; para el
lago base dan los mismos tres de antes.

### 4.3 Carteles
Cada construcción tiene un cartel con su nombre (LAGO / HUERTA) encima,
que se mueve con ella (`TownPlan.signOf`). Huerta: 2 tiles a la
izquierda de su esquina superior izquierda; si ahí está el
trazado viejo (§ 4.1), un lugar u otra construcción, prueba una fila más abajo, después 1 tile
a la izquierda (dos filas) y por último a la derecha. Lago: dos tiles a
la derecha de su borde, en la segunda fila (alternativas: pegado a la
derecha, una fila más abajo, a la izquierda). El del lago base queda en
(12, 15) como antes; el de la huerta base, en (18, 18) (los dos tiles a
la izquierda son del trazado viejo).

### 4.5 Puertas despejadas (v0.49.31)
Ningún árbol suelto (`TownLayout.trees`) se pinta en la fila justo al
sur de un lugar (de una columna antes a una después) ni en el tile de
llegada debajo de su centro (los dos del medio si el ancho es par):
`TownPlan.doorClearance`. Como el plano se arma de cero en cada carga,
los pueblos guardados con un lugar movido o reubicado (la TIENDA, un
lugar tardío) quedan arreglados sin migrar nada. El borde de bosque del
mapa no es decorado y no cambia.

### 4.6 Caminos dibujados (protocolo 113)

La herramienta CAMINOS (§ 1.7) pinta caminos a mano, de a un tile.

- Panel a la derecha (`TownPathPicker`): PINTAR / BORRAR, los materiales
  como casillas de INVENTARIO (miniatura del arte) y debajo el detalle del
  elegido (nombre en Título, costo y nivel en Detalle, descripción en
  Cuerpo). Un material bloqueado va gris y no se elige; su tooltip (ancho
  y letra fijos del DS) dice el costo y el motivo. Al entrar se elige el
  mejor material que el nivel del pueblo ya habilita.
- Pintar: clic y arrastrar (sin huecos aunque el mouse vaya rápido).
  Borrar: el modo BORRAR del panel, Shift o el botón derecho. Arrastrar
  no mueve la cámara en CAMINOS (queda WASD / flechas).
- Nada va encima de otra cosa. Un camino va dentro del pueblo (sin la
  fila de árboles), sobre pasto o camino, nunca sobre un lugar, una
  construcción (huerta = parcelas, lago = agua), su cartel o cofre ni una
  decoración (`PathRules.tileError`). Ahí el pincel sale rojo y una ficha
  al lado del mouse dice el motivo ("Ahí ya hay algo"). Las decoraciones
  tampoco van sobre un camino dibujado ("Ahí hay un camino dibujado").
- **Luces sobre caminos (v0.49.62, pedido del dueño):** faros y
  decoraciones de luz (farolito y demás con `light`) sí van sobre un
  camino dibujado, y se puede pintar camino debajo de ellas; no lo
  tapan ni lo devuelven. Así un pueblo todo pavimentado se puede
  iluminar.
- Construcción sobre caminos dibujados: se permite y esos tiles se
  BORRAN y se DEVUELVEN (oro y material, al costo de hoy) a quien pone o
  mueve (`PathRules.dropCovered` + `refund`, en el anfitrión después de
  `place` / `move`, también al mover un lugar). Antes de confirmar, el
  fantasma marca esos tiles en el color de peligro.
- Saves viejos: al cargar (`TownState.fromJson`) se descartan los tiles
  dibujados (o el viejo `stone_path`) que quedaron debajo de algo, sin
  devolver nada.
- Orden de dibujo: los caminos son suelo. `PathLayer` se dibuja en la
  pasada de suelo, antes que parcelas, carteles, casas, lugares, adornos
  y personajes, y solo en tiles que el plano deja como camino.
- También se pinta en la plaza y en la salida. Se borra cualquier camino
  (todos son pintados). Borrar no devuelve nada (como las decoraciones).
- Materiales (`kTownPaths`, `game_engine/data/path_catalog.dart`), costo
  POR TILE pintado; números en `kTuning[TuningId.town]` (Editor → Balance
  → Pueblo):

| id | es-AR | en | oro (`*Gold`) | material (`*Ore`) | nivel del pueblo (`*Level`) |
|---|---|---|---|---|---|
| `dirt` | Tierra | Dirt | 2 | — | 1 (Caserío) |
| `stone` | Piedra | Stone | 6 | mena de cobre × 0 | 2 (Aldea) |
| `rune` | Adoquín rúnico | Runic cobble | 15 | mena de bronce rúnico × 1 | 3 (Pueblo) |

  El nivel del pueblo es el de renown_town_growth.md § 5.1 (índice de
  `townTiers` + 1). Orden de los motivos (`PathRules.lock`): nivel
  ("Necesitás pueblo nivel 3 (ahora: nivel 1)") → oro ("Te falta oro
  (2/6)") → material ("Te falta mena de bronce rúnico (0/1)").
- Autotile por material: cada tile mira a sus vecinos N / E / S / O que
  son camino DEL MISMO material (`PathRules.mask`, `Autotile.mask4`; los
  fijos y automáticos cuentan como Tierra) y elige una de 16 piezas:
  borde oscuro + claro en los lados abiertos, esquinas redondeadas.
- Arte: `items.vida_path_<id>_<0..15>` y `vida_path_<id>_icon` (paleta),
  pixel art 16×16 de `tool/export_path_sprites.dart` (tierra apisonada
  con huellas; Piedra: adoquines grises en hilera trabada, juntas de 1 px
  y luz arriba, con las hileras atravesadas al sentido del camino;
  adoquines de pizarra con borde de bronce y alguna runa celeste). Se cambian en el manifest sin tocar Dart. Se
  dibujan sobre el tile de camino y el vestido del pueblo
  (`PathLayer`).
- Red: `town {o: paintPath, id: <material>, x, y}` y
  `town {o: erasePath, x, y}` (tile del mapa), uno por tile. El anfitrión
  valida candado (§ 1.3), nivel, costo y tile (`PathRules.paint` /
  `erase`) y cobra a quien pinta.
- Guardado: `TownState.paths` (tile del pueblo base → material), JSON
  `pth: [[id, x, y], …]` ordenado por fila. El viejo `stone_path` de las
  decoraciones (cozy_life.md § 2) se migra al cargar a un camino de
  Piedra en el mismo tile, y ya no está en la paleta.

## 5. Lagos y huertas
- 5.1 Capacidad de un lago: `max(lakeMin, tiles × lakePerTile)` (2;
  0,2: el base tiene 10, uno de 6 × 6, 7). Rareza: `lakeZoneRare` por
  cada 36 tiles por encima de 48 + cría (`farming.md` § 7).
- 5.2 Se pesca en el lago más cercano: su tabla (las especies del
  pueblo + sus soltados) y su rareza. La pesca automática usa los
  soltados de todos.
- 5.3 Borrar: un lago pierde sus peces (la confirmación lo dice). Una
  huerta devuelve una semilla por parcela plantada a quien la borra (la
  opción amable: el cultivo se pierde, la semilla no). Lo arado vacío
  se pierde.
- Mover una huerta conserva sus parcelas (van relativas a su esquina).
- AGREGAR ESPECIES (en las opciones del lago) suelta peces de la bolsa
  en ese lago. La pestaña PESCA Y CULTIVO sigue con SOLTAR EN EL LAGO:
  va al lago más cercano. Soltar lo puede hacer cualquiera (son sus
  peces); construir, mover, borrar y ampliar, quien tiene el candado (§ 1.3).

- Huertas pegadas también se funden (v0.25.5): una huerta más grande con
  las parcelas, semillas, ayudantes y cofre de las dos.
- Opciones de una huerta o un lago: GRANJEROS / PESCADORES con CONTRATAR
  AYUDANTE y DESPEDIR (farming.md § 8.1). Cada construcción tiene un cofre
  al lado del cartel, en la misma fila (nunca arriba ni abajo): del lado
  de afuera y, si ahí no entra (borde, construcción, cartel o
  trazado viejo), del otro (`TownRules.chestOf`, v0.32.2). AGREGAR ESPECIES es una grilla: elegís el pez, ves
  el detalle y SOLTAR EN EL LAGO.

### 5.1 Cercos (autotile)
- El CERCO y la TRANQUERA (`fence`, `fence_gate` en `kFarmDecos`, mismo
  costo `decorFenceCost`) se ponen de a una casilla y **no se rotan**:
  cada pieza mira a sus vecinas N / E / S / O que también son cerco o
  tranquera (`Autotile.mask4`, bit 1 N, 2 E, 4 S, 8 O) y elige una de 16
  piezas: poste solo, punta, recta, esquina, T y cruz
  (`Autotile.shape`, `CozyRules.decorSprite`). Poner o sacar una pieza
  rehace las vecinas en el mismo cuadro: el dibujo se deriva, no se
  guarda.
- La tranquera va N-S solo si sus vecinas son N/S y ninguna E/O; si no,
  E-O. Se une al cerco como una pieza más.
- Arte: `items.vida_decor_fence_<0..15>`, `vida_decor_fence_gate_h/_v`
  (y `vida_decor_fence` / `vida_decor_fence_gate` para la paleta),
  píxel 16×16 de `tool/export_building_sprites.dart`; se cambian en el
  manifest sin tocar Dart.
- Guardado y red: sin cambios de formato (`dc: [id, x, y]`); un save
  viejo con cercos se ve conectado al cargarlo.
- **Colisión (v0.49.39):** el CERCO es sólido; la TRANQUERA y los huecos
  que deja el jugador al construir se cruzan. Lo mismo el cerco del
  patio de gallinero / establo (su tranquera se cruza; animals.md § 3.1). El mapa
  del pueblo lleva esas casillas en `GameMap.blocked`
  (`MapGenerator.fenceSolids`); `WorldRules.isSolid` las cuenta, así
  que la predicción del cliente (`stepPlayer`) frena ahí, y el host
  rechaza un `MoveAction` que entra en un cerco
  (`WorldRules.hitsFence`). Quien quedó encima de un cerco recién puesto
  puede salir caminando. El resto de las decoraciones no es sólido.
  Test: `test/game_engine/fence_collision_test.dart`.

## 6. Carteles con el mouse
Solo el mouse sobre un cartel (jugando o editando) muestra un tooltip
de tamaño fijo: LAGO con cada especie una vez y "N/M soltados"; HUERTA
con cada cultivo plantado una vez y "6 de 12 parcelas" (plantadas /
tiles de la huerta). Los dos suman la línea de ayudantes ("Granjeros 1 /
2 · cada uno atiende 8 parcelas", con las semillas del granjero) y el
cofre. Las parcelas y el agua no tienen tooltip.

## 7. Datos
### 7.1 `TownState`
`sides` (lado → ampliaciones), `builds` (lista de `TownBuild`: `id`,
`kind`, `parts` en coordenadas del pueblo base, `stock` si es lago,
`plots` relativas a la esquina si es huerta). `plots` y `stock` del
pueblo son vistas calculadas (todas las parcelas en coordenadas del
mapa; los peces de todos los lagos). Mundo nuevo: el lago base `l0`
(3, 14, 8 × 6) y la huerta base `h0` (19, 18, 4 × 3).

`marks`: lugar movido (`@forge`) → esquina en coordenadas del pueblo
base; solo los que no están en su lugar de siempre.

JSON: `sides {n,s,e,o}`, `builds [{id, k, p: [[x,y,w,h]], st?, pl?}]`,
`marks? {"@forge": [x, y]}` (sin `marks`, todo en su lugar: los saves
viejos no cambian), `pth? [[material, x, y]]` (caminos dibujados, § 4.6).

### 7.2 Migración de v0.23
Sin `builds`: `exp` pasa a ser ampliaciones al ESTE; cada zona i de
`zones` una construcción en el mismo lugar (franja i ÷ 2, norte si es
par): LAGO 6 × 6 en (33 + 8·franja, 7 | 14), HUERTA 6 × 4 una fila más
abajo; `stock` al lago base; las parcelas a la huerta que las contiene.

## 8. Red (protocolo 46; candado en 50, § 1.3)
`town {o: expand|place|move|remove|stock|hireHelper, id?, tg?, x?, y?}`:
`expand` con `id` = lado (`n`/`s`/`e`/`o`); `place` con `id` = la del
catálogo y (x, y) la esquina en tiles del mapa; `move` con `tg` y (x,
y) (`tg` = `@<lugar>` mueve un lugar fijo, § 3.3; v0.25.2, protocolo 46); `remove` con `tg`; `stock` con `id` = especie y `tg` = lago. El
anfitrión valida todo (pueblo, candado, reglas de § 3.2) y el pueblo
viaja en el estado.

## 8.1 Faros (v0.27.0)

CONSTRUIR suma FARO: 1×1, `faroCost` de oro, en pasto o camino, no es
sólido; MOVER y BORRAR como lo demás
(day_night_weather.md § 5). `TownState.lights` (`lt`).

## 9. Pendiente
- Otros tipos de construcción (decorado, corrales).
- Rotar construcciones y achicar lagos.
