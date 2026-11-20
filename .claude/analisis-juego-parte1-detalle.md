# Modo Mundo, v0.49.60 (main, a44742d8): informe de solo lectura

**Cómo leerlo**
- No edité nada, no ejecuté el juego y no corrí tests ni builds.
- **[V]** = visto en el código (incluye cuentas hechas con esos datos). **[J]** = hay que probarlo jugando. **[H]** = hipótesis apoyada en la lógica: no está demostrada y también hay que probarla. Las mejoras son propuestas.
- **Rutas:** cada una se completa con el valor de su prefijo. `R` = `C:\Users\joses\Documents\Desarrollos\echos-release`, `GE` = `R\lib\game_engine`, `GR` = `GE\rules`, `W` = `R\lib\features\world\presentation`. `TUN` = `GE\data\tuning_catalog.dart`, `SE` = `GR\session_engine.dart`, `FARM` = `GR\session_engine_farming.dart`, `MINE` = `GR\session_engine_mining.dart`, `CTRL` = `W\session_controller.dart`, `MG` = `W\map\map_game.dart`, `RES` = `GR\resident_rules.dart`, `WEV` = `GR\world_event_rules.dart`. "~" = línea aproximada.
- **Cobertura:** P3 solo cubre la estructura de los menús. P1, P7, P10 y P11 tienen partes sin revisar, detalladas en (e).

**Lo más importante**
1. Los ayudantes de huerta, lago y rancho, y el puesto, no trabajan si no hay ningún humano en la sala del pueblo. **Eso incluye dormir** (P2).
2. Los mineros no sacan nada de lo que viene de a 1, gemas y raros incluidos, pero gastan la veta (P5).
3. La luz de cueva se dibuja sin recortar (P6).
4. Los encuentros de exploración se reparten por orden alfabético de bioma: Abismo y Bosque 85% de los días, Ruinas ~3% (P12).
5. Subir un oficio da mucha XP de personaje al principio. Las peleas no son la única vía rápida (P1).

---
## 1. Jugador nuevo

**Comienzo [V]**
- Nivel 1, arma de clase, 3 pociones, 1 éter y 0 de oro (`R\lib\features\characters\domain\account.dart:426`; `GE\models\player_profile.dart:290-291`).
- El pueblo **ya trae un lago de 8x6 y una huerta de 4x3** (`GE\models\world_save.dart:39-41`). Según `R\docs\specs\town_editor.md` § 3.1, poner una huerta o un lago es gratis y lo que se paga es el terreno. También hay caña, regadera y pico iniciales (`GE\models\life_skills.dart:22`, `GE\models\farm_skills.dart:20`, `GE\data\mine_catalog.dart:99`).
- Las semillas comunes de zona 1 que vi cuestan 4-8 de oro y crecen en 150-300 s, sin bonus ni riego (`GE\data\farming_catalog.dart:173-180`).
- El tutorial es opcional, de combate y por cuenta (`tutV`, `account.dart:129-132`). Usa un kit prestado y no da XP ni botín (`R\docs\specs\combat_tutorial.md` §§ 2-3).
- Cada nivel da 1 punto de atributo. La sala espera a que los humanos con puntos los gasten (`SE:3296-3305`, `4975-4983`).

**Curva [V]:** `10+8l²` hasta nivel 10 (`GR\progression_rules.dart:111`). Acumulado: N2=18, N3=60, N4=142, **N5=280**, N6=490, N7=788, N8=1190, N9=1712, **N10=2370**.

**XP de misiones:** XP cruda × `1+0.15(nivel−1)` × bonus del mundo. No se divide entre jugadores (`GR\zone_rules.dart ~104-125`; `SE:4733`, `4798-4801`). Uso medias por grupo y supongo que se gana todo. No confirmé la asignación exacta de niveles (`_levelFor`) ni que solo el primer élite del grupo cuente ×3.
- **Zona 1:** grupos ≈15 y 20, élites ≈35.5 y 40, jefe en solitario ≈96.
  - Mínima: 4×15+4×20+96 = **236**.
  - Completa: 5×15+5×20+75.5+96 ≈ **346**.
- **Zona 2:** grupos ≈28.4 / 34.5 / 45.3, jefe en solitario ≈291. Mínima ≈4×108.2+291 = **724**; completa ≈ **1657**.

| Meta | Camino calculado |
|---|---|
| N2 | 18/(14-16) = **2 peleas comunes**, o 1 élite |
| N5 | **1 zona 1 completa** (250 antes del jefe, 346 después), o **2 mínimas** (472) |
| N10, solo zona 1 | 2370/346 = **7 completas**, o 2370/236 = **11 mínimas** |
| N10, pasando a zona 2 | 1+**2 completas**, o 1+**3 mínimas**. Esta última entra en N4 cuando se recomienda N6: la dificultad es **[J]** |

**Minutos:** la única referencia es la meta de rango S, ~7.1 min en zona 1 y ~10.7 en zona 2. **No mide cuánto dura jugar.** Si cada partida durara exactamente eso, 1+2 completas serían ~28.5 min, sin menús, viajes ni derrotas. No alcanza para estimar la primera hora.

**Atajo por oficios [V]**
- Cada nivel de oficio da `120 × nivel nuevo` de XP de personaje, sin el tope por estadía (`TUN:623`; `FARM:574-576`). Pesca, Granjero y Herrería usan `40×l^1.5`, con máximo 30 (`TUN:57-59`, `207-209`, `656-658`).
- El primer nivel pide 40 de XP y da **240 de personaje: N1 → N4**.
- Una veta de nivel 1 da 17 de XP de Herrería y otros tiles dan 2 (`GR\mining_rules.dart:451-454`; `TUN:780`, `857`). Solo con vetas de nivel 1, sin bonus:

| Herrería | XP total | Vetas | XP de personaje | Nivel de personaje |
|---|---|---|---|---|
| 2 | 40 | 3 | 240 | 4 |
| 3 | 153 | 9 | 600 | **6** |
| 4 | 361 | 22 | 1080 | 7 |
| 5 | 681 | 41 | 1680 | 8 |
| 6 | 1128 | 67 | 2400 | **10** |

- Otros tiles reducen las vetas necesarias. No comprobé cuántas vetas hay a mano. **Cuánto tarda y si opaca al combate es [J].** Si es intencional, no es un bug.

**Progreso y posibles baches**
- **Primer progreso [V]:** subir con 2 peleas o 3 vetas, y vencer al jefe, que abre la zona siguiente (`SE:5124-5145`). Una zona 1 completa da ≈247 de oro, ~370 con rango S, más los cofres. Alcanza para el pico de cobre (150).
- **Primer habitante [V]:** Ilda pide relación 3 (`TUN:552`). Hierba + trucha + un regalo pueden alcanzar el mismo día.
- **Bache económico fuerte [V]:** su casa cuesta **800 de oro + 3 tablas**. Fabricar las 3 tablas pide **45 cosechas, 15 esquirlas y 330 de oro**: en total **1130 de oro** (`GR\life_craft_rules.dart:49-70`; `TUN:463-469`, `568`, `587`). El hongo de mina da 2 fibras (`MINE:284-295`); no descarté otras fuentes. Mientras tanto, el habitante da vueltas por la fuente y **no activa su beneficio** (`RES:203-205`, `1243`).
- Subir a los cinco a casa 3 por esta ruta cuesta **1350 cosechas, 450 esquirlas y 33900 de oro**, más productos del bioma.
- Otros costos: ayudante 800 + 5 materiales y oficio nivel 5 (el de rancho usa su propio nivel), casa propia 1500, cocina 400.
- **Posible hueco de guía:** encontré "!" en la fuente y en la cocina, pero no una secuencia que una oficios, invitación, tablas y casa. Como no recorrí todo el flujo inicial, **no lo doy por confirmado [J]**.

**Mejoras**
- **S:** abaratar solo la primera casa, o bajar `resHouseMat` o la receta con tuning. Es global y cambia el balance de los guardados en curso. Si solo se abarata la primera, hace falta código.
- **S:** mostrar el total de la casa, materiales incluidos, antes de invitar. Solo interfaz.
- **S:** revisar `lifeLevelCharXp` después de probar el comienzo. No cambia el formato del guardado. Todos tienen que usar el mismo balance.

---
## 2. Dormir

**Reglas [V]**
- En producción hay salas separadas (`R\lib\core\di\service_locator.dart:132`). **Todos los humanos de todas las salas** tienen que estar acostados; los compañeros no cuentan (`GR\world_engine.dart:172-203`).
- Se valida casa, lobby y cama cercana, pero no qué cama ni si está ocupada. Solo existe `inBed`, así que varios pueden compartirla (`GR\session_engine_home.dart:9-78`).
- **Se puede dormir de día:** salta a la noche, y de noche salta a la mañana (`GR\home_interior_rules.dart ~236-256`). No hay espera entre usos. Con un día de 600 s, empezando a la mañana:
  - 2 sueños = 1 día
  - **14 = 7 días = 1 estación** (70 min despierto)
  - **56 = 1 año**
- Entre los relojes 0 y 20 salta solo 20-40 s y no cambia el número de día.

**Pantalla [V]**
- No encontré pose, fundido ni animación al dormir. `SleptEvent` solo agrega un aviso (`CTRL:7198-7201`), y la espera la ve únicamente quien está acostado (`W\hud\world_hud.dart:508`; `CTRL:1468-1478`).
- Afuera cambian la luz y el cielo. Adentro **no se oscurece ni cambia el sprite de la ventana**: de día hay manchas de luz en el piso y de noche desaparecen (`W\map\home_interior_layer.dart:120-128`).
- El HUD muestra día, hora, clima y estación; el tooltip suma el pronóstico (`W\hud\day_clock.dart:33-103`).
- Ya hay un fundido desde negro para cambiar de piso (`MG:548-551`, `663`, `2443-2451`). Sirve de base, pero faltarían el fundido **hacia** negro y el texto correcto.

**Bug importante [V en la lógica]**
- Al dormir, todos están en la sala de la casa y el pueblo se queda **sin humanos**. La ronda se marca como hecha y después termina porque no hay dueño (`FARM:117-123`, `233-246`). **No trabajan granjeros, pescadores ni ayudantes de rancho.**
- El puesto no atiende a nadie (`FARM:185-196`). Las órdenes usan niveles 1/1/0 (`FARM:135-141`) y los animales pierden los bonus de los jugadores (`GR\session_engine_animals.dart:25-35`).
- **También pasa si todos están en biomas, minas, mazmorras o interiores.** Contradice `R\docs\specs\player_house.md` § 4.
- El test de dormir en co-op solo revisa el salto, los relojes, los eventos y que se levanten. No cubre ayudantes (`R\test\game_engine\player_house_test.dart`, "co-op across rooms").
- **Arreglo (M):** pasarle al tick los perfiles humanos de todo el mundo. Para el puesto, guardar cada perfil en su sala. No parece necesitar protocolo. Riesgos: pagar dos veces, pisar perfiles y repetir eventos. Conviene empezar por un test con pueblo vacío, dos jugadores y salas distintas.

**Otros casos**
- **Mineros [V]:** al dormir, cada tick dura 1 s y hace como mucho un paso (`MINE:434-437`, `460-465`). El rendimiento queda en ~60/96/80/69/60% según el nivel del pico. Además, `stepAcc` se acumula; su efecto posterior es **[J]**. Arreglo (S/M): procesar los pasos pendientes con un límite y probar el rendimiento.
- **Reloj de salas [H]:** el salto adelanta `s.time` en el pueblo, pero `_share` no copia `time`. Las salas vacías se eliminan (`world_engine.dart:382-392`) y las nuevas copian el pueblo. La casa ocupada sigue con su reloj anterior. `_move` iguala `seq`, no `time` (:374-375). No comprobé efectos visibles.

**Qué cambia lo que pidió el dueño**

| Cambio | Tamaño | Puntos a cuidar |
|---|---|---|
| Solo de noche | **S** | Validar en el host al acostarse **y al decidir el salto**: puede amanecer mientras esperan. Cambiar el aviso y la spec |
| Oscurecer y volver | **S** | Solo visual. Respetar la opción de reducir movimiento |
| Mostrarlos acostados, sin asignar cama | **M** | Puede salir de `inBed` y la posición, sin protocolo. Falta definir superposiciones, camas 2x2 y qué pasa si hay más jugadores que camas |
| Una cama exclusiva por jugador | **M** | Guardar el uid de la cama durante la sesión y enviarlo en el snapshot: **cambia el protocolo**. No hace falta cambiar perfiles. Hay que liberarla al salir o desconectarse |
| Ventanas de noche | **S** | Solo visual |

**Qué avanza con los días [V]:** cultivos, clima y rayos, pedidos, órdenes y topes diarios, eventos, puesto, animales y mineros.
- Sin comida o caricias, un animal pierde afecto; sin comer, además, no avanza su producto (`GR\animal_rules.dart:523-563`).
- Se puede perder un torneo sin jugarlo (`FARM:200-222`; `GR\renown_rules.dart`, `expire`).
- Un pedido ignorado 4 días deja descontento al habitante (`RES:663-673`).
- **Dormir solo de noche frena la cadena de 2 sueños por día, pero igual permite 1 por noche**: hay que esperar la noche siguiente, salvo en los minutos previos a la mañana.

---
## 3. Menús
Solo revisé la estructura. **Qué tan pesado se siente es [J].**

1. **Personaje tiene 9 pestañas [V]:** Atributos, Oficios, Equipamiento, Árbol, ULT, Filtro, Build, Bestiario y Hazañas. Mezcla estadísticas, objetos, reglas, planificación y colecciones (`W\panels\character_panel.dart:67-107`). **S/M:** agrupar las pestañas en secciones existentes sin quitar accesos.
2. **Oficios [V]:** Personaje → Oficios → Habilidades/Inventario, y luego Pesca/Granjero/Herrería (`W\panels\oficios_view.dart:11-17`; `life_items_view.dart:202`). **S:** recordar la última subpestaña. Antes hay que comprobar si ya pasa al volver a abrir.
3. **Dos "inventarios" [V]:** Equipamiento describe cómo ordenar el inventario y Oficios tiene su propio **INVENTARIO**, con 40 espacios por oficio (`character_panel.dart:73-81`). **S:** llamarlo, por ejemplo, "BOLSAS DE OFICIO".
4. **Registros repartidos [V]:** el Diario muestra **solo lo encontrado** y Oficios muestra la **colección completa**; las comidas van en Cocina (`W\panels\profession_journal.dart:21-25`; `life_collection.dart:15-17`; `cooking_view.dart:95`). **S:** nombres claros y un enlace entre pantallas.
5. **Textos fijos en español [V]:** Personaje tiene nombres y ayudas en el código, pero Oficios y el Diario usan i18n (`character_panel.dart:67-107` frente a `oficios_view.dart:54`). **S:** mover esos textos a los tres idiomas. No confirmé si luego se traducen en otra capa.
6. **Ayuda larga en una línea [V]:** Filtro, Build y Oficios juntan varias reglas en el subtítulo. **S:** una frase corta y el resto en la ayuda. Cuánto molesta es **[J]**.
7. **Habitante [V]:** el diálogo tiene grupos y sube arriba un encargo o pedido listo (`W\panels\biome_npc_panel.dart:575-770`). Conviene mantenerlo.

**Riesgos:** solo interfaz, sin red ni guardado. Cuidar teclado, tamaño de texto y pantallas chicas. No revisé todos los clics de agropecuario, fuente, viaje, residentes o herrería, así que esta lista **no es un ranking completo**.

---
## 4. Habitantes

**Cadenas [V]** (`RES:98-160`; `R\assets\data\npcs\npcs.json`)

| Habitante | Pasos |
|---|---|
| Ilda | 3 hierbas → 1 trucha → 2 helechos → mazmorra zona 2 |
| Velda | 3 musgos de cobre → 1 pez → mazmorra zona 3 |
| Kael | 3 cristales → 1 trucha de hielo → élite zona 6 |
| Brann | 3 raíces ígneas → 2 chiles → mazmorra zona 7 |
| Oren | 3 polvos de eco → 1 pez → 2 trigos → mazmorra zona 9 |

- **17 pasos: 12 entregas (70.6%) y 5 combates (29.4%).** Las entregas son 5 de recolección, 4 de pesca y 3 de cultivo. Las cinco cadenas empiezan igual y terminan en combate.
- Cada paso da relación +1; el final da +2 y un objeto único.
- **Órdenes repetidas: 100% entregas**, cada 1 día (`RES:754-795`). Con todo desbloqueado, los pesos nominales dan ~30% armas, 24.5% lingotes, 15.9% comida y 29.6% pez o cultivo. Es una cuenta de independencia: la tirada real es determinista.
- **Eventos de historia [V]:** cada uno tiene un encargo **de otro tipo**. Ilda, Velda y Kael piden vencer enemigos; Brann y Oren piden explorar (`world_events.json`). Son 5 y cada uno sale **una vez por mundo**. Si se suman a las cadenas, quedan **12 entregas de 22 (54.5%)** y 10 de combate o exploración, sin las órdenes repetidas.
- **Pescadores nativos [V]:** son 5, no se mudan y piden 1-3 peces de su lago por día, con tamaño mínimo (`GR\biome_fisher_rules.dart:26-92`). Son **todas entregas**. Los NPC hechos con datos no piden nada (`RES:684-685`).

**Necesidades [V]**
- **Las reglas son iguales para los cinco:** casa hasta nivel 3 y después camino, faro, huerta o muelle. El orden es `open[rep % open.length]`, **sin mirar quién pide** (`RES:697-707`).
- Se saltea lo ya conseguido o presente. Huerta, faro y muelle deben estar a 6 tiles; "camino" comprueba acceso (`RES:710-723`). Solo cambia el producto del bioma.

**Casas [V]**
- Hay 3 niveles × 3 colores y **el color sale de la posición, no del habitante** (`W\map\farm_layer.dart:421-429`). Los 9 sprites miden 48×48.
- Lo propio de cada uno es el objeto de su campamento junto a la puerta (:568-575). **No comparé las imágenes**, así que no digo cuánto se parecen las formas.

**Mejoras con lo existente**
- **S:** color fijo por habitante. Es visual y no toca el guardado.
- **S:** prioridad propia entre los 4 pedidos. El lore respalda empezar por **huerta** con Ilda y sus salidas nocturnas. Velda tiene una salida llamada `velda_lamp`; no leí la frase, así que **el dueño tiene que confirmar si respalda el faro**. Para los demás, el dueño tiene que confirmar el vínculo.
- **S:** reemplazar pasos del medio por `mazmorra` o `elite`, que ya funcionan, en el JSON **y en el respaldo del código**. Textos y traducciones los define el dueño.
- **M:** reutilizar `defeat`/`explore` de los eventos o los objetivos de piso de mazmorra. El `QuestKind` de los pisos es **otro enum**: hay que conectarlo.
- **Riesgo:** el guardado usa el índice `quest` y `progress`. Cambiar cantidad, orden o tipo puede afectar cadenas en curso. Mantener la cantidad o migrar. Un tipo nuevo pide que todos usen la misma versión.

---
## 5. Ayudantes

**Huerta, lago y rancho [V]**

| Tipo | Qué hace | Cuándo frena y cómo avisa |
|---|---|---|
| **Huerta** | 1 tarea por vuelta en 12 parcelas y riego (`FARM:248-273`). Ciclo base de 45 s | "!" y motivo: cofre lleno, área, tareas, semillas, estación, todo plantado o nada para hacer. Esperar el crecimiento no cuenta |
| **Lago** | Saca 2 peces base por vuelta (`FARM:275-303`). **No usa cebo** | Solo "!" por cofre lleno. Con 2 base: tormenta o nieve → 1; niebla → 2. **No filtra calidad ni tamaño**: Rareza da una segunda tirada y no guarda legendarios |
| **Rancho** | Usa el heno **del edificio**, acaricia, recolecta producto y suelo (`animal_rules.dart:601-643`) | Sin heno no alimenta, pero sigue con lo demás. Con el cofre lleno deja pendiente lo que no entra. **No tiene "!" ni motivo**, porque `blockers()` devuelve `[]`. **S:** avisar sin heno o cofre lleno |

En ninguno vi explicado que, si el pueblo se queda vacío, se detienen los tres (P2).

**Mineros [V]** (`GR\mine_work_rules.dart`)
- Eligen la veta de menor camino + golpes, **no la más valiosa** (:290-350). Cada paso dura `1.2/(1+0.25×nivel)` s y todos pegan con fuerza 1. Mejorar el pico acelera y habilita mineral, pero **no reduce los golpes**.
- **Por qué quedan quietos:** con 10 van a la estación, y solo descargan si la vagoneta está ahí (:526-555). Sale sola **recién con 30**, tarda 90 s, espera a que **alguien la descargue en el pueblo** y vuelve en 60 s (:800-847). Mientras falta, llenan la bolsa y esperan. En la mina también se puede vaciar a mano. **Es la causa más probable.**
- **Bajar de nivel** (:726-764, 776-794) pide: no tener vetas posibles, **bolsa vacía**, estar en la estación (o sin camino), y que el destino tenga **su propia estación** y una veta libre. Busca primero hacia abajo, después desde arriba y, si no encuentra, descansa 15 s. Las vetas vuelven a los 900 s: puede quedarse en el mismo nivel. Si la vagoneta falta y tiene algo, no puede cambiar.
- El panel muestra trabajo, descarga, vagoneta lejos o en el pueblo, y sin vetas. **Faltan descanso y "falta estación".** Tampoco hay "!" en el mapa; la estación sí muestra carga o ausencia.
- **Animación:** camina y usa el golpe del jugador (`W\map\mine_layer.dart:355-381`). Sus golpes no crean grietas, chispas, sonido ni partículas porque `minerStep` no emite `MineDugEvent`. El último golpe no se ve: rompe y entra en la baldosa. **S/M:** usar los efectos locales con límite de distancia y cantidad.
- **[H]** `digTarget` (:431-448) no usa los mismos bloqueos que `minerStep`. Con varios mineros, el pico podría apuntar a otra baldosa. Como `work` no guarda su objetivo, un cambio de ruta podría pasar golpes a otra.

**Bug fuerte: `minerYield` [V]** (:275-285)

| Cantidad original | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| Lo que saca | **0** | 1 | 1 | 2 |

- Veta común: media 0.5 contra 1.5 (**33%**); **la mitad no da mineral**. Veta rica: 1.5 contra 3.5 (43%). Sin estación ni bonus.
- **Gemas y raros vienen de a 1: siempre dan 0 y la veta se gasta.** El panel dice 50% (`W\panels\miner_panel.dart:44`).
- **S:** redondeo probabilístico, parte entera + 1 según la fracción. Mantiene el 50% medio y no cambia formato ni red; sí la economía.

---
## 6. Luz en el bosque

**Causa más probable.** El dibujo sin recorte está confirmado **[V]**. Que sea lo que vio el dueño es **[J]**.
- `drawCaveShade` comprueba si hay **algún** tile techado en el cuadrado alrededor de la luz. Si lo hay, suma el **círculo completo** con `BlendMode.plus`, alfa 0.28/0.1/0 (`W\map\region_light_layer.dart:196-288`).
- No lo recortan la cueva ni las paredes. Aparece de golpe incluso sobre pasto o detrás de roca. Como revisa cada 2 tiles, uno fino puede entrar y salir al caminar.

**Condiciones exactas [V]** (`MG:1643-1661`, `2015-2022`; `GR\light_rules.dart:104-146`)
- Estar en una región de bioma, con una luz activa y un tile techado detectado en su cuadrado.
- Luz del jugador: `darkness>0.25`, Llama errante o estar bajo techo.
- `darkness` 0.25-0.5: 4.5 tiles, intensidad 0.6. Desde 0.5, la Llama se enciende: **9.5 tiles, intensidad 1**.
- **De día y afuera, sin la Llama, tu propia luz no lo provoca.** Sí puede hacerlo la de otro jugador dentro de una cueva.

**Otros saltos instantáneos [V]:** pasar `darkness` 0.5; pisar techo de noche (11 tiles, intensidad 1.5); o de día y sin Llama (5.5 tiles, intensidad 1).

**Arreglo:** **S**, recortar el brillo a los tiles techados. **S/M**, suavizar radio e intensidad. Es visual, sin red ni guardado. Medir el rendimiento con `R\test\perf\region_light_perf_test.dart`.

---
## 7. Mazmorras

**Sprites [V]**

| Objeto | Uso actual |
|---|---|
| **Cofres** | Dibujo compartido (`R\lib\core\procedural\chest_sprites.dart`): madera/plata/oro en mazmorras y madera en exteriores, minas y pueblo. El custodiado suma candado; el de oficios usa el compartido. **El alijo de la casa usa otro** |
| **Árboles** | `Tile.tree`: pasto y `_tree`, que intenta la vegetación procedural (`W\map\tile_painter.dart:419-421`, `1034-1059`). **Los muros de la mazmorra de Bosque usan `_forestWall`**, con pinos o copas geométricas (:235-236, `1274 ss.`). Pradera y mundo usan vegetación como muro |
| **Agua** | En los mapas, fuera de las zonas del pueblo dibujadas como `lobby`, si el tema es `pueblo`, `mundo` o termina en `_ext`, usa **agua detallada**. **Las mazmorras usan color plano** y la misma línea animada (`W\map\terrain_tiles.dart:25-26`; `tile_painter.dart:265-278`). Cavernas suma placas de hielo |

- **Si pide consistencia:** las diferencias confirmadas son el agua de exteriores y mazmorras, los árboles-muro de Bosque y el cofre del alijo. **S:** probar `_waterDetail` en una mazmorra. **M:** pasar `_forestWall` a vegetación compartida, cuidando que se note que es muro y el rendimiento.
- **Si se queja de repetición:** los cofres ya son muy uniformes, y la línea del agua se repite. **S:** variar detalles por baldosa sin cambiar la lectura.
- Conviene **preguntarle cuál de las dos cosas es**. Solo cambia el dibujo.

**Trampas [V]**
- **Solo en las 3 Pruebas** (N30/40/50; `GE\data\trials_catalog.dart:43-45`): parámetros de 6/8/10 púas y 4/6/8 Pulsos. Se colocan en grupos, así que **no son el número exacto de tiles ni confirmé si es por piso** (`GR\trial_rules.dart ~170-193`).
- Púas: 8/10/12% de la vida máxima cada 1 s, sin matar. Pulso: ciclo de 3 s; el último lleva al inicio del piso, sin daño (`trial_rules.dart:30-45`; `SE:2413-2445`).
- El vacío del Abismo devuelve al inicio sin daño (`SE:4418-4435`). En lo revisado **no encontré láseres ni proyectiles cronometrados**; lo más parecido es el Pulso.
- Las mazmorras comunes sí tienen secretos, atajos, santuarios y objetivos, pero no trampas de daño. Llevar Pulsos a las comunes puede reutilizar código (**M**), pero **agrega contenido a las mazmorras**. Riesgos: colocación y caminos bloqueados.

**Jefe [V]:** el primer contacto mete a **todos los jugadores de esa instancia**, estén donde estén; no a quienes están en otras salas (`SE:4402-4414`, `4508-4512`). Los que entran después llegan como refuerzo con retraso (`SE:1191-1201`, `1239-1245`). Al bajar también se mueve todo el grupo (`SE:3132-3165`). No encontré una espera previa para reunirse. **S:** avisar antes a los que están lejos, sin frenar la pelea. Si hace falta un mensaje del host, podría cambiar el protocolo; con las posiciones del snapshot quizá alcance un aviso local.

---
## 8. Minas: picos y bombas

Para romper hace falta el nivel de la mina y **+1 para vetas profundas o gemas**, hasta 4 (`GR\mining_rules.dart:290-311`). Golpes por nivel 0-3: roca 3/5/7/9 y veta 5/8/11/14.

**Segundos por baldosa (roca / veta) [V]:** `ceil(golpes/fuerza)×intervalo`, sin caminar ni bonus de árbol. "—" = no puede.

| Pico | Fuerza; intervalo | Mina 0 | Mina 1 | Mina 2 | Mina 3 | Extra | Compra / fabricación |
|---|---|---|---|---|---|---|---|
| T0 | 1; 0.38 s | 1.14/1.90 | — | — | — | 0% | incluido |
| T1 | 1; 0.30 s | 0.90/1.50 | 1.50/2.40 | — | — | 5% | 150 / 50 oro + 4 lingotes |
| T2 | 2; 0.28 s | 0.56/0.84 | 0.84/1.12 | 1.12/1.68 | — | 10% | 400 / 133 + 6 |
| T3 | 2; 0.22 s | 0.44/0.66 | 0.66/0.88 | 0.88/1.32 | 1.10/1.54 | 18% | 900 / 300 + 8 |
| T4 | 3; 0.10 s | 0.10/0.20 | 0.20/0.30 | 0.30/0.40 | 0.30/0.50 | 25% | 2000 / 666 + 10 |

"Extra" = probabilidad de 1 unidad más por veta. Los valores de veta son de las comunes: **las profundas piden un pico un nivel más alto**. **El nivel del pico no suma área**: siempre rompe 1 baldosa, aunque la rama Veta A puede romper otras (`MINE:197-211`).

**Bomba [V]:** hasta **21 baldosas**, 1.2 s de mecha. Cuesta **40 de oro**, o 2 menas cualquiera sin oro, y fabricarla da Herrería (`MINE:363-383`). **No controla dureza:** incluso con T0 rompe vetas profundas y gemas de cualquier mina (`mining_rules.dart:334-346`; `MINE:478-497`). Da el mismo botín, bonus del pico y XP. No rompe cofres ni roca irrompible, y no daña a los jugadores.

- **Velocidad, 21 rocas:** T0/mina 0: 23.9 s; T1/mina 1: 31.5; T2/mina 2: 23.5; T3/mina 3: 23.1; T4/mina 3: **6.3**. Frente a 1.2 s, la bomba es **19-26× más rápida que T0-T3 y ~5× que T4**. Es su mejor caso: no cuenta colocarla, moverse ni las 21 baldosas incompletas.
- **Plata:** una veta común vende en promedio 1.5 menas + 6% de raro: **11.7×nivel de oro**. La bomba de 40 se paga con **~3.4 vetas de nivel 1 o 0.7 de nivel 5**. La hecha con 2 menas de cobre cuesta 12 por venta directa (16 si se funden) y se paga con ~1-1.4 vetas de cobre. **En roca sola pierde plata.** Los cuatro picos cuestan 3450, ~86 bombas.
- **Conclusión:** no siempre convienen por plata, pero **en velocidad y acceso las bombas opacan a T0-T3**. T4 compite en uso continuo. Que convenga en una salida real es **[J]**.

**Señales al mejorar [V]:** el ritmo más rápido y menos golpes; las grietas avanzan más por golpe. **El pico siempre tiene el mismo dibujo y colores, también el T4** (`drawSwing`, `mine_layer.dart:643-663`), y usa el mismo `Sfx.hit` y partículas. Si la roca es muy dura, rebota y avisa el nivel.
- **S:** paleta, chispa y sonido por nivel con lo existente. Solo local.
- **S:** aplicar la dureza a la bomba en el host y en la vista previa. Sin formato nuevo, pero con **cambio fuerte de balance** y jugadores en la misma versión.
- **S:** alternativamente, ajustar radio, precio o receta en tuning.

---
## 9. Tutoriales de oficios

**Lo que ya existe [V]**
- Combate, por cuenta: `tutV` (`account.dart:129-132`; `R\lib\features\characters\data\account_repository.dart:314-328`).
- Perfil: `npcSeen` guarda `~fountain` y `~kitchen`, que quitan el "!" al abrir por primera vez (`GR\quest_track_rules.dart:188-210`; `CTRL:6139-6147`). Va en el JSON como `seen`. `markSeen` **acepta solo esas dos claves y los habitantes**. Usarlo para oficios exige código en el host y que todos actualicen. Como ya informaste, el arreglo de `normalize` está en `fix/profile-lost-marks`; **usar `npcSeen` depende de ese arreglo**.
- También hay aviso de puntos sin usar (`W\hud\unused_points_notice.dart`), Diario de oficios con solo lo encontrado, colecciones, pistas en paneles e invitación al tutorial.

**Reutilizable:** una ventana de páginas con `PanelFrame`, `DsButton`, los botones anterior/siguiente y los íconos `LifeIcon`. `DsCarousel` (`R\lib\app\design\ds_carousel.dart:12`) está hecho para elegir ítems, **no es un visor de páginas listo**. El glosario del tutorial también puede servir de referencia.

**Dónde guardarlo:** recomiendo una marca **por cuenta y oficio**, con versión, siguiendo `tutV`. Así se ve una vez por oficio aunque se cree otro personaje, sin red ni `npcSeen`. **Hay que confirmar si "una vez por oficio" es por cuenta o por personaje**; por personaje tendría que ir en el perfil y contemplar `normalize`. Primera versión: **M**, por las páginas, los textos en tres idiomas y las imágenes. Un campo opcional en la cuenta no necesita migración, pero debe tener valor por defecto y lectura tolerante.

**Primera acción de cada oficio [V]:** hay **tres oficios** (`GE\data\life_tree_catalog.dart:6-11`).

| Oficio | Primera acción sugerida | Dónde está |
|---|---|---|
| **Pesca** | Primera captura propia | `FishCaughtEvent`, `GR\session_engine_fishing.dart:530`. **Filtrar por jugador, `auto:false` y colección**. El evento no dice si viene de una red u otra fuente |
| **Granjero (cultivos)** | Primera siembra aceptada | `FarmOp.plant` en `_farmTile` (`FARM:311 ss.`). No vi un evento propio: detectar en el cliente el cambio confirmado. Alternativa: `CropHarvestedEvent` (`FARM:506`), filtrando las cosechas del ayudante (:266) y la recolección (`GR\session_engine_biome.dart:163`) |
| **Herrería (minas)** | Entrar por primera vez a una mina | Detectar en el cliente que `MiningRules.isMine(place)` pasa de falso a verdadero (`mining_rules.dart:70`). La primera veta es `MineDugEvent` (`MINE:243`); **no usar el evento de la onda (:271) ni el de la bomba** como primer golpe |

- **Actividades del mismo oficio:** animales usa la XP de Granjero (`GR\session_engine_animals.dart:60-75`; acciones desde :78). La cocina entra por `FarmShopOp.cook` (`FARM:690`) y pertenece al sistema de Granjero. Fundición y forja entran por `SmithOp` (`MINE:508-572`). Como el dueño confirmó **un tutorial por oficio**, recomiendo incluirlas en el de Granjero o Herrería, **no crear ventanas aparte**.
- **Co-op:** mostrarlo solo a quien hizo la acción y, si hay una ventana, batalla o reparto abierto, dejarlo en cola. Nunca pausar ni bloquear al grupo. Si se reconecta, la marca de cuenta evita repetirlo.
- **Cuentas con progreso:** recomiendo no abrirlos todos juntos, sino esperar la próxima acción. **Es decisión del dueño.** Mostrarlo una vez no impide dejar un acceso para releerlo.
- **Páginas:** ciclo, bolsa/inventario y puntos, límites (nivel 30) y sistemas relacionados. Texto e imágenes los aprueba el dueño.

---
## 10. Colecciones

| Tema | Registro actual [V] | Hueco confirmado o límite |
|---|---|---|
| Monstruos | Muertes por tipo y **por cuenta** (`GE\models\bestiary.dart:6-51`) | En este modelo no hay fecha ni lugar |
| Peces | Récord de tamaño; colección. `fishFinds` suma lugar, día y cantidad (`profession_journal.dart:95-113`) | Por personaje |
| Cultivos | Mejor calidad (`cropLog`) y colección | El registro no guarda lugar ni fecha |
| Comidas | Mejor calidad (`mealLog`; `GR\cooking_rules.dart:137-143`) y colección en Cocina | Está separada de las otras |
| Minerales y materiales | `oreLog`: primer lugar, día y cantidad; `logOres` y colección de Herrería | Por personaje |
| Productos animales | `goods` es el **inventario actual** (`farm_skills.dart:120-122`) | No encontré un registro histórico; no leí todos los caminos |
| Armas | El armero muestra **hasta 3 propias** (`R\docs\specs\player_house.md` § 8.2; `home_interior_layer.dart:141-149`) | No encontré un registro de todas las obtenidas o forjadas. No es una colección completa |
| Hazañas | 39 logros (`GE\data\achievements_catalog.dart`) | Por sus ids, son mayormente de forja, objetos, combate y endgame. **No encontré ids dedicados a Pesca, Granjero o minería** |

**Mejora:** **S**, enlazar los registros y aclarar cuáles son por cuenta o por personaje. Si se quiere historial animal, es **M**: campo opcional en el perfil y revisar red y `normalize`. **No hay que reconstruirlo desde `goods`**, porque lo vendido ya no está. En mis búsquedas no encontré "museo" en docs ni código. No diseñé ninguno: necesita su spec.

---
## 11. Dónde puede aburrir

Los datos son **[V]**. Que aburran es una **hipótesis [J]**.
1. **Entregas:** 70.6% de las cadenas y 100% de las órdenes repetidas y de los pedidos de pescadores.
2. **Casas:** 270 cosechas, 90 esquirlas y 6780 de oro por habitante por fabricación. Siempre piden primero la casa hasta nivel 3 y después los mismos cuatro pedidos.
3. **Mineros:** esperan que alguien vaya a descargar 30 unidades. Viaje + vuelta suman 150 s, **más la espera de la persona**. Encima no sacan gemas ni raros.
4. **Esperas:** las vetas vuelven a los 900 s. Según `persistent_dungeons.md`, los jefes vuelven a los 5 días (50 min despierto) u ofreciendo; no comprobé el costo exacto.
5. **Recompensa que pierde efecto:** el beneficio de un habitante llega a nivel 5 (`resMaxTier`). Etapa 2 + casa 2 + objeto 1 ya dan 5. Con relación 10, casa 3 y el objeto, **más relación no sube su beneficio**. Siguen las órdenes y, si faltan, los hitos: no digo que deje de servir del todo.
6. **Mejoras anuladas:** el pico del minero no sube su fuerza y las bombas saltean la dureza. Los raros del minero no aparecen.
7. **Charlas:** hay solo 3 saludos y pocas frases diarias; 4 de los 5 repiten las mismas 3 (P13).
8. **Encuentros:** los de exploración salen lejos del camino corto, no se anuncian y son raros en Ruinas y Grieta (P12).
9. **Medio y final:** los oficios llegan a 30 y la Maestría tiene 20 niveles de `12000+3000m`. Si `m` va de 0 a 19, suman **810000 de XP**. Es una meta larga, pero no calculé el ritmo de XP del endgame y **no puedo afirmar que haya un hueco de contenido**.

**Mejor orden:** primero bugs que quitan premios, después avisos de espera y finalmente variedad con tipos que ya existen.

---
## 12. Eventos del exterior

### Tipos y datos activos [V]
Fuente: `R\assets\data\events\world_events.json`. El spec no incluye en su tabla los tres encuentros de exploración. El JSON no fija renombre, estación ni clima para ningún evento.

**Tirada general:** cada **5 días**, siempre salen **1 o 2** eventos, 50% cada cantidad, elegidos por peso y sin repetir (`WEV:97-164`). No se vuelve a tirar hasta 5 días después. Un evento activo no se repite y las historias salen una vez por mundo. El intervalo es global, **sin espera propia por evento**; duran menos que el intervalo, salvo las historias (6 días).

| Evento | Peso, duración | Lugar / requisito |
|---|---|---|
| Relojera | 3; 3 días | Pueblo |
| Cronista | 2; 2 días | Pueblo; día 5 |
| Peregrina | 3; 3 días | **Bosque**, junto al camino |
| Autómata | 2; 3 días | **Ruinas**, junto al camino; día 10 |
| Grieta de eco | 3; 3 días | Un bioma al azar, junto al camino; día 5; una activa por bioma |
| 5 historias | 2 cada una, Oren 1; 6 días | Cada habitante tiene que vivir en el pueblo; Oren, día 15. **Sin actor en el mapa** |
| Caravana | 2; 3 días | Pueblo; día 10 |

**Encuentros de exploración:** tirada diaria de **85% por bioma**, 1-2 por bioma, duran 1 día. Élite errante peso 4, mercader 3, viajero 3 (`WEV:217-263`; `TUN:1093-1094`). Salen en las zonas profundas, no en las secciones de cueva.

**Otros sistemas:**
- El **rumor** no aparece solo: es una acción de un NPC de evento. Marca una mina o grieta mientras dura el evento y sigue ahí lo buscado (`GR\rumor_rules.dart`).
- El **torneo de Kael** es un evento del pueblo propuesto en el diálogo: relación 8, renombre 30, 2 días de aviso y 10 de espera (`renown_rules.dart`; JSON de renombre). **No es una tirada del exterior.**
- Los NPC hechos con datos también pueden ocupar un evento. No encontré otros eventos de bioma que funcionen igual; **no revisé todo el sistema de clima**.

**Dónde tienen que estar los jugadores [V]:** en ningún lado. El host tira los eventos con el cambio de día. El grupo puede estar en otro bioma, y **dormir puede hacer que un evento empiece y venza sin que nadie lo vea**. El evento de un duelo en curso se conserva (`WEV:277-302`; `FARM:200-222`).

### Sesgo de biomas: bug probable [V]
- Son **tres tipos en total por día** y cada uno se usa **en un solo bioma**. El código recorre los biomas en **orden alfabético**: abismo, bosque, cavernas, grieta y ruinas (`WEV:221-263`). Los primeros agotan los tipos. **El comentario "por bioma" no describe ese reparto.**
- Estos son los resultados exactos, suponiendo independencia entre tiradas, ningún encuentro previo del día y todos los tipos disponibles:

| Abismo | Bosque | Cavernas | Grieta | Ruinas |
|---|---|---|---|---|
| **85.0%** | **85.0%** | **38.9%** | **12.1%** | **3.1%** |

- Cuenta: cada bioma toma 0 (15%), 1 (42.5%) o 2 (42.5%) de los 3 tipos, hasta agotarlos. Las chances de que **quede alguno** son 100 / 100 / 45.8 / 14.2 / 3.6%; se multiplican por 85%.
- También usa **todos los biomas `open`**, y los cinco lo están, **sin comprobar si el jugador los desbloqueó** (`WEV:43-45`; `GE\data\biomes_catalog.dart:47-66`). Los bloqueados gastan tipos y grietas. Que la tirada ignore el desbloqueo es **[V]**; que sea un error o una decisión, lo decide el dueño.
- **Arreglo del orden (S/M):** mezclar los biomas con semilla y día. Mantiene la cantidad y reparte las chances. **Filtrar por desbloqueo:** definir qué cuenta para todo el grupo; `town.openZone` es una base. Cambian los próximos eventos del mismo mundo, pero se conservan los activos. Los clientes reciben el resultado del host. No cambia el formato; agregar tests.

### Camino corto: distancia
- La entrada está en la fila 31.5 y la plaza en la 16. Los portales de mazmorra están entre las filas 7 y 9. El izquierdo queda 8-10 columnas a un lado; el derecho, 4-6 (`GR\biome_regions.dart:193-195`, `436-501`).
- **Estimación Manhattan:** 15.5 hasta la plaza + 6-8 hasta el frente + 4-10 al costado = **~25.5-33.5 tiles**. El portal de Ecos está 3-5 tiles a la derecha de la entrada: su costado puede quedar más cerca o más lejos. El camino serpentea y `_carve` puede sumar pasos; **no ejecuté el generador**. Por eso uso un rango de **25-37**.
- Velocidad: 98 px/s = **6.125 tiles/s** (`TUN:669`). Son **~4-6 s** sin frenar ni modificadores. **Hay que medirlo [J].**

### ¿Se vería?
- La vista virtual base es de **480×288 px = 30×18 tiles** (`MG:296-297`). El zoom y la ventana pueden cambiar el área visible.
- **Junto al camino:** el primer lugar posible está en `main[4]`, 2 tiles a la izquierda o 3 a la derecha: ~2.5 filas después de la entrada. Los siguientes van cada 2 filas, si hay lugar (`biome_regions.dart:672-686`). El primer evento de un bioma usa el primer lugar, por lo general cerca de la entrada. Con el zoom base, estaría cerca **si el terreno dejó lugar**. Si no queda ninguno, **el actor no tiene posición**.
- **De exploración:** se ubican fuera del frente de 60×34 (`biome_wilds.dart:157-161`, `571-580`). El camino queda ~15 tiles desde los portales hasta el borde lateral de ese frente y ~7-9 filas hasta el de arriba. Con media vista de 15×9 tiles, **por lo general no se ven**. La posición exacta de las zonas y el zoom impiden decir 0%: es **[J]**.

### ¿Cada cuánto se encontraría uno?
**Supuestos:** mundo nuevo sin habitantes, llegada en un momento al azar y despierto, catálogo actual. La grieta elige cualquiera de los 5 biomas. Solo cuento actores **junto al camino de Bosque** y doy por hecho que hay lugar. No es frecuencia medida.

**Primera tirada:** el mundo empieza en el día 1, reloj 45 s, así que la primera es en el día 5: `4×600−45 = 2355 s`, **~39 min** despierto. **Antes hay 0% de eventos junto al camino.** Los encuentros lejanos sí salen desde el día 1.

**Desde el día 5 hasta el 9, en Bosque** (peso total 11: relojera 3, cronista 2, peregrina 3, grieta 3):
- Con 1 evento: `3/11 + (3/11)(1/5)` = **32.7%**
- Con 2: chance de que salga la peregrina 53.8%. Sin ella pero con grieta 33.3%, por 1/5 = 6.7%. Total **60.5%**.
- Promedio: **46.6% de las tiradas**. Como duran 3 de 5 días: 0.466×3/5 = **28% de las llegadas** en un momento al azar.

**Desde el día 10** (peso 15; se suman autómata y caravana, 2 cada uno):
- Con 1: 3/15 + (3/15)(1/5) = **24.0%**. Con 2: peregrina 39.2% + (sin peregrina y con grieta 29.2%)×1/5 = **45.1%**.
- Promedio **34.5% por tirada**, o **20.7% de las llegadas**.
- Con habitantes, las historias compiten y **la chance baja**.

**Encuentro de exploración:** 85% de los días hay al menos uno en Bosque, pero **casi siempre fuera de vista en ese camino corto**. Quien solo va del ingreso a los portales tiene entonces ~0% antes del día 5, ~28% del 5 al 9 y ~21% desde el 10 de tener un actor junto al camino en un momento al azar. **Verlo sigue siendo [J]**. Durante los días 5-7 de ese primer ciclo es 46.6%, no 28%. Ir de nuevo el mismo día muestra el mismo evento: **las visitas no son tiradas nuevas**.

### Cómo se entera el jugador
- **Generales:** chat y mensaje cuando llegan a ese cliente (`CTRL:7089-7111`), "!" en el mapa de viaje y Diario → Eventos (`R\docs\specs\world_events.md` § 6).
- **De exploración:** **no tienen aviso de chat, a propósito** (`CTRL:7098-7101`). El texto dice que se encuentran explorando. Que tengan "!" en el mapa de viaje depende de `events.at(place)`; **no lo comprobé**.
- **En el bioma:** actor o portal. El NPC tiene "!" si queda un regalo, rumor o duelo; comerciar no cuenta. No encontré un sonido propio al aparecer en las búsquedas realizadas.
- **Minimapa y mapa:** muestran **lugares de rumores**, pero no todos los eventos (`W\hud\world_hud.dart:1235-1251`). **No encontré una flecha de borde, brújula ni radar reutilizable** en lo revisado.

### "!" cercano: primera versión (S/M)
- Reutilizar `WorldEventRules.spot` para ubicarlo, `drawNpcMark` (`W\map\farm_layer.dart:710`) para el "!", `_drawWorldEvents` (`MG:984 ss.`) y la conversión de cámara. Solo habría que **sumar el cálculo del borde de la pantalla**. `OverworldMark` y el cuadrado con "!" del minimapa (`W\hud\minimap.dart:590-612`) sirven para otra opción.
- El cliente ya recibe `events` y calcula el lugar igual: **no hace falta protocolo ni guardado** si es local.
- Reglas sugeridas: solo en el mismo bioma, dentro de una distancia configurable, **uno a la vez** (el más cercano), sin sonido repetido ni texto y siempre opcional. Desaparece al acercarse, terminar o vencer. **Puede vencer antes de que lleguen.** No mostrar grietas ya ganadas por ese jugador. Para NPC, decidir si se marca todo el tiempo o solo si queda algo por hacer.
- **Decisión del dueño:** marcar los de exploración cambia su descubrimiento actual. Un radio chico no los alcanzaría desde el camino corto y uno grande revelaría lugares lejanos.
- **Co-op:** cada jugador puede ver un evento distinto, pero es compartido. Evitar que el mismo aviso aparezca cada vez que alguien cruza el borde de distancia (usar una distancia de entrada y otra de salida).

### ¿Alcanza con tuning?
- **Frecuencia, sí:** `exploreChance`/`exploreMax` están en tuning; `interval`, `minPerRoll`, `maxPerRoll`, `chance`, pesos y duración están en el editor de eventos. **Subir solo `exploreChance` o `exploreMax` agota antes los tres tipos y empeora el reparto a los biomas del final.** Hay que arreglar el orden primero.
- **Posición, no:** está en el código (`eventSpots`, `exploreSpots`). Se puede usar `deep` para pasar un evento de un conjunto al otro. Pero **`deep:0` también lo saca de la tirada diaria** y lo pasa a la general: no cambia solo el lugar. Para aparecer cerca del camino sin cambiar de tirada hay que programarlo.
- Cambiar la generación del mapa puede mover lugares y afectar mundos existentes. Es mejor **elegir entre posiciones ya válidas** que regenerar el bioma.

---
## 13. Vida de los habitantes

### Movimiento [V]
- **En su bioma:** tramos de 6 s; camina hasta 2 s y queda quieto 4 s, en un radio de 1.25 tiles. Uno de cada tres tramos tiene actividad durante la pausa (`GR\npc_camp_rules.dart:17-51`).
- **Invitado sin casa:** pasea **alrededor de la fuente, día y noche** (`RES:1240-1243`). Sale desde un punto fijo propio y llega a destinos de hasta 7 tiles; si puede, a 3 o más (`GR\resident_walk_rules.dart:86-101`). **Es la causa directa de que den vueltas ahí.** Con caminos de 3-7 tiles camina **4.2-9.8 s** por ciclo de 44-68 s: está quieto **~78-94%** del tiempo.
- **Con casa, de día:** va desde la puerta a un destino de 6-22 tiles si puede, se queda un rato y vuelve (:71-83, 134-166). Eso son **8.4-30.8 s** de caminata por ciclo: está quieto **~30-88%** según la ruta y el ciclo. Cerca del amanecer o la noche se acorta. Si está encerrado, queda al lado de la casa (`_build`).
- **Con casa, de noche:** está adentro y no se ve. Sale 12% de las noches, Oren 30% (`TUN:557-562`), a un lugar propio. Ahí se mueve como mucho 12 px a cada lado (`nightSpot`). **Si el lugar pedido no existe, usa la fuente** (`RES:1256-1284`).
- El recorrido sale del reloj y las reglas del pueblo, sin enviar cada paso. Esa base sirve para ampliar rutinas, pero **cada sala tiene su reloj**: un cambio tiene que cuidar la sincronización (P2).
- Los visitantes y caravanas también se ponen cerca de la fuente (`WEV:341`, `382-388`), lo que puede concentrar más gente ahí.

### Frases [V]

| Habitante | Saludos | Frases sueltas fuera / pueblo | Temas (+ subtemas) | Frases nocturnas | Renombre |
|---|---|---|---|---|---|
| Ilda | 3 | 3 / 3 | 5 (+1) | 2 | 2 |
| Velda | 3 | 3 / usa las 3 de fuera | 5 (+1) | 2 | 2 |
| Kael | 3 | 3 / usa las 3 de fuera | 4 | 2 | 2 |
| Brann | 3 | 3 / **4 propias** | 4 (+1) | 2 | 2 |
| Oren | 3 | 3 / usa las 3 de fuera | 4 (+1) | 2 | 2 |

- Cada tema principal tiene una línea, igual que los subtemas que vi. Además hay frases al aceptar la invitación y al recibir casa.
- **Pescadores:** 3 saludos, 2 frases sueltas y 3-4 temas cada uno (el del Abismo suma un subtema).
- **Saludo:** se elige al azar en ese cliente (`W\panels\npc_talk.dart:46-47`). **Puede repetirse enseguida: 1/3** si solo están los 3 de base. En co-op cada uno puede recibir uno distinto.
- **Frase suelta:** usa `día % cantidad` (`GR\npc_talk_rules.dart:127-130`; `CTRL:2026-2028`). Con 3 se repite **cada 3 días (30 min despierto)** y con 4, cada 4 días (40 min). **Todos los mundos siguen el mismo orden**, porque no usa la semilla.
- **Qué las cambia:** charlas, pedidos, relación, renombre, lugar y día/noche. También hay frases de noche y de renombre. **No encontré condiciones de estación ni de clima en los temas**; el spec del editor marca como pendiente las de los generadores (`R\docs\specs\npc_editor.md` § 7).
- Los edificios solo influyen en casos concretos: frases de agradecimiento por casa y salidas a la huerta. Hay temas de oficio fijos, **pero no encontré comentarios que cambien con el oficio del jugador ni con los eventos activos**. No revisé todos los usos posibles de las fichas de hazañas.

### Pedidos y pequeño jardín
- **Datos actuales [V]:** nivel de casa, pedidos ya pagados (`met`), relación, día del pedido y qué hay cerca (P4).
- **Con objetos que ya existen:** prioridades distintas, distancia, cantidad, árbol, cerco, tranquera, macetas, lámparas, espantapájaros o **espacio libre**. Árboles y decoraciones están en `decor`, pero **detectarlos como pedido o medir espacio libre requiere código nuevo**. Agregar valores al enum de pedidos afecta guardado y red, y todos tienen que actualizar.
- **Colisiones que hay que respetar [V]:**
  - `TownRules.place/move`: límites, otros edificios y carteles, accesos, árboles sueltos y tranqueras (`GR\town_rules.dart:294-336`).
  - `CozyRules.decorError`: otra decoración, reglas de los faros y tranqueras. Para las piezas sólidas del pueblo, también césped, entradas despejadas y paso libre (`GR\cozy_rules.dart:115-147`). **Ese último control depende de que la pieza esté marcada como `town`; no vale para todo objeto.**
  - El cerco es sólido y la tranquera se cruza. Se guardan en `decor`; cada pieza se adapta sola a las vecinas (`town_editor.md` § 5.1). `TownAccess` cuenta como sólidos los cercos y árboles del pueblo (`GR\town_access.dart:17-30`).
  - `TownPlan` deja despejadas las entradas y calcula quién queda sin acceso.
- **Patio de habitante:** es contenido nuevo. La versión segura reserva **un área chica y fija al colocar la casa**, solo si está libre. Después el host agrega **una pieza válida por vez**, tras volver a probar todos los controles. Nunca pisa decoraciones, edificios, caminos, parcelas o entradas. **Los habitantes nunca crean caminos.** Si el espacio está ocupado, no hace nada.
- **Falta decidir** a quién pertenecen esas piezas, si el jugador puede quitarlas y qué pasa al mover la casa. Esto debe guardarse: las acciones del jugador no salen de la semilla. Además, el host no debe agregar nada **mientras alguien edita el pueblo**.
- **Riesgo:** un mundo viejo puede tener poco lugar. No mover cosas de jugadores ni reservar espacio de forma retroactiva.

### Ánimo actual [V]
- `unhappy` pertenece a **cada habitante**: llega tras 4 días sin cumplir un pedido (`RES:663-673`). **Baja un nivel el beneficio**, sin quedar bajo el nivel 0 (`RES:203-209`), y desaparece al cumplir (`RES:738-749`). Se ve en diálogo, panel y Diario (`biome_npc_panel.dart:368-385`, `840-842`; `quest_entries.dart:160-165`). El texto dice que **nunca se va del pueblo**.
- **Relación (`rep`):** sube con pasos, regalos, órdenes, pedidos, charlas con pescadores y otros. En lo revisado **no encontré una regla normal que la baje**. No audité cada escritura.
- **Renombre:** pertenece al mundo y se **calcula** con zonas, jefes, grietas, historias, torneos, **habitantes y edificios** (`renown_rules.dart`, `score`; pesos 10/25/8/12/15/6/1). Como cuenta los edificios actuales, **quitar uno puede bajarlo**; los logros guardados suman. El puntaje del pueblo también es derivado (habitantes ×4, edificios ×1, renombre ×0.1). Son medidas de progreso, **no de ánimo**.
- **Ánimo general del pueblo:** en la búsqueda de términos relacionados no encontré ninguno.

| Señal propuesta | ¿Ya existe? |
|---|---|
| Pedido sin terminar | **Sí**, `request` + día y `unhappy` |
| Nadie habla con alguien | **Parcial:** `bonds.talkDay` guarda el último día contado. Sirve aunque el habitante tenga relación aparte. No dice quién habló |
| Torneo perdido | **Parcial:** si vence, el torneo programado pasa a `held` (`renown_rules.dart`, `expire`). `held` **también incluye torneos jugados**, ganados o perdidos |
| Evento general perdido | **No hay historial persistente.** Al vencer se quita de `active` (`WEV:268-275`) |
| No hay lugar para construir | **No hay una señal guardada.** Se puede buscar espacio, pero depende del objeto y del terreno. Que no haya lugar para algo no significa que falte para todo |
| Amenaza ignorada | **No encontré** un sistema de amenaza del pueblo, ni su historial. La grieta vence, pero el código no la trata como amenaza |

**Riesgo:** quitar beneficios por no hablar, jugar eventos o responder haría obligatorio lo opcional. Dormir salta días, los eventos vencen sin que nadie esté cerca y en co-op castigaría a todos por la decisión de uno. **Mi recomendación:** el ánimo debería **cambiar frases y rutinas, nunca quitar beneficios**. Si hay un valor común, mejor que solo suba o vuelva a "normal". `unhappy` **ya castiga**: el dueño tiene que decidir si encaja con su idea de juego opcional.

### Qué se puede editar hoy [V]
- **Admin NPC:** Ficha, Diálogo y Pedidos (`R\lib\features\admin\presentation\editor\npcs_page.dart:468-475`). Saludos, temas, líneas, frases, noche, invitación y agradecimientos; condiciones de charlas, pedidos, relación, renombre, lugar y hora; cadenas y reglas globales de pedidos. Los NPC hechos con datos también editan lugar, posición y hora, pero en el mapa **quedan quietos** (`npc_editor.md` § 6).
- **Tuning:** velocidad de salida, probabilidad de salidas nocturnas y algunos números de pedidos.
- **El área LAYOUT edita pantallas de la interfaz, no rutinas ni el terreno del pueblo** (`R\docs\specs\editor_layout.md`). El editor del pueblo es otra herramienta.
- **No encontré** en el editor rutinas por hora para los cinco, destinos diurnos, rasgos, peso de actividades ni jardín. La duración de ciclos y pasos diurnos está fija en el código. Las salidas nocturnas y sus lugares también están en código; su texto se puede editar.

### Comportamiento base y variación con semilla: diseño nuevo

**Ayudas existentes [V]**
- `mulberry32`, secuencia con semilla (`GR\mulberry32.dart`).
- `WeatherRules.unit(seed, día, texto, sal)`: número estable de 0 a 1 (`GR\weather_rules.dart ~163-173`). **Es el mejor punto de partida** para la combinación mundo + día + habitante.
- `ResidentWalkRules.hash/unit` (:34-47): estable por habitante, **pero no usa la semilla del mundo**.
- `SkyLayer.noise` (`W\map\sky_layer.dart:317`) y `_noise` del generador de zonas (`GR\zone_generators.dart ~445`) son ruido suave. **El primero es de interfaz y el otro, privado.** Para usar ruido en las reglas, habría que mover o crear una función pura en `game_engine`. El recorrido ya interpola posiciones y otros usan curvas `x²(3−2x)`.
- También hay generadores con semilla para variantes de NPC (`SeededRng`) y vegetación (`VegRng`).
- **La salida nocturna no usa la semilla del mundo**: mezcla habitante y día (`RES:536-544`). Dos mundos con el mismo día tienen las mismas salidas. **Es un límite para el pedido de mundos distintos, no un bug.**

**Quién decide y qué se guarda**

| Parte | Responsable | ¿Se guarda? |
|---|---|---|
| Rutina y frase opcional sin premio | Cálculo igual en todos, con semilla, día, habitante y estado ya compartido | No |
| Premios, pedidos, ánimo con efectos, jardín y sus piezas | **Host** | Sí, si no salen del estado existente |
| Eventos vistos, respuestas y cambios hechos por jugadores | **Host**; o local si es solo una preferencia personal | Sí: **la semilla no sabe lo que hicieron** |
| Datos del comportamiento base | Archivo versionado del editor | En los archivos del juego, no en cada mundo. **Si cambian, el resultado también** |
| Ruido o interpolación del movimiento | Cada cliente con **el mismo reloj** | No |

- La semilla del mundo ya está en `sky.seed` y alimenta los biomas. Para que cambien las versiones sin alterar mundos viejos por accidente, **guardar la versión de la fórmula si los resultados deben mantenerse**. Con números enteros y las funciones multiplataforma existentes se evita que nativo y web den resultados distintos.
- Para el texto, **la semilla solo debe elegir entre frases y condiciones que el dueño aprobó**. No generar historias. Cada idioma elige el mismo id, no su propio texto al azar.
- El movimiento tiene que partir del mismo reloj. **Antes hay que aclarar los relojes de las salas (P2).** Si cambia la actividad a mitad del paseo, terminar primero el ciclo para evitar saltos.

**Primer paso más chico (S):** usar semilla del mundo + día + id del habitante en `nightOuting`. Solo cambia **la noche en que sale y cuál de las salidas existentes elige**. Mantiene las probabilidades, textos, lugares y pedidos, sin premios ni castigos. No agrega guardado ni mensajes. **Todos tienen que actualizar juntos**, aunque el formato no cambie, o un jugador verá al habitante afuera y otro adentro. En mundos existentes cambia qué noches salen desde la actualización. **Hay que probar el cambio de versión.**

**Pasos siguientes, separados:**
1. **S/M:** evitar saludos repetidos y elegir la frase del día con la semilla.
2. **M:** en el editor, pocos pesos por habitante para lugares o actividades **ya existentes**, con valores predeterminados iguales a los actuales.
3. **M/L:** ruido suave para cambiar las actividades, sin teletransportes.
4. **L, spec aparte:** jardín persistente.

---
## Cierre

### (a) Las 10 mejoras con mejor relación entre impacto y tamaño

| # | Mejora | Tamaño |
|---|---|---|
| 1 | Corregir `minerYield`: hoy siempre pierde gemas y raros | **S** |
| 2 | Usar los humanos de todo el mundo para ayudantes, puesto, órdenes y bonus | **M** |
| 3 | Recortar el brillo de cueva y suavizar sus saltos | **S**; suavizado S/M |
| 4 | Mezclar los biomas en `exploreRoll`; decidir aparte si se excluyen los bloqueados | **S/M** |
| 5 | Explicar por qué paran mineros y rancho: descanso, falta de estación, vagoneta, heno y cofre | **S/M** |
| 6 | Dormir solo de noche, con doble validación y fundido | **S**; poses aparte, M |
| 7 | Ajustar el costo de la primera casa y mostrar el total antes de invitar | **S** |
| 8 | Aplicar dureza a las bombas y dar señales propias a los picos | **S** cada uno |
| 9 | Color y prioridad de pedidos por habitante, más variedad con pasos `elite`/`mazmorra` | **S**, con cuidado en cadenas guardadas |
| 10 | "!" local para **un** evento cercano, opcional y con límite | **S/M** |

**Cambios por los puntos 12 y 13:** entran el reparto de biomas (4) y el "!" (10). La variedad de frases y rutinas queda fuera por ahora: los bugs y bloqueos tienen prioridad. Su mejor primer paso es `nightOuting` con la semilla. Los tutoriales también quedan fuera por tamaño (M) y porque agregan contenido, pero siguen siendo importantes para el jugador nuevo.

### (b) Bugs probables

| Problema | Confianza |
|---|---|
| `minerYield` da 0 con 1 unidad, incluidas las gemas, y gasta la veta | **Muy alta**; contradice el 50% que muestra el panel |
| Sin humanos en el pueblo, se detienen ayudantes y puesto; se pierden niveles y bonus | **Alta por lógica**; falta un test de integración |
| El brillo de cueva se dibuja fuera de ella | **Alta** como defecto; **media-alta** como causa de lo que vio el dueño |
| El reparto por orden alfabético favorece a los primeros biomas | **Muy alta** en la lógica; **alta** en que no sea intencional |
| Al dormir, los mineros rinden menos | **Alta** en el rendimiento; **baja** en los efectos posteriores de `stepAcc` |
| El pico del minero puede apuntar a otra baldosa o pasar los golpes | **Media**, hipótesis |
| Los relojes de salas quedan distintos tras dormir | Diferencia en la lógica: **alta**; efecto visible: **baja/media**, sin probar |

**No los cuento como bugs sin que el dueño confirme:** dormir de día o sin límite, vagoneta manual, bombas sin dureza, pedidos iguales, mucha XP por oficios, biomas bloqueados en la tirada, falta de avisos en exploración y noches iguales entre mundos. **La falta de aviso del rancho es un hueco de información confirmado.** Si amanece mientras todos esperan, `_sleep` podría saltar al otro tramo: **pasará a ser un error al limitar el sueño a la noche** si no se vuelve a validar. El bug de `normalize` no es nuevo.

### (c) Ideas que agregan contenido
- Tutoriales de varias páginas con imágenes.
- Láseres o proyectiles, o llevar trampas a las mazmorras comunes.
- Museo (necesita spec propia) e historial nuevo de animales o armas.
- Jardines que crecen, comportamiento configurable, comentarios e historias variables y ánimo de todo el pueblo.
- Nuevos tipos de encargo, aunque reutilicen objetivos.
- Un indicador de evento en el borde es **interfaz nueva con eventos existentes**. Mostrar personas en las camas también reutiliza el sistema, pero suma animación o dibujo.

### (d) Solo se puede comprobar jugando
- Tiempo real por misión y hasta N5/N10, dificultad de zona 2 en N4 y peso del atajo de oficios.
- Que la luz sea el caso que vio el dueño; prueba: de noche, acercarse a una cueva sin entrar, y de día con otro jugador adentro.
- Cuánto se notan el día nuevo, los picos y los mineros quietos; si la mira del minero falla; y el efecto de los relojes o `stepAcc`.
- Si molestan los menus, las entregas, las charlas o las esperas, y si las bombas ganan en una salida real.
- Duración real del camino, visibilidad con cada zoom, y cuánto molesta o ayuda el "!".
- Si las casas parecen iguales y qué quiso decir el dueño sobre los sprites.

### (e) Lo que no pude comprobar
- **P1:** botín inicial garantizado o probable, niveles exactos por grupo, recorrido completo desde crear el personaje hasta la primera misión, otras fuentes de fibra y cuántas vetas hay cerca. Tampoco confirmé que los materiales iniciales de todos los oficios estén completos.
- **P3:** cantidad real de clics y textos de todos los menús; no revisé a fondo agropecuario, fuente, viaje, residentes, HUD ni herrería.
- **P4-P5:** no abrí las imágenes de casas ni revisé todas las frases de la interfaz de ayudantes.
- **P7:** no comparé las imágenes. Faltan los íconos `cofre`/`cofre_acento`, el detalle de lava, los avisos de la barrera del jefe y la cantidad exacta de trampas por piso.
- **P8:** si la interfaz limita el uso de bombas. En el host no encontré espera ni límite.
- **P9:** no comprobé cada camino de cliente para detectar la primera siembra ni todas las pistas existentes. Si pescar con red o en otro lugar debe contar como primera captura, hay que definirlo.
- **P10:** que no exista **ningún** registro histórico de animales o armas en otra parte, ni el contenido completo de las 39 hazañas.
- **P11:** ritmo de XP, oro y botín del endgame, Ecos, Abismo, Pruebas y Maestría. **Sin eso no hay evidencia suficiente para decir que falta contenido en la mitad o el final.**
- **P12:** no generé mapas, así que las distancias son un rango calculado y no una muestra de semillas. No probé si siempre hay lugar junto al camino. Las probabilidades no salen de una simulación. No descarté que exista otro sonido o una flecha con otro nombre.
- **P13:** no revisé todas las escrituras de relación, cada uso de las frases, el detalle visual de cada paseo ni el límite de espacio en mundos guardados.
- No busqué que cada propuesta ya tuviera un test. No ejecuté ninguno.