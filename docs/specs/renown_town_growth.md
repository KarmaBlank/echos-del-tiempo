# Spec: Renombre, crecimiento del pueblo y eventos de amistad

El mundo reacciona a lo que hace la party: jefes vencidos, zonas
abiertas, grietas cerradas, historias cumplidas y el pueblo que crece.
Todo es del **mundo** (vive en `TownState`, lo calcula el anfitrión, se
guarda con el mundo y viaja en el snapshot) y todo se edita en el Editor
(área **RENOMBRE**). Todos los textos de este spec son **BORRADOR**: el
dueño los reescribe en el editor.

Fases:

- **Fase A (implementada):** renombre y niveles, condición `renown` en la
  charla, fichas de hazañas (`{lastBoss}`, `{townName}`, …), frases de
  reconocimiento, renombre mínimo en eventos del mundo, nivel del pueblo
  con barra de progreso, página RENOMBRE del Editor.
- **Fase B (implementada en parte):** el **torneo** propuesto por un
  habitante amigo (programar, inscribirse, tres peleas, premio). El
  **festival** queda especificado (§ 6.3) para más adelante.
- **Fase C (pendiente):** cambios visuales por nivel del pueblo
  (estandartes, más faroles, plaza) y lo que desbloquea cada nivel (§ 5.2).

## 1. Hitos (`RenownState`, JSON `rn` en `TownState.farmJson`)

Lo que cuenta para el renombre. El anfitrión lo anota en el momento:

| hito | cuándo | campo |
|---|---|---|
| zona vencida | misión de zona ganada (jefe de la zona) | `z` (índices de zona) |
| jefe de bioma | la zona vencida es la última de su bioma | derivado de `z` |
| grieta cerrada | grieta de eco ganada (world_events.md § 3.3) | `r` (cantidad) |
| historia cumplida | historia de evento cumplida (§ 3.4) | `l` (cantidad) |
| torneo ganado | final del torneo ganada (§ 6.2) | `t` (cantidad) |
| habitantes | los que viven en el pueblo | derivado del pueblo |
| edificios | edificios del pueblo (`builds`) | derivado del pueblo |

Además guarda la última hazaña para las fichas: `lb` (nombre del último
jefe vencido) y `lp` (id del último bioma cuyo jefe cayó). Un save viejo
sin `rn` arranca en cero (los jefes ya vencidos antes no cuentan hasta
la próxima victoria: no hay forma fiable de reconstruirlos del mundo).

## 2. Renombre

`RenownRules.score(town, cfg)` = suma de cada fuente × su peso
(`RenownConfig.sources`, editables):

| fuente | id | peso por defecto |
|---|---|---|
| zona vencida | `zone` | 10 |
| jefe de bioma (extra) | `biomeBoss` | 25 |
| grieta cerrada | `rift` | 8 |
| historia cumplida | `lore` | 12 |
| torneo ganado | `tourney` | 15 |
| habitante | `resident` | 6 |
| edificio | `building` | 1 |

### 2.1 Niveles de renombre (`tiers`, BORRADOR)

| desde | es-AR | en | zh-Hans |
|---|---|---|---|
| 0 | Desconocidos | Unknown | 无名之辈 |
| 30 | Conocidos en la zona | Known around here | 小有名气 |
| 90 | Se habla de ustedes | People talk about you | 声名渐起 |
| 180 | Héroes del presente | Heroes of the present | 当世英雄 |
| 320 | Leyenda de los ecos | Legend of the echoes | 回声传奇 |

El primero tiene que empezar en 0; los umbrales suben estrictamente.
`RenownRules.tierOf(score)` es el índice del último umbral alcanzado.

## 3. Fichas de hazañas en los textos

`LocalizedText` reemplaza fichas `{nombre}` al mostrarse (`text`,
`resolve`). La capa de juego publica los valores en
`LocalizedText.tokens` (igual que el idioma activo) cada vez que llega el
pueblo. Una ficha desconocida queda tal cual. Fichas:

- `{lastBoss}`: último jefe vencido (o "un jefe" si no hay).
- `{lastBiome}`: bioma de ese jefe.
- `{townName}`: nombre del mundo (`GameSession.worldName`).
- `{renownTier}`: nombre del nivel de renombre.
- `{townTier}`: nombre del nivel del pueblo.

Sirven en cualquier texto: charla de habitantes, eventos del mundo y
frases de reconocimiento. El editor las muestra como ayuda en cada campo.

## 4. Quién te reconoce

### 4.1 Condición `renown` en la charla

`TalkTopic.renown` (JSON `renown`, se omite en 0): renombre mínimo para
que el tema se abra (npc_editor.md § 1). Se suma a `talks`, `orders`,
`rep`, `where` y `time`. `NpcTalkRules.progress` trae el renombre del
mundo. El editor NPC la muestra con las otras condiciones y PROBAR deja
elegir el renombre.

### 4.2 Frases de reconocimiento (`lines`)

`RecognitionLine`: `id`, `who`, `minRenown`, `text` (todos los idiomas).
`who`:

- `visitor`, `wanderer`, `caravan`: lo dice el actor del evento del
  mundo de esa categoría al abrir su panel (una línea extra arriba).
- id de un habitante (`ilda`, …): se suma a sus saludos al abrir.

Elegible = `minRenown <= renombre`. Entre las elegibles se elige la de
mayor `minRenown` (la más "nueva"); empates, la primera del archivo. Así
cada nivel nuevo cambia lo que dicen.

Catálogo inicial (BORRADOR, es-AR; en y zh-Hans en el archivo):

- visitante 30: "¡Ah! ¿Vos sos quien derrotó a {lastBoss}? Se habla de eso
  en otras partes."
- visitante 180: "En {townName} vive gente que pelea con ecos. Vine a
  verlo con mis ojos."
- viajero 30: "Escuché de {lastBoss}. El eco de esa pelea llegó hasta acá."
- caravana 90: "Nos dijeron que en {townName} se compra bien. Y que es
  seguro."
- dos por habitante (Ilda, Velda, Kael, Brann, Oren) en 30 y 180.

### 4.3 Eventos con renombre mínimo

`WorldEventDef.minRenown` (JSON `minRenown`, se omite en 0): el evento
solo entra en la tirada si el renombre del mundo llega
(`WorldEventContext.renown`). El editor EVENTOS lo muestra en FICHA.

## 5. Nivel del pueblo

### 5.1 Cálculo

Puntos del pueblo = habitantes × `town.resident` (def. 4) + edificios ×
`town.building` (def. 1) + renombre × `town.renown` (def. 0.1).
Niveles (`townTiers`, BORRADOR): caserío 0, aldea 15, pueblo 35, ciudad
70. `RenownRules.townTier` devuelve el nivel, el siguiente y la fracción
de avance.

En la FUENTE RÚNICA: "Aldea · Renombre: Conocidos en la zona
(42/90 puntos)" (lo que falta para el próximo nivel de renombre; en el
último, solo los puntos) y una barra (`DsPercent`) hacia el próximo nivel del pueblo.

### 5.2 Vestido del pueblo por nivel (fase C, implementado)

Datos en `kTownTierDressing` (`game_engine/data/town_dressing_catalog.dart`),
una entrada por nivel de `townTiers`. Va sobre pasto, nunca sobre camino.

**Piezas del pueblo (v0.49.60, protocolo 120).** Las cercas, faroles,
estandartes, el pozo y el tablón son decoraciones de `TownState.decor`
(`fence` y las `FarmDecoDef.town`: no se venden). **Son sólidas** para
jugadores y habitantes y se mueven o borran en EDITAR PUEBLO.

- `TownPropsRules.settle` las agrega **una vez por nivel**, en el
  anfitrión y nunca durante una edición. `TownState.dressed` (JSON `td`)
  guarda hasta qué nivel se hizo: lo borrado no vuelve. Subir de nivel
  agrega solo lo que falta.
- Cada pieza va a su lugar de siempre o al libre más cercano (5 tiles);
  las cercas solo a su lugar, en tramos de hasta 4 con 2 tiles abiertos.
  Si no entra, no se pone. Nunca se toca lo que pusieron los jugadores.
- Nunca pisan lugares, construcciones, carteles, cofres, árboles, luces,
  caminos ni otra decoración (`CozyRules.decorError`). Tampoco van en
  `keepClear`: plaza, salida, pasillos viejos, frentes de puertas y lo
  que rodea al agua, carteles, cofres y posibles entradas de corral.
- `keepsWay`: todo lo que se podía alcanzar se sigue alcanzando y ningún
  corral cambia su entrada. También vale al mover una pieza del pueblo.
- Si una aparece sobre un jugador, pasa al tile libre más cercano.
- Una construcción o un lugar no puede tapar una decoración sólida.
- El empedrado, los techos y lo de los eventos se siguen calculando; los
  puestos y el centro del evento esquivan decoraciones, luces y cofres.

| Nivel | Cercas | Faroles | Pozo / tablón | Plaza | Techos | Estandartes |
|---|---|---|---|---|---|---|
| Caserío | no | 0 | no | no | lisos | 0 |
| Aldea | sí | 2 | no | no | lisos (la chimenea la trae el sprite de la casa de nivel 2-3) | 2 |
| Pueblo | sí | 4 | sí | no | + cumbrera | 2 |
| Ciudad | sí | 6 | sí | empedrada (radio 2 de la fuente) | + veleta | 4 |

- `TownDressingRules.select(town, día)` = nivel del pueblo (§ 5.1) +
  evento de hoy (§ 6.4). `layout(map, dressing)` elige los lugares de siempre en el
  rectángulo del pueblo base (26 × 14 desde `townOrigin`): faroles en
  pasto junto a las puertas de los lugares, repartidos (pintar caminos no
  los mueve); cercas en el borde (con huecos frente
  a la fuente por los cuatro lados y junto
  a los caminos), con las mismas piezas unidas que las cercas de los
  jugadores (`CozyRules.decorSprite`, v0.49.53); estandartes junto a los caminos que salen o, si
  no hay, a la salida sur; pozo y tablón
  lo más cerca posible de la fuente; techos sobre cada grupo de tiles de
  casa.
- `TownDressingLayer` graba la parte fija en dos `Picture` (suelo y por
  encima de los actores) por mapa + vestido; por cuadro solo dibuja lo
  animado. Sprites procedurales en el manifest (`tiles.town_*`,
  `tiles.festival_*`). Arte pixel 8-bit, paleta apagada.
- Desbloqueos sugeridos (pendiente): aldea = festival, pueblo = torneo,
  ciudad = visitantes raros con más peso.

## 6. Eventos del pueblo propuestos por amistad

`TownEventDef` (lista `events` del archivo): `id`, `kind`
(`tournament` | `festival`), `proposer` (habitante), `minRep` (amistad
con él), `minRenown`, `delay` (días entre aceptar y el día del evento),
`cooldown` (días antes de poder proponerlo otra vez), textos (`title`,
`propose`, `accept`, `signup`), y para el torneo `rounds` (3 grupos de
ids de enemigo: los luchadores), `levelBonus` y `prize` (oro por
jugador).

### 6.1 Proponer y programar (fase B, implementado)

- Disponible si el habitante vive en el pueblo, su amistad ≥ `minRep`,
  el renombre ≥ `minRenown`, no está programado y pasó el `cooldown`
  desde la última vez.
- En su charla aparece una opción con `title`: muestra `propose` y
  ACEPTAR. Aceptar manda `ScheduleTownEventAction(id)` (`tev`); el
  anfitrión valida y guarda `scheduled[id] = día + delay`. Aviso en el
  chat con `accept`.
- El día llegó (`día >= scheduled`): el evento está **en curso** ese día.
  Si el día pasa sin jugarlo, se pierde (sale de `scheduled`, cuenta el
  `cooldown`).

### 6.2 Torneo (fase B, implementado)

> Es el comportamiento actual. Lo va a reemplazar el torneo entre
> jugadores de `tournament.md` (en diseño).

- En curso, hablar con el habitante muestra INSCRIBIRSE (`signup`).
  Manda `ProposeTourneyAction(id)` (`tourney`): abre la votación de
  misión `tourney` igual que una grieta (v0.49.20: entra
  directo; en coop los demás se suman con UNIRSE).
- Arena: un piso del tipo de la zona más alta vencida del mundo (zona 1
  si ninguna), nivel `maxLevel` de esa zona + `levelBonus`.
- Llave de 3 peleas: tres luchadores (`rounds`) en el campo; solo el
  primero está despierto. Ganarle despierta al siguiente; el tercero es
  el campeón (jefe): ganarle termina la misión.
- Al ganar: `prize` de oro para cada humano, `t++` en el renombre,
  el evento sale de `scheduled` y anota `held[id] = día`. Perder = se
  termina igual (sin premio) y se anota `held`.

### 6.3 Festival (especificado, pendiente)

- Día de fiesta: banderines y faroles extra en el pueblo (solo ese día),
  un puesto temporal (grilla del AGROPECUARIO con su propio stock) y dos
  actividades:
  - **Concurso de pesca:** el pez más pesado del día en el lago del
    pueblo; el anfitrión guarda el mejor por jugador.
  - **Concurso de cosecha:** la cosecha de mayor calidad entregada a la
    fuente ese día.
- Premios por puesto (oro y un objeto de decoración), `festival` suma al
  renombre (peso propio). Coop: cada jugador compite por su cuenta.

### 6.4 Vestido del día del evento (implementado)

Mientras un evento está en curso (`scheduled[id] == día`; si hay dos, gana
el festival), `kTownEventDressing[kind]` suma al vestido del nivel:

| Tipo | Centro | Guirnaldas | Puestos | Gente | Farolillos al cielo |
|---|---|---|---|---|---|
| festival | fogata | 4 | 3 | 8 | 10 (solo de noche) |
| torneo | tarima con banderas | 2 | 1 | 10 | 0 |

- Guirnaldas con banderines entre las casas más cercanas (≤ 12 tiles);
  de noche llevan farolillos encendidos. Fogata y banderas animadas; la
  gente se balancea y a veces levanta un brazo.
- Farolillos al cielo: suben desde el centro y se desvanecen; encima del
  tinte de la noche para que brillen.
- Movimiento reducido: todo queda en un cuadro fijo (`secs = 0`).
- `ambience` (`festival` / `tournament`) es el gancho para la música:
  hoy no cambia la pieza del pueblo (pendiente: variante festiva).

## 7. Red y guardado

- `RenownState` viaja en `TownState.farmJson` (`rn`: `z`, `r`, `l`, `t`,
  `lb`, `lp`, `sc` programados, `hd` celebrados). Session: `tourney`
  (id del torneo en curso). Acciones `tev` y `tourney`. Sube
  `kProtocolVersion` (70 → 71).
- El catálogo (`assets/data/renown/renown.json`) no viaja: cada par lee
  el mismo archivo; el anfitrión manda. Lector único `RenownLoader`
  (lib/core/data); archivo roto o ausente = `kRenownDefaults` y se loguea.

## 8. Editor → RENOMBRE

Mismo estilo que EVENTOS: barra de GUARDAR RENOMBRE / RECARGAR con el
primer problema a la vista, y subpestañas:

- **FUENTES:** el peso de cada fuente y los pesos del nivel del pueblo.
- **NIVELES:** grilla de niveles de renombre y del pueblo (filtro por
  tipo) con el detalle a la derecha: umbral y nombre en todos los idiomas.
- **FRASES:** grilla de frases (filtro por quién) con el detalle: quién,
  renombre mínimo y el texto en todos los idiomas (con las fichas de § 3
  como ayuda).
- **EVENTOS DEL PUEBLO:** grilla de torneos / festivales con el detalle:
  habitante, amistad, renombre, demora, enfriamiento, luchadores, premio
  y textos.

Validación (`RenownConfig.validate`): falta de idioma en cualquier texto,
niveles que no empiezan en 0 o no suben, pesos negativos, ids repetidos,
`who` desconocido, habitante o enemigo desconocido, torneo sin 3 rondas.

## 9. Tests

`test/game_engine/renown_test.dart`: renombre desde hitos, umbrales de
nivel, fichas, temas y eventos con renombre, nivel del pueblo, ida y
vuelta JSON (catálogo y estado), validación del editor.
`test/game_engine/tourney_session_test.dart`: proponer, programar,
inscribirse, tres peleas, premio.
`test/game_engine/rules/town_dressing_rules_test.dart`: vestido por nivel,
evento de hoy, lugares sin tapar caminos. `test/features/world/
town_dressing_layer_test.dart`: render por nivel y evento, movimiento
reducido, presupuesto (caché de capas fijas, < 2 ms por cuadro).
`TOWN_DRESSING_PREVIEW=1` escribe `docs/preview/town_tier_<n>.png` y
`docs/preview/festival_<kind>.png` (noche; `_day` de día).
