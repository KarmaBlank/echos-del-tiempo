# Spec: aprendices de los vecinos (aprobado)

Pedido del dueño (P18 "B", P19 "A", P20 "por ahí va", 02/12/2026). Aprobado el 02/12/2026 (§ 4).

## 1. Qué hace hoy cada vecino

| Vecino | Oficio | Bioma | Beneficio en el pueblo | Además |
|---|---|---|---|---|
| Ilda | Herbolaria | Bosque | Pociones curan +v % | Semillas de helecho y arándano |
| Velda | Archivista | Ruinas | Se ven v salas más al entrar a una mazmorra | Semillas de lirio y calabaza |
| Kael | Instructor | Cavernas | +v % de XP en misiones para el grupo | Requisitos del Coliseo |
| Brann | Forjador | Grieta | Mejoras de forja v % más baratas | Vende menas y lingotes; encargos de forja |
| Oren | Vidente | Abismo | Vida llena al volver y +v % de vida máxima | Semillas de trigo y rosa |

## 2. Cómo llega un aprendiz

1. Cuando el vecino alcanza su nivel de amistad más alto (o su casa está
   al máximo), un día avisa que trae a alguien para que aprenda el oficio.
2. Al día siguiente aparece el aprendiz con su propia cama en la casa del
   vecino. No ocupa otra casa.
3. **Mientras están los dos**, el pueblo tiene el beneficio de siempre más
   la ayuda nueva del aprendiz (§ 3).
4. Más adelante el vecino avisa que vuelve a su bioma a investigar algo
   de su oficio. Queda como **evento en ese bioma**: se lo puede ir a
   buscar y acompañar.
5. Si no se lo acompaña, puede morir afuera. El **aprendiz se queda** y
   mantiene el servicio. El pueblo nunca pierde la función.

## 3. La ayuda de cada aprendiz (algo nuevo, nunca solo un número)

| Aprendiz de | Ayuda nueva |
|---|---|
| **Brann** | Vende minerales raros. De vez en cuando, una mejora de fusión gratis. A su nivel máximo, **una vez por arma legendaria**, el jugador elige una de dos: cambiar el elemento o la pasiva especial, **o** una ranura de fusión por encima del límite. |
| **Ilda** | Cada día deja una **poción especial** en un cofre. Vende **semillas raras**. |
| **Velda** | **Marca la sala secreta** de las mazmorras. Cada día cuenta un **rumor**. |
| **Kael** | Pone un **muñeco de práctica** en el pueblo. ~~Una vez por semana, reparto de pasivas gratis~~ → **entrenamiento diario** (§ 10). |
| **Oren** | **Predice el élite o evento de mañana**. A veces se equivoca (los ecos pueden engañar). |

## 4. Respuestas del dueño (02/12/2026) — APROBADO para programar

1. **Nombre:** generado (no fijo en el editor). Se arma con una lista de nombres del pueblo y la semilla del mundo; no repite el de un vecino ni el de otro aprendiz.
2. **Llegada:** es un evento de historia que puede ocurrir cuando la amistad con el vecino **supera el 70 %** de su máximo.
3. **Partida del vecino:** como mínimo **una estación** después de que llegó el aprendiz; desde ahí, un día al azar (probabilidad diaria, decidida con la semilla del mundo).
4. **Si se lo acompaña y vuelve con vida:** quedan **los dos**, con sus dos ayudas, para siempre.
5. **Brann:** una fusión gratis **cada 3 días**. **Oren:** acierta el **75 %**.

## 5. Fases de programación (decidido con el dueño ausente, 03/12/2026)

Cada fase es una versión propia.

1. **Fase 1 — llegada:** estado del aprendiz en el pueblo (vecino, nombre, día de llegada, estado del vecino: en casa / investigando / volvió / perdido). Evento de llegada con amistad > 70 %, aviso en el pueblo, cama en la casa del vecino, el aprendiz se ve y se puede hablar con él. Guardado y red.
2. **Fase 2 — ayudas:** las 5 ayudas de § 3, una por una, empezando por las más simples (rumor diario de Velda, poción diaria de Ilda, predicción de Oren con 75 %), después Kael (muñeco y reparto semanal) y Brann (minerales raros, fusión gratis cada 3 días, elección de arma legendaria).
3. **Fase 3 — partida y rescate:** el vecino se va tras una estación más un día al azar; evento en su bioma para acompañarlo; si muere afuera, el aprendiz sigue con el servicio; si vuelve, quedan los dos.

## 6. Fase 1 — lo que se decidió al programar (03/12/2026)

- **Máximo de amistad:** la relación del último hito del vecino (`msRepUnique`, hoy 30). La llegada pide **estrictamente más** del 70 % (`ApprenticeRules.arrivePct`): con 30, relación 22 o más.
- **Cuándo se mira:** al cambiar el día del mundo (`ApprenticeRules.onDay`, lo corre el anfitrión junto a los pedidos de los habitantes). Ese día se avisa y el aprendiz llega el día siguiente (`arrivalDay = announceDay + 1`).
- **Cama en la casa del vecino:** solo vecinos que viven en el pueblo **con casa** traen aprendiz; sin casa no hay dónde dormir.
- **Nombre:** de `kApprenticeNames` (24 nombres) con la semilla del mundo (`sky.seed`) y el id del vecino; se descartan los nombres de los vecinos y de los otros aprendices. Mismo mundo, mismos nombres.
- **Estado guardado:** `TownState.apprentices` (JSON `apr`): vecino `n`, nombre `nm`, día del aviso `ad`, día de llegada `d`, estado del vecino `st` (`h` en casa — se omite —, `r` investigando, `b` volvió, `l` perdido). Viaja en el pueblo: protocolo **125**. Un guardado viejo sin `apr` carga sin aprendices.
- **Avisos:** cada cliente agrega en su idioma el aviso del vecino y, al día siguiente, el de la llegada (registro, chat y aviso en pantalla).
- **En el pueblo:** de día camina desde la puerta de la casa del vecino con su propio recorrido (`ResidentWalkRules` con id `apr:<vecino>`); de noche duerme adentro. Con E se abre un cuadro de diálogo con una frase del día (3 frases, `ui.town.apprentice.line.*`). Sprite provisorio por manifest (`vida_npc_apr_<vecino>`), cambiable sin tocar código.
- **Pendiente para la Fase 2/3:** clic con el mouse sobre el aprendiz (hoy solo E), las ayudas y la partida del vecino.

## 7. Fase 2a — rumor, poción y predicción (03/12/2026)

Cada ayuda vale solo mientras el aprendiz de ese vecino vive en el pueblo (`arrivalDay` ya pasó). Todo lo decide el anfitrión; el cliente solo muestra. Código: `ApprenticeHelpRules` (`lib/game_engine/rules/apprentice_help_rules.dart`).

### 7.1 Velda: el rumor del día

- El sistema de rumores existente (marcas de rumores de las minas, world_events.md § 3.6.1) apunta a pisos de mina y no es texto para contar: no encajaba. Se usan **8 frases** propias (`ui.town.apprentice.rumor.0..7`), elegidas con la semilla del mundo (`sky.seed`) y el día. Mismo mundo y día, mismo rumor.
- Al hablarle (E), en vez de la frase de siempre dice el rumor del día. No se guarda nada: sale de la semilla y el día, que ya viajan.

### 7.2 Ilda: la poción del día

- La poción especial es el **Éter** que ya existe (`aethers`, revive a un aliado caído con toda la vida). No hay objeto nuevo.
- Cada día del mundo hay un Éter en el cofre **por jugador** (por nombre de perfil). Al hablarle aparece la opción «Tomar la poción del cofre»; el cliente pide la acción `cozy` con la op nueva `aprGift` (id `ilda`) y el anfitrión la da.
- Se marca en `town.daily` con la clave `apr:gift:<jugador>:<día>`, que se borra sola al cambiar el día. Se guarda con el pueblo.
- Con la pila de Éter llena (`kMaxItemStack`) no se entrega: queda en el cofre hasta que haya lugar ese mismo día.

### 7.3 Oren: la predicción de mañana

- Los eventos del mundo del día siguiente **sí se pueden calcular**: `WorldEventRules.onDay` es determinista con la semilla de eventos y el estado. La «verdad» es lo que daría ese tirón para mañana con el estado de hoy: el primer evento del mundo que empieza; si no hay, el primer élite errante (`isFoe`); si no, «día tranquilo» (`''`).
- Cada día, después de tirar los eventos del día, el anfitrión guarda la predicción en el aprendiz de Oren (`fc` = id del evento o `''`, `fd` = día en que se hizo). Viaja en el pueblo: protocolo **126**. Un guardado viejo sin `fc` carga sin predicción.
- Acierta el **75 %**: un número con la semilla del cielo y el día decide si ese día acierta (`rightOn`). Si no acierta, dice otra respuesta creíble elegida con la semilla: otro evento o élite del catálogo, o «día tranquilo» si mañana sí pasa algo.
- Límite conocido: si durante el día cambia algo que pesa en el tirón (un habitante nuevo, el renombre), la predicción ya hecha no se rehace; ese día puede fallar aunque «debía» acertar.
- Si el evento no tiene título, dice que algo pasa pero no lo ve bien.

### 7.4 Pendiente

- Fase 2b: hecha en § 8 (salvo lo que queda en § 8.5).

## 8. Fase 2b — Brann, Ilda, Velda y Kael (03/12/2026)

Igual que en § 7: cada ayuda vale solo mientras el aprendiz de ese vecino vive en el pueblo, y todo lo decide el anfitrión. Código: `ApprenticeHelpRules` (sección «Phase 2b»).

**Esperas de más de un día:** `town.daily` se borra al cambiar el día, así que no sirve para «cada 3 días». Se guarda en el aprendiz: `ApprenticeState.uses` (JSON `u`), clave `<ayuda>:<jugador>` → día del mundo en que la usó. Viaja en el pueblo: protocolo **127**. Un guardado viejo sin `u` carga sin usos (todo listo).

### 8.1 Brann: fusión gratis cada 3 días

- «Mejora de fusión» = las operaciones de la mesa de fusión que pasan algo de un arma a otra: **trasladar afijo, pasiva o habilidad** (`CraftOp.transferAffix` / `transferPassive` / `transferSkill`). No las mejoras de forja por estadística (esas ya tienen el descuento de Brann).
- Es automática: la próxima fusión en el pueblo (lobby, sin Travesía) **no cobra oro** si pasaron 3 días desde la última gratis de ese jugador (`fusionEveryDays`). Los materiales y el arma sacrificada se gastan igual. Funciona aunque no te alcance el oro (`withoutGold`), y la mesa no la muestra en gris por oro (`ShopGuards.freeFusion`). El precio que muestra la mesa no cambia (límite conocido); el aprendiz avisa en el diálogo si la próxima es gratis o cuántos días faltan.
- Una sola por vez y por jugador; el anfitrión anota el día en `uses` (`fuse:<jugador>`).

### 8.2 Minerales raros (Brann) y semillas raras (Ilda)

- Se suman a la tienda del vecino **en el pueblo** (`ResidentRules.townStock`, que usa también `townSeedPrice` al comprar). No se agregó tienda nueva.
- Brann: `ore_echo`, `rare_magma`, `rare_sand` (los niveles más altos del catálogo de minería) al precio de mercancía de los vecinos (`warePrice`: precio de venta × `resWareMarkup`).
- Ilda: las semillas rara y legendaria del bosque (`arandano_sombra` a 110, `seta_reloj` a 330 = 3 × la rara, el mismo precio que la vende Ilda a su nivel más alto), sin pedir amistad.

### 8.3 Velda: la sala secreta marcada

- Las mazmorras sí tienen salas secretas (PdI `secret`). Con el aprendiz, al entrar a cada piso todas sus salas secretas quedan **vistas** (`poiSeen`) y salen en el mapa y el minimapa. Hay que abrirlas igual. No cambia la red: `poiSeen` ya viajaba.

### 8.4 Kael: el muñeco de práctica

- Está en el tile a la derecha de la esquina de abajo de la casa de Kael (`dummyAt`). Sin casa, no hay muñeco. No choca con nada.
- Con E al lado (alcance del tajo), el jugador tira el tajo, ve el destello y un **número de daño** que sale de su ataque (el mayor entre ataque y magia, ± 10 %, crítico con su chance; `dummyHit`). Es solo visual y local: no manda nada, no da botín ni experiencia.
- Se dibuja con formas simples (poste, travesaño, cabeza de paja), provisorio hasta tener sprite.

### 8.5 Lo que no se hizo

- **Reparto de pasivas gratis una vez por semana (Kael):** **reemplazado por el entrenamiento diario (§ 10)**, aprobado por el dueño. el reparto ya es **gratis siempre** en el pueblo (`ResetTreeAction` y quitar nodo no cobran nada; `canRespec` en lobby y preparación). Agregar una espera de 7 días a algo que ya es gratis no ayuda a nadie: queda para que el dueño decida qué debería dar (por ejemplo, repartir en medio de una mazmorra una vez por semana).
- **Elección legendaria de Brann (Fase 2c):** cambiar el elemento o la pasiva especial de un legendario, o una ranura de fusión sobre el límite, una vez por arma. Pide una marca nueva por arma en `ItemInstance` (ya usada), una operación nueva para cambiar elemento/pasiva fija y que los topes de ranuras acepten una extra por arma: cambios grandes de modelo. Queda como **Fase 2c**.

## 9. Fase 3 — partida y rescate (03/12/2026)

Código: `ApprenticeRules` (sección «Phase 3»), lo corre el anfitrión en el cambio de día (`ApprenticeRules.onDay` → `departures`). Todo lo decide el anfitrión; el cliente solo muestra.

### 9.1 Cuándo se va

- **Una estación como mínimo:** `seasonDays` del clima (hoy 7 días del mundo, `WeatherRules.seasonDays`). Puede irse desde el día `arrivalDay + seasonDays`.
- Desde ahí, cada día tira un **20 %** (`leaveChancePct`) con la semilla del mundo (`sky.seed`), el vecino y el día: mismo mundo, mismo día de partida.
- Solo se va si está **en casa** y sigue viviendo en el pueblo. Un vecino que volvió (`back`) o se perdió (`lost`) no se vuelve a ir.
- Al irse: estado `researching` y `leftDay` = ese día (JSON `ld`). Aviso en el pueblo (cada cliente en su idioma): adónde fue y cuántos días hay para buscarlo.

### 9.2 Mientras está afuera (investigando o perdido)

- **El beneficio del pueblo no se pierde:** `ResidentRules.bonus` sale de los habitantes (`invited`, casa, etapa) y el vecino **sigue siendo habitante**; el estado del aprendiz no lo toca. Lo mismo la tienda del pueblo (`townSeedPrice`, `townStock`).
- **La casa queda vacía:** `ResidentRules.position` da `null` (no camina, no sale de noche, no se le puede hablar en el pueblo).
- **La tienda y los encargos pasan por el aprendiz:** al hablarle, el aprendiz cuenta adónde fue el vecino y ofrece «Ver la tienda de {vecino}», que abre la pantalla de siempre del vecino (tienda, encargos, pedidos). No se perdió ninguna función.
- Las ayudas del aprendiz (§ 7 y § 8) siguen igual.

### 9.3 El evento en el bioma

- Se revisaron los eventos del mundo (`WorldEvent`, world_events.md): son visitantes, élites, caravanas y grietas que salen del tirón diario y tienen su propio catálogo. Lo más cercano y simple fue el **campamento del vecino en su bioma** (overworld_biomes.md § 9.2): mientras investiga, el vecino **vuelve a aparecer en su campamento** (Ilda en el Bosque, Velda en las Ruinas, Kael en las Cavernas, Brann en la Grieta, Oren en el Abismo), con su fogata y su paseo de siempre (`ApprenticeRules.inCamp`).
- Hablarle (E o clic) abre su diálogo: pide que lo acompañen y dice cuántos días le quedan. «Acompañar de vuelta al pueblo» manda la acción `cozy` con la op nueva `aprRescue`. El anfitrión comprueba que el jugador está en ese bioma y cerca del vecino (48 px) y lo pasa a `back`.

### 9.4 Plazo y final

- **Plazo: 5 días del mundo** (`researchDays`). Se puede rescatar desde el día que se fue hasta el día `leftDay + 4`; al empezar el día `leftDay + 5`, sin rescate, queda **perdido** (`lost`). Aviso suave en el pueblo; el aprendiz se queda con el servicio para siempre.
- **Rescatado:** `back`, vuelve a su casa y quedan **los dos** con sus dos ayudas, para siempre. Aviso en el pueblo.

### 9.5 Guardado y red

- `ApprenticeState.leftDay` (JSON `ld`, se omite en 0) y el estado `st` (ya existía). Un guardado viejo sin `ld` / `st` carga con el vecino en casa.
- Protocolo **128**: `ld`, los estados nuevos en uso y la op `aprRescue`.

### 9.6 Lo que no se hizo

- No hay marca en el mapa de viaje ni pelea: alcanza con ir al campamento y hablarle. Si el dueño quiere más tensión, se puede sumar una pelea antes de que acepte volver.
- Un vecino perdido no tiene forma de volver.

## 10. Kael: el entrenamiento diario (03/12/2026)

Reemplaza al reparto de pasivas semanal (§ 8.5), que no ayudaba porque el reparto ya es gratis. Aprobado por el dueño; puede cambiar. Código: `ApprenticeHelpRules` (sección «Kael: the daily drill») y la op `aprDrill` en `session_engine_cozy.dart`.

### 10.1 Qué pide

- **Uno por jugador y por día del mundo**, solo mientras el aprendiz de Kael vive en el pueblo. Se ve hablándole: el diálogo muestra el entrenamiento de hoy y el progreso, o que ya está hecho.
- Dos tipos, elegidos con la semilla del mundo (`sky.seed`), el día y el nombre del jugador (`ApprenticeHelpRules.drill`): mismo mundo, día y jugador, mismo entrenamiento.
  - **Golpes:** pegarle **5 veces** al muñeco (`drillHits`).
  - **Crítico:** darle **un golpe crítico** al muñeco.

### 10.2 Los golpes llegan al anfitrión

- El muñeco sigue mostrando su número local como en § 8.4. Mientras el entrenamiento de hoy no está hecho, cada golpe manda además la acción `cozy` con la op nueva **`aprDrill`**.
- El anfitrión la toma solo si: el jugador está en el pueblo (lobby), el aprendiz de Kael está y hay muñeco (`dummyAt`), está a **40 px** o menos del muñeco (alcance del tajo, 30 px, más margen por latencia; `drillReach`) y pasaron **0,4 s** desde su último golpe tomado (`drillGapSec`; el tajo del cliente ya espera 0,45 s).
- **El crítico lo tira el anfitrión**, con la semilla del mundo, el jugador, el día y un contador de golpes del día, y la chance de crítico del jugador. El número que ve el cliente puede decir otra cosa: lo que cuenta es lo del anfitrión.
- La espera de 0,4 s vive solo en la memoria del anfitrión (`SessionEngine.drillLastHit`), no se guarda.

### 10.3 Premio

- **XP = redondeo del 7 % de la XP que le falta al jugador para su próximo nivel** (`drillXpPct`, `drillXp`). En el nivel 50 se usa lo que falta para la próxima Maestría; con la Maestría al tope no da nada.
- **Alcance:** si el nivel del jugador está por debajo del promedio de los jugadores conectados en la sala, **+50 %** de esa XP (`drillCatchUpPct`).
- Entra por el camino de siempre (`grantCharXp` → `gainXp`), así que las subidas de nivel funcionan igual. Aviso en el pueblo: «X completó el entrenamiento del aprendiz de Kael: +N de experiencia».

### 10.4 Guardado y red

- El progreso va en `town.daily`: `apr:drill:<jugador>:<día>` (progreso) y `apr:drillN:<jugador>:<día>` (golpes tomados, para el crítico). Se borra al cambiar el día. Un guardado viejo carga sin progreso.
- Protocolo **129**: la op `aprDrill`.

### 10.5 Lo que no se hizo

- El número de daño y el destello del cliente no se corrigen con el crítico del anfitrión (sería otro evento de red); el aviso al completar sí sale del anfitrión.
- El promedio de nivel es el de los jugadores de la misma sala, no de otras salas del mundo.
