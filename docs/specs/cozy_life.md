# Spec: Vida cozy (rama feat/cozy-life, protocolo Mundo 91)

Primer paso del orden del dueño. Sigue `design_pillars.md`. Código puro en
`lib/game_engine/rules/cozy_rules.dart` y `data/cozy_catalog.dart`; sala en
`session_engine_cozy.dart` (parte de `session_engine.dart`). Tunables:
Editor → Balance → **Regiones de bioma** (`TuningId.regions`, claves
`cozy*`, `gather*`, `search*`, `raft*`, `decor*`, `scarecrow*`).

Fuera de alcance (pasos siguientes): modo automático con R, widget de
escritorio, tienda, jefes e invocaciones.

## 1. Pesca cozy

- **Música:** pescando (o en balsa) fuera del pueblo suena `Music.cozy`
  (charango lento, 66 bpm, procedural en `tracks/cozy_theme.dart`) a
  `cozyMusicLevel`. En el pueblo sigue la ocarina de `Music.fishing`.
  No hay pista grabada: la pieza es procedural (hook en el catálogo de
  música; cambiar la pieza es cambiar el id).
- **Ambiente:** cada `cozyAmbGapMinSec`–`cozyAmbGapMaxSec` s suena, según
  el lugar y la hora, agua (`amb.water`), pájaros de día (`amb.bird`) o
  grillos de noche (`amb.cricket`), además del soplo/goteo de
  `biome_regions.md § 7.2.3`. Recetas procedurales en `sfx_recipes.dart`
  (sin archivos de audio; hooks `Sfx.amb*`).
- **Luciérnagas:** de noche, pescando o en balsa, hasta `cozyFireflies`
  puntitos de luz que flotan cerca del jugador sobre el agua
  (`fishing_layer.dart`).
- **Cámara y HUD:** pescando, la cámara se acerca un nivel entero del
  zoom del mundo (`worldZoomFishSteps`, ver `exploration.md § Cámara`,
  "Zoom del mundo"), con corte instantáneo; si el jugador ya está en el
  nivel máximo no hay acercamiento. El HUD baja a `cozyHudOpacity`. Al
  soltar la caña vuelve al nivel elegido por el jugador. El HUD, los
  menús y los paneles nunca cambian de tamaño ni de lugar. v0.49.28:
  reemplaza el acercamiento fraccional suave (`cozyFishZoom`,
  `cozyFishZoomSec`, quitados), que deformaba el pixel art.
- **Decorar la balsa:** cosmético, barato, en el pescador del bioma
  (pestaña BALSA). Piezas: farol (`raftLanternCost`), techito
  (`raftRoofCost`) y pintura (`raftPaintCost`, 4 colores). Comprar una pieza
  la prende; tocar una comprada la prende/apaga (la pintura es una sola a
  la vez). Se guarda en el perfil (`life.rd` compradas, `life.ro` puestas).
  Pantalla (v0.49.33): grilla de INVENTARIO (`LifeItemGrid`), sin precio
  debajo de la casilla; el precio (`₵`), si la tenés y si está puesta
  van en la ficha del mouse y en el detalle. COMPRAR gris sin oro, con
  el motivo en el tooltip.

## 2. Huerta cozy

- **Ambiente** (parado en una huerta propia del pueblo): azada al arar,
  agua al regar (eventos), pájaros de día, grillos de noche y lluvia sobre
  los cultivos cuando llueve (`amb.rain`).
- **Decoraciones** en EDITAR PUEBLO, como el faro (mismo flujo: elegir,
  apoyar, mover, borrar): cerco, espantapájaros, maceta y farolito. El
  caminito de piedra pasó a ser un camino de Piedra de la herramienta
  CAMINOS (town_editor.md § 4.6); los saves viejos se migran solos. 1×1, no sólidas, en pasto o camino. Costo `decor<Id>Cost`.
  Viajan en `town.dc` (`[[id, x, y], ...]`). Id estable `deco@x,y`.
- **Espantapájaros:** +`scarecrowQualityBias` de sesgo de calidad en las
  parcelas a `scarecrowRadius` tiles o menos (no se acumula). Opcional y
  chico (pilar 4).

### 2.0 Luces del pueblo (protocolo Mundo 116)

El farolito estaba en la pestaña de la huerta y no alumbraba: su luz
nunca llegaba al mapa de luz (lighting.md § 4). Ahora alumbra.

Desde v0.49.63 los **postes de farol del pueblo** (`town_lamp`, los que
aparecen al subir de nivel) también alumbran con la luz `farolito`.

- `FarmDecoDef.light` es la clave de `kLightDefs`. Toda decoración con
  luz va en la pestaña **LUZ** de CONSTRUIR, junto al faro, y lleva
  "Alumbra de noche". Alumbra de noche y se refleja con su color.
- Luces nuevas (`FarmDecoDef.found`): salen como **???**, con una pista,
  hasta que ese personaje las encuentra. Después se compran con oro.

| Id | Luz | Se desbloquea |
|---|---|---|
| `glow_mushroom` | `hongo_pueblo` | al juntar hongos en una mina |
| `echo_crystal` | `cristal_pueblo` | al romper un cristal en una mina |
| `glow_plant` | `planta_pueblo` | al ver una planta luminosa de orilla, a `glowSeeTiles` o menos |
| `relic_lamp` | `magitec_pueblo` | al abrir un cofre reliquia de una mina |

- Lo de las minas se gasta para todos: lo desbloquean todos los jugadores
  que estén en ese nivel. La planta, solo quien la ve.
- Se guarda en el personaje (`LifeSkills.glows`, JSON `gl`). Los saves
  viejos empiezan sin ninguna: antes no se anotaba quién las encontró.
- El anfitrión rechaza poner una sin descubrir (`CozyRules.decorLocked`).
  Las que ya están puestas las puede mover o borrar cualquiera que pueda
  editar.

### 2.1 Pararrayos (decoración magitec; protocolo Mundo 113)

Un mástil de bronce con un cristal de eco: un resto magitec del pasado
que todavía guarda la tormenta. Decoración nueva (`lightning_rod`), no un
nivel del espantapájaros: el espantapájaros no tiene niveles y el
pararrayos hace otra cosa (proteger, no sesgar la calidad).

- **Dónde se consigue:** en EDITAR PUEBLO, categoría huerta, como las
  demás decoraciones (mismo flujo: elegir, apoyar, mover, borrar). Precio
  `decorLightningRodCost` (150 de oro). Pide nivel `lightningRodLevel`
  (3) de Cultivo (`FarmingRules.level`); si no, la ficha queda gris con
  `Pide Cultivo N`. `lightningRodBuyable` (1): 0 lo saca de la venta
  (`No se vende todavía`) para una futura receta de taller.
- **Qué hace:** con tormenta, el rayo que iba a caer en una parcela a
  `lightningRodRadius` tiles o menos (5; distancia euclídea, como el
  espantapájaros) de un pararrayos cae en el pararrayos más cercano
  (empate: el primero puesto) y no hace daño: la parcela queda como
  estaba. Varios pararrayos no se suman: alcanza con uno en el radio.
  `CozyRules.lightningRodFor`.
- **Lo dice explícitamente:** la ficha dice "Protege las parcelas de los
  rayos en un radio de N tiles" (N = `lightningRodRadius`; en `main` no
  hay markup `**…**`, va en texto plano). Al ponerlo o moverlo, y con el
  cursor encima o elegido en EDITAR PUEBLO, los tiles que cubre se marcan
  en verde como el área de un ayudante (`TownEditLayer.drawRodCoverage`).
- **Al desviar:** el rayo se dibuja cayendo en la punta del pararrayos con
  un anillo de chispas celestes, suena el trueno y cada par agrega en el
  chat, en su idioma, "El pararrayos desvió un rayo: la parcela está a
  salvo." (`ui.world.ctl.rod_redirect`).
- **Red:** el evento `bolt` lleva `f: [x, y]` (la parcela a la que iba)
  cuando lo desvió un pararrayos; `x, y` son entonces el pararrayos.
  Protocolo Mundo 113.
- **Arte:** `items.vida_decor_lightning_rod` (16×16) en
  sprite_manifest.yaml, generado por
  `tool/export_lightning_rod_sprite.dart`.

## 3. Recolectar manteniendo E

- Las matas del exterior ya no se toman con un toque: **mantener E** (o el
  click) llena una barrita como la de la mina; al completarse se manda
  `ForageAction`. Soltar antes cancela. Con el mouse (v0.49.9, sin
  herramienta en la mano): mantener el clic sobre la mata (o un tile al
  lado) o sobre el árbol de enfrente hace lo mismo que mantener E
  (`gatherPress`, soltar = `gatherHoldEnd`); un clic sobre una parcela
  madura cosecha, como E. Los avisos dicen `[Mantené E/Clic]`.
- Duración: `gatherHoldSec × (1 − gatherSpeedPerLevel × (nivel de Cultivo
  − 1))`, nunca menos que `gatherHoldMinSec`.
- **Mantener = repetir (v0.49.16):** mientras E o el botón del mouse
  siguen apretados, cada `holdRepeatSec` s se vuelve a mirar el objetivo
  (E: lo de enfrente; clic: el tile bajo el cursor con las mismas reglas
  del clic, si no lo de enfrente) y, si hay uno válido, se hace la acción
  de nuevo: picar (el pico sigue a su ritmo de golpe y, con el mouse,
  apunta al tile al lado bajo el cursor), arar / plantar / regar /
  cosechar la parcela de enfrente, o empezar la barrita en la próxima
  mata o árbol. Caminar no corta el mantener; solo una barrita en curso
  se reinicia si cambia su objetivo. Cada objetivo se trabaja una vez por
  mantener (la misma parcela no pasa de plantar a regar sola; un árbol ya
  buscado hoy se saltea sin aviso). Hablar, abrir cofres o paneles,
  viajar y los santuarios siguen siendo de un solo toque: el repetir
  nunca llama a `interact`. En co-op cada repetición manda la misma
  acción que un toque.
- **PNJ de la mina** (minera / ermitaño): E o clic a su lado abre su
  cuadro de diálogo (panel `mineNpc`) con su frase del día; hablar tiene
  prioridad sobre picar (antes solo dejaba una línea en el chat y el clic
  con el pico picaba).
- **Buscar en árboles:** mantener E frente a un árbol común del exterior
  (tile `T`) busca. El anfitrión tira (`CozyRules.searchRoll`):
  semilla del bioma (`searchSeedChance`), hongo (`searchMushroomChance`),
  nido (`searchNestChance`: lombrices) o, rara vez, una **receta de abono**
  nueva (`searchRecipeChance`; si ya las sabe todas, una bolsa de abono).
  Si no sale nada: "Nada esta vez". Da `searchXp` de Cultivo.
- **Árboles buscables:** no todos. Cada día, cerca de `treeSearchFraction`
  (0.33) de los árboles del exterior con un lado caminable se pueden
  buscar; la elección es determinista por bioma + día + tile
  (`CozyRules.searchable`, hash FNV), igual en todos los pares sin estado
  extra en la red, y cambia al día siguiente. El anfitrión rechaza los
  demás y el cliente no muestra aviso frente a ellos. Los buscables se
  mueven suave y sueltan un par de hojitas de píxel (`TreeRustleLayer`,
  solo tiles en pantalla); una vez buscado hoy, se quedan quietos.
  En el pueblo no se busca (solo exteriores de bioma).
- **Límite diario:** cada árbol una vez por jugador por día; clave
  `wx:<jugador>:<bioma>:v<layout>:t<x>.<y>:<día>` en `town.daily` (misma
  poda y migración que el botín de la intemperie, `wild_loot_rules.dart`).
- **Recetas de abono** (`kCompostRecipes`): cosechas → bolsas de abono.
  Se preparan desde el diario de Cultivo (PREPARAR). Se guardan en
  `life.farm.rc`.

### 3.1 Hacha, semillas de árbol y árboles del pueblo (protocolo 111)

- **Hacha:** una sola, se compra una vez en HERRAMIENTAS (`axeCost`) y
  queda en el perfil (`farm.ax`). En un exterior, **R** la saca o la
  guarda (cerca del agua R sigue siendo la pesca). Se guarda sola al
  salir del exterior. Con el hacha en la mano, mantener E / clic tala en
  vez de recolectar o buscar. Todo árbol o mata al alcance tiene cursor y
  aviso: verde si se tala; naranja y con el motivo si no (árbol del
  borde o flor del eco, protocolo 112).
- **Qué se tala:** las matas y los **árboles sueltos**
  (`BiomeLayout.looseTrees`): todos los que están dentro del marco del
  mapa, también los bosquecillos, el claro de la flor del eco y los
  huecos rellenos (protocolo 112; se ven iguales que los demás). Solo
  el marco (2 tiles a los lados y arriba, 1 abajo:
  `BiomeLayout.isFrame`) delimita el mundo: no se tala. La flor del
  eco tampoco. La lista no cambia el azar ni el plano: los
  índices de matas y piedras guardados siguen valiendo.
- **Host:** `cozy` con `op: chop` y el tile. Valida el hacha, el alcance
  y que siga en pie. Lo talado queda en `TownState.felled` (JSON `fl`:
  bioma → base64, un bit por tile), compartido por todos y **no vuelve a
  crecer**. El estado de la sala solo manda el bioma del grupo; el
  guardado, todos. Cambiar la versión del plano lo borra (§ 7 de
  biome_exploration.md). Una mata talada conserva su índice, pero no se
  recolecta ni vuelve.
- **Semillas:** un árbol da `treeSeedPerTree` semillas del árbol de su
  bioma; una mata, una con `bushTreeSeedChance`. Caen como botín con
  imán (`tseed:<bioma>`) y van a `farm.ts`. Cada tala da `chopXp` de
  Cultivo. Tarda `chopSec`.
- **Árboles del pueblo:** EDITAR PUEBLO → filtro ÁRBOLES, uno por bioma
  (`tree_<bioma>` en `kFarmDecos`), dibujado con la vegetación de ese
  bioma. Cuesta 1 semilla, no oro; borrarlo la devuelve a quien lo borra.
  Es sólido: solo en pasto libre (nunca en caminos ni frente a una
  puerta) y nunca sobre un jugador. Crece al instante.
- Tampoco se puede poner o mover una construcción o un lugar si tapa
  un árbol (edificio, cartel, cofre o frente de puerta):
  hay que moverlo o sacarlo primero.

### 3.2 Árboles originales del pueblo (v0.49.60, protocolo 120)

- BORRAR también saca los árboles sueltos que ya venían
  (`TownLayout.trees`), para todos y al toque. **No dan semilla.** Los
  del borde no se sacan (`TownRules.looseTreeAt`).
- Quedan en `TownState.cleared` (JSON `ct`, coordenadas del pueblo base).
  El anfitrión valida el candado y que el árbol siga ahí
  (`TownOp.remove` con `tree@x,y`).
- Nada más se mueve: `cleared` solo cambia los tiles de `TownPlan`. Los
  lugares y la estación se siguen ubicando con la lista completa, y las
  entradas de corral se eligen como si los árboles estuvieran (solo si
  así no hay ninguna, se mira el pueblo sin ellos).

## 4. Diarios de oficio (DIARIO [J] → pestaña OFICIOS)

Subpestañas solo de los oficios que el jugador tiene (algo hecho):
PESCA (especies, récord, dónde y cuándo la pescó por primera vez:
`life.ff` especie → `[día, lugar, veces]`), MINERÍA (minerales y vetas
de `life.ol`), CULTIVO (cosechas de `cropLog`, semillas que tiene y
recetas de abono). Grilla con detalle a la derecha (`LifeItemGrid`). No
toca PERSONAJE → OFICIOS.

## 5. Red

Host autoritativo. Acción nueva `cozy` (`CozyAction`: `op` search /
raftDeco / compost, `id`, `x`, `y`). Nuevos campos: `town.dc`,
`life.rd`, `life.ro`, `life.ff`, `life.farm.rc`. **Mundo protocolo 91**
(otras ramas usan 89 → 90; esta rama salta a 91 para no chocar).
