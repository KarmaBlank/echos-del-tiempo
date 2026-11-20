# Segundo informe: puntos 14-18 y cambios al top 10 (v0.49.60, solo lectura)

Los puntos 1-13 ya los envié, así que no los repito. No corrí el juego ni los tests.

**Etiquetas:** **[V]** = visto en el código. **[J]** = hay que probarlo jugando. **[H]** = propuesta o estimación sin confirmar; los tamaños S/M/L también son estimaciones. **Nada de esto está aprobado para programar.**

**Rutas:**
- `R` = `C:\Users\joses\Documents\Desarrollos\echos-release`
- `GE` = `R\lib\game_engine`
- `GR` = `GE\rules`
- `W` = `R\lib\features\world\presentation`
- `SE` = `GR\session_engine.dart`
- `FARM` = `GR\session_engine_farming.dart`
- `MINE` = `GR\session_engine_mining.dart`
- `TUN` = `GE\data\tuning_catalog.dart`
- `EXP` = `GE\data\exploration_catalog.dart`

Las líneas con `~` son aproximadas.

## En pocas palabras

| Idea | ¿Ayuda? | Tamaño |
|---|---|---|
| Charlas compartidas | Sí, si son optativas y al principio no cambian nada. | M/L |
| Decisiones permanentes | Pueden ayudar. Conviene que cambien actitudes o lugares, no servicios. | L |
| Quitar habitantes | No lo recomiendo: hoy el juego promete que no se van. | L, riesgo alto |
| Maga con tomo | Sí; ya está aprobada. Las invocaciones existen, pero hacen falta un tomo nuevo y otra forma de guardar el arma inicial. | M (M/L con límite de una o cambios de IA) |
| Monturas terrestres | Quizá en biomas. Las distancias del pueblo, las minas y las mazmorras no las justifican. | M/L |
| Vuelo libre | No: puede saltear contenido. | L |
| Puzles | Sí, si son optativos y se puede comprobar su solución. Conviene empezar por las mazmorras. | M/L; L en minas o con cofre grupal persistente |
| Más premios que no sean armas | Sí. La queja coincide con el botín de combate, no con todo el juego. Ya existe un desbloqueo sin poder que sirve de modelo. | S/M para ampliarlo |

---

## 14. Diálogo y decisiones de grupo

### Qué hace hoy [V]
- **Texto:** `DsDialogueBox` (`R\lib\app\design\ds_dialogue.dart:258`) escribe a 18 ms por carácter. Clic, Enter o Espacio completan la frase, y después aparecen las opciones.
- **Conversación:** `NpcTalk` (`W\panels\npc_talk.dart:31-140`) guarda en el cliente el recorrido y los temas ya vistos. El saludo también se elige ahí, al azar: **dos jugadores pueden leer cosas distintas**.
- **Opciones:** los temas pueden ser solo texto o abrir `invite`, `trade` y `house`. El panel suma hablar, regalos, pedidos, órdenes, encargos, hitos y torneo (`W\panels\biome_npc_panel.dart:575-770`).
- **Cliente y host:** leer y elegir temas es local. Los cambios al mundo pasan por el host. Por ejemplo, `TownOp.talk` cuenta una charla por día (`FARM:1277-1285`), y `TownOp.seen` está en `FARM:1243`.

### Qué se puede reutilizar [V]

| Sistema | Qué sirve | Qué le falta |
|---|---|---|
| **`TutorialInvite`**, la mejor base (`GE\models\tutorial.dart:197 ss.`; `GR\world_engine.dart` ~589) | Es de todo el mundo, tiene id y `yes`/`no`, y no usa timer. No espera a todos, descarta respuestas viejas y se cancela si quien invita se va. | Opciones, participantes, votos, empates y, si hace falta, guardado. |
| `MissionVote` (`GE\models\game_session.dart:645-654`; `SE:1414-1439`) | Propuesta y votos guardados por el host. | Es por sala y **un solo "no" la cancela**. En el Mundo, las misiones entran directo con movimiento libre (`SE:1001-1002`). |
| `MissionPrep.ready`, `LeaveReadyAction` | Registrar quién está listo. | No permiten elegir entre opciones. |
| `ScheduleTownEventAction` (`SE` ~2188) | El host valida una elección hecha en un diálogo. | No es una decisión grupal. |

### Qué haría falta [H]
- **Lectura compartida, M/L:** el host guarda id, NPC, frase y participantes. Los textos viajan por id y cada uno los ve en su idioma. El azar local no sirve aquí. Cambian acciones, snapshot y **protocolo**. Si se cancela al reiniciar, no hace falta guardarla.
- **Decisión permanente, L:** `TownState` (en `GE\models\world_save.dart`) guardaría decisión, opción, versión y fecha. El efecto se aplica **una sola vez**, y los mundos viejos empiezan sin decisión. También hay que definir qué ve quien entra después.
- **Votación sin timer:**
  - Solo cuentan los jugadores reales que aceptaron participar.
  - Se puede cambiar el voto o salir. Quien se desconecta deja de contar.
  - Un empate no decide nada. El host no desempata solo y la propuesta puede quedar para después.
  - Antes de un efecto permanente, se muestra qué cambia y se pide confirmar.
  - **Falta decidir:** mayoría o acuerdo de todos, y si los ausentes pueden opinar. Que decidan solo los presentes evita bloqueos, pero puede molestar a los demás dueños del mundo.

### Qué se rompe si se va un habitante

| Sistema | Dependencia |
|---|---|
| Roles | Ilda: pociones (`SE:1682`, `4506`). Velda: salas visibles (`SE:4128`). Kael: XP (`SE:4791`). Brann: descuento (`GR\resident_rules.dart` ~248). Oren: vida (`SE:1156`, `4507`, `5073`). |
| Herrería | Brann tiene encargos (`FARM:997-1004`). `SmithOp.brann` pide que haya sido invitado y tenga casa, y su rareza máxima depende de él (`MINE:572-590`). También forja con pescado y productos animales, y desarma peces (`MINE:525-570`). **`SmithOp.forge`, la forja propia, no pide que Brann tenga casa.** |
| Torneo | Kael propone `tourney_kael` con relación 8 y renombre 30 (`GE\data\renown_catalog.dart:121`). |
| Progreso | Se afectan tienda, pedidos, cadena y objeto único, órdenes, casa, hitos, eventos, salidas y campamento. Cada habitante suma 6 de renombre y 4 puntos del pueblo, además del efecto de ese renombre. Parte del progreso queda en cada perfil, no solo en el mundo. |
| Ayudantes | Los de edificios y minas no son habitantes. **No encontré una dependencia directa**, pero el bono de rol podría afectarlos indirectamente. |

`ui.town.npc.unhappy_desc` dice que **nunca se van**. Quitar a uno rompe esa promesa y puede dejar premios fuera de alcance.

**Opción más segura [H]:** cambiar su actitud, lugar o rutina, pero conservar servicios y premios. Si igual se decide quitarlo:
- no borrar `ResidentState`, sino usar un estado propio;
- reemplazar sus servicios y liberar la casa;
- cerrar con seguridad pedidos, eventos y torneos pendientes;
- conservar o compensar los hitos de todos, incluidos los ausentes.

**Ritmo y claridad de una lectura grupal: [J].**

---

## 15. Maga con tomo invocador

### Cómo se asigna el arma hoy [V]
- La Maga usa báculo y tomo: VIT 6, **ESP 13**, AGI 7, FUE 4 y DES 6 (`GE\data\classes_catalog.dart:19-30`). Cada clase tiene un único `startWeaponId` (`GE\models\class_def.dart:11`).
- El Báculo de Aprendiz es de nivel 1, pide ESP 8, tiene MAG 5 + 0.75×ESP y trae `chispa` y `cura` (`GE\data\weapons_catalog.dart:59-61`).
- `starter/create` solo reciben nombre y clase, y después llaman a `normalize` (`R\lib\features\characters\domain\account.dart:426-436`).
- **Cambiar solo el arma equipada al crear el personaje no alcanza:** `normalize` vuelve a agregar el báculo si falta (`GR\progression_rules.dart` ~408-427). Además, `startWeaponId` define:
  - el arma de respaldo (~154-167) y `resetBuild` (~436-447 y ~518);
  - el arma protegida (`GR\inventory_rules.dart:375-385`);
  - la ULT base (`GR\ult_rules.dart:163-177`);
  - las ofertas (`GR\reward_offer_rules.dart:187`).

### Qué sirve en el nivel 1 [V]
**No hay ningún tomo invocador listo para el nivel 1.** Están en `GE\data\summoner_catalog.dart:223-240`:

| Tomo | Nivel | ESP | Habilidades |
|---|---:|---:|---|
| `tomo_invocador` | 6 | 18 | Fuego, Gólem, Sacrificio |
| `grimorio_mareas_vivas` | 18 | 27 | Agua, Hielo, Comandar |
| `codice_enjambre` | 30 | 40 | Electro, Enjambre, Sacrificio |
| `tomo_pacto` | 36 | 46 | Fuego, Hielo, Sacrificio |
| `libro_cuatro` | 44 | 54 | Espíritu, Enjambre, Comandar |

- **Las habilidades ya existen:** `invFuego`, `invAgua`, `invElectro` e `invHielo` son de apoyo y cuestan 6 MP cada una (`summoner_catalog.dart:117-133`). En la definición no vi requisitos de nivel ni de árbol. El árbol del Invocador solo las mejora. No revisé todo `SkillRequirements`.
- **Límite:** hay hasta 4 activas por defecto. Al pasar el máximo, desaparece la más vieja (`GR\battle_engine_summons.dart:36-45`). Cada una dura **4 turnos propios**, no toda la pelea.
- **MP base:** `round(4 + ESP×1.5 + nivel)` (`GR\stats_calculator.dart:73-80`). Con ESP 13 y nivel 1 da 24.5: **25 MP, o 4 invocaciones (24 MP)**. Supone que el tope blando no cambia ESP 13, que se redondea hacia arriba y que no hay bonus, regeneración ni pociones.
- **Estimación para Fuego [H]:** vida = `(MAG×1.5 + nivel×6 + vida máxima×0.15)×0.8`; daño = `MAG×0.9` (`GR\summon_rules.dart:80-112`). Con MAG ~15 y 46 de vida, da **unos 28 de vida y 13-14 de poder**. El poder no es el daño final: MAG puede sumar otros bonus y el enemigo tiene defensa.

### Opción más chica [H]
1. Crear un **tomo nuevo de nivel 1**, con ESP 13 o menos, **una** invocación y un ataque o apoyo ya existente. **No conviene bajar `tomo_invocador` a nivel 1:** también da Gólem y Sacrificio, y cambiaría el botín y los precios.
2. Guardar la elección en un campo optativo del perfil. Solo se aceptan opciones válidas para esa clase; si falta, se usa el báculo.
3. Centralizar la elección en una función, por ejemplo `startWeaponIdOf(profile)`, y usarla en todos los lugares de arriba.
4. **Conservar el campo en `normalize`, JSON, red y cambios de perfil.**

**Falta definir "un elemental":**
- **Un solo tipo:** es lo más simple, pero permite repetirlo hasta 4 veces.
- **Una sola activa:** necesita una regla nueva. Hay que decidir si vale solo para este tomo y cómo convive con las mejoras del árbol.

### Qué más cambia
- **Creación [V]:** hay que agregar la elección y la vista previa (`R\lib\features\lobby\presentation\title_screen.dart:690`, `722`).
- **Editor y textos:** el editor también usa `startWeaponId` en `admin_index.dart:162`, `impact_panel.dart:79-110`, `layout_previews.dart:94` y `balance_codecs.dart:688` [V]. Además, hacen falta textos en los tres idiomas, tests y quizá un sprite del tomo [H].
- **ULT [V]:** el tipo `tomo` ya tiene `ult_tomo`, Paradoja (`GE\data\skills_catalog.dart:271`). No hace falta una ULT propia para el arma.
- **Tutorial [V]:** usa el mismo kit con espada para todos (`GR\tutorial_rules.dart:68`, `438-466`). La opción no lo rompe, pero **no enseña a invocar**. Una ayuda breve al elegir el tomo alcanza para empezar [H].
- **Compañeros IA, hueco importante [V]:** `companion_ai.dart:30-105` cura, usa la ULT, busca combos y, si no, ataca. **No tiene un paso para invocar**, y no encontré lógica de invocaciones en el planificador de combos. Por eso, es probable que una Maga compañera con este tomo no invoque. Hay que confirmarlo con un test o jugando [J]. Regla mínima: invocar si alcanza el MP y no tiene una activa.
- **Guardados [H]:** los personajes existentes siguen con el báculo. Si una versión vieja abre un personaje nuevo, puede perder el campo, agregar el báculo o no reconocer el tomo.
- **Protocolo:** las invocaciones ya viajan [V]. Por el arma y el campo nuevos, todos deberían usar la misma versión, y **probablemente haya que subir el protocolo** [H].

**Tamaño:** M; M/L si se limita a una activa o se ajusta la IA. **Balance [J]:** zona 1 con 1-4 jugadores, duración de las peleas, MP y golpes que atraen las invocaciones.

**¿Ayuda?** Sí: usa sistemas existentes y sigue siendo optativa.

---

## 16. Movimiento y monturas

### Velocidades y viajes de hoy [V]
- **Caminar:** 98 px/s, o **6.125 tiles/s** (`TUN:669`; `GR\world_rules.dart:168-182`). En diagonal no se va más rápido.
- **Viento del Eco:** ×1.4, o **8.575 tiles/s**, durante 60 s. Es solo para mazmorras. Puede aparecer en pisos de 1000 tiles caminables o más, con 70% de chance (`EXP`, `kWind*`).
- **Balsa:** ×0.8, o **4.9 tiles/s** (`TUN:158`). Arpón suma hasta `raftMax`, cuyo valor no revisé (`GR\profession_gear_rules.dart:520-522`).
- **Sprint o energía:** no los encontré con `speedMult|sprint|stamina|moveSpeed`. No descarto otro bonus con otro nombre.
- **Otros viajes:**
  - piedras en biomas (`GR\waystone_rules.dart:11-66`), minas (`GR\mine_stone_rules.dart`) y mazmorras;
  - mapa desde la salida sur, atajos e ir con otro jugador (`GR\world_engine.dart:427-448`).
- La partida animada dura 3 s. **Las vagonetas llevan mineral, no jugadores**: 90 s de ida y 60 s de vuelta.

### Tiempos a velocidad normal
**Son cálculos por tamaño [V], no rutas reales.** "En L" suma ancho y alto. Las curvas, los obstáculos y las paradas agregan tiempo; una diagonal libre puede ser más corta.

| Lugar | Tamaño en tiles | Ancho / alto | En L |
|---|---|---:|---:|
| Pueblo inicial (crece con las ampliaciones) | 34×22 | 5.6 / 3.6 s | 9.1 s |
| Bioma completo | 150×112 | 24.5 / 18.3 s | **42.8 s** |
| Frente del bioma | 60×34 | 9.8 / 5.6 s | 15.3 s |
| Mina | 72×48 | 11.8 / 7.8 s | 19.6 s, sin picar |
| Piso orgánico normal | unos 49-59×35-42 | 8.0-9.6 / 5.7-6.9 s | **13.7-16.5 s** |
| Laberinto | unos 54-60×38-44 | 8.8-9.8 / 6.2-7.2 s | 15.0-17.0 s |
| Corazón del Tiempo | unos 59-67×42-47 | 9.6-10.9 / 6.9-7.7 s | 16.5-18.6 s |

- Los pisos salen de `GR\zone_generators.dart:193-220`: `areaScale` 0.7 (`TUN:1212`) multiplica cada lado por unos 0.837. **En el laberinto, el camino real puede ser mucho más largo.** Las ruinas usan otro generador (`:102`) y no calculé su tamaño.
- Cada zona tiene entre 2 y 5 pisos (`GE\data\zones_catalog.dart`).
- Ir de la entrada del bioma a los portales lleva **4.1-6.0 s** (25-37 tiles; estimación del primer informe).
- Las cavernas exteriores son parte del bioma. **No medí su recorrido típico.**

**¿Hace falta una montura?** Por distancia, no en el pueblo, las minas ni los pisos comunes. Solo las zonas lejanas de un bioma pueden justificarla, y ya hay piedras. **Si esos viajes se sienten largos o vacíos es [J].**

### Antes de sumar velocidad: control del host
`MoveAction` llega con una **posición**. Se revisan epoch, modo y vida. En balsa, el destino debe ser agua, y tampoco se puede entrar a un cerco (`SE:1365-1412`) [V]. **En ese bloque no se controlan velocidad, distancia, teletransportes ni las colisiones generales.** Antes de enviar la posición, el cliente calcula el movimiento con `WorldRules.stepPlayer` [V].

Busqué los archivos que mencionan `MoveAction` y no encontré un validador de movimiento aparte. Aun así, no revisé toda la red. Es un **riesgo de consistencia en co-op, no una falla que haya reproducido**. Tampoco demuestra que se pueda explotar.

- **Arreglo [H], M:** primero registrar los saltos raros sin bloquearlos. Después, limitar la distancia según el tiempo, con margen para lag. Hay que exceptuar los teletransportes del host, la balsa, el Viento y los cambios de sala.
- **Riesgo:** si el control es muy estricto, puede hacer retroceder a quienes tienen lag. Quizá no cambie los mensajes, pero si el host corrige posiciones hay que revisar el protocolo.

### Qué tocaría una montura

| Sistema | Terrestre | Voladora o accesorio de vuelo |
|---|---|---|
| Agua, muros y huecos | Puede usar las colisiones de hoy. Hay que cuidar puertas, pasos estrechos y el vacío: **el jugador puede caerse**. | Puede saltear agua, lava, vacío, muros y cercos. |
| Puertas y minas | Debe respetar las puertas. En las minas conviene desmontar. | Puede pasar barreras o bloques sin picar. No debería usarse ahí. |
| Secretos y progreso | Se llega antes, pero por el mismo camino. | Puede saltear rutas hacia cofres, cuevas, piedras, santuarios o jefes. |
| Enemigos y eventos | Más velocidad cambia quién alcanza a quién y la iniciativa (`stepX/stepY`). | También hay que definir contactos, ataques y participación desde el aire. |
| Acciones | Hay que desmontar para pescar, recolectar, usar E, subir a la balsa o entrar a interiores. | Lo mismo, más aterrizajes seguros. |
| Cámara y sprites | Predicción, animaciones de 4 clases, tamaño y otros jugadores. | Además, altura, sombra y qué se dibuja adelante. |
| Co-op | El host debe validar el estado y la velocidad. | También, dónde se puede volar y aterrizar, incluso al desconectarse. |

- **Terrestre:** M/L. Solo en biomas, con la misma caja de colisión y desmontando al actuar o entrar. Sincronizarla cambia el protocolo; desbloquearla cambia el guardado.
- **Vuelo libre:** L. **Puede saltear contenido o dejar a alguien atrapado**, así que no lo recomiendo. Un accesorio que solo parezca volar evita esos saltos si usa las colisiones del suelo, pero no da la libertad de volar.

### Mejoras más chicas [H]
1. Medir rutas reales y preguntar en qué tramos se aburren. No cambia el juego.
2. Señalar mejor las piedras que ya existen (S/M). Agregar o mover piedras cambia mapas existentes.
3. Probar un pequeño aumento de velocidad solo en biomas (S/M). `playerSpeed` es S, pero también cambia cómo se esquivan o alcanzan enemigos en otros lugares.
4. Ajustar la balsa (S) o el Viento (S), **solo si se sienten lentos al probarlos**.

Cliente y host deben usar los mismos valores. **Para un mundo lindo de recorrer, importa más tener cosas para descubrir en el camino que cruzarlo más rápido.**

---

## 17. Puzles y mecánicas

### Qué existe hoy

**Mazmorras [V]**
- **Salas secretas:** se intenta crear una, o dos desde 1100 tiles caminables, con 80% de chance por intento. Se abren con E en la pared agrietada (`EXP`, `kSecret*`; `SE` ~4022).
- **Objetivos:** encender 3 braseros en cualquier orden, vencer al guardián, buscar la reliquia, limpiar el piso, abrir la sala secreta o abrir todos los cofres. Hay uno por piso, o hasta dos desde 1000 tiles (`GR\poi_generator.dart` ~300-360). Los braseros **no forman una combinación**.
- **Interacciones:** los atajos se abren desde el lado lejano. El comentario dice "palanca" (`GE\models\game_map.dart:151`), pero **es una sola interacción, no un puzle de palancas**. Los santuarios bendicen y las piedras se activan. También hay faroles, vetas y Viento.
- **Cofres custodiados:** se abren al vencer al guardián. No vi llaves que tenga que buscar el jugador.
- **Pruebas:** tienen púas y Pulso.
- **Salas hechas a mano:** pueden usar muros, pisos, agua, aberturas, cofres y élites (`GE\data\vaults_catalog.dart`).

**Minas y exterior [V]**
- Las minas tienen cámaras selladas, grutas y reliquias. El exterior tiene cofres y santuarios que **cada jugador** puede usar una vez por día (`GR\session_engine_biome.dart:235-275`).

**Grupo:** busqué placas de presión, palancas, interruptores y `PuzzleKind`; solo apareció ese comentario. **No encontré puzles que necesiten varios jugadores**, pero la búsqueda no cubre cualquier nombre posible. Dormir pide que todos se acuesten; no es un puzle.

### Minas: qué se rompe y qué no [V]
- **Roca madre (`X`):** no se rompe. Picos y bombas comparten `MineTile.breakable`, y la bomba también deja intactos los hallazgos sólidos (`GR\mining_rules.dart:301-342`; `GE\data\mine_catalog.dart:14-58`).
- **Sí se rompen:** roca común y más dura, vetas, minerales ricos o profundos, gemas, cristales y antorchas de pared.
- **No están en esa lista:** cofres, reliquias, hongos, textos, agua, estación, piedras ni pozo. Algunos se usan con E: usar un cofre, una reliquia o un hongo lo marca como abierto, así que **no siempre queda un obstáculo fijo**.
- **Mineros:** **no encontré el código que decide qué tiles atraviesan.** Hay que revisarlo antes de usar roca madre como pared de un puzle.

### ¿Puede haber una sala de puzle en las minas?
**Sí, pero hoy el generador no la tiene.**

**Base actual [V]** (`GR\mine_generator.dart:106-380`):
- La entrada es una cámara de 7×4. El resto se abre picando.
- El centro del pozo no puede caer en roca madre (~186), y hay piedras junto a la entrada y al pozo.
- `sealedSpot` solo acepta un cuadrado de roca común con 2 tiles de margen y lejos del inicio.
- El borde externo de 2 tiles es de roca madre.
- **Las vías no son una ruta larga:** ocupan tiles abiertos de la fila de la estación, hasta 4 a la izquierda y 3 a la derecha (`mining_rules.dart:197-217`).
- El test que leí prueba que se llega a la salida de entrada, que hay vetas y que cada nivel salvo el último tiene pozo (`R\test\game_engine\mining_smithing_test.dart:80-125`). **No prueba el camino desde la entrada hasta el pozo picando.**

**Reglas para una sala segura [H]:**
1. Reservar la sala y su entrada lejos del inicio, la salida, las piedras, la estación, las vías y todo el hueco del pozo.
2. Usar roca madre en las paredes y dejar **al menos una entrada alcanzable**, abierta o rompible.
3. Comprobar los caminos de inicio a estación, pozo y sala. Solo cuenta como rompible lo que pueda abrir el pico esperado; no hay que suponer que el jugador tiene bombas.
4. Probar que picos, bombas, mineros y vetas que reaparecen no la abran ni la tapen.
5. Nunca exigirla para bajar de nivel.

**Tamaño: L.** El riesgo mayor es el guardado: `dug`, `grown` y `opened` usan posiciones del mapa. Si cambia el generador o su orden de azar, esos datos pueden apuntar a otra cosa. Hace falta una **versión de mapa**: las minas ya creadas conservan la vieja y solo las nuevas usan la nueva.

### ¿El generador puede comprobar que tiene solución?
- **Hoy comprueba accesos [V]:** los PdI usan BFS, las zonas conectan áreas aisladas y los biomas tienen reparación. `R\test\game_engine\exploration_test.dart` revisa accesos con la barrera abierta. **Llegar a un puzle no prueba que se pueda resolver.**
- **Se puede sumar [H]:** con pocas posiciones y reglas fijas, se puede armar desde una solución y volver a comprobarla con una búsqueda. Si falla, usar una versión segura o no crear el puzle. Debe revisar cada cantidad de jugadores, el reinicio y la salida.
- **Límite:** si depende de reflejos o del momento exacto, no alcanza con un BFS. Conviene evitarlo.
- En mapas y Ecos existentes, el azar del puzle debe ir aparte, o hay que usar otra versión del mapa. Si no, puede cambiar todo lo que se genera después.

### Adaptable o para pedir ayuda: dos tipos distintos
**El mismo requisito no puede adaptarse a una persona y, a la vez, exigir a dos.** Se pueden ofrecer ambos si están claramente separados [H].

**Puzle normal, adaptable:**
- Siempre tiene una versión para una persona.
- La cantidad se fija **cuando los participantes lo activan**, no al crear el mapa. Cuentan las personas presentes que aceptaron, no toda la sala ni los compañeros IA.
- Quien llega tarde puede ayudar sin hacerlo más difícil.
- Si alguien sale o se desconecta, se liberan sus objetos y acciones. Si el intento ya no se puede resolver, se cancela y se puede volver a activar con la cantidad nueva.

**Cofre dorado grupal, optativo:**
- Muestra desde el principio un requisito fijo, por ejemplo 2 personas. **No baja a 1.**
- Si no alcanza el grupo, queda pendiente. No bloquea la salida, la historia ni otro premio.
- Tiene que estar en un lugar que siga existiendo y al que los amigos puedan ir. No debería estar en un Eco, una Prueba u otra zona temporal.
- Conviene que el premio no dé más poder. Si lo da, quien juega solo queda atrás.

**Reglas para ambos:**
- El host guarda el id del intento, valida cada acción y descarta las repetidas o viejas.
- Se puede salir o reiniciar sin timer, castigo ni perder objetos. Ninguna puerta puede encerrar a alguien; si alguien queda adentro, siempre debe poder salir.
- Después de una desconexión, se puede volver o reiniciar.
- El premio se marca como cobrado una sola vez. **Falta decidir si es compartido o por persona.** Si es por persona, también hay que definir si quien llega después puede cobrarlo.

**Guardado:** `DungeonSave` conserva la mazmorra, incluidos enemigos, cofres, faroles, PdI y pisos. Después de los días configurados, reviven los enemigos normales y élite (`GE\models\dungeon_save.dart:5-32`) [V]. **Ese reinicio no borra por sí solo los PdI**, así que podría guardar un cofre pendiente. Falta revisar qué ocurre al terminar, abandonar o reemplazar la mazmorra. El intento activo puede reiniciarse, pero "pendiente", "resuelto" y "cobrado" tienen que guardarse. **Los pasos nuevos en snapshots o acciones cambian el protocolo.**

**Tamaño:** adaptable en mazmorra M/L; cofre grupal persistente L; puzle de mina L. **¿Ayuda?** Sí, como descubrimiento optativo. Conviene empezar con uno adaptable en una mazmorra y dejar las minas para después. **Claridad, dificultad y cooperación: [J].**

---

## 18. Recompensas

### Cómo leer los porcentajes
- Comparan **cantidades promedio** de armas con materiales y, donde se indica, pociones. Son para **nivel 1**, por jugador y sin extras.
- **No incluyen oro ni XP:** no se puede comparar "40 de oro" con "1 arma" como si fueran iguales. Tampoco miden rareza, utilidad o valor de venta.
- No suman bendiciones, Atlas, extras de Eco, material o fragmentos de jefe, núcleos, legendarios propios ni filtros. Tampoco miden cuántas veces aparece cada fuente, así que **no dan un porcentaje para todo el juego**.

### Combate y fin de misión
Cada fuente hace una tirada por jugador (`GR\loot_rules.dart:380-468`; `SE` ~2958-3010). En nivel 1, la base de materiales es 11.1%: 8% esquirla, 2.5% cristal y 0.6% prisma. Se multiplica según la fuente y, a nivel 50, sube otro 50% (`TUN:1244-1255`) [V].

| Fuente | Armas promedio | Materiales promedio | **Parte que son armas** |
|---|---:|---:|---:|
| Batalla común | 0.30 | 0.111 | **73.0%** |
| Élite | 1.50 | 0.333 | **81.8%** |
| Jefe, botín base | 2.00 | 1.555 | **56.3%** |
| Fin de misión, rango S | 0.90 | 0.222 | **80.2%** |
| Fin de misión, rango A | 0.70 | 0.222 | **75.9%** |
| Fin de misión, rango B | 0.50 | 0.222 | **69.3%** |
| Otro rango | 0 | 0.222 | **0%** |

- Las chances por rango están en `SE:5052-5058` y se usan en `5097-5103`.
- A nivel 50: batalla 64.3%, élite 75.0% y jefe 52.2%.
- **El botín base del jefe se tira una vez.** Solo un jefe de Eco con tiradas extra lo repite. Además puede dar un legendario propio, fragmento, núcleos y material (`SE` ~4948-4958). Esos premios no están en la tabla.
- Las peleas también dan oro y XP.

### Cofres y objetivos
Los cofres de mazmorra usan `kChestTiers` (`EXP:86-128`), y `_chestDrops` les pasa su propia chance de arma, en vez de usar la general (`SE` ~3893-3942) [V].

| Fuente | Armas | Materiales | Pociones o semillas | **Parte que son armas** |
|---|---:|---:|---:|---:|
| Mazmorra, madera (peso 70) | 0.45 | 0.222 | 0.30 pociones | **46.3%** |
| Mazmorra, reforzado (peso 24) | 0.85 | 1.444 | 0.15 pociones | **34.8%** |
| Mazmorra, dorado (peso 6) | 1.30 | 2.666 | 0.10 pociones | **32.0%** |
| **Promedio por pesos 70/24/6** | 0.597 | 0.662 | 0.252 pociones | **39.5%** |
| Exterior | 0.45 | 2.222 (2 minerales seguros) | 0 | **16.8%** |
| Mina | 0.45 | 0.222 | 0.20 semillas de arma viva | **51.6%** |
| Reliquia de mina | 1.30 | 2.666 | 0.20 semillas de arma viva | **31.2%** |
| Objetivo optativo, nivel <30 | 0.80 | 4 (3 esquirlas + 1 cristal) | 0 | **16.7%** |
| Objetivo optativo, nivel 30-44 | 0.80 | 4.5 | 0 | **15.1%** |
| Objetivo optativo, nivel ≥45 | 0.55 | 4.5 + 0.25 Eco | 0 | **10.4%** |
| Santuario exterior | 0 | 1 material raro | 0 | **0%** |

- **Los materiales** incluyen las esquirlas seguras y las tiradas extra. Las filas de cofres suponen nivel 1. En los objetivos, la cantidad segura no cambia salvo por el prisma desde nivel 30.
- **El cofre dorado** da 1 arma Rara o mejor segura y otra con 30% de chance.
- **El promedio de cofres** usa los pesos base. Las salas secretas y los cofres especiales pueden cambiar la mezcla real.
- **Ecos y Anclas no están en las filas de cofres.** Desde nivel 46, los cofres reforzados y dorados dan Ecos con 8% y 20%. Dentro de un Eco, dan Anclas con 10% y 30%, y los objetivos suman 1 Ancla.
- **La semilla de mina se cuenta como no arma**, pero puede terminar en un arma viva. Si contara como arma, los porcentajes serían **74.5%** para el cofre de mina y **36.0%** para la reliquia. El 20% sale de `TUN:906`, y el código está en `MINE:253-283`.
- **En los objetivos, el premio principal es un arma 55%, un Eco 25% y una bendición 20%.** Debajo de nivel 45, el Eco también se vuelve arma: **80% de los premios principales son armas**. Si se suman los materiales seguros, las armas bajan al 15.1-16.7% del total. Por eso un objetivo puede sentirse como "otra arma" aunque dé más materiales. La bendición no es un objeto y queda fuera de la cuenta. También da `60 + 6×nivel` de oro (`EXP`, `kQuest*`; `SE` ~4185-4228).
- **Oro:** los cofres exteriores y de mina dan 15-40. La reliquia multiplica esa cantidad por 2 y el santuario da 40 (`TUN:1095`; `GR\session_engine_biome.dart:251-273`).

### Las demás fuentes [V, salvo lo pendiente]

| Fuente | Qué da | Armas directas |
|---|---|---|
| **39 logros** (`GE\data\achievements_catalog.dart`) | Oro, materiales, pociones, éteres y 6 ULT. Se cobran una vez. | **0/39 (0%)**; las ULT son 6/39 (15.4%) y **sí dan poder** |
| **Hitos de cada habitante** (`GR\resident_milestone_rules.dart:14-70`) | 7 cobros y 2 mejoras automáticas: cofres, material, comida, Eco u oro, un arma épica y una única. | **2/9 pasos (22.2%) o 2/7 cobros (28.6%)**. Los 2 cofres también pueden dar armas. |
| **Pedidos, cadenas y órdenes** | Oro, XP, relación, objeto único, puntos de árbol y, en un caso, semillas. | No vi armas directas. Falta revisar si los objetos únicos dan poder. Un encargo a Brann **se paga; no es un premio**. |
| **Pescadores** | XP y oro. Al invitar a uno: 400 de oro, 150 XP, un punto de árbol y pagos ×1.25. | No vi armas directas |
| **Eventos** | Según el evento: comercio, cebo, material, rumor, relación u oro. | Duelos y grietas sí. No calculé sus chances ni el premio del viajero. |
| **Torneo del pueblo** (`prize` 300 en `R\assets\data\renown`; `SE` ~2283-2297) | Al ganar, **300 de oro por jugador** y renombre. No encontré un arma fija como premio. | Las peleas sí dan botín (`SE` ~4960-4963), y `missionEnd` tiene botín por rango. No confirmé qué rango usa el torneo. |
| **Oficios** | Peces, cosechas, animales, minerales, gemas, recetas, semillas, comida y XP. | Algunas cajas, fuentes de equipo, semillas y la forja sí. **No calculé un porcentaje.** |
| **Exploración** | Minerales, recolección, santuarios, piedras, secretos, recetas y luces. | Depende de la fuente; ver cofres. |

**No sirve sumar estos porcentajes ni contar tipos de premio.** Los logros y los hitos se cobran una vez, las batallas se repiten y los oficios dependen de cómo juega cada uno. Para un total real, hay que registrar sesiones: fuente, cantidad, arma equipada o vendida, y tiempo [J].

### ¿El dueño tiene razón?
**En gran parte, sí en el combate; no si habla de todo el juego.**
- Las armas son **56-82%** de lo contado en batallas, élites, jefes y misiones de rango S-B. Además, son el premio principal del 80% de los objetivos hasta nivel 44.
- Con los pesos base, son **39.5%** en cofres de mazmorra. En cofres exteriores son 16.8%, en santuarios 0% y entre los logros no hay armas directas.
- **Una posible causa [H]:** un arma llama más la atención y hay que compararla o desarmarla, mientras que los materiales se acumulan. Hay que ver si molestan la cantidad, la poca variedad o los avisos [J].

### Qué se puede usar sin dar poder
**Ya existe el mejor modelo: las luces decorativas que se descubren [V].** `glow_mushroom`, `echo_crystal`, `glow_plant` y `relic_lamp` aparecen como `???` hasta encontrarlas (`GE\data\cozy_catalog.dart` ~84-95). Cada personaje guarda sus hallazgos en `life.glows`, una sola vez, con un aviso (`GR\session_engine_cozy.dart:8-40`; `GR\cozy_rules.dart` ~166-170). En las minas, **lo descubren todos los que están en el nivel** (`MINE:242`, `263`, `293`). Se desbloquea la opción de construirlas, pero **igual tienen un costo**.

| Opción | ¿Está lista? |
|---|---|
| Luces decorativas descubiertas | **Sí.** Es la mejor base y casi no afecta la economía. |
| Otras decoraciones de granja o pueblo, y árboles | Existen, pero casi todas se compran o dependen de otras reglas. Hay que separar las que hacen algo, como el pararrayos. |
| Muebles, cuadros, pisos y pinturas | Existen, con niveles y costos (`GE\data\home_furniture_catalog.dart`). **No todos son decoración:** cama, cocina y cofre tienen funciones. Hay que agregar el descubrimiento y guardarlo. |
| Decoraciones de balsa y caminos | Existen. Hay que revisar cómo se consiguen y si cambian algo más que el aspecto. |
| Nombres de rango del pueblo | Existen, pero **no son títulos personales**. Los títulos serían un sistema nuevo. |
| Recetas | Las de comida pueden dar bonus. Solo las decorativas no dan poder. |
| Textos, lugares, vistas y pistas | Los textos y las piedras ya existen. Las vistas como premio serían nuevas. |

**No cuentan como premios sin poder:** armas, gemas, ULT, puntos de árbol, materiales de mejora ni mejoras de pico, bolsa o ayudantes.

### Qué conviene hacer
1. **Primero, medir sin cambiar el botín:** armas usadas, vendidas y desarmadas por fuente y nivel [J].
2. **Después, si se aprueba, S/M [H]:** ampliar el sistema de luces con algunas **decoraciones que ya existen**. Se descubrirían en secretos, santuarios o hitos, **además** del premio actual. Así se suman sorpresas sin sacar mejoras de equipo. Si aparece una repetida, no se da oro; se marca como conocida.
   - **No conviene ocultar decoraciones que hoy se pueden comprar:** los jugadores perderían algo que ya tienen. Es mejor usar variantes sin estrenar o descubrir un lugar o un texto. Una decoración nueva es **contenido nuevo**, no un arreglo.
   - No debe depender de jugar todos los días ni hacer falta para completar la historia.
3. **Solo si los datos muestran que sobran armas, S técnico:** bajar un poco las armas comunes repetidas en batallas. **No empezar por élites, jefes ni cofres.** Puede frenar las mejoras, el oro por ventas y los materiales al desarmar, así que el balance es [J] y hay que compensarlo. Cambiar la rareza **no reduce la cantidad de armas**.

**Co-op y guardados [H]:**
- El botín se tira por jugador. Si una decoración es de todo el mundo, hay que entregarla una sola vez; si es por personaje, sirve el modelo de las luces.
- En los mundos viejos, no deben desaparecer opciones que ya están desbloqueadas.
- Un id nuevo en `life.glows` quizá no cambie el formato, pero todos necesitan el mismo catálogo y hay que probar versiones mezcladas. **Un campo o una acción nueva sí cambia el protocolo.**
- Para evitar oro infinito, el premio debe ser un desbloqueo único, no un objeto vendible.

**Para un mundo relajado y lindo de recorrer:** combinar descubrimientos únicos en los caminos, decoraciones, pistas e historias cortas con las armas que hacen falta para progresar. Siempre optativos, sin listas obligatorias ni apuro.

---

## Cambios al top 10
**El top 10 y su orden no cambian.** Lo de los puntos 14, 15, 17 y las monturas son funciones nuevas, aunque usen sistemas existentes. La Maga está aprobada, pero va **aparte de los arreglos**.

Quedan dos candidatos fuera del top 10:
- **Control de movimiento en el host (M):** es un arreglo técnico. No reemplaza a un problema visible sin probar antes que afecta las partidas, pero **debe hacerse antes de cualquier montura o vuelo**.
- **Premios de combate:** primero hay que medirlos. Podrían entrar si sobran armas. Ampliar las luces es una mejora aparte porque necesita contenido nuevo o decidir qué decoraciones se descubren.

**Huecos nuevos, no confirmados jugando:**
1. `MoveAction` no controla distancia ni las colisiones generales en el bloque revisado.
2. La IA de compañeros no tiene un paso para invocar. **También puede afectar a los tomos que ya existen**, no solo al inicial.

## Decisiones para el dueño
1. ¿"Un elemental" significa un solo tipo o **una sola invocación activa**?
2. En las decisiones de grupo, ¿alcanza la mayoría o hace falta acuerdo? ¿Opinan los ausentes? ¿Se mantiene la promesa de que los habitantes no se van?
3. En el cofre grupal, ¿cuántas personas hacen falta? ¿El premio es compartido o por persona? ¿Puede cobrarlo quien llega después? Recomiendo no contar a la IA.
4. Con los premios, ¿molesta la **cantidad** de armas, que sean **repetidas** o que siempre sean el **premio principal**?

## Qué falta
- **Para probar jugando [J]:**
  - tiempos de rutas reales en cada lugar, incluidas las cavernas exteriores, y si se sienten vacías;
  - Maga con tomo en zona 1, con 1-4 jugadores y como compañera IA;
  - lectura en grupo, y puzles con entradas, salidas y desconexiones;
  - armas usadas, vendidas o desarmadas en sesiones reales.
- **Sin confirmar en el código:**
  - tamaño de los pisos de ruinas, `raftMax` y otros bonus de velocidad;
  - controles de movimiento en toda la red;
  - todos los requisitos de las habilidades de invocación y qué tiles atraviesan los mineros;
  - el camino de la entrada al pozo en todas las minas y qué pasa con `DungeonSave` al terminar o reemplazar una mazmorra;
  - chances de equipo en oficios, duelos y grietas; premio del viajero; botín por rango del torneo; objetos únicos y extras de jefes y Ecos;
  - qué efectos y formas de conseguirlos tienen todos los muebles y decoraciones.
