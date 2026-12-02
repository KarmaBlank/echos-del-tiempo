# Spec: Minería y herrería (v0.44.0 → minas v2, protocolo 77)

Pedido del dueño: minas tranquilas en cada exterior de bioma, vetas que
se pican con un pico, materiales de herrería con sentido (mena → lingote
→ arma) y la Herrería como oficio de jugador, con Brann como camino para
quien no forja. Todo mínimo.

Código: datos en `lib/game_engine/data/smithing_catalog.dart`; minas en
`lib/game_engine/rules/mine_generator.dart`; reglas puras en
`lib/game_engine/rules/mining_rules.dart` (`MiningRules`,
`SmithCraftRules`); sala en `session_engine_mining.dart`. Tunables:
Editor → Balance → **Minería y herrería** (`TuningId.smithing`).

## 0. Lo que no cambia

- Esquirlas, Cristales y Prismas siguen siendo los materiales de
  **mejora de armas encontradas** (materials_economy.md). La herrería no
  los usa ni los da.
- Pueblo 100 % opcional (roles.md § 0): nada del camino crítico depende
  de minar o forjar; el balance de solo mazmorras no cuenta las armas
  forjadas.
- Clima y estaciones (weather_seasons.md): cada material tiene `seasons`
  (vacío = todo el año). `MiningRules.inSeason` lo aplica con
  `WeatherRules.season(día)`: un material fuera de temporada no sale de
  vetas de mina ni de mazmorra. Hoy todos los materiales tienen
  `seasons` vacío (sin cambio de balance).

## 1. Minas (v2, protocolo 72)

Código v2: catálogo de tiles y herramientas en
`lib/game_engine/data/mine_catalog.dart`; estado persistente en
`lib/game_engine/models/mine_state.dart`; generación en
`mine_generator.dart`; reglas puras en `mining_rules.dart` (niveles,
picar, bombas) y `mine_work_rules.dart` (vetas que vuelven, mineros,
vagonetas); sala en `session_engine_mining.dart`; dibujo en
`presentation/map/mine_layer.dart` y `map/mine_tiles.dart`.

### 1.1 Entradas

Cada exterior de bioma tiene bocas de mina (`Tile.mineEntrance`, `m`) con
el cartel `MINA` (encima de la boca; se oculta mientras un jugador está
parado frente a ella, para no tapar su nombre). **Único punto de
entrada para ubicarlas:** `MiningRules.entrances(lay)` →
`mineEntrances(lay)` en `mine_catalog.dart` (hoy devuelve
`BiomeLayout.mines`; otra rama puede cambiar las posiciones candidatas
ahí sin tocar el resto). El layout del exterior no cambia.

Lugares: nivel 0 = `mine:<bioma>:<i>`; nivel L > 0 =
`mine:<bioma>:<i>:<L>`. Se viaja del bioma al nivel 0 y entre niveles
vecinos (±1) (`MiningRules.canTravel`). E frente a la salida (`<`) sube
(o sale al bioma, frente a la misma boca); E frente al **pozo** (`>`)
baja.

**Prioridad de E (v0.48.1):** la piedra de paso de cada mina
(`WaystoneSite.mine`) queda a un tile de la boca y su alcance
(`waystoneReach`, 26 px) cubre todo el frente de la boca. Por eso
`nearMineEntrance` va **antes** que `nearWaystone`, tanto en `interact`
como en el texto del prompt: frente a la boca, E entra a la mina; la
piedra se usa parada frente a ella (su tile de acceso queda fuera del
alcance de la boca). Antes (v0.47.0–v0.48.0) la piedra ganaba y E solo
la activaba: nunca se podía entrar. El layout no cambia (sale de la
semilla del mundo), así que partidas viejas no necesitan migración.
Cubierto por `test/features/world/mine_entry_test.dart`.

#### 1.1.1 Piedras de paso dentro de la mina (protocolo 116)

Pedido del dueño: piedras de teletransporte en la entrada y en el pozo.
Reglas en `MineStoneRules`; son distintas de la piedra de afuera
(`WaystoneSite.mine`), que sigue igual.

- **Dos por nivel:** una en la esquina noroeste de la cámara de entrada y
  otra en la esquina suroeste del hueco del pozo. El último nivel no
  tiene pozo, así que lleva solo la de la entrada. No tapan `<`, `>`, la
  estación, el riel, la llegada ni al PNJ.
- **Mismo mapa:** se ponen al final, sin gastar números al azar. El
  resto del nivel sale igual, también en partidas viejas. Si ahí había
  una antorcha o una veta nueva, manda la piedra y no se borra nada
  guardado.
- **Uso:** E activa la piedra cercana, para ese jugador, y abre el
  panel. Desde una piedra activa se viaja a otra activa de **la misma
  mina**, en cualquier nivel. Se guardan junto a las de los biomas
  (`TownState.waystones`, clave `<jugador>|mine:<bioma>:<i>:s<piedra>`).
- **Panel:** una casilla por piedra y el detalle a la derecha, con
  VIAJAR. Las que faltan activar salen como desconocidas.
- **Red:** en el mismo nivel, `WaystoneAction`; a otro nivel,
  `TravelAction` con `stone` (`st`). El anfitrión revisa la distancia y
  que las dos estén activas. Cada uno viaja solo con sus compañeros; con
  una sala única, viaja el grupo, como con las escaleras.
- **Se distinguen de la roca (v0.49.56):** son de piedra clara y dan una
  luz celeste suave (`LightId.piedraMina`), estén activadas o no.
- Al activarla, su runa además brilla, solo para ese jugador.

### 1.2 Niveles (`mineLevels`, 3–5)

`MineGenerator.generate(bioma, i, nivel, semilla, params)`:
`mineW` × `mineH` tiles (72 × 48), determinista (mulberry32; semilla
FNV de `<mundo>|<bioma>|<i>|<nivel>`; **ya no cambia por semana**).

- **Primero cavar**: todo es roca maciza salvo la cámara de entrada
  (arriba al medio, con la salida, el lugar de la estación `Z` y la
  aparición), el lugar del pozo y unas pocas **cámaras chicas selladas**
  (`chambers`, radio `chamberMin..chamberMax`) a las que se llega
  cavando: cuarto con cofre (`chestRate`), hongos (`mushroomChance`),
  piedra con inscripción (`loreChance`), charco (`lakeChance`) o gruta de
  cristal (`grottoChance`). No hay pasillos ni redes de cuevas abiertas
  (`caveDensity` = 0; si se sube, aparecen bolsones abiertos).
- Roca madre de 2 tiles en el borde (`X`, irrompible) y formaciones
  irrompibles sueltas (`formations`).
- Arroyos chicos de decorado (`streamChance`): agua sellada en la roca,
  sin orillas abiertas, nunca un camino.
- Pozo al nivel siguiente siempre sellado en la roca, lejos de la entrada
  (el último nivel no tiene).
- Vetas en las paredes, visibles: brillan apenas a través de la roca
  (luz `veta`, escala `veinGlow` × `veinGlowRich/Deep/Gem`; más las
  raras, siempre tenue), así el jugador elige hacia dónde cavar.
- Vetas en la roca, en racimos (`veinClusters` + 3 por nivel, tamaño
  `veinSizeMin..Max`): común `r`, rica `d`, profunda `e`, gema `a`; los
  pesos (`wCommon`, `wRich…`, `wDeep…`, `wGem…`, más por nivel) hacen
  que lo hondo sea más rico.
- **Hallazgos ocultos**: gruta secreta sellada (`secretChance`) con gemas
  y, con `relicChance`, un **cofre reliquia magitec** (`U`); en las
  cámaras, cofres (`$`; al abrirlos el oro, el botín y a veces una
  semilla de arma **caen al piso** sobre el cofre, loot.md § 4c), hongos
  (`y`, dan fibra) y la **piedra con
  inscripción** (`&`; frases `ui.world.mine.lore.<n>`, **BORRADOR**).
- PNJ ocasional como en v1. **Sin enemigos**: la mina es un mapa lobby.
- Arte: tiles auto-ajustados (borde según vecinos) en
  `mine_tiles.dart`, colores de `MinePalette`; íconos de menas,
  lingotes, herramientas e insumos en el manifest (`vida_mine_*`,
  placeholders generados por `tool/export_mine_icons.dart`).

Más hondo es más difícil: golpes por roca `rockHits` +
`rockHitsPerLevel` × nivel (vetas × `veinHitMult`, cristal la mitad) y
pico mínimo `reqTierLv<n>`.

### 1.3 Picar

Con la mano PICO, E (o clic) sobre el tile al frente/apuntado manda
`MineAction(dig, x, y)`; mantener E sigue picando. El anfitrión valida
alcance (`mineReach`), ritmo (`tool<n>Swing`), roca madre y nivel de
pico; acumula golpes (`fuerza` del pico) hasta romper. Romper:

- Abre el tile para todos (persistente, § 1.10) y manda `MineDugEvent`.
- Veta: menas del bioma (`veinYield`: rica +`richOreBonus`, profunda y
  gema con raros); cristal con `crystalRareChance`; XP de Herrería
  `digXp`.
- Al cliente: chispas, 3 grietas según el daño, escombros, la mena
  "salta" hacia el jugador, sonido (`Sfx`).
- Con `mineBaitChance` (0.05), al romper una veta sale un cebo
  (`BaitRules.foundBait`, los comunes más seguido; weather_seasons.md).
- Los materiales fuera de temporada no salen (`inSeason`, § 0).

### 1.4 Vetas raras en mazmorras y jefes

Sin cambios (v1): `PoiKind.ore` en pisos de mazmorra y `bossCore` de los
jefes.

### 1.5 Vetas que vuelven (reemplaza el cambio semanal)

Los túneles quedan abiertos para siempre. Una veta original picada
"hace eco" y vuelve: tras `regrowSec` aparece en roca intacta a
≤ `regrowRadius` tiles de donde estaba, **solo donde nadie la ve**: fuera
de la pantalla de cada jugador del nivel (`regrowSafeTiles`) y de la luz
de cada antorcha que un jugador del nivel podría ver (a ≤ `kViewAcross`
× `kViewDown` tiles, la pantalla entera contra el borde del mapa). Una
antorcha que nadie ve no frena nada: si no, las que ponen los mineros
agotaban el nivel para siempre. Si hay roca intacta pero ningún lugar
oculto, espera; si ya no queda roca intacta en ese radio, busca en el
doble, y así hasta todo el nivel (nunca en el marco). (Lore: el futuro
inmutable "recuerda" la veta.) La roca no se vuelve a cerrar.

**Al guardar (v0.49.53).** El reloj de la sala arranca de 0 al cargar,
así que el mundo se guarda con los segundos que **faltan**
(`MiningRules.toSave` / `rebase`; las vagonetas en viaje y lo silvestre,
`BiomeRules`, igual). Antes cada sesión más corta que `regrowSec` volvía
a empezar la espera y las vetas no volvían nunca.

### 1.6 Herramientas, luz e insumos

Barra de herramientas de la mina (`ToolHud`, como ABONO/CEBO; 1–4 o
rueda/R): **PICO/TALADRO**, **ANTORCHA**, **BOMBA**, **ACEITE**.

- Picos (`kMineTools`): `pico` (inicial, nivel 0), `pick_copper` (1),
  `pick_frost` (2), `pick_ember` (3), `drill_echo` (4, **taladro**:
  mantener pica continuo). Cada uno: fuerza, ritmo, bonus de rendimiento,
  precio (`tool<n>Gold`) y lingotes (`tool<n>Ingots`). Se usa siempre el
  mejor que se tenga.
- **Oscuridad**: las minas son oscuras; el jugador lleva una luz chica
  (`LightId.minero`). **Antorchas** (`mine_torch`) se clavan en piso o
  pared; persisten por nivel y se recuperan al picar su roca. La luz
  fija se cachea por mapa (el mapa del nivel es el mismo objeto mientras
  no cambie un tile ni una antorcha) y solo se dibuja lo visible.
- **Bomba** (`mine_bomb`): mecha `bombFuse` s, rompe en radio
  `bombRadius` (redondo; nunca roca madre), sacude la pantalla.
- **Aceite de veta** (`vein_oil`): `boostSec` s con más mineral
  (`boostYield`) y raros (`boostRare`).
- Venta: AGROPECUARIO › MINERÍA. Fabricación: HERRERÍA › MINERÍA
  (lingotes; antorchas/bombas/aceite en tandas `…Batch`).

### 1.7 Mineros

En la estación del nivel (`Z`, se arma por `stationGold` + `stationIngots`
lingotes de cobre) se contratan mineros (`minerCost`; G contrata,
Shift+G despide; usan `HelperStat` del sistema de ayudantes).

**Límite por jugador y mina (protocolo 117).** Cada jugador tiene hasta
`minerMax` (3) mineros **en cada mina**, sumando todos sus niveles; los de
otras minas no cuentan. Ningún minero cambia de mina. El dueño es el nombre del
perfil (`MinerState.owner`, JSON `o`), como en § 1.11. El límite sigue
contando a los mineros de quien no está conectado. Cada uno despide solo
a los suyos **de esta mina** (primero los de este nivel); cualquiera puede mejorar un pico. Los mineros de partidas
viejas no tienen dueño: siguen trabajando, no cuentan para nadie y
cualquiera los despide desde su mina.

**Contratar en cada nivel (protocolo 117).** El minero viene con el pico
que pide ese nivel (`MineWorkRules.hireCost`). Cuesta lo mismo que
contratarlo con el pico inicial y comprarle cada mejora: `minerCost` más
la suma de `upgradeCost` hasta ese pico. Sin el oro o los lingotes no se
contrata, y G dice en pantalla solo lo que falta (también si ya tenés el
máximo). Los demás bajan solo si su pico alcanza.

**Id fijo.** `MinerState.id` (JSON `id`, > 0, único en el mundo) lo pone
el anfitrión al contratar, y a los viejos en su primer paso. `upgrade`
manda ese id, no la posición en la lista: si el minero cambió de nivel
mientras el panel estaba abierto, mejora al que se eligió.

**Bolsa.** Lo picado va a la bolsa del minero (`MinerState.bag`, JSON
`b`). Con `minerBag` (10) unidades o más camina hasta la vagoneta de
**su nivel** y la vacía ahí (a `kMinerDropTiles` de la estación). Si la
vagoneta no está, sigue picando hasta llenar la bolsa, y entonces espera
junto a la estación; al volver la vagoneta sigue solo.

**De nivel en nivel.** Sin vetas que su pico alcance y pueda romper,
vacía la bolsa, va a la estación y aparece en la del nivel siguiente más
profundo de la misma mina que tenga **estación armada** y una veta para
él; los niveles sin estación se saltean (no habría vagoneta). Si más
abajo no queda nada, vuelve al nivel más alto con vetas. Si no hay en
ninguno, descansa `minerRestSec` (15) y vuelve a buscar. Las vetas de los
niveles con estación también vuelven sin nadie en la mina; en un nivel
que alguien mira, la sala de ese jugador sigue cuidando que no crezcan a
la vista (§ 1.5). Al despedir un minero, su bolsa va a la vagoneta de su
nivel.

**Por qué está parado.** El panel MINEROS dice en el detalle de cada uno
qué hace (`MineWorkRules.statuses`, calculado en cada equipo con el estado
que ya llega a todos): `Trabajando`, `Lleva su bolsa a la vagoneta`,
`Espera a que vuelva la vagoneta` (si ya está en el pueblo: `Descargá la
vagoneta en el pueblo para que vuelva`) o `Sin vetas libres para su pico
en este nivel`. Sin vetas, si un pico mejor le daría trabajo acá o en
otro nivel de la mina con estación, agrega cuál necesita
(`MineWorkRules.pickNeeded`).

**Costo.** Los mineros de un nivel comparten los costos de cada baldosa
(`MineGrid`, por nivel de pico) en cada paso, y la ruta usa cubetas por
distancia. Lo mide `test/perf/miner_coop_perf_test.dart` (1, 4 y 8
jugadores por el protocolo real, en un solo proceso).

**Sin trabarse.** Dos mineros de frente en un túnel se cruzan
intercambiando baldosas si el otro no está picando.

Cada `minerStepSec` cada minero va a la veta más cercana por la ruta más
barata (caminar 1, cavar según golpes): si no hay camino, **cava túnel**
(más lento, `minerPower`), pone una antorcha cada `minerTorchEvery`
tiles, y lo picado va a su bolsa. Corre en la sala del mundo, aunque
nadie esté en la mina; se ven trabajando.

**Armar la estación (v0.49.19).** A `stationReachTiles` (1.5) tiles o
menos del lugar, sin necesidad de mirarlo, el aviso dice
`[E] Armar estación de vagonetas (₵oro, n lingotes)` (moneda de oro) y E
la arma aunque se tenga el pico en la mano: las interacciones (estación,
cofres, hongos, piedras de saber, NPC) le ganan a la herramienta, y
mantener E después no se convierte en golpes de pico. Los avisos de
herramienta nunca se cortan con "…": la caja crece y el texto baja de
renglón.

**Avisos siempre a la vista.**
- El aviso de herramienta (`ToolPrompt`) va centrado abajo y no se achica
  por el chat ni por la fila del grupo: si los toca, sube arriba de ellos
  (`_BottomLayout`). Los avisos del medio quedan arriba de él.
- Sin oro o lingotes, E dice **solo lo que falta** y cuánto (`Para la
  estación te falta: ₵50 · Lingote de cobre ×4`).
- Eso, el pico que falta, la roca madre, las piedras de saber y la
  estación del pueblo sin vagoneta salen también en pantalla, arriba del
  aviso de herramienta (`ActionNotice`), esté como esté el chat. Dura
  según DURACIÓN DE LOS AVISOS y Retroceso lo cierra.

- **Pico del minero** (`MinerState.tier`, 0–4, JSON `pt`): solo rompe la
  roca o la veta cuyo nivel pedido (`MiningRules.reqTierOf`: el del
  nivel de la mina, +1 para vetas profundas y de gema) sea ≤ su pico; lo
  demás lo rodea o lo saltea. Mejorar un pico cuesta
  `minerUpGold` × nivel de oro y `minerUpIngots` × nivel lingotes del
  pico de ese nivel (`MineOp.upgrade` con el índice del minero; lo valida
  el anfitrión). Al máximo pica todo.
- **Velocidad (v0.49.53).** Cada minero tiene su propio ritmo: un paso
  (caminar una baldosa o dar un golpe) dura `MineWorkRules.stepSec` =
  `minerStepSec` / (1 + `minerTierSpeed` × nivel de pico), es decir +25%
  por nivel y el doble al máximo. El anfitrión mira cada `tickSec` (0,1
  s) quién terminó (`due`); los demás conservan sus baldosas y su veta.
  Nunca pican en área. Usan el mismo pico y el mismo golpe que el
  jugador (`MineLayer.drawSwing`), hacia el bloque que pican
  (`digTarget`); si no pican, el pico va quieto al hombro.
- **Filtros de MINEROS:** ESTA MINA y OTRAS MINAS si hay en las dos; el
  conteo es el de esta mina.
- **Panel MINEROS** (`WorldPanel.miners`): E sobre la estación armada, o
  G al lado de un minero (como cualquier ayudante), lo abre. Grilla de
  los mineros de este nivel, los del resto de la mina y los propios de
  otras minas (ícono del pico, `N<nivel>`), con «Tus mineros en el
  mundo: n/máx» arriba y el detalle a la derecha: mina y nivel donde
  está, dueño, bolsa, pico actual y nivel, si rompe la roca/vetas de este nivel y
  las vetas profundas/gemas (con el nivel que piden), rinde `minerYield`
  en % contra un jugador, el siguiente pico y su costo (chip de costo:
  oro y lingotes, en rojo lo que falta) y MEJORAR (gris si no alcanza;
  MÁXIMO al tope). U en la estación queda como atajo: mejora el pico más
  bajo con la misma operación.
- **Movimiento y reservas (protocolo 107).** Lo decide el
  anfitrión en `MineWorkRules.minerStep` (Dart puro) y viaja en el
  snapshot:
  - **Reservas.** En cada paso los mineros eligen en orden; cada uno
    reserva su veta destino y la baldosa a la que entra (camina o pica).
    El siguiente saltea las vetas reservadas y nunca entra a una baldosa
    ocupada o reservada por otro minero, así que van a vetas distintas.
  - **Nunca comparten baldosa.** Al contratar, el minero aparece en la
    baldosa libre caminable más cercana a la estación. Sin veta libre,
    el minero queda quieto cerca; si comparte baldosa (partidas viejas),
    se corre a una vecina libre.
  - **Interpolación.** `MinerState` guarda la baldosa de origen
    (`fx`/`fy`, JSON `fx`/`fy`) y el segundo del paso (`at`, JSON `at`).
    La posición dibujada sale de `HelperMotion.walkThenWork` (la misma
    curva de caminar/trabajar que usan granjeros y ayudantes de corral
    vía `HelperMotion.workThenWalk`): camina de origen a destino en el
    primer 40 % del paso y después trabaja. Todos los clientes calculan
    lo mismo con la hora de la sala.
  - **Caminata procedural.** Mientras avanza, cada mitad de las
    piernas del sprite se levanta por turno (dos pasos por baldosa),
    el cuerpo sube 1 px y mira hacia donde va. Sale de la posición:
    los pies no patinan y todos ven el mismo paso (`drawWalker`).
  - **Herramienta.** Mientras camina el pico queda quieto en la mano;
    solo se balancea al picar.
- **Rinde menos que un jugador**: cada veta da `minerYield` (< 1) de lo
  normal en promedio, sin bonus de herramienta, aceite de veta, pasivas ni
  nodos de oficio. Se redondea al azar (`valor × minerYield + azar`, sin
  pasar lo que da la veta), así que una gema o un raro de 1 unidad sale
  con esa chance en vez de nunca (antes de v0.49.61 daba siempre 0).

### 1.8 Vagonetas

Vagoneta llena (`cartCap`) sale por riel al pueblo (`cartTravelSec`),
llega a la **estación de vagonetas del pueblo** (landmark `VAGONETAS`,
junto a la salida), rotulada con mina, nivel y bioma. E la descarga
(todo al que descarga) y vuelve vacía (`cartBackSec`). Todo lo decide el
anfitrión; en cooperativo cualquiera descarga.

- **Recoger en la mina** (protocolo 113): frente a la estación del nivel,
  con la vagoneta ahí y al menos 1 unidad, E (`MineOp.unload` con ese
  nivel) pasa toda la carga a la bolsa de quien la recoge, sin esperar a
  que se llene: `[E] Recoger mineral (n/max)`. La vagoneta queda vacía en
  su lugar, sin viaje. Cualquiera puede; lo que los mineros llevan encima
  no se toca. Con la vagoneta vacía o de viaje, E abre MINEROS.
- **Estación de 4 × 3 tiles** (protocolo 116), sólida y con dibujo
  propio (`Tile.cartYard`). Desde v0.49.56 hay **una sola vía en U**: al
  oeste, en una roca, dos huecos bajan bajo tierra. Del de arriba salen
  las vagonetas llenas y hacen **fila** hacia el este; la primera espera
  en la punta de la U (marcada en dorado). La línea de abajo va de ahí al
  otro hueco, por donde se van las vacías. Todo queda **dentro de la
  estación**: nunca hay riel fuera de sus 4 × 3.
- **Lugar en el pueblo** (`CartStationRules`): la posición se guarda en la
  marca `@cart_yard`, aparte de la vieja `@carts` (que queda solo para
  saber dónde estaba la estación de 2 × 1). Así ningún otro lugar, cartel,
  cofre ni árbol cambia de sitio. Sin marca, va al hueco libre más cercano
  a la estación vieja:
  - no pisa lugares (1 tile de margen), plaza, salida, construcciones
    (1 tile), ni, con su margen, carteles, cofres o árboles sueltos;
  - tampoco faros, decoraciones (cercas, portones, árboles) ni caminos
    pintados: **no se borra nada**;
  - el tile del frente se puede alcanzar y todo lo que se alcanzaba a pie
    se sigue alcanzando, contando las cercas.
  Al empezar la sesión el anfitrión guarda la posición
  (`CartStationRules.settle`) y ya no cambia sola. Todas las PC reciben
  esa marca con el pueblo.
- **Pueblo sin hueco:** queda la estación chica de 2 × 1 donde estaba
  (marca `@cart_small`), sin rieles. Se vuelve a intentar en cada sesión,
  y MOVER la pone ya de 4 × 3.
- MOVER pide los 4 × 3 libres, también de faros y decoraciones.
- **Animación** (`CartYard`, solo vista): hacen fila en el orden en que
  llegan. La de adelante **no se mueve hasta que se descarga**; recién
  cuando deja libre la punta avanza la siguiente, y después las demás,
  de a una. En la fila entran 4; el resto **espera bajo tierra** y el
  rótulo dice cuántas son. E descarga siempre la de adelante, que es la
  que llegó primero; si todavía está entrando, se va al llegar a la
  punta. Al llegar al pueblo ya están en su lugar, sin animación.
- Piso, rieles y vagonetas se dibujan debajo de los personajes; los
  rótulos, encima y uno por línea, con su lugar en la fila (1 = la de adelante).
  Vista previa: `docs/preview/mining_v2/05_town_cart_station.png`
  (`MINING_PREVIEW=1 flutter test test/features/world/town_cart_preview_test.dart`).

### 1.9 Sensación

Golpe animado, chispas, grietas, escombros, mena volando al jugador,
sacudida de bomba, ganchos de sonido (`Sfx`). Todo cliente (`MineLayer`).

**Golpe del pico.** El pico sale del hombro del jugador y
apunta al tile golpeado (de frente, de costado, arriba o abajo). Cada
golpe: bajada rápida (`MineLayer.strikeMs`), rebote (`recoilMs`) y
vuelta a levantarlo por encima del hombro durante el resto del ritmo del
pico (`tool<n>Swing`); mientras se mantiene E / el clic queda en alto
esperando el próximo golpe. Al impactar: astillas de roca que saltan
hacia el jugador, polvo que sube, un par de chispas, el tile tiembla
(`hitShakeMs`) con un destello breve y la grieta crece por segmentos con
el daño (hasta 8, con desconchados al final). Si el pico no alcanza
(§ 1.12) solo saltan chispas.

**Indicador de picado.** Sobre el tile que se está picando aparece el
mismo recuadro de objetivo que en la huerta (`drawTileTarget`), verde si
el pico lo puede romper y naranja si no, con una barra fina abajo que se
llena con los golpes dados sobre los que hacen falta (predicción local).
Se ve mientras se mantiene E / el clic y hasta `indicatorLingerMs`
(0,6 s) después del último golpe; al romperse el tile desaparece.
Vista previa: `docs/preview/mining_feedback.png`
(`MINING_PREVIEW=1 flutter test test/features/world/mine_feedback_test.dart`).

### 1.10 Guardado

`TownState.mines` (`mn` en el bloque del pueblo, también sincronizado a
los clientes): por nivel, tiles cavados, antorchas, hallazgos abiertos,
vetas que volvieron y sus relojes, estación, mineros, vagoneta y vetas
descubiertas por jugador.

### 1.11 Vetas descubiertas en el minimapa

El anfitrión, dos veces por segundo, marca como descubiertas para cada
jugador (por nombre de perfil, `MineLevelState.known`, JSON `k`) las
vetas a ≤ `discoverLit` tiles (su brillo se ve) y las que asoman en la
cara de un túnel (vecinas de suelo caminable) a ≤ `discoverView` tiles.
El minimapa de ese jugador las pinta del color de la veta mientras sigan
siendo veta; en la base del minimapa la roca, las vetas y los hallazgos
sellados se ven como roca. Una veta que vuelve (§ 1.5) aparece en otro
tile: hay que redescubrirla.

**Mineros en el minimapa.** Dentro de una mina, el minimapa marca a cada
minero del nivel (`MapMark.miner`) con la misma posición con la que se
dibuja (`MineWorkRules.minerPos`). Se ven los de todos: los propios son
más grandes y llevan borde; los ajenos y los que no tienen dueño, más
chicos y sin borde. Siempre están sobre suelo abierto, que la base ya
muestra, así que la marca no revela nada más.

### 1.12 Controles

Con PICO o TALADRO, E pica el tile al frente y el clic izquierdo el tile
clicado si está al lado del jugador (si no, el de al frente);
mantener E o el clic sigue picando al ritmo del pico (el taladro, sin
pausa); clics o toques repetidos también pican (el ritmo lo limita el
pico, y el anfitrión lo valida). Si el pico no alcanza, rebota y avisa
«Necesitás un pico mejor (nivel N)» (`ui.world.mine.need_tier`, como
mucho cada 2 s).
El tile clicado se mantiene mientras siga al lado del jugador; si camina
y queda lejos, el pico pasa al objetivo que elija el cursor de acción
(controls.md § Cursor de acción) o deja de picar, y la barra de progreso
de la roca lejana desaparece (el anfitrión ya rechazaba esos golpes; la
predicción local no debe mostrarlos).

**Pista de la boca (v0.49.63):** la boca de una mina profunda en un bioma
tiene un brillo suave (luz `boca_mina`, también de día, así se ve dentro
de una caverna oscura) y unos destellos de mineral adentro.

## 2. Materiales de herrería

Guardados en el perfil, `LifeSkills.ores` (JSON `ore`, tope 999 por
material). Ids en inglés; nombres en `data.materials.smith.<id>.name`.

| Bioma | Mena (nivel) | Lingote | Raro del bioma |
|---|---|---|---|
| Bosque | `ore_copper` Mena de cobre (1) | `ingot_copper` | `rare_amber` Ámbar de raíz |
| Ruinas | `ore_bronze` Mena de bronce rúnico (2) | `ingot_bronze` | `rare_cog` Engranaje antiguo |
| Cavernas | `ore_frost` Mena de hierro helado (3) | `ingot_frost` | `rare_rime` Cristal de escarcha |
| Grieta | `ore_ember` Mena de acero ígneo (4) | `ingot_ember` | `rare_magma` Corazón de magma |
| Abismo | `ore_echo` Mena de plata del eco (5) | `ingot_echo` | `rare_sand` Arena detenida |

Especiales: `schematic` Plano antiguo (receta, vetas de mazmorra) y
`guardian_core` Núcleo de guardián (jefes).

### 2.1 Colección de materiales

OFICIOS → Herrería → COLECCIÓN, sobre la plantilla compartida
`DsCollectionTemplate` (design_system.md § 6.1;
`lib/features/world/presentation/panels/smith_collection.dart`). Por
jugador,
`LifeSkills.oreLog` (JSON `ol`: `{id: [día, origen, total]}`): primer
hallazgo, origen (`mine:<bioma>`, `dungeon:<zona>`, `boss`, `smelt`) y
cuántos se encontraron en total. Usos por material, sacados de los datos
(`SmithCollection.usesOf`: `smelt`, `forge`, `rare`, `legend`).
`SmithCollection.entries(perfil)` devuelve cada material (id, ícono del
manifest, clave del nombre, descubierto y filas como clave i18n +
argumentos `ui.inventory.smith.col.*`); los no descubiertos van sin
filas (la UI los muestra como "?" gris, sin pistas).

UI: subtabs TODOS / MENAS / LINGOTES / RAROS / ESPECIALES y contador
descubiertos/total. Material descubierto: dónde se encontró (mina de un
bioma, veta de mazmorra con su bioma y zona, fundido en la forja o
guardián de zona), primer día, usos, rareza (color y etiqueta), total
encontrado y cuántos tenés. Tipografía por rol del sistema de diseño,
sin cortes; test de overflow en
`test/features/world/smith_collection_test.dart`.

### 2.2 Ingresos del herrero

- AGROPECUARIO › MINERÍA › VENDER: menas `orePricePerTier` × nivel,
  lingotes `ingotPricePerTier` × nivel (un lingote vale más que sus
  `smeltOre` menas + la fundición), raros `rarePricePerTier` × nivel,
  especiales `specialPrice` (`SmithCraftRules.sellPrice`). Lo que trae
  una vagoneta se vende igual.
- Armas forjadas: marca `smith-` en el uid; venden × (`forgedSellMult` +
  `forgedSellPerRarity` × rareza) sobre el botín de igual rareza.
- Pedidos de herrería: con la infraestructura de pedidos de vecinos, si
  alguien de la sala tiene Herrería, con `smithOrderChance` el pedido es
  un lote de lingotes (`smithOrderMin..Max`, nivel ≤ 1 + Herrería / 5),
  pagado × `smithOrderPay`.
- Pedidos de arma forjada (v0.48.x): desde Herrería `forgeOrderLevel`
  (la mejor de la sala), con `forgeOrderChance` por día y vecino
  (determinista; se tira **antes** que el lote de lingotes, y este antes
  que la comida) el pedido es 1 arma forjada (uid `smith-`) de un tipo
  del catálogo, rareza mínima ≤ mín(la que forja ese nivel,
  `forgeOrderMaxRarity`) y nivel de objeto mínimo `ingotIlPerTier` ×
  (nivel de lingote − 1) con nivel de lingote ≤ 1 + Herrería / 5. Id de
  orden `wpn:<tipo>:<nivelMín>`, `orderQ` = rareza mínima, `orderN` = 1.
  - Valor = `itemValue(nivelMín)` × fracción de venta de la rareza ×
    (`forgedSellMult` + `forgedSellPerRarity` × rareza) ×
    `forgeOrderPay`; `orderReward` usa ese valor (sin el × (1 + q) de
    las otras órdenes): XP de personaje, oro, relación y punto de árbol
    como siempre. Además da `forgeOrderXp` × (rareza mínima + 1) de
    Herrería a quien entrega.
  - Entrega: el jugador elige cuál arma (`TownAction(order, id: vecino,
    target: uid)`; sin `target`, la primera que sirva). El anfitrión
    valida tipo, rareza, nivel y la marca de forja; el arma equipada
    nunca cuenta ni se consume. Sin cambio de protocolo (`target` ya
    viajaba).
  - UI: la casilla de ORDEN muestra el ícono del tipo (acento de la
    rareza), "1 × {tipo} forjada ({rareza} o mejor, nivel N+)", cuántas
    tenés, las recompensas y, si sirven varias, un botón por arma para
    elegir. El diario la lista como "Tipo (nv N+)".

## 3. Fundir

En la FORJA del pueblo, pestaña HERRERÍA → FUNDIR: `smeltOre` menas +
`smeltGoldPerTier` × nivel de oro → 1 lingote. XP `smeltXp` × nivel por
lingote. Lotes ×1 / ×5. Cualquiera puede fundir.

## 3.1 Pantalla de HERRERÍA (v0.49.18)

Tres pestañas arriba, una por actividad, con verbo (nunca mezcladas con
los pasos de la forja):

| Pestaña | Qué hace |
|---|---|
| **FUNDIR** | menas → lingotes (§ 3). Línea de ayuda: los lingotes son el material para forjar armas y herramientas. |
| **FORJAR ARMA** | forja por piezas (profession_gear_v2.md § 3), paso a paso. |
| **HERRAMIENTAS DE MINA** | fabrica picos y suministros de mina con lingotes y oro (§ 1.6). No es una tienda: no se compra nada. |

FORJAR ARMA muestra un **stepper numerado** `1 Tipo › 2 Base › 3 Cabeza ›
4 Mango › 5 Engaste (opcional)` (átomo `DsStepper`): el paso actual
resaltado, los pasos elegidos con el ícono del material, cualquiera se
puede tocar. Debajo, una línea de ayuda por paso con la regla real (tipo =
forma; base = nivel de objeto y afinidad; cabeza / mango = color y
calidad; engaste = cambia la afinidad y suma calidad). Cada paso es la
plantilla TALLER (grilla tipo INVENTARIO, detalle a la derecha) con: qué
aporta esa pieza, la **vista previa** del arma (ícono con los colores de
cabeza y mango) con calidad, rareza y afinidad estimadas, y el costo.
ELEGIR pasa solo al paso siguiente. FORJAR queda gris con el motivo hasta
tener tipo, base, cabeza y mango.

Toda casilla tiene ícono (los peces desarmados muestran su pez; si falta
un sprite, el de su categoría) y tooltip con el nombre.

## 4. Forjar un arma

> **Desde v0.49.63** el tope de rareza de la forja propia lo dan los nodos
> de la rama Forja, no el nivel (smithing_forge_branch.md). La columna de
> nivel queda solo para los pedidos de forja de los vecinos.

HERRERÍA → FORJAR: grilla de bases del catálogo de armas (las de nivel ≤
el nivel de objeto posible), detalle a la derecha con lingote, rareza y
costo. `SmithAction(forge, base, ingot, rareza)`.

- Nivel de objeto = mín(nivel del personaje − `craftIlGap`, `ingotIlPerTier`
  × nivel del lingote). Las mejores armas siguen saliendo de las mazmorras.
- Costo: lingotes por rareza (`ingots<Rareza>`), materiales raros del
  bioma del lingote (`rare<Rareza>`, desde Raro) y `craftGoldPerIl` × nivel
  de objeto.
- Rareza por nivel de Herrería:

| Rareza | Nivel | Lingotes | Raros | Extra |
|---|---|---|---|---|
| Común | 1 | 3 | 0 | |
| Mágico | `lvMagico` 4 | 4 | 0 | |
| Raro | `lvRaro` 10 | 6 | 1 | |
| Épico | `lvEpico` 18 | 8 | 2 | |
| Legendario | `lvLegend` 25 | 10 | 3 | 1 Plano antiguo **o** 1 Núcleo de guardián |

- Legendario = un único (`LootRules.pickUnique`) con preferencia por la
  familia de la base elegida; usa el Plano si hay, si no el Núcleo.
- Mods, elemento y pasiva salen como un arma de cofre de esa rareza.
- XP: `craftXp` × (rareza + 1).

## 5. Encargo a Brann

HERRERÍA → BRANN (solo con Brann viviendo en una casa, roles.md § 4):
la misma receta, pero Brann pone el oficio. Paga `brannGoldPerIl` × nivel
de objeto en vez de `craftGoldPerIl`. Rareza máxima = la del encargo de
forja (`ResidentRules.commissionRarity`: oficio más alto + relación;
legendaria solo arraigado, con su objeto y el oficio en
`comLegendLevel`), y el legendario igual pide el Plano o el Núcleo. Da
`smithXpCommission` / 2 de Herrería a quien lo pide. Es la extensión
del encargo de forja de siempre, que sigue igual.

### 5.1 Dónde se pide

Desde el menú de Brann (**Encargar arma → ENCARGOS DE FORJA**), solo con
Brann viviendo en una casa; la HERRERÍA de la Forja ya no tiene filtro
BRANN. Arriba: lingote y rareza (hasta su tope). Grilla de bases de arma
(casillas de inventario, tooltip al pasar) y detalle: base, tipo, nivel de
objeto, costo, tiempo (al instante), su tope de rareza contra el propio,
la XP de Herrería que da, el oro extra y los modificadores **al azar**
(no se muestran tiradas).

## 6. Red

- Protocolo 71: `ore` y `ol` en `LifeSkills`, acciones `mine` y `smith`
  (`o`, `b`, `g`, `r`, `n`), `PoiKind.ore`, lugares `mine:<bioma>:<i>`.
- Protocolo 77 (minas v2, sobre las regiones de bioma del 76): `mn` en el bloque del pueblo; `mine` con
  `o` (op: dig, bomb, torch, boost, use, hire, fire, unload, buy, craft,
  sell), `x`, `y`, `i`, `g`, `n`; eventos `mDug`, `mBomb`, `mBlast`;
  lugares `mine:<bioma>:<i>:<nivel>`.
- Todo lo valida el anfitrión (distancia, veta lista, pueblo, costo,
  nivel, Brann). La Travesía rechaza todo.

## 7. Balance

Números en `kTuning[TuningId.smithing]` con etiqueta en Balance. Prueba
`test/game_engine/mining_smithing_test.dart`: el nivel de objeto
forjado queda debajo del personaje, la rareza respeta el nivel y un
Épico forjado cuesta al menos `ingotsEpico` × `smeltOre` menas.

## 8. Pendiente

- Arte final (tiles de mina, vagonetas, mineros, íconos: placeholders).
- Pedidos de vecinos de un arma forjada (hoy solo lotes de lingotes).
- Roca que se vuelve a cerrar (opcional).
- Frases de las piedras con inscripción: **BORRADOR**.
- Materiales de temporada: el gancho existe (§ 0) pero ningún material
  tiene `seasons` todavía.

## 9. Equipo de Herrería y sub-caminos (v0.50, protocolo 92)
Armas solo de forja (`forgeGearChance` desde Herrería `forgeGearLevel`)
y forja de pez de Brann: profession_gear.md § 4.2 y § 5. Sub-caminos:
Forja (`forge` / `forgeAffix`), Veta (`veinArea`: un golpe en una veta
rompe hasta N vetas vecinas, con el indicador de área en el mapa /
`rareOre`), Fundición (`smeltDouble` / `salvage`), Pico (`mineSpeed`:
swing más corto / `detect`: descubre vetas ocultas en un radio) y
Encargos (`orderPay` / `orderChest`). Los cofres de la mina pueden traer
semillas de arma (`seedMineChestChance`).
