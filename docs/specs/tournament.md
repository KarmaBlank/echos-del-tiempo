# Spec: Torneo entre jugadores

Estado: **publicado en v0.49.64** (protocolo 123), por orden del dueño
(02/12/2026), sin la prueba con 3 PC. Reemplaza al torneo cooperativo.

## 1. Objetivo y decisiones del dueño

Cada jugador se inscribe por su cuenta. Si la llave cruza a dos
compañeros del mundo, pelean entre ellos.

Aprobado el 2026-11-29:

- 1 contra 1 (las parejas quedan para después).
- Poder parejo: el equipo no decide la pelea.
- Siguen los requisitos de Kael, visibles en el DIARIO.
- Espera de 10 días, contada desde que termina el torneo.

Con el pedido de construirlo (2026-11-29) se suman:

- Siempre 8 lugares, completados con NPC (§ 4).
- NPC contra NPC no se mira: se simula y se revela de a una (§ 4.1).
- Entre peleas, la llave avanza y se presenta la siguiente (§ 4.1).
- Se invita a todos a mirar las peleas con humanos (§ 6.1).
- Un modo de prueba para jugar sin esperar (§ 4.2).

Los números de esta spec son valores iniciales: van a `kTuning` (grupo
`tourney`) y a `balance_codecs`. Los del evento (requisitos, espera,
días de inscripción) siguen en `TownEventDef`.

## 2. Recorrido

| Estado | Qué pasa | Pasa al siguiente cuando |
|---|---|---|
| `locked` | El DIARIO muestra cada requisito y cuánto falta | Se cumplen todos |
| `signup` | Se avisa a todos y se abre la inscripción | Pasaron `delay` (2) días y hay al menos un inscripto |
| `ready` | Se puede empezar y todavía se puede entrar o salir | Un inscripto lo empieza |
| `running` | La llave queda fija y las peleas van de a una | Termina la final |
| `cooldown` | El DIARIO muestra cuántos días faltan | Pasan `cooldown` (10) días |

- **Requisitos:** Kael vive en el pueblo, amistad ≥ 8 y renombre ≥ 30.
  Se revisan al pasar a `signup`; si después bajan, el torneo sigue.
- Se abre solo: **ya no hace falta hablar con Kael para aceptarlo.**
- **No vence.** Sin inscriptos se queda en `signup`. En `ready`, si se
  van todos, vuelve a `signup` sin esperar otra vez los dos días.
- **Avisos:** chat, notificación y entrada fija en el DIARIO al abrirse,
  al quedar listo y cuando te toca pelear. Quien no estaba ve al entrar
  el estado actual, no los avisos viejos. Nada se abre encima de lo que
  el jugador está haciendo.
- Se puede entrar desde el DIARIO o hablando con Kael.
- **Cancelar:** solo el dueño del mundo, con confirmación. No da premios
  ni renombre y empieza la espera. Sirve si el grupo lo abandona.
- Los días solo avanzan con el mundo abierto, como siempre.

## 3. Inscripción

- Se inscribe un personaje, no la persona. Cada jugador conectado anota
  solo el que está usando. Los compañeros controlados no se anotan.
- **Requisito:** nivel `minLevel` (30) y una ascensión elegida (decisión
  del dueño, 30/11/2026). Lo comprueba el anfitrión con
  `DuelRules.canEnter`. El modo de prueba no lo pide (§ 4.2). Los NPC
  también tienen ascensión.
- **Clave estable:** el id de conexión cambia al volver a entrar y el
  nombre se puede repetir, así que ninguno sirve. **El id de
  `CharacterSlot` tampoco:** es `c1`, `c2`… en cada cuenta, y el primer
  personaje de casi todos es `c1`.
- Cada `CharacterSlot` suma `duelKey`: 128 bits al azar y seguros
  (`Random.secure`), creados una sola vez, la primera vez que el
  personaje entra a una sala (`DuelKeyStore`). **Se usa solo si ya quedó
  guardada en disco**; si no, se juega igual, pero sin inscripción. Si la
  cuenta trae una clave repetida, la copia recibe otra; restaurar un
  respaldo conserva la suya.
- La clave va en el `hello` (`dk`), fuera de `PlayerProfile`, porque el
  perfil viaja a los demás. En memoria vive en `SessionWorld.duelKeys`,
  nunca en `GameSession`, que también viaja. El anfitrión la guarda junto al inscripto y no la
  reenvía: los demás reciben el número de inscripto, el nombre y la
  clase. El personaje del anfitrión usa la suya por el mismo camino.
- El anfitrión asocia la clave con la conexión. Si ya está conectada,
  **rechaza la segunda** en el torneo (esa conexión puede jugar, pero no
  inscribirse ni manejar al luchador); nunca le pasa el lugar mientras la
  primera siga conectada.
- La clave la informa el cliente. Alcanza para partidas entre amigos,
  pero no protege de un cliente modificado.
- Hay 8 lugares, por orden de inscripción. El resto queda en espera y
  sube si alguien sale antes de empezar. La sala admite 8 a la vez, pero
  en un mundo pueden ir rotando más.
- Antes de empezar se puede salir. Después, salir es perder la pelea
  propia que esté en curso o la siguiente.

## 4. Llave

- Siempre 8 lugares y 7 peleas. Con 4 inscriptos, entran 4 NPC, y según
  el sorteo entre 4 y 7 peleas tienen humanos.
- El anfitrión completa con NPC, guarda una semilla y **sortea todos los
  lugares**. No separa ni junta a los compañeros a propósito. Todos ven
  la llave antes de la primera pelea.
- Se juega ronda por ronda y de arriba hacia abajo, una pelea a la vez.
  Las peleas entre dos NPC se resuelven al instante con la semilla.
- **Si hay ausentes al empezar**, quien toca EMPEZAR ve sus nombres y
  tiene que confirmar.
- **Llamado:** no hay sala de espera. Cuando te toca, marcás LISTO y
  seguís donde estás; solo se puede fuera de misiones y peleas, y se
  desmarca si entrás en una. Cuando están listos todos los humanos de la
  pelea, `startDuel` los lleva a la arena. Hay `callSec` (120 s) para
  marcarlo, y el contador solo corre si espera otro inscripto que también
  marcó LISTO (el rival o alguien de otra pelea, incluso eliminado). Se
  reinicia en cada pelea y al volver a abrir el mundo.
- Si no llegás, un NPC ocupa tu lugar desde esa pelea y no podés volver a
  la llave. Conservás lo ganado en rondas anteriores. Si faltan los dos,
  entran dos NPC. Antes de que te toque, estar ausente no te saca.
- **Dejar el torneo en curso:** si estás en un duelo, te rendís. Si no,
  perdés tu próxima pelea sin jugarla. Si la dejaron los dos rivales de
  una pelea, entran dos NPC.
- Si eliminan a todos los humanos, lo que queda se resuelve entre NPC.
- Las reglas están en `bracket_rules.dart` (clase
  `Bracket`, Dart puro) y las del torneo en `tournament_rules.dart`. El
  anfitrión las corre en `world_engine_tourney.dart`. Al empezar se
  termina la lista de espera.
- Cada resultado se guarda una sola vez, con el id de su pelea. Un
  mensaje repetido o atrasado no cambia nada.

### 4.1 Ritmo

- Las peleas entre NPC no abren la arena ni se miran. Cada ganador se
  revela de a uno en la llave (`revealSec`, 2 s). El resultado ya está
  guardado: lo que se ve no lo cambia.
- Antes de cada pelea con humanos, la llave avanza y aparece **SIGUIENTE
  PELEA** con los dos luchadores (`introSec`, 4 s). El turno no corre
  mientras tanto.

### 4.2 Modo de prueba

- El dueño del mundo lo abre desde DIARIO > TORNEO y se juega con las
  mismas reglas, llave y arena.
- No pide requisitos ni los 2 días. No da oro, título, trofeo ni
  renombre, y no toca `renown.held` ni empieza la espera.
- Vive aparte, en `TownState.tournamentTest`, para no pisar el torneo
  real. No pueden estar los dos en `running` a la vez. La llave dice
  PRUEBA en todas sus pantallas.

## 5. Duelo

### 5.1 Reglas

- **Siempre por rondas** (`TurnRule.porRonda`, el modo por defecto del
  juego; decisión del dueño, 30/11/2026), sin importar el modo de la
  sala. Cada luchador tiene un turno por ronda: la velocidad decide quién
  va primero, nunca cuántos turnos tiene.
- **No hay bloques:** aunque los dos sean jugadores seguidos, cada uno
  tiene su propio turno (`currentId`). Retrasos, Congelación, Prisa y
  turnos extra siguen las reglas de turn_modes.md § 4. ESPERAR deja ir
  antes al rival, una vez por ronda; TERMINAR TURNO es Pasar.
- Vida y maná llenos, definitiva en 0 y sin estados. Sin pociones,
  comidas, bendiciones, ayudas del pueblo, compañeros controlados ni
  acciones dobles. Las invocaciones de la clase sí valen y pelean para su
  dueño.
- El orden de cada ronda sale de la velocidad; si empatan, de la
  semilla.
- **Tiempo por turno:** `turnSec` (60 s). Con el ajuste de la sala en
  "sin límite", `turnSecLong` (120 s). Si se acaba, el luchador se
  defiende. Al tercer turno seguido sin jugar (`maxTimeouts`), pierde.
- **Rendirse** pide confirmación.
- **Límite:** cuando los dos completaron `maxTurns` (20) turnos propios,
  o alguno llegó al doble. Los turnos extra no cuentan. Gana quien tenga
  mayor porcentaje de vida; después, quien hizo más daño real a la vida
  rival (sin exceso, escudos ni invocaciones); después, la semilla.
- Si caen los dos en la misma acción, se usan el daño real y la semilla.
- Prisa (la que acelera a los aliados) no se puede usar: no hay
  aliados.
- Gana quien derrota al **luchador** rival. Sus invocaciones no lo
  mantienen en pelea, y perder una no es perder el duelo.

### 5.2 Poder parejo

- `DuelRules` (Dart puro) arma una copia para la pelea. **No escribe en
  el perfil.**
- Los dos usan el nivel `duelLevel` (30) para la vida, el ataque y los
  demás atributos básicos. Se conservan la clase, el tipo de arma, las
  habilidades, las pasivas y las mecánicas.
- Los atributos finales quedan entre `statMin` y `statMax` (los dos en
  100 %) de la referencia de su clase **y tipo de arma** (una build
  estándar de nivel `duelLevel`, sin equipo extra ni árbol), con equipo, pasivas y mejoras ya
  sumados. `_refreshStats` recalcula durante la pelea, así que **el
  límite se aplica ahí** y no solo al empezar. Los efectos temporales
  del combate se suman después.
- Los atributos cuya referencia es 0 usan su propio tope (`cap.<stat>`),
  porque un porcentaje de 0 no sirve. Cada uno tiene que declarar el suyo.
- **Entre clases** (`hp.<clase>` y `power.<clase>`, después de la
  referencia): Guerrero ×1,05 de vida y ATQ / MAG; Maga ×1,5 de vida y
  ×1,25 de ATQ / MAG; Paladín ×0,8 de vida; Tirador ×0,85 de vida.
- Cuentan las primeras `maxPassives` (15) pasivas, en el orden en que se
  tomaron. La ascensión cuenta completa. El dueño aprobó estos números el
  30/11/2026 (R3, § 12.3).
- Multiplicadores propios, una sola vez por impacto o curación: daño
  (`dmgMult` 0,45), curación (`healMult` 0,3) y quiebre (`breakMult` 0,5).
  También hay un máximo de turnos seguidos sin poder jugar
  (`maxControl`, 1). Después, el luchador queda inmune hasta completar un
  turno.
- **Daño creciente (activo, § 12.5):** desde la ronda 12, +30 % por
  ronda (aprobado el 01/12/2026). Desde la ronda
  `riseFrom` (0 = apagado), el daño a los luchadores suma `risePer` en
  cada ronda: ×(1 + `risePer` × (ronda − `riseFrom` + 1)). Vale igual para
  los dos, incluye estados y daño directo, y no cambia la curación ni las
  peleas normales. Usa la ronda guardada en la pelea, así que no hace
  falta guardar nada más.
- **Daño que sale de otro daño:** los reflejos y la parte extra de una
  reacción que detona una mecánica parten de un golpe que ya tiene
  `dmgMult`, así que no lo aplican otra vez (`scaled`).
- **Quebrar:** un luchador usa la barra de quiebre de los jugadores y
  nunca queda Fisurado. Las habilidades base de Quebrar no se pueden usar
  en un duelo.
- **Invocaciones:** no se pueden elegir como objetivo. Se van por sus
  reglas de siempre, como su duración o el máximo activo.
- Juramento Eterno (daño compartido) solo reparte golpes de enemigos y
  los remates no afectan a jugadores: ninguno actúa en un duelo.
- **Límite conocido:** un personaje avanzado tiene más habilidades,
  pasivas y mecánicas. Los atributos se emparejan, pero eso no. La etapa
  F mide esa diferencia. Si pesa demasiado, **lo decide el dueño**: por
  ejemplo, con builds prearmadas.
- Los efectos que solo tienen sentido contra enemigos (tipo, familia,
  jefe, botín, experiencia) no hacen nada en un duelo. Cada uno tiene que
  quedar en la lista de § 7.2.
- **Primer golpe (v0.49.63, P1 del dueño):** mientras ningún luchador hizo
  daño, cada golpe pega ×`firstHitMult` (0,75). Así empezar da menos
  ventaja. Greta usa `pal_pararrayos` (con `pal_templario` no ganaba).

### 5.3 Luchadores NPC

- Usan clases, habilidades y límites de jugador, no estadísticas de
  enemigo. Por eso **las peleas contra NPC también necesitan el duelo**.
- El catálogo (`kDuelNpcs`) tiene 8, todos distintos y originales: dos
  por clase, con una plantilla de build y ascensión. Alcanzan siempre:
  cada persona de la llave deja uno libre para reemplazarla. El nombre es
  igual en todos los idiomas, la frase se traduce y usan los sprites de su
  clase.
- Juegan con `CompanionAi`, que hoy lee `party` y `enemies` directamente.
  Pasa a pedir aliados y rivales según el luchador. Para curarse solo usa
  habilidades, porque no hay pociones.

#### 5.3.1 Poder de los NPC (P7 "A", programado en v0.49.63)

**Pedido del dueño (01/12/2026):**

- El desafío sube con el **poder general**, no solo con el nivel. En el
  endgame se sigue ganando poder y el torneo tiene que seguir siendo un
  reto.
- Si participa una sola persona, se usa su poder. Si son varias, el
  **promedio**. Hay NPC **por debajo y por encima** de ese valor.

**Decisión del dueño (01/12/2026): poder parejo en todas las peleas**,
entre jugadores (también en un futuro modo competitivo, que sigue solo en
análisis) y contra NPC. Se descartó usar el poder real contra los NPC.

Los atributos se emparejan (§ 5.2), así que tener más nivel o mejor
equipo casi no cambia los de la persona. **Subir los atributos de los NPC
según el equipo castigaría a quien lo mejora.** Lo que sí crece en un
duelo es lo que § 5.2 no empareja: las habilidades, las pasivas (hasta
15), la ascensión, el nivel de la definitiva y la pasiva especial del
arma. Falta decidir si la pasiva del arma también se empareja.

**Lo programado (02/12/2026, P7 "A" del dueño):**

- `DuelNpcRules.power(build)` (0–1): mitad pasivas que cuentan (de
  `maxPassives`), mitad puntos de ascensión gastados (de los que da el
  nivel del duelo). Nivel, atributos y equipo no cuentan.
- El anfitrión promedia el poder de los inscriptos que están en el mundo
  y arma cada NPC con `member(npc, power:)`: esa parte de sus pasivas y de
  sus puntos de ascensión. Los atributos nunca cambian.
- Cada NPC queda a pasos de `npcSpread` (0,15) por debajo o por encima del
  promedio: −2, −1, 0, +1, +2, −1, +1, 0, según un sorteo con la semilla
  del torneo (estable en todas las PC). Sin nadie presente: builds
  completas.
- **Medido** (8 NPC × 100 duelos, cada lado empieza la mitad): un paso
  arriba gana el 62 % con promedio 0,5 y el 53 % cerca del tope; dos
  pasos, el 67 %; build completa contra vacía, el 66 %.
- **Pendiente:** con todos en el tope no hay NPC por encima. Una IA más
  lista para los NPC de arriba se muestra como opción antes de programarla.

La propuesta original:

- **Medida (`DuelPower`, Dart puro):** un puntaje de lo que cuenta en un
  duelo. No suma nivel, atributos ni mejoras de atributos. El peso de
  cada parte sale de simulaciones.
- **Promedio:** solo los jugadores con un lugar en la llave; con una sola
  persona, su puntaje. Lo calcula el anfitrión al tocar EMPEZAR y lo
  guarda con el torneo. De quien no está conectado se usa el último
  guardado.
- **NPC:** el promedio decide qué tan completa es su build (pasivas,
  ascensión, definitiva y pasiva del arma). Hay NPC por debajo y por
  encima, y el orden se sortea. Un reemplazo, o un único NPC, usa el
  promedio. Todos tienen los mismos atributos parejos que las personas.
- **Tope:** cuando las builds están completas, no pueden subir más. Desde
  ahí, el poder que los duelos no cuentan tampoco da ventaja. Si todos
  están en el tope, no puede haber NPC por encima solo con la build. Si
  igual resultan fáciles, se muestran opciones antes de cambiar algo (por
  ejemplo, mejores builds o una IA mejor), nunca atributos extra.
- **Riesgo:** en grupos desparejos, el promedio puede dar un NPC difícil
  al más débil y uno fácil al más fuerte. Hay que medirlo.
- **Meta inicial:** contra un NPC de puntaje igual al suyo, la persona
  simulada gana entre el 40 % y el 60 %.

**Mediciones con las reglas actuales** (01/12/2026, con daño creciente y
400 duelos por NPC): los NPC ganan en promedio el 46 % contra builds de
nivel 30 y el 36 % contra builds de nivel 50. Si los NPC también usan
builds de nivel 50, ganan el 48 % contra las de 50. Los atributos estaban
emparejados, así que **esto no mide el poder del equipo**.

### 5.4 Sin consecuencias fuera del duelo

- No cambia la vida, el maná, la definitiva, las pociones, los
  materiales, el equipo, la experiencia, el botín ni las estadísticas de
  enemigos. Tampoco avanza misiones ni logros de combate.
- `startDuel` y `finishDuel` son caminos propios. No pasan por
  `startBattle`, `finishBattle` ni `missionEnd`. Tampoco por
  `_onBattleOver`, que copia la vida, el maná, la definitiva y las
  pociones al jugador.
- **Las ayudas del pueblo (`townHp` y `townPotion`) hoy son del motor de
  combate, que comparten todas las salas.** Una pelea en otra sala puede
  cambiar el valor que lee un duelo. Pasan a `BattleState`, y en un duelo
  valen 0. Las reglas de duelo también van en el estado, nunca en el
  motor.
- Ese cambio se hace **después** de la etapa A y en un commit aparte. Las
  referencias de una sola sala tienen que dar lo mismo. Se suma una
  prueba con dos salas, que hoy pueden mezclar sus valores.

## 6. Arena, espectadores y desconexiones

### 6.1 Arena

- Es una sala propia (`arena`), no una mazmorra: no tiene `MissionRun` y
  `DungeonRules.park` no la guarda. El reloj del mundo sigue solo en el
  pueblo. La llave vive en `TownState`, así que cerrar la sala no la
  pierde.
- Antes de cada pelea con humanos, todos reciben una invitación a mirar
  que no interrumpe lo que hacen.
- Van los dos luchadores y quien quiera mirar. Nadie está obligado, y el
  resto del mundo sigue con lo suyo. La arena se abre con cada pelea
  (`WorldEngine.startDuel`) y se cierra al terminar: todos vuelven al
  pueblo. Solo hay una a la vez.
- **Desde la llave (v0.49.70):** DIARIO > TORNEO muestra la llave en
  cualquier momento. La pelea en la arena dice **EN VIVO · clic para
  mirar** y se entra a mirar con un clic en su casillero. Vale para toda
  pelea con al menos un jugador, también contra un NPC. Las de NPC
  contra NPC se resuelven al instante y solo muestran quién ganó.
- Si no se puede ir (misión o pelea en curso), IR A MIRAR queda gris con
  el motivo y el casillero no responde al clic.
- Para ir a mirar hay que estar fuera de misiones y peleas. Un espectador
  puede salir cuando quiera; un luchador no sale: se rinde.
- Un duelo no toca la vida, el maná, la definitiva, los consumibles, la
  experiencia ni las hazañas del personaje.
- Un espectador ve todo, pero **no puede actuar**. El anfitrión solo
  acepta comandos del luchador que tiene el turno. Esconder los botones
  no alcanza.
- **Hoy, quien entra durante una pelea se suma como refuerzo**
  (`battles.join`). En un duelo entra siempre como espectador.
- Cada luchador ve su personaje del lado del grupo, y los espectadores
  ven al primero de la llave de ese lado. Es solo visual: el estado y los
  ids son iguales para todos.

### 6.2 Desconexiones

- Si un luchador se va, **no se llama a `battles.leave`**: hoy saca al
  personaje sin revisar si terminó la pelea. El duelo queda en pausa y se
  muestra un contador de `reconnectSec` (60 s).
- Si vuelve con su clave, entra directo a la arena y retoma su luchador.
  La pelea sigue igual y con el tiempo de turno que quedaba. En la pausa
  no se puede jugar, pero el rival sí puede rendirse.
- Los luchadores de un duelo usan ids fijos (`f0` y `f1`).
  `SessionBattle.duel` (`DuelMatch`) dice qué conexión maneja cada uno, y
  al volver **solo cambia eso**. El anfitrión lo calcula en cada paso con
  las claves (`SessionWorld.arenaKeys`), que no viajan.
- La pausa es por jugador y por pelea: cada uno tiene 60 s en total, así
  que desconectarse varias veces no da más tiempo.
- Si se termina el tiempo, gana el rival. Si faltan los dos, gana quien
  tenga tiempo; si ninguno tiene, se aplica el desempate de § 5.1. Si la
  arena queda sin inscriptos, el contador se detiene. Si queda vacía, se
  cierra sin resultado y la pelea se repite cuando vuelva alguno.
- **Se va el anfitrión:** el mundo se cierra, porque no hay cambio de
  anfitrión. Al volver a abrirlo, la llave sigue y la pelea sin terminar
  **empieza de nuevo**. La semilla es la misma, pero en un duelo con
  humanos solo decide los empates: los demás dados no se repiten. Las
  peleas entre NPC sí dan siempre el mismo resultado. Un corte antes de guardar
  puede repetir la última pelea, pero no dar dos veces el premio (§ 8).

## 7. Cambios en el combate

### 7.1 Bandos

- Hoy `isPlayer` mezcla dos preguntas: "¿tiene kit de jugador?" y "¿de
  qué lado está?". En un duelo las respuestas no coinciden.
- `isPlayer` pasa a significar solo **kit de jugador**. El bando sale de
  la lista: `party` es el bando A y `enemies` el B. Una invocación tiene
  el bando de su dueño.
- `BattleState` suma `sideOf`, `alliesOf`, `foesOf`, `areFoes` y
  `isDuel`. Las listas no cambian de nombre, para no tocar de más el JSON
  ni la interfaz.
- En un duelo, el luchador B está en `enemies` con `isPlayer = true`. Las
  invocaciones de los dos siguen en `summons`.
- `_checkEnd` hoy busca a cada derrotado en el catálogo de enemigos para
  calcular la recompensa. Con un jugador en `enemies` eso fallaría: en
  duelos tiene que salir antes, con un resultado que diga el bando
  ganador y el motivo, no solo victoria o derrota.

### 7.2 Revisión obligatoria

Al escribir esta spec, `battle_engine.dart` tiene 84 líneas con
`isPlayer` y 108 con `.party` o `.enemies`. También los usan las
invocaciones, los jefes, la IA, la serialización y la escena. Una línea
puede tener más de un uso, así que esto sirve de guía y **no es una lista
cerrada**. Cada uso se clasifica en la etapa A:

| Tipo | Ejemplo | Pasa a usar |
|---|---|---|
| Kit | recalcular atributos, definitivas | `isPlayer` |
| Bando | objetivos, auras, curaciones, trampas | `alliesOf` / `foesOf` |
| Control | de quién es el turno, tiempo, comandos | mapa de control |
| Solo enemigos | familia, fases de jefe, botín | `enemyType != null` |
| Pantalla | ubicación, flechas, textos, audio | vista de cada jugador |

Zonas con más riesgo: quiebre y vulnerabilidad (hoy usan reglas distintas
para cada lado), auras del grupo, daño compartido, reflejo, trampas,
cargas, curaciones sobre un objetivo elegido, resurrección, control,
turnos extra, invocaciones y definitivas.

**Quiebre:** en un duelo, los dos usan la barra de quiebre de los
jugadores, con `breakMult`. Nunca la de los enemigos.

### 7.3 Las peleas normales no cambian

- **Antes** de tocar el motor se graban peleas de referencia con semilla:
  todas las clases, los tres modos de turno, jefes, invocaciones,
  estados, quiebre, trampas, refuerzos, abandonos y el TUTORIAL. Se
  comparan los eventos y el JSON del estado después de cada acción
  (`battle_reference_test.dart`). El archivo guarda huellas encadenadas,
  una cada 20 pasos: un cambio en cualquiera se nota.
- Grabadas con el motor de v0.49.51: 600 peleas al azar (150 por cada
  `TurnRule`), el TUTORIAL con 1, 2 y 4 personas y 8 partidas de
  Travesía. Son 118.187 pasos, con los 39 enemigos y 161 de las 162
  habilidades (falta `ponzonaEco`).
- En el TUTORIAL (solo con humanos, sin compañeros) y la Travesía se
  compara cada acción o tick que movió la pelea, con todos sus eventos.
- La etapa A tiene que dar **exactamente lo mismo**. Si algo cambia, se
  corrige el código; las referencias no se regeneran para que pase.
- **El Coliseo es solo del RPG.** Paradoja (la Travesía) usa el mismo
  motor, así que sus peleas se graban solo para comprobar que no
  cambian. No recibe duelos ni pantallas.

## 8. Premios

| Resultado | Premio |
|---|---|
| Pelear al menos una vez | `goldEntry` (100) |
| Cada victoria en una pelea jugada | + `goldWin` (100) |
| Ser campeón | + `goldChampion` (300), título y trofeo |

- Cuenta como pelea jugada si el duelo empezó y el jugador eligió al
  menos una acción. Ganar porque el otro no llegó hace avanzar en la
  llave, pero no da oro por victoria. Si el rival abandona después de
  empezar, sí.
- **Nada da poder.** El título es solo visual; hoy no hay sistema de
  títulos, así que se suma uno mínimo al perfil.
- **Trofeo:** un mueble 1×1 sin efectos. Hoy solo se guardan los muebles
  colocados, no hay un inventario. Por eso el premio **desbloquea** el
  mueble en el perfil. Después se coloca gratis, uno por casa, y sacarlo
  no lo pierde. Sin desbloquearlo no aparece en la tienda.
- La casa muestra los muebles del dueño del mundo si está adentro. Si no,
  los de otro jugador presente. **Un invitado recibe el trofeo en su
  perfil, pero puede no verse en la casa del anfitrión.**
- Si gana un NPC, nadie recibe el título ni el trofeo. Los demás premios
  se dan igual.
- **Renombre:** suma un torneo cuando termina y al menos un humano peleó,
  gane quien gane. No depende de cuántos jugaron.
- **Título:** `heroTitle` agrega "Campeón del Coliseo" después de la
  ascensión, en el HUD y en el chat.
- **Trofeo:** `champion_trophy` en `kHomeFurniture` (player_house.md
  § 8.2). Es gratis y no usa los ajustes de costo.
- **Una sola vez:** cada torneo tiene un id de 128 bits al azar, creado
  por el anfitrión. No se repite aunque se copie o restaure el mundo. Los premios quedan pendientes por personaje y se entregan cuando
  está conectado, aunque el torneo haya terminado antes.
- El perfil guarda qué premios cobró, por id de torneo, y la
  entrega y ese registro se hacen en el mismo cambio. El anfitrión borra
  el pendiente **solo cuando el cliente confirma que lo guardó**. Si hay
  un corte, se manda de nuevo y el registro evita cobrarlo dos veces.
- El cliente confirma solo los premios de un perfil que **ya se guardó en
  el disco**, y reintenta cada 2 s. `ProgressionRules.normalize` revisa el
  personaje al cargarlo o al unirse, y **tiene que conservar
  `tourneyPrizes`**. Si no, el premio se pagaría otra vez y se perdería
  el título.

## 9. Pantallas

- **DIARIO > TORNEO:** estado, requisitos con su progreso, inscriptos,
  lista de espera, llave y premios. En `locked` muestra qué falta, y en
  `cooldown`, cuántos días. Sin secciones apiladas: las vistas van en
  subpestañas (ESTADO, LLAVE y PREMIOS). Los inscriptos y los premios
  usan la grilla de INVENTARIO con detalle.
- **Llave:** columnas por ronda, unidas con líneas. Cada lugar muestra
  retrato, nombre, clase y si es NPC. Se distinguen la pelea actual, la
  propia y los eliminados, no solo por color. Con 8 lugares tiene que
  entrar en 1280×720 sin cortar nombres.
- **Duelo:** reutiliza la pantalla de combate y muestra "TU TURNO" o
  "TURNO DE …", el límite de turnos, RENDIRSE y el contador de
  reconexión. Los espectadores ven "MIRANDO" y SALIR.
  No les aparece "Tu turno" ni cuánto falta para jugar. Los efectos y
  sonidos usan el bando que ve cada uno: los golpes al rival se ven como
  golpes a un enemigo. No aparece el resultado de una pelea normal.
- **Llamado e invitación:** una tarjeta sobre el pueblo, que no frena el
  juego. Tiene LISTO y VER TORNEO, o IR A MIRAR y AHORA NO. Quien pelea
  puede volver a su pelea. No aparece si ya hay una votación o una
  invitación.
- **Avisos:** cuando se puede empezar, cuando empieza, cuando te toca
  pelear, quién ganó y tu premio. Al entrar a un mundo no se repiten los
  anteriores.
- **Marca en DIARIO:** inscripción (solo si el personaje puede anotarse),
  torneo listo para empezar y LISTO.
- **Kael** ofrece "Ver torneo", que abre DIARIO > TORNEO. Dice `propose`
  si está cerrado y `signup` si está abierto o en curso.
- **PRUEBA** aparece en las tres subpestañas, la tarjeta y el duelo.
- **Resultado:** ganador, motivo (derrota, rendición, abandono, tiempo o
  límite) y próxima pelea.
- Los botones que no se pueden usar van en gris, con el motivo si no es
  obvio. Todos los textos van en es-AR, en y zh-Hans, sin borradores.

## 10. Datos, red y guardado

- **`TownState.tournament`** (`TournamentState`): id, estado, día de
  apertura, día en que terminó, inscriptos, semilla, llave y resultados.
  Los premios pendientes van aparte, en `TownState.tourneyPrizes`. Viajan
  también la conexión de cada inscripto, quién está listo y el llamado,
  que no se guardan. `live` (`lv`) avisa que la pelea actual está en la
  arena, y tampoco se guarda. `renown.held` guarda el día en que
  **termina**, y de ahí sale la espera.
- El guardado incluye las claves de los personajes. **Los envíos a los
  clientes usan otra versión, sin claves**, y cada uno recibe cuál es su
  número de inscripto.
- **`SessionBattle.duel`**: id de la pelea, control de `f0` y `f1`,
  turnos completados, daño, tiempos agotados, pausa y tiempo de
  reconexión. Viaja para que todos vean lo mismo, pero no se guarda en el
  mundo.
- **Acciones:** `tourneySignup`, `tourneyLeave`, `tourneyStart`,
  `tourneyCancel`, `tourneyReady`, `tourneyTest`, `arenaEnter`, `arenaLeave`, `duelSurrender` y
  `tourneyPrizeAck`. El anfitrión valida estado, identidad, sala y
  permisos en todas. Las que se refieren a una pelea llevan su id, y se
  ignoran si ya terminó.
- **Protocolo:** un solo cambio al publicar, con el primer número libre
  (115 o más). Todos tienen que actualizar.
- **Mundos guardados:**
  - Un torneo ya aceptado con el sistema viejo pasa a `signup` y conserva
    su día. Si ese día ya pasó, se puede empezar apenas haya inscriptos.
  - Una espera en curso se respeta.
  - El contador de torneos del renombre no cambia.
  - Un `TournamentState` dañado se descarta sin impedir que cargue el
    mundo, pero **los premios pendientes se leen aparte** para no
    perderlos.
- Si falla una regla del torneo, se anota en el registro y no frena el
  reloj ni las demás salas.

## 11. Etapas

Nada se publica hasta terminar todas. Cada etapa tiene sus pruebas y deja
el juego funcionando, con el torneo actual hasta la etapa E.

| Etapa | Qué incluye | Está lista cuando |
|---|---|---|
| **A. Bandos** | Grabar las referencias, revisar los usos y separar kit, bando y control | Las peleas normales dan exactamente lo mismo |
| **B. Duelo** | Ayudas del pueblo por pelea, `DuelRules`, poder parejo, final, límites e IA por bando | Todas las clases terminan duelos de prueba contra todas |
| **C. Red** | Clave estable, arena, comandos, espectadores y reconexión | Pasan las pruebas de § 12 con varios clientes simulados |
| **D. Torneo** | Estados, inscripción, llave, NPC, guardado y migración | Se puede cerrar y abrir el mundo en cualquier punto |
| **E. Pantallas** | DIARIO, llave, duelo, resultado y premios; reemplazo del torneo actual | Se revisaron capturas en 1280×720 y 1920×1080, en los tres idiomas |
| **F. Balance y prueba real** | Simulaciones, ajustes y pruebas entre varias PC | Se cumplen los objetivos de § 12 y el dueño aprueba publicar |

Cambio respecto de la propuesta: ahí las peleas contra NPC iban primero.
Como también usan el duelo (§ 5.3), el motor va antes. La etapa A es la
de más riesgo. **Si no se puede hacer sin cambiar las peleas normales, se
frena y se consulta al dueño.**

## 12. Pruebas

- **Motor:** las referencias de § 7.3. Cada habilidad, definitiva y
  mecánica de jugador, usada desde A y desde B, nunca confunde aliados
  con rivales. Al cambiar los lados, con los mismos luchadores y la misma
  suerte, gana el mismo luchador.
- **Final:** derrota, caída doble, rendición, turnos sin jugar, límite y
  cada desempate. Todos los duelos terminan.
- **Sin consecuencias:** el perfil y los datos del jugador son iguales
  antes y después, salvo los premios. Se prueba también con abandono.
- **Modo de prueba:** no cambia perfiles, renombre, espera ni el torneo
  real.
- **Llave:** de 1 a 9 inscriptos, siempre con 8 lugares, con ausentes, reemplazos, NPC, lista de
  espera y cancelación. La misma semilla da la misma llave.
- **Permisos:** se rechazan las acciones de espectadores, del rival fuera
  de su turno, de quien no se inscribió, repetidas o de otra pelea.
- **Identidad:** dos cuentas con personaje `c1`, el mismo nombre y la
  misma clase son dos inscriptos distintos. La clave no cambia al cerrar
  y abrir el juego.
- **Conexión:** volver con otro id, la misma clave dos veces, varios
  cortes, la caída de los dos, la del anfitrión y entrar durante un duelo.
- **Privacidad:** ningún envío a los clientes incluye claves ajenas.
- **Guardado:** cerrar y abrir en cada estado, migrar mundos viejos y
  cargar datos dañados.
- **Premios:** cortes antes y después de cada paso; se entregan una sola
  vez, también a quien se fue.
- **Balance:** cada par de clases, con 1000 duelos simulados por lado y
  builds de distinto avance. Objetivos iniciales:
  - Con avance parecido, ninguna clase gana menos del 40 % ni más del
    60 % en total, y ningún cruce pasa del 70 %.
  - Con la misma clase, el personaje avanzado gana como máximo el 65 %.
  - Un duelo dura en promedio entre 6 y 14 turnos por luchador, y menos
    del 10 % llega al límite.
  - La simulación usa `CompanionAi`, que **no juega como una persona**.
    Sirve para encontrar problemas grandes, no reemplaza las partidas
    reales.
- **Prueba real (obligatoria):** al menos 3 PC por internet, con un duelo
  entre compañeros, un espectador, una reconexión, el cierre del
  anfitrión y un torneo completo.

### 12.1 Primera medición (30/11/2026)

> **Ya no vale:** se midió con línea de tiempo y los duelos van por
> rondas (§ 5.1).

**No cumple los objetivos y falta una decisión del dueño.** Medida sobre
la base v0.49.60, con 200 duelos por cada par ordenado de clases. No
reemplaza la etapa F. Cada luchador prueba una habilidad al azar en la
mitad de los turnos y en el resto elige `CompanionAi`, así que no juega
como una persona. Las armas se sortean y las pasivas también, con 0 %,
8 % o 40 % de los nodos. Sin ascensión ni puntos de atributo repartidos.

| | Objetivo | `dmgMult` 0,6 | 0,45 a 0,15 |
|---|---|---|---|
| Tirador (victorias) | 40–60 % | 82–94 % | 78–95 % |
| Paladín (victorias) | 40–60 % | 0–9 % | 0–28 % |
| 40 % de pasivas contra ninguna | 65 % máx. | 100 % | 100 % |
| Turnos por luchador | 6–14 | 3,1–5,1 | 4,2–16,2 |
| Llegan al límite | < 10 % | 2–6 % | 5–43 % |

- Las filas de clases, turnos y límite usan luchadores con la misma
  proporción de pasivas. La de 40 % contra ninguna es un caso extremo.
- Con 40 % de pasivas, en el 17 % de los duelos alguien no llega a jugar.
- Ningún valor probado de `dmgMult` cumple todos los objetivos. Los
  límites de § 5.2 comparan cada clase con su propia referencia, así que
  no emparejan las clases entre sí (velocidad de referencia con un arma
  sorteada: Tirador 17,2 y Paladín 7,7). La causa exacta no se midió.
- **Opciones para el dueño:** builds prearmadas e iguales para todos, o
  atributos comunes para todas las clases y pasivas apagadas. Hay que
  medir cualquiera de las dos. Los números aprobados no se cambiaron.

### 12.2 Con el personaje propio (30/11/2026)

> **Los números ya no valen:** se midieron con línea de tiempo y los
> duelos van por rondas (§ 5.1). Los ajustes que acá figuran apagados
> ahora usan los valores de R3 (§ 12.3).

El dueño pidió probar cómo equilibrarlo **con el personaje propio**, en
lugar de usar prearmados. Esta medición corrige la de § 12.1, que usaba
pasivas al azar.

- `duel_lab.dart` usa las 20 plantillas de build (5 por clase), con los
  puntos, pasivas y ascensión de cada nivel y un arma sorteada de una
  rareza acorde. Cada luchador prueba sus acciones en una copia, con otra
  suerte, y elige la mejor. Sigue sin jugar como una persona. No
  cuenta la forja ni las mecánicas propias de Maestría.
- Los números de abajo salen de **400 peleas por cruce y nivel**, con
  semillas que no se usaron para elegirlos. Cada clase se mide contra las
  otras tres; las peleas entre iguales cuentan solo para los turnos y el
  límite.

Ajustes nuevos, **todos apagados por defecto** y solo para duelos:
`speedMix` y `speedBase` (cuánto se iguala la velocidad de referencia),
`hp.<clase>`, `power.<clase>`, `maxPassives` y `maxAscension` (los
primeros nodos que cuentan, en el orden en que se tomaron).

**Candidato F:** `speedMix` 1, `dmgMult` 0,45, `healMult` 0,3, `statMin` y
`statMax` 1, `hp.maga` 1,35, `power.maga` 1,15, `hp.paladin` 0,9,
`hp.tirador` 0,95 y `maxPassives` 15.

| Victorias (meta 40–60 %) | Guerrero | Maga | Paladín | Tirador |
|---|---|---|---|---|
| Nivel 20, actual → F | 48 → 71 | 32 → 52 | 25 → 31 | 93 → 45 |
| Nivel 30 | 43 → 50 | 31 → 45 | 36 → 51 | 88 → 53 |
| Nivel 40 | 45 → 39 | 22 → 39 | 48 → 64 | 84 → 57 |
| Nivel 50 | 37 → 39 | 23 → 48 | 52 → 59 | 87 → 52 |

| Misma plantilla, gana el más avanzado (máx. 65 %) | Actual | F |
|---|---|---|
| 50 contra 30 | 47–63 % | 49–60 % |
| 30 contra 20 | 62–85 % | 57–80 % |
| 50 contra 15 | 83–96 % | 60–80 % |

| | Meta | Actual | F |
|---|---|---|---|
| Turnos por luchador | 6–14 | 5,3–6,4 | 7,0–8,1 |
| Llegan al límite | < 10 % | 11–16 % | 13–17 % |
| Alguien no llega a jugar | sin meta | 1–14 % | 0 % |

- **Causa principal de la ventaja del Tirador: la velocidad.** Con 100
  peleas por cruce en los niveles 20, 30 y 50, igualarla sin tocar nada
  más lo baja de 87–93 % a 59–62 %.
- **Falta:** el nivel 20 (Guerrero 71 % y Paladín 31 %), el 40 y el
  Guerrero en el 50. También hay cruces de más del 70 %, el límite, y la
  ventaja contra personajes sin ascensión. Subir al Paladín para el nivel
  20 lo pasa en el 50: hace falta algo que dependa del progreso, no solo
  un número por clase.
- **Siguiente prueba:** repetir con mínimos de progreso (por ejemplo,
  nivel 30 y ascensión) y con daño que suba en peleas largas. **Las dos
  son reglas nuevas y las decide el dueño.**
- Nada de esto se probó con personas. Ningún valor aprobado cambió.

### 12.3 Por rondas, con el personaje propio (30/11/2026)

**Esta es la medición vigente.** Usa las mismas builds y el mismo
simulador de § 12.2 (sin valorar `nextTurn`, que no da más turnos por
rondas), con 400 peleas por cruce y nivel, y semillas que no se usaron
para elegir los números. El luchador simulado no usa ESPERAR.

**Candidato R3:** `dmgMult` 0,45, `healMult` 0,3, `statMin` y `statMax` 1,
`maxPassives` 15, `hp.maga` 1,5, `power.maga` 1,25, `hp.paladin` 0,8,
`hp.tirador` 0,85, `hp.guerrero` y `power.guerrero` 1,05. No toca la
velocidad ni la ascensión. **El dueño lo aprobó y son los valores por
defecto.** "Actual" en las tablas son los números anteriores.

| Victorias (meta 40–60 %), actual → R3 | Guerrero | Maga | Paladín | Tirador |
|---|---|---|---|---|
| Nivel 20 | 58 → 64 | 29 → 61 | 46 → 26 | 64 → 47 |
| Nivel 30 | 54 → 51 | 13 → 50 | 64 → 45 | 67 → 51 |
| Nivel 40 | 53 → 44 | 6 → 45 | 75 → 54 | 64 → 55 |
| Nivel 50 | 50 → 39 | 15 → 55 | 68 → 54 | 65 → 51 |

| Misma plantilla, gana el más avanzado (máx. 65 %) | Actual | R3 |
|---|---|---|
| 40 contra 30 | 36–63 % | 38–63 % |
| 50 contra 30 | 51–67 % | 45–62 % |
| 30 contra 20 | 68–82 % | 60–74 % |
| 50 contra 15 | 86–97 % | 58–85 % |

| Desde el nivel 30 | Meta | Actual | R3 |
|---|---|---|---|
| Cruce más desparejo | máx. 70 % | 95 % | 68 % |
| Turnos por luchador | 6–14 | 5,3–5,8 | 6,8–7,6 |
| Llegan al límite | < 10 % | 12 % | 13–16 % |
| Alguien no llega a jugar | sin meta | 8–10 % | 0 % |

- **Por rondas, igualar la velocidad casi no cambia nada.** No hace falta
  tocarla. El problema principal es la Maga.
- Desde el nivel 30, R3 cumple todas las metas medidas salvo el Guerrero
  en el 50 (39 %) y el límite de turnos.
- Con los valores ya activados se repitió la medición de los niveles 30,
  40 y 50, y de 40 y 50 contra 30. Coincide con la columna R3.
- **Las metas son por clase y esconden diferencias entre builds.** Entre
  los niveles 30 y 50, contra las otras clases, las builds simuladas van
  del 0 % al 85 %. La más baja es `pal_eclipse` (0–4 %) y la más alta,
  `gue_berserker` (75–85 %). No se midió la causa: puede ser la build o
  cómo la juega el simulador. Hay que revisarlo antes de la etapa F.
- Por debajo del nivel 30 (sin ascensión) no cumple: en el 20, la Maga y
  el Guerrero pasan del 60 % y el Paladín no llega al 40 %.
- Faltan las 1000 peleas por lado de la etapa F, personajes de más del
  nivel 50, y partidas con personas.
- El dueño aprobó pedir nivel 30 y ascensión (§ 3). También pidió
  probar daño que suba en las peleas largas (§ 12.4).

### 12.4 Daño creciente (30/11/2026)

El dueño pidió probarlo. Primero se compararon 6 opciones con 200 peleas
por cruce y nivel. Las 6 bajan del 10 % de peleas al límite. Dos se
confirmaron con 400 peleas que no se usaron para elegirlas, sobre R3:

| Niveles 30 a 50 | Meta | Apagado | Ronda 10, +0,25 | Ronda 12, +0,3 |
|---|---|---|---|---|
| Llegan al límite | < 10 % | 13–16 % | 3–5 % | 4–6 % |
| Turnos por luchador | 6–14 | 6,8–7,6 | 6,1–6,8 | 6,4–7,1 |
| Victorias por clase | 40–60 % | 39–55 % | 40–55 % | 40–55 % |
| Cruce más desparejo | máx. 70 % | 68 % | 68 % | 68 % |
| 40 o 50 contra 30 | máx. 65 % | 38–63 % | 42–63 % | 42–63 % |

- **Recomendación:** `riseFrom` 12 y `risePer` 0,3. Cumple estas metas y
  es la que menos acorta los duelos de las dos. El Guerrero en el 50
  llega justo al mínimo (39 → 40 %), una diferencia que puede ser azar.
- **Después de corregir la doble reducción** (§ 5.2, daño que sale de
  otro daño), con las mismas 400 peleas. Estos números reemplazan a los de
  R3 en § 12.3 y a los de la tabla de arriba:

| Niveles 30 a 50 | Meta | Apagado (R3) | Ronda 10, +0,25 | Ronda 12, +0,3 |
|---|---|---|---|---|
| Llegan al límite | < 10 % | 12–15 % | 3–5 % | 4–6 % |
| Turnos por luchador | 6–14 | 6,5–7,4 | 6,0–6,7 | 6,2–6,9 |
| Victorias por clase | 40–60 % | 40–56 % | 40–56 % | 40–56 % |
| Cruce más desparejo | máx. 70 % | 69 % | 69 % | 69 % |
| 40 o 50 contra 30 | máx. 65 % | 38–63 % | 42–63 % | 42–63 % |

- **No corrige las diferencias entre builds** (§ 12.3): no se midieron
  otra vez por build.
- **El dueño aprobó activarlo con 12 y 0,3 el 01/12/2026 (§ 12.5).**

### 12.5 Simulación final (01/12/2026)

1000 duelos por lado en cada cruce de clases distintas (12.000 por nivel
y opción), con las 20 builds y `duel_lab`. Estos números reemplazan a
los anteriores. Después de ver estos resultados, el dueño activó el daño
creciente (la última columna). Lo demás de R3 no cambió.

| Niveles 30 / 40 / 50 | Meta | Apagado (R3) | Ronda 12, +0,3 |
|---|---|---|---|
| Llegan al límite | < 10 % | 8,0 / **10,4** / **10,6** % | 2,1 / 1,3 / 3,0 % |
| Turnos por luchador | 6–14 | **5,96** / 6,5 / 6,7 | **5,7** / 6,0 / 6,4 |
| Victorias por clase | 40–60 % | 40,0–58,7 % | 40,7–57,8 % |
| Cruce más desparejo | máx. 70 % | **70,8 %** (Paladín–Guerrero, 50) | 69,4 % |
| 40 o 50 contra 30 | máx. 65 % | **65,5 %** (Tirador, 50) | **65,5 %** |
| 50 con Maestría 20 contra 30 | máx. 65 % | **65,4 %** (Tirador) | **65,4 %** |
| 50 con Maestría 20 contra 50 | máx. 65 % | 50 % | 50–51 % |

- En negrita, lo que no cumple. El daño creciente corrige el límite y el
  cruce, pero acorta los duelos: en el nivel 30 duran 5,7 turnos. Al
  Tirador le sobra medio punto, que puede ser azar.
- **Empezar:** en general gana el 50 %. Con la misma clase y build, entre
  un nivel 40 o 50 y uno 30, sin daño creciente, gana quien empieza el
  67–70 % en Tirador, el 63–64 % en Paladín y el 53–58 % en Guerrero y
  Maga. No se midió entre personajes del mismo nivel. Quién empieza se
  decide por la semilla.
- **Maestría:** suma sus nodos después de los 15 que cuentan
  (`maxPassives`), así que casi no cambia el duelo.
- **Builds (nivel 50, sin daño creciente): no están parejas.** Ganan
  entre el 4 % (`pal_eclipse`) y el 82 % (`pal_grupo`). También quedan
  abajo `gue_quiebre` (11 %) y `gue_tormenta_filo` (16 %). En el nivel 30,
  `pal_eclipse` gana el 0 % y `gue_berserker` el 84 %.
  - Con solo 1 pasiva o solo 1 nodo de ascensión (240 duelos por build),
    `pal_eclipse` (4–7 %) y `gue_quiebre` (13–15 %) siguen muy abajo. Las
    pasivas y la ascensión no explican esos dos casos.
  - Con la IA del juego en lugar de la que prueba cada acción,
    `pal_eclipse` sigue en 0 %. En cambio, `gue_quiebre` sube de 11 a
    62 % y las Magas bajan a 13–29 %. **Esos resultados dependen mucho de
    cómo juega cada IA**, no solo de la build.
  - Causa probable en `pal_eclipse`: tiene muchas habilidades de apoyo y
    poco daño. `pal_guardian` usa la misma arma y tiene los mismos
    atributos, pero lleva tres habilidades distintas, y gana el 81 %.
    También cambian sus pasivas y su ascensión, y no se probó cambiando
    solo las habilidades, así que no está confirmado.
- **NPC, nivel 50:** con la IA del juego, entre ellos ganan del 0 % (Greta)
  al 84 % (Runa). **Greta no ganó ninguna de 1000 peleas.** Contra las 20
  builds, con la IA que prueba cada acción, ganan del 6 % (Greta) al 60 %
  (Ulises).
- Ninguna de las dos IA juega como una persona. **No alcanza para decir
  que el Coliseo es justo con cualquier build.**
- **Más mediciones con daño creciente (01/12/2026):**
  - **Empezar, misma clase, build y nivel** (1000 duelos por clase y
    nivel), gana quien empieza: en el nivel 30, Guerrero 57 %, Maga 62 %,
    Paladín 66 % y Tirador 73 %; en el nivel 50, 68 %, 50 %, 50 % y 67 %.
  - **Con el arma de otra build de su clase** (480 duelos por caso):
    `pal_eclipse` no pasa del 3 % con ningún arma, así que cambiarle el
    arma no alcanza. `pal_templario`, la build de Greta, pasa del 11 % al
    49 % en el nivel 30 y del 49 % al 81 % en el nivel 50 con maza y
    escudo. Con espada y escudo, al 46 % y al 70 %.
- **Al medir:** la paridad de la semilla decide quién empieza. Cambiar de
  lado con la misma paridad hace que siempre empiece el mismo luchador.
  Una primera tanda tuvo ese error y se descartó. La final reparte por
  separado el lado y quién empieza.

El dueño aprobó estudiar las builds, los NPC, la ventaja de empezar y las
metas que no se cumplen. **Tiene que ver las opciones antes de que se
cambie algo.** También faltan las partidas reales y la
prueba con al menos 3 PC.

## 13. Fuera de alcance

Duelos por parejas, apuestas, clasificación, temporadas, emparejamiento
entre mundos, repeticiones, duelos amistosos fuera del torneo, cambio de
anfitrión y protección contra clientes modificados.

## 14. Modalidades por equipos (aprobado 03/12/2026)

Decisiones del dueño:

- **Modalidades:** 1v1 (la actual), 2v2, 3v3 y bandos libres (1v2, 2v3, …).
- **Llave:** en 1v1, 2v2 y 3v3 se arma una llave de 8 equipos. Los jugadores eligen su equipo y los NPC rellenan los huecos.
- **Bandos libres:** una sola pelea, sin llave, solo en el modo de prueba y sin oro ni fama.
- **Torneo real:** te puedes inscribir solo o en equipo.
  - A los inscritos solos el juego los agrupa equilibrando el poder.
  - Un equipo incompleto se rellena con NPC de poder parecido al promedio del equipo.
- **Cada pelea es un combate de grupo normal:** cada humano maneja solo a su personaje y los NPC aliados usan la IA de compañero.
  - Un bando gana cuando caen todos los rivales.
  - Cada personaje actúa una vez por ronda. El bando más chico no recibe ventaja.
- **Si alguien se rinde, se desconecta o agota sus turnos sin actuar:** cae solo ese personaje y su equipo sigue peleando.
- **Desempate por límite de turnos o doble KO:** gana el bando que hizo más daño. Si empatan, el que conserva más vida en proporción. Si siguen empatados, decide la semilla.
- **Oro:** lo cobra cada humano del equipo ganador que actuó al menos una vez. Si en el equipo hay un NPC, el trofeo de campeón igual lo reciben los humanos.
- **Daño en grupo:** antes de publicar se simula si atacar todos al mismo rival en 2v2 y 3v3 necesita topes nuevos (ver § 12).
- **Partes:**
  1. Motor N contra M.
  2. Llave por equipos.
  3. Pantalla de modalidad e inscripción.
  4. Bandos libres.
- **Red:** las partes 1 a 3 salen juntas con el protocolo 124. Una partida guardada sin modalidad se lee como 1v1.

### 14.1 Cómo quedó programado (03/12/2026, decisiones tomadas con el dueño ausente)

- **Llave:** sigue siendo de 8 lugares; cada lugar es el **capitán** del equipo (su entrante) o un NPC. Los compañeros guardan `team` = id del capitán.
- **Modalidad:** la elige el dueño del mundo con 1v1 / 2v2 / 3v3 mientras la inscripción está abierta. Si se achica, los miembros que no entran quedan inscritos solos.
- **Inscripción:** INSCRIBIRSE (solo) o UNIRSE A <capitán> mientras su equipo tenga lugar.
- **Al empezar:** los equipos van en orden de inscripción. Los que van solos se ordenan por poder y se reparten en serpiente (1, 2, … n, n, … 1) entre los equipos con hueco y los nuevos. Los que no entran en los 8 primeros equipos esperan.
- **Huecos:** los rellenan NPC del catálogo de luchadores, nunca repetidos en una misma pelea (hay 9).
- **El llamado:** en 1v1 sigue igual. En equipos, quien no está listo a tiempo queda fuera y un NPC ocupa su sitio. Si un equipo se queda sin humanos, pierde su lugar como en 1v1.
- **Peleas solo entre NPC:** se simulan con el duelo 1 contra 1 de sus primeros luchadores (aproximación barata).
- **Daño en equipos:** se multiplica por `tamaño ^ -teamDmgExp`, donde el tamaño es el del bando más grande y vale lo mismo para los dos bandos. Con `teamDmgExp` = 0.45, simulación con 40 peleas por formato, todos atacando al mismo rival:

| Formato | Rondas (mediana) | Primera caída (mediana) | Fin |
|---|---|---|---|
| 1v1 | 11 | 11 | 40 KO |
| 2v2 | 16 | 10 | 40 KO |
| 3v3 | 20 | 8 | 40 KO |

  Sin el factor, en 3v3 el primero caía en la ronda 5 de 16. Con 0.6, el 3v3 llegaba siempre al límite de turnos.

- **Bandos libres:** solo en el torneo de prueba. El dueño elige LIBRE 1 vs 2, 1 vs 3 o 2 vs 3 (`sizeB`), cada jugador se anota en BANDO A o BANDO B, e INICIAR arma una sola pelea con NPC en los huecos. Sin llave ni premios; al cerrar la arena la prueba queda en espera. Usa el mismo protocolo 124 (campos nuevos `zb` y `b`, que un cliente viejo ignora).
