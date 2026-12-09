# Spec: Mapa de viaje y exteriores de bioma (v0.26.0; todos los biomas en v0.29.0)

Estado: implementado en v0.26.0. Precisa `town_loop.md` § 2 y § 11b
(exteriores y refuerzos) y § 6 (dificultad por sala). Lore: únicamente
`docs/lore.md`. Números tunables en Editor → Balance → Pueblo
(`kTuning[TuningId.town]`).

Código: `lib/game_engine/data/biomes_catalog.dart` (lugares, layout del
Bosque, peces y semillas), `lib/game_engine/rules/biome_rules.dart`
(reglas puras), `session_engine_biome.dart` (acciones del host),
`panels/travel_panel.dart` (UI). Tests:
`test/game_engine/overworld_biomes_test.dart`.

## 1. Mapa de viaje

- Se abre con E en la **salida del borde sur** (las dos últimas filas):
  en el pueblo, el claro entre los árboles, sin camino (town_editor.md
  § 4.1); en cada exterior, el tile de camino. También con MAPA DE VIAJE
  en la fuente rúnica.
- Lista los lugares de `kBiomes`, en orden: PUEBLO, BOSQUE, RUINAS,
  CAVERNAS, GRIETA y ABISMO (v0.29.0). Un bioma todavía cerrado muestra el
  botón gris "ZONA N" con el tooltip "Se abre al llegar a la zona N".
- El lugar actual muestra ACÁ. VIAJAR lo toca cualquiera y mueve solo a
  quien lo toca (v0.33.0, free_movement.md).
- Viaje instantáneo (sin cinemática en esta pasada).

### 1.1 Desbloqueo (v0.29.0)
- Cada bioma tiene dos zonas (`BiomeDef.zones`); se puede viajar cuando el
  jugador que viaja tiene desbloqueada la primera (`unlockedZone >=
  zones.first`). Lo valida el anfitrión con el perfil de quien viaja
  (`canTravelTo`, v0.33.0).
- BOSQUE 1-2, RUINAS 3-5, CAVERNAS 4-6, GRIETA 7-8, ABISMO 9-10. Las
  familias de enemigos y su escala por nivel son las de cada zona.

## 2. Lugar del grupo

- `GameSession.place`: `null` = pueblo, si no el id del bioma
  (`bosque`). Viaja en el snapshot (`place`, protocolo 48).
- `SessionEngine.mapFor`: en `lobby` / `prep` sin misión, si `place` es
  `bosque` devuelve `MapGenerator.bosque(picked)`; si no, el pueblo.
- El mapa del exterior es `lobby = true` (zona segura, sin combate) y
  lleva `GameMap.place`; `WorldRules.townSpot` no ofrece los lugares del
  pueblo ahí, y la capa de la huerta, sus carteles y la edición del
  pueblo no se dibujan.
- Al volver de cualquier mazmorra (`toLobby`) el grupo aparece en el
  **pueblo** (ahí está el comerciante): `place = null`.

> **v0.46.0 (protocolo 73):** los exteriores de bioma ya no son mapas
> fijos: cada bioma es una región explorable generada por semilla del
> mundo (camino principal corto, senderos a lagos, minas, campamentos,
> piedras de paso, recolección estacional). La disposición de las
> secciones 3.x queda como referencia histórica; el comportamiento
> vigente está en `biome_regions.md`.

## 3. Exterior del Bosque

Todos los exteriores son un `BiomeLayout` de `kBiomeLayouts` (34 × 22,
mismo esqueleto: borde sólido, camino del sur, ramal norte a las dos
entradas, lago con dos muelles, matas, obstáculos y un habitante).
Mapa del Bosque: tema `bosque_ext`: borde de
árboles, camino de tierra del sur al cruce del norte, lago al este con dos
muelles, ocho matas y dos entradas de mazmorra; desde v0.35.0, a la
derecha de cada entrada, el portal de Ecos de esa zona (ecos_zone.md § 2).

### 3.1 Lago del Bosque
- Tabla propia `kForestFish`: Mojarra de sombra, Bagre de raíz (comunes),
  Trucha musgosa (rara), Lucio rúnico (épico) y **Salmón del Eco Quieto**
  (legendario: un eco del futuro que remonta un río que todavía no
  existe; siempre llega).
- Misma pesca de siempre (barra, caña, muelles con `dockBonus`, pity,
  botín del agua). Sin bonus de lago del pueblo (ni capacidad ni cría).
- Basura del Bosque: Hojarasca mojada y Rama empapada.
- La auto-pesca sigue usando el lago del pueblo.

### 3.2 Recolección
- 8 matas (`BosqueLayout.forage`) de 3 tipos: **Moras**, **Hierbas** y
  **Hongos**, que dan Moras del bosque, Hierba de rocío y Hongo ámbar
  (productos silvestres, bioma `silvestre`: van a la bolsa de cosechas
  con calidad normal y se venden al comerciante como cualquier cosecha).
- E a menos de 26 px del centro de la mata (**desde cozy_life.md § 3 se
  mantiene E** hasta llenar una barrita; más rápido con nivel de Cultivo;
  los árboles comunes también se revisan). El host valida distancia y
  rebrote; otorga y marca `TownState.wild["bosque:<i>"] = ahora +
  forageRespawnSec` (240 s). La mata se ve pelada (`Q`) hasta rebrotar.
- Cuenta como **Cultivo**: `forageXp × (rareza + 1)` de XP de Cultivo.
  Sin XP de personaje en esta pasada.
- Con `forageSeedChance` (0.12) también da una semilla del Bosque.

### 3.3 Semillas del Bosque
- `kForestSeeds` (peso): Helecho dulce (común, 0.7), Arándano de sombra
  (raro, 0.25), Seta del reloj (épica, 0.05). Son `CropDef` con bioma
  `bosque`: se plantan en la huerta del pueblo como cualquier semilla y
  pueden devolver semilla al cosechar.
- No se venden ni salen de los hallazgos de la huerta
  (`FarmingRules.rareSeed` solo sortea las del pueblo).

### 3.4 Entradas de mazmorra
- Pradera Esmeralda (zona 1) y Bosque Hondo (zona 2), con el arco de
  siempre (`ZoneEntrance`): E entra directo (v0.33.0: sin votación; se suma a amigos que ya estén),
  con el desbloqueo de siempre. El tablero del pueblo sigue andando igual.

## 4. Party

- Desde v0.33.0 (free_movement.md): **cada jugador va por su cuenta**.
  `TravelAction` mueve solo a quien la manda (y a sus compañeros de
  solitario). Pueblo, cada exterior y cada mazmorra son instancias
  separadas; `GameSession.place` es el lugar de la instancia.

## 5. Refuerzos

- Quien entra a la sala mientras el grupo está en una misión aparece en
  la llegada del piso actual (ya era así).
- Si hay batalla, entra a esa pelea (`BattleEngine.join`) con su primer
  turno en `reloj + intervalo × (1 + reinforceDelay)` (1 intervalo
  extra). En el tutorial no hay demora. Aviso en el chat.
- Los modos por ronda / por bando reparten turnos a su manera; la demora
  vale para la línea de tiempo (ver deuda).

## 6. Dificultad por sala

- `BiomeRules.roomSize(presentes, ausentes)` = presentes + ausentes ×
  `absentWeight` (0.6). `BattleEngine.start(roomExtra:)` interpola vida
  y ATQ de los enemigos entre el tamaño del grupo y el siguiente.
- Hoy todos los de la sala bajan juntos, así que `roomExtra = 0` siempre;
  la regla queda lista para la party dividida.

## 7. Tunables (Pueblo)

| Clave | Valor | Qué |
|---|---|---|
| `forageRespawnSec` | 240 | Rebrote de cada mata (s) |
| `forageSeedChance` | 0.12 | Chance de semilla del Bosque al recolectar |
| `forageXp` | 6 | XP de Cultivo base por recolectar |
| `reinforceDelay` | 1 | Intervalos extra del refuerzo en batalla |
| `absentWeight` | 0.6 | Peso de cada ausente en la dificultad |

## 8. Red y guardado

- v0.29.0: sin cambio de protocolo (los ids de bioma nuevos viajan en
  `place` y `travel` como texto).

- Protocolo 46: snapshot `place`; `town.wild`; acciones
  `{"t":"travel","p":"bosque"}` y `{"t":"forage","i":3}`. Host
  autoritativo en todo.
- `TownState.wild` se guarda en el mundo (`accounts/worlds/<id>.json`).
  Al cargarlo (`setWorld`) ningún rebrote espera más que
  `forageRespawnSec` (el reloj de la sala arranca de cero). Saves viejos
  sin `wild` cargan vacío.

## 3.5 Biomas de v0.29.0

Cada uno: tema propio (`map_themes.dart`, solo ahí los colores), lago con
5 peces (2 comunes, raro, épico, legendario) y 2 basuras, 9 matas de 3
productos silvestres, 3 semillas exclusivas (común 0.7, rara 0.25, épica
0.05) y un habitante. Misma pesca y recolección que el Bosque.

| Bioma | Tema | Lago | Peces (legendario al final) | Silvestres | Semillas |
|---|---|---|---|---|---|
| RUINAS | `ruinas_ext` | Estanque de engranajes | Carpa de cobre, Anguila de runa, Pez piñón, Barbo de relojería, Esturión de las Eras | Musgo de cobre, Liquen rúnico, Bayas de engranaje | Lirio mecánico, Calabaza rúnica, Olivo de las Eras |
| CAVERNAS | `cavernas_ext` | Lago helado | Pez de escarcha, Lenguado de cristal, Trucha de hielo, Lucio del eco frío, Pez del Invierno que Vendrá | Cristales de escarcha, Liquen azul, Hongos fríos | Nabo de escarcha, Flor de cristal, Lirio del eco |
| GRIETA | `grieta_ext` | Lago de brasas | Pez ceniza, Bagre de brasa, Salamandra del lago, Dorado ígneo, Pez del Último Fuego | Pimientos de brasa, Flores de ceniza, Raíces ígneas | Chile de volcán, Flor de brasa, Fruta de la forja |
| ABISMO | `abismo_ext` | Mar de ecos | Pez eco, Medusa del mañana, Raya del reloj, Pez paradoja, Leviatán del Futuro Quieto | Polvo de eco, Flores del mañana, Frutos paradoja | Trigo del eco, Rosa del futuro, Árbol paradoja |

- Basura: Engranaje oxidado y Placa rúnica rota (Ruinas), Estalactita
  rota y Guante helado (Cavernas), Escoria y Hueso chamuscado (Grieta),
  Arena de reloj y Manecilla perdida (Abismo).
- Día y noche / clima (day_night_weather.md): los exteriores son al aire
  libre salvo CAVERNAS (`SkyRules.undergroundThemes`): ahí no hay noche
  ni clima.

## 9. Habitantes de bioma (v0.29.0)

Uno por exterior, parado en `BiomeNpcDef.tile` con su sprite
(`items.vida_npc_<id>`, arte provisorio) y su nombre encima. E cerca (26
px) abre su pantalla: una frase (cambia con el día del mundo), el
beneficio que daría en el pueblo y sus semillas en la grilla de oficios
(`LifeItemGrid`, detalle a la derecha).

| Bioma | Habitante | Rol | Beneficio permanente (base + paso por nivel) |
|---|---|---|---|
| BOSQUE | Ilda | Herbolaria | Pociones curan +10 % (+5 %) |
| RUINAS | Velda | Archivista | Mazmorras: 1 sala revelada (+1) al entrar |
| CAVERNAS | Kael | Instructor | +5 % de XP (+3 %) para todo el grupo |
| GRIETA | Brann | Forjador | Mejoras de la forja 5 % (+3 %) más baratas |
| ABISMO | Oren | Vidente | Vida llena al volver y +3 % (+2 %) de vida máxima |

### 9.1 Comercio
- Vende las semillas común y rara de su bioma (`BiomeNpcDef.seeds`,
  precio en oro). Usa la acción de siempre `farmShop buySeed`: el
  anfitrión acepta una semilla que el agropecuario no vende solo si el
  grupo está en el bioma de quien la vende (`BiomeRules.vendorPrice`).
  Sin cambio de red.
- **Compra rápida**: en AGROPECUARIO, los insumos (semillas, cebos,
  abonos, antorchas, bombas y aceite) se compran de a ×1, ×5 y ×10,
  cada botón con su total; gris si no alcanza el oro o el lugar. En la
  tienda del habitante, ×1/×5/×10 eligen la cantidad. Las pociones
  (tope 9) van de a ×1 y ×5. El anfitrión rechaza, sin cobrar, los
  insumos de mina que pasarían `stackCap`.

#### 9.1.1 Mercancía según el oficio

Además de semillas, cada habitante puede vender **mercancía de su oficio**
(`BiomeNpcDef.wares`, lista de `NpcWare(id, tier, home)` en
`biomes_catalog.dart`; datos, no nombres en código):

- Un `NpcWare` es un id de `kSmithMaterials`; aparece en la tienda desde el
  nivel de relación `tier`, o siempre en su propio bioma si `home`.
- Precio (`ResidentRules.warePrice`): insumos y herramientas de mina al
  precio del comerciante (`MiningRules.price`); menas, lingotes y raros al
  precio que paga el comerciante × `resWareMarkup` (Balance, def. 2.0), así
  comprar nunca es mejor negocio que vender.
- Forjador (Brann): antorcha, mena y lingote de cobre desde el nivel 0;
  bomba y lingote de bronce desde 1; aceite de veta y lingote helado desde
  2; lingote ígneo desde 3; mena ígnea siempre en la Grieta.
- Herbolaria (Ilda) y el resto: solo semillas (no hay pociones como
  ítem de oficio todavía).
- Compra: la misma acción de siempre (`FarmShopAction buySeed`, sin
  cambio de protocolo); si el id es un material, el anfitrión valida el
  precio contra el stock del habitante (en su bioma o con casa en el
  pueblo), el oro y el tope `stackCap`, y lo suma a `life.ores`.
  `townSeedPrice` sigue igual (también devuelve el precio de la
  mercancía en el pueblo).
- Tienda: la misma grilla + detalle; los materiales muestran su tipo y
  nivel y van a los materiales de Herrería.

### 9.2 Campamento y paseo (v0.41.9)

Mientras vive en su bioma, cada habitante tiene un campamento chico
al lado de `BiomeNpcDef.tile` (`kNpcCamps`, `lib/game_engine/data/npc_camp_catalog.dart`):

- Una hoguera (`items.vida_camp_fire`) que da luz `campfire` (lighting.md
  § 3, titila). Una sola luz por campamento; entra al mapa de luz solo
  si el campamento cae cerca de la vista.
- Un objeto de su oficio al lado, a la misma escala (16 × 16):

| Habitante | Objeto (`items.vida_camp_<id>`) | Actividad |
|---|---|---|
| Ilda | `basket` (cesta de semillas) | se agacha a juntar semillas (chispas verdes) |
| Velda | `scrolls` (rollos de notas) | se agacha a anotar (chispas azules) |
| Kael | `dummy` (muñeco de práctica) | practica golpes (chispas blancas) |
| Brann | `anvil` (yunque chiquito) | martilla (chispas de brasa) |
| Oren | `orb` (orbe de vidente) | mira el orbe (chispas de eco) |

Los dibujos son provisorios y se cambian en el manifest o el editor.
Las cosas del campamento son decorado: no cortan el paso.

**Paseo.** `NpcCampRules.state(npc, time)` (puro) da la posición en px
y la pose a partir del reloj de la sala (`GameSession.time`), así todos
los clientes ven lo mismo sin mandar nada por la red (sin cambio de
protocolo). El tiempo se corta en tramos de `NpcCampRules.segment` (6 s);
cada tramo tiene un destino dentro de un radio `NpcCampRules.radius`
(1.25 tiles) del centro de su tile, sacado de un hash de (id, tramo).
Los primeros `walk` (2 s) camina en línea recta del destino anterior al
nuevo; el resto queda quieto. Uno de cada 3 tramos (por el hash) hace su
actividad durante la pausa: chispas del color del
oficio. Como los dos extremos caen dentro del círculo, toda la recta
también.

**Hablar.** E (26 px) y el clic usan la posición del paseo, no el tile
fijo. Al mudarse al pueblo el campamento desaparece (§ 10.1) y allá se
comporta como siempre.

## 10. Habitantes en el pueblo (v0.30.0)

El ciclo central: biomas → botín → pueblo → partidas más fuertes. Las
reglas están en `ResidentRules` / `ResidentState` (puras, con test); el
estado va en `TownState.residents` (JSON `res`, se guarda en el mundo y
viaja en el snapshot). Tunables en Editor → Balance → Pueblo (`res*`,
`order*`, `com*`). Red: protocolo 51 (netcode.md).

Pantalla del habitante (en su bioma o en el pueblo, E cerca): cuadro de
diálogo con HABLAR (§ 12) y el resto de las opciones; en cada ventana,
relación, etapa (solo si vive en el pueblo y estás ahí, § 12.1) y "Beneficio: …" con el del nivel siguiente; pestañas
TIENDA, ENCARGOS, PEDIDOS (orden del día y pedido), REGALOS y CASA, cada
una una grilla con el detalle a la derecha. Desde v0.41.9 la grilla usa
la casilla de INVENTARIO (44 px, solo ícono y marco de rareza, sin
texto debajo) con la ficha estándar al pasar el mouse (semillas: tiempo
de crecimiento, bioma, afinidad, precio); la TIENDA tiene la grilla a la
izquierda y el detalle (cantidad, total, COMPRAR) a la derecha, con alto
según la pantalla para entrar sin desbordes en 1280×720 y 1920×1080. Lo
mismo el PUESTO y el PEDIDO del pescador del bioma.

En el pueblo pasean de día (§ 10.1, del reloj de la sala) y de noche
están adentro. Un "!" encima si
tienen pedido u orden. La pantalla sigue con él aunque se aleje.

La relación sube con regalos (el primero de cada día del mundo: +1; se
aceptan productos silvestres, cultivos y peces de su bioma), encargos,
pedidos y órdenes.

### 10.1 Invitar
- Relación con el habitante (sube con encargos y pedidos cumplidos). Con
  `resInviteRep` (3) se lo puede invitar al pueblo.
- En EDITAR PUEBLO se pone una CASA (town_editor.md § 3.4) y se le
  asigna. Vive cerca de su casa (camina de día, adentro de noche) y
  conserva su servicio (su grilla de comercio, sus semillas).

#### 10.1.1 Mudanza (v0.42.6, protocolo 68)
- **Aceptar.** Al elegir INVITAR, el habitante contesta en el diálogo
  `invite_accept` de npcs.json (npc_editor.md § 1; "Sí, acepto. Me gustaría ir a tu
  pueblo.", texto del dueño) y queda solo ADIÓS. La invitación
  (`TownOp.invite`) se manda recién al cerrar el diálogo (ADIÓS, Esc o
  cerrar el panel por otro lado).
- **Salir del bioma.** El anfitrión marca `ResidentState.leftAt` (`la`,
  reloj de la sala). Desde ahí `ResidentRules.departure` lo lleva del
  punto de su paseo, por la ruta de `BiomeRouteRules.toTown` (v0.48.5),
  hasta el cartel **CAMINO AL PUEBLO** (`mainPath.first`, el borde sur
  del sendero) y de ahí sale por el borde, a `resWalkSpeed` px/s. La ruta
  es A* 4-direcciones sobre los tiles caminables del layout del bioma:
  nunca agua, pesca, lava, vacío ni sólidos; el sendero (`,`) y los
  puentes cuestan 1 y el resto del suelo 4, así que sigue el camino
  aunque sea un poco más largo. Desempate fijo y caché por (bioma,
  semilla, inicio): todos los pares calculan la misma ruta, sin red
  nueva. *Antes:* iba en L hasta x = 17 y cruzaba agua y lava; se desvanece en los últimos 24 px. Sale del reloj
  de la sala, así que todos lo ven igual. Al llegar (o si el reloj volvió
  atrás, otra sesión) el anfitrión limpia `leftAt` en cada tick
  (`settleDepartures`).
- **En el pueblo sin casa.** Aparece apenas se lo invita: sin casa da
  paseos cortos alrededor de la fuente rúnica (`ResidentWalkRules.plaza`,
  hasta 7 tiles, de día y de noche, solo por tiles libres) y lleva la
  marca de pendiente "!" (`QuestTrackRules.mark`) hasta tener casa.
  *Causa del bug de v0.42.5:* `ResidentRules.position` devolvía `null`
  sin casa, y el bioma ya no lo dibujaba por estar invitado: desaparecía
  de los dos lados aunque la invitación sí se guardaba.
- **Asignar casa.** Si hay una CASA libre, su diálogo en el pueblo
  ofrece ASIGNAR CASA (si no, la opción sale gris con el motivo). Abre la
  cámara de EDITAR PUEBLO sin paleta (como contratar desde la fuente) con
  las casas libres resaltadas; clic en una y confirmar "Asignar casa a
  <NPC>" (`TownOp.assign`, mismo candado de edición). Al confirmar se
  reabre su diálogo agradeciendo, según la hora:
  `house_thanks.day` de npcs.json (texto del dueño) o
  `house_thanks.night` (**BORRADOR**, a revisar por el
  dueño).
- **Rutina (v0.49.53).** De día pasea por el pueblo
  (`ResidentWalkRules`): sale de su puerta, va a un lugar a no más de
  `maxSteps` (22) tiles, se queda un rato y vuelve. Cada uno tiene su
  propio ciclo (44 a 68 s), momento de salida, pausas y destinos, así que
  no se mueven a la vez. Solo pisa tiles por donde se llega caminando
  (`TownAccess.reach`): nunca agua, cercos, árboles, corrales, faros ni
  cofres. Si la puerta está tapada, sale del tile libre más cercano de
  su casa; si está encerrada, se queda en la puerta. Todo sale del reloj de la sala y
  del pueblo: igual en todos y sin red. Al anochecer ya volvió a su
  puerta; de noche entra (no se ve).
  Salidas nocturnas: cualquier habitante con casa puede salir de noche
  (ver § 10.1.1 "Salidas nocturnas").
- **Vallas y decoración (v0.49.55).** Ningún habitante, con o sin casa,
  de día o de noche, atraviesa lo que está parado en el piso
  (`TownNpcRules.solids`): las vallas y árboles puestos, los cercos de
  los corrales y la decoración del pueblo por renombre y eventos (vallas,
  postes, estandartes, pozo, tablero y puestos), en el mismo lugar donde
  se dibuja. Pasa por las puertas de valla y los huecos. Los pescadores
  tampoco: si una valla corta la orilla, todos usan el tramo con más
  lugares. El granjero de corral camina siempre dentro de su cerco.
- **Casa con su oficio.** Al lado de la puerta de una CASA habitada se
  dibuja el prop de su campamento (§ 9.2: canasta, pergaminos, yunque…).
- Textos nuevos de la edición (`ui.town.edit.house_*`, `hint_house`) y
  `ui.town.npc.assign_house` / `no_free_house`: **BORRADOR**.

#### Salidas nocturnas (v0.42.7)
- **Quién.** Todo habitante con casa. Cada uno tiene su chance por noche
  en el tuning del pueblo: `resNightOut<Id>` (`resNightOutIlda`,
  `resNightOutVelda`, `resNightOutKael`, `resNightOutBrann`: 0,12;
  `resNightOutOren`: 0,3, el vidente sale más). Uno nuevo sin clave
  propia usa `resNightOutBase` (0,12).
- **Determinista.** `ResidentRules.nightOuting(town, npc)` tira con una
  semilla de (id del habitante, día del mundo): primero si sale, después
  cuál de sus motivos (`BiomeNpcDef.nightOutings`). Todos los jugadores
  ven lo mismo; no hace falta tocar el protocolo.
- **Adónde va.** Cada motivo (`NightOuting`) apunta a un lugar del
  pueblo (`TownSpot`) o a la HUERTA más cercana a su casa; si el lugar
  no existe en ese pueblo, a la fuente rúnica. Se queda frente a él, yendo
  y viniendo ±12 px (`ResidentRules.nightTarget`), sin salirse de los
  tiles libres; si el lugar está tapado, en el tile libre más cercano.
- **Al hablarle** de noche mientras está afuera, dice la frase de su
  motivo (en vez del saludo del día). El agradecimiento por la casa
  recién asignada tiene prioridad.

| Habitante | Motivo (`night.<id>` de npcs.json) | Lugar |
|---|---|---|
| Ilda | `ilda_garden`: espanta plagas y revisa los brotes | HUERTA |
| Ilda | `ilda_dew`: junta rocío curativo antes del alba | Fuente |
| Velda | `velda_lamp`: lee sus notas bajo la lámpara | Tablero |
| Velda | `velda_statue`: copia las runas magitec que brillan de noche | Estatua |
| Kael | `kael_watch`: vigila el portal por si vuelven los ecos | Portal |
| Kael | `kael_drill`: entrena a solas | Loot perdido |
| Brann | `brann_embers`: cuida las brasas de la forja | Forja |
| Brann | `brann_stock`: cuenta el stock bajo el farol | Armería |
| Oren | `oren_stars`: lee las estrellas (el futuro ya está escrito) | Estatua |
| Oren | `oren_fountain`: mira en el agua lo que todavía no pasó | Fuente |

Frases (**BORRADOR**, el dueño escribe el diálogo final; es-AR y en, zh-Hans
vacío):
- `ilda_garden`: "De noche la huerta se queda sola y las plagas lo saben.
  Vengo a espantarlas y a ver si los brotes aguantan el rocío."
- `ilda_dew`: "El rocío de la fuente cura mejor si lo junto antes de que
  amanezca. Así lo hacían los de antes, con frascos que brillaban."
- `velda_lamp`: "Bajo la lámpara del tablero se leen mejor mis notas. De
  día el pueblo hace demasiado ruido para pensar."
- `velda_statue`: "De noche las runas de la estatua se encienden apenas.
  Son del pasado, cuando las máquinas hablaban. Las estoy copiando."
- `kael_watch`: "Alguien tiene que mirar el portal de noche. Los ecos no
  avisan cuándo vuelven."
- `kael_drill`: "Entreno cuando no me ve nadie. El cuerpo aprende mejor
  en el silencio."
- `brann_embers`: "Una forja no se deja morir. Si las brasas se apagan,
  el mecanismo de abajo se enfría y cuesta una semana despertarlo."
- `brann_stock`: "Cuento lo que queda bajo el farol. Si mañana falta una
  pieza, prefiero saberlo hoy."
- `oren_stars`: "Las estrellas ya están donde van a estar. Yo solo las
  leo; el futuro no se mueve, pero se puede ver venir."
- `oren_fountain`: "El agua de la fuente refleja lo que todavía no pasó.
  Esta noche está tranquila. Eso es bueno."

### 10.2 Encargos
- Cadena de 2 a 4 pasos por habitante (`kResidentQuests`): recolectar,
  pescar, cultivar, bajar a una mazmorra de su bioma, vencer un élite.
  Cada paso da oro y relación; el último, un objeto único. Se ven en su
  pantalla y en un registro de encargos (FUENTE → REGISTRO DE ENCARGOS:
  subpestañas por habitante, grilla, detalle a la derecha). Valida el
  anfitrión; se guarda en el mundo. Los pasos de recolectar, pescar y
  cultivar se ENTREGAN desde la bolsa (lo que haya, hasta completarlo,
  en el bioma o en el pueblo); los de mazmorra y élite cuentan solos al
  ganar esa zona (o vencer un élite en ella) y pagan el oro a cada uno de
  la party.
- Cadenas: Ilda (hierbas de rocío ×3, trucha musgosa, helecho dulce ×2,
  Bosque Hondo; Frasco de Ilda), Velda (musgo de cobre ×3, pez piñón,
  Ruinas Cronales; Placa de Velda), Kael (cristales de escarcha ×3,
  trucha de hielo, élite del Laberinto Temporal; Silbato de Kael), Brann
  (raíces ígneas ×3, chile de volcán ×2, Grieta Ígnea; Martillo de Brann),
  Oren (polvo de eco ×3, pez eco, trigo del eco ×2, Abismo; Reloj de
  Oren).
- Objeto único: un recuerdo guardado en su estado (`relic`); mientras
  vive en el pueblo, su beneficio sube un nivel.

### 10.3 Etapas y beneficio
- Invitar: con `resInviteRep` (3), INVITAR AL PUEBLO en su pantalla.
- Recién llegado → Asentado (`resSettledRep` 5) → Arraigado
  (`resRootedRep` 12). Nivel del beneficio = etapa + nivel de su casa
  − 1 (+1 con su objeto único, −1 descontento, nunca debajo de 0; tope
  `resMaxTier`), permanente mientras viva en el pueblo y para todos los
  de la sala (lo aplica el anfitrión). Sin casa no hay beneficio. La
  FUENTE muestra un resumen.
- Valor: `res<rol>Base + res<rol>Step × nivel`. Su pantalla muestra
  "Beneficio: …" y el del nivel siguiente; la fuente, un resumen.

Desde la v0.48.x, Arraigado pide relación 10 (antes 12) y la relación
también paga hitos concretos (cofres, materiales, comidas, armas, Ecos):
ver roles.md § 9.

### 10.4 Pedidos, ánimo y edificio
- Cada `resRequestEveryDays` (2) días del mundo, si no tiene pedido,
  pide una mejora: primero subir su edificio (hasta `resMaxHouse` 3, oro
  `resHouseGold` × nivel más botín de su bioma; el sprite cambia por
  nivel y cada nivel abre mejores servicios: mejor stock, opciones de
  forja), después camino a la puerta, faro cerca, huerta o muelle. Se ve
  un "!" sobre él y en el registro.
- Cumplido (construido en la edición, valida el anfitrión): +
  `resRequestRep` (2) de relación y se le pasa el descontento.
- **Sin repetir (v0.49.53).** Solo pide lo que todavía no está cerca de
  su casa (`hasRequested`), y cada mejora que no es la casa se pide y
  paga una sola vez por habitante (`ResidentState.met`, guardado como
  `mt`): borrarla y volver a construirla no da más relación. Si no le
  falta nada, no pide. Un pedido ya abierto en una partida vieja se
  puede cobrar una última vez.
- **Ánimo (v0.49.63, town_mood.md):** reemplaza al "descontento". Un pedido
  que nadie aceptó nunca baja nada; si el grupo lo acepta (ACEPTAR) y vence,
  baja el ánimo. Triste varios días: el beneficio baja un nivel. Para que
  el pueblo suba de nivel, el ánimo promedio tiene que estar en contento.
- Subir la casa, en dos lugares con la misma acción y las mismas
  reglas: la ficha del habitante (CASA → SUBIR NIVEL) y EDITAR PUEBLO
  (clic en cualquier casa habitada: costo y SUBIR NIVEL). El botón
  gris muestra en el tooltip qué falta. Costo: `resHouseGold` × nivel de oro,
  `resHouseMat` × nivel tablas y `resHouseLoot` × nivel del primer
  producto silvestre de su bioma. Cumple el pedido de casa. Sprite por
  nivel (`items.vida_casa_<n>`).
- Los demás pedidos (camino: se llega a pie de la plaza a la casa; faro,
  huerta, lago: a menos de `resNearTiles` de la casa) se marcan con
  CUMPLIDO cuando ya están.
- Tienda: la semilla común siempre; la rara en su bioma o desde el nivel
  `resStockRare`; la legendaria del bioma desde `resStockLegend` (al
  triple de la rara). En el pueblo el anfitrión acepta `buySeed` de lo
  que vende algún habitante con casa.

### 10.5 Órdenes de entrega
Ver roles.md § 3 (pedido diario de pescados y cosechas, XP de personaje
con tope diario, oro, relación, puntos de árbol) y § 4 (encargo de forja
de Brann).

### 10.6 Cómo se aplica cada beneficio (anfitrión)
- Ilda: la poción cura 45 % × (1 + beneficio) dentro y fuera de batalla.
- Velda: al estar en un piso, sus primeros N PdI (N = beneficio) se ven
  en el mapa.
- Kael: la XP de cada batalla ganada × (1 + beneficio), para todos.
- Brann: la forja de estadísticas cuesta beneficio % menos.
- Oren: vida máxima × (1 + beneficio) y vida llena al volver de una
  misión.
- La Travesía y el tutorial no los usan.

### 10.7 Quieto mientras se habla

Mientras un jugador tiene abierta la pantalla de un habitante (del
pueblo o de su campamento de bioma), ese habitante se queda quieto donde
estaba, sin el saltito de caminar. Al cerrarla vuelve a su paseo: en
0,6 s se desliza desde donde quedó hasta donde lo pone el reloj de la
sala (sin saltar). El paseo sigue siendo función del reloj; lo que viaja
es quién habla con quién: el jugador manda `talk` (`npc` o nada al
cerrar) y el snapshot lo lleva en `tk`, así todos ven al habitante
detenido (protocolo 133). Lógica pura en `NpcHold`
(`game_engine/rules/npc_hold_rules.dart`).

## 11. Mazmorras oscuras (v0.32.0)

Las mazmorras de CAVERNAS (tema `cavernas`) son oscuras siempre y las de
ABISMO (tema `abismo`) en los pisos impares: ambiente casi negro, se ve
lo que alumbran los jugadores, las antorchas de pared y los braseros, y
los enemigos fuera de la luz no se dibujan (los jefes sí). Los
recolectables de los exteriores brillan un poco de noche. Detalle y
números en lighting.md § 3 y § 5.3.

## 12. Charla, arraigados y su puesto (v0.32.6)

> Los textos (saludos, temas, frases al invitar) y las cadenas de
> encargos viven en `assets/data/npcs/npcs.json` y se editan en el
> Editor → NPC (npc_editor.md).

Todos los habitantes (los cinco que se mudan y los cinco pescadores
nativos) usan el mismo cuadro de diálogo (`DsDialogueBox` +
`DsChoiceMenu`, ui_minimal.md § 10). Todo lo que hacen (tienda,
encargos, pedidos, regalos, casa, pedido del día, puesto, invitar) sale
de una opción del menú; no hay textos de sistema en la pantalla ("No se
muda al pueblo…" se fue).

### 12.1 HABLAR
- Opción HABLAR en todos, aparte de los encargos y la tienda. Cambia el
  menú a los temas abiertos; cada tema es 1 o 2 frases cortas y algunos
  abren sub-temas (VOLVER sube un nivel). Si quedan temas por abrir, un
  "…" gris dice "Volvé otro día".
- Datos en `kNpcTalks` (game_engine/data/npc_talk_catalog.dart): por
  habitante, saludos, temas (`TalkTopic`: charlas, pedidos y relación
  mínimos; dónde: siempre, solo en el bioma o solo en el pueblo) y, para
  los arraigados, la respuesta a la invitación y el nombre del regalo.
  Lore: solo docs/lore.md.
- Al abrir el diálogo dice un saludo al azar (sus saludos + sus frases
  de siempre). Si tiene un encargo nuevo para contarte, eso va primero
  (roles.md § 8.4).
- Frases sueltas en el pueblo (v0.13.5): las `ambient` pueden incluir la
  oferta de mudarse ("Llevame a tu pueblo…"). Cuando el habitante ya vive
  en el pueblo (`ResidentState.invited`), se usan sus `homeAmbient`
  (JSON `home_ambient`) en lugar de `ambient`, así nunca vuelve a ofrecer
  mudarse; si no tiene `homeAmbient`, siguen las `ambient`. Regla:
  `NpcTalkRules.ambient(npc, inTown:)`. Hoy tienen `homeAmbient` Ilda y
  Brann (BORRADOR); los demás no tienen frases de reclutamiento.
- Abrir el diálogo cuenta una charla (`town {o: talk, id}`), una por día
  del mundo y por habitante. Las charlas, los pedidos / encargos
  cumplidos y la relación abren temas ("¿Vivís acá?" desde la segunda
  charla). Reglas: `NpcTalkRules` (puras, con test).
- La etapa ("Recién llegado", "Asentado", "Arraigado") es de la vida en
  el pueblo: solo se ve con el habitante que vive en el pueblo y
  hablándole en el pueblo (y en el diario si ya vive ahí). En su bioma
  no aparece.

### 12.2 Se mudan / arraigados
| Habitante | Bioma | Tipo |
|---|---|---|
| Ilda, Velda, Kael, Brann, Oren | uno por bioma | Se mudan (§ 10) |
| Nera de la Orilla | Bosque | Arraigada |
| Tadeo Engranaje | Ruinas | Arraigado |
| Sila Escarcha | Cavernas | Arraigada |
| Bruno Brasa | Grieta | Arraigado |
| Eco Viejo | Abismo | Arraigado |

Criterio (para revisar con el dueño): los que tienen oficio para el
pueblo (curar, archivar, entrenar, forjar, ver) se mudan; los pescadores
viven atados a su lago, que es único de su bioma. Se cambia con
`NpcTalkDef.rooted`.

### 12.3 Invitar a un arraigado
- Amistad propia (`NpcBond.rep`, JSON `town.nat`): +1 por charla del
  día, +2 por pedido del día cumplido.
- Con amistad `inviteRep` (8) y `inviteOrders` (3) pedidos cumplidos
  aparece INVITAR AL PUEBLO (antes no se muestra). Dice que no con sus
  palabras ("acá me siento bien, no me voy a mover") y le da al que
  invita su regalo único, una sola vez por mundo
  (`town {o: nativeInvite, id: bioma}`): 400 de oro, 150 de XP de Pesca,
  1 punto de árbol y su favor: desde entonces su pedido del día paga
  ×1,25 de oro. (El objeto único de un habitante que se muda sube un
  nivel su beneficio; este regalo es un poco más grande a propósito.)

### 12.4 Después: visitas y PUESTO
- Sigue pidiendo un pez distinto cada día (fishing.md § 12), sigue
  abriendo temas con las charlas.
- PUESTO (solo después de la invitación): grilla con el detalle a la
  derecha. Vende los peces comunes de su lago (precio × 3) y, cada 3 días
  del mundo, una NOVEDAD: el pez más raro de su lago. Compra los peces de
  su lago que tengas en la bolsa a precio × 1,5
  (`town {o: nativeTrade, id: bioma, tg: pez, n, x: 1 compra / 0 venta}`).
- Constantes en `NpcTalkRules` (todavía no en Balance).

### 12.5 Red y guardado
- Protocolo 56: `town.nat` (lista de
  `{n, t, td, r, o, d}`) y `town` con `talk` / `nativeInvite` /
  `nativeTrade`. Un mundo guardado sin `nat` carga con todo en cero.
