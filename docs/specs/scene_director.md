# Spec: Director de escenas (herramienta de grabación, solo desarrollo)

Pedido del dueño (15/12, vía Redes): "prefiero que se tarde ahorita en
hacer eso, pero que luego podamos hacerle pedidos y que genere
grabaciones muchísimo mejor". Amplía el modo tráiler
(`trailer_mode.md`): en vez de manejar el juego a mano o con teclas
sueltas, una **escena** describe en un archivo qué mundo armar y qué
hace el personaje, y un **piloto** la juega con movimiento continuo.

## 1. Alcance y garantías

- Solo en `main_trailer.dart` (`FeatureFlags.trailerMode`). El build
  publicado (`main_p2p.dart`) no lee escenas ni tiene piloto: todo pasa
  por `SessionController.trailer*`, que ya no hace nada sin la flag.
- No es contenido nuevo: no agrega objetos, enemigos, textos ni reglas
  al juego; arma estados que el juego ya sabe dibujar y usa las mismas
  acciones que el jugador (caminar, picar, sembrar, golpear al jefe).
- **No guarda.** Mientras hay una escena cargada el controlador no
  escribe el mundo ni el perfil (`TrailerCheats.scene`): el pueblo
  grande, el oro o los animales de una escena nunca quedan en la
  partida real. Además, el grabador abre el juego sobre una **copia** de
  la partida (`APPDATA` apunta a una carpeta temporal por toma, que se
  borra al terminar salvo con `--keep-open`): `saveNow()` solo no
  alcanzaba, porque forjar con el bolso lleno guardaba por otra vía.
- Solo partida solitaria (anfitrión), como el resto del modo tráiler.

## 2. Archivo de escena

JSON en `tool/trailer/scenes/<id>.json`. Se elige con la variable de
entorno `ECHOES_SCENE=<ruta>` al abrir el build de tráiler: el título
entra solo con el último mundo y personaje jugados (sin clics), y la
escena arranca en cuanto el mundo carga. F10 la vuelve a empezar.
Junto al archivo quedan `<id>.json.log` (pasos del piloto, trabas y
errores), `.ready` (empieza la grabación) y `.done` (fin de la pelea).

```json
{
  "id": "farm_animals",
  "season": "summer",          // spring | summer | autumn | winter
  "hour": 0.32,                 // fracción del día; fija mientras dure
  "weather": "clear",           // clear | rain | storm | snow
  "town": "big",                // keep | small | big (§ 3)
  "place": "town",              // town | mine | boss (§ 4)
  "zoom": 1,                    // nivel de zoom del mundo (sus topes)
  "start": [12, 1],             // tile de arranque (en el pueblo, desde la fuente)
  "noclip": false,
  "mine": { "lit": true, "fresh": true, "instantDig": false, "helpers": 3, "bombs": 6 },
  "boss": "golemReloj",
  "script": [ ... ]             // § 6
}
```

Todo campo es opcional: lo que falta queda como está.

## 3. Pueblo

Pueblos armados por código (`game_engine/trailer/town_presets.dart`,
Dart puro, probado): misma forma que la toma de vitrina de noviembre.

| Preset | Qué tiene |
|---|---|
| `small` | Lado inicial solo: fuente, 2 casas de nivel 1, huerta chica recién sembrada, 2 vecinos. |
| `big` | Lados norte y este abiertos: lago, huerta grande cercada con cultivos crecidos y nuevos, gallinero (gallinas y patos) y establo (vacas, cabras, ovejas), 6 casas de nivel 1 a 3, faroles, espantapájaros y todos los vecinos que el pueblo admite. |
| `keep` | El pueblo de la partida, sin tocar. |

`small` y `big` usan la **misma cámara y el mismo tile de arranque**,
así el antes/después se corta de la misma toma.

## 4. Lugar

- `town`: el pueblo (con el preset de § 3).
- `mine`: el log de la escena vuelca el nivel como filas de texto
  (`#` roca, `r`/`d` vetas, `X` formación, `*` cofre, `W` piedra guía)
  para planear el túnel. Viaja como el jugador (pueblo → bioma → primera mina).
  `mine.fresh` (por defecto) deja el nivel sin excavar: roca alrededor
  de la entrada. `mine.lit` la ilumina entera. `mine.helpers` levanta la
  estación y contrata ayudantes por el camino normal (la escena paga oro
  y lingotes; los de otros niveles de esa mina se apartan mientras dura).
  `mine.bombs` da bombas y antorchas.
- `boss`: entra a la primera misión disponible y pone a `boss` (id de
  `kEnemies`, nunca `bestiaMagma` por pedido del dueño de esta tanda)
  delante del personaje. El piloto lo golpea (arranque con ventaja,
  como el jugador) y la pelea corre en **automático** (la IA de los
  compañeros juega por el jugador); la ULT se carga al llegar el jefe a
  ⅓ de vida (y pasados 12 s, para que sea el cierre). `party` suma
  aliados de IA por clase (20 niveles arriba, sin guardarse); en la
  escena el jefe nunca tiene más del 40 % de vida por fase, así la pelea
  entra en 20–30 s. La grabación empieza 1,6 s después de entrar a la
  batalla (sin el cartel de entrada). Al terminar la pelea (golpe final incluido) la escena deja
  `.done` 1,8 s después del golpe final (el cuerpo cae) y el grabador corta ahí: el clip nunca muestra el resumen.

## 5. Grabación

`tool/trailer/record_scene.py <id> <segundos> [--vertical]`:

1. Toma `pantalla.lock` (regla de un solo juego abierto) o espera.
2. Copia la carpeta de datos del jugador a una temporal y abre el juego
   sobre esa copia (`APPDATA`), que borra al terminar: las escenas
   regalan oro, lingotes y nodos, y la partida real no se toca.
   Abre `EchoesOfTheUnwritten.exe` del build de tráiler con
   `ECHOES_SCENE` (entra solo al mundo).
3. Espera `.ready` y graba el área de la ventana a 60 fps con ffmpeg,
   sin el puntero, hasta los segundos pedidos o hasta `.done`.
4. Salida en `docs/business/karmagames/raw/echoes_<id>_<fecha>.mp4`:
   1920×1080 h264. Con `--vertical` además saca un 1080×1920 recortando
   el centro (la cámara sigue al personaje, la acción queda al medio).
5. Cierra su juego (verifica exe y ruta) y borra el lock.

Los tiles de las escenas del pueblo cuentan desde la fuente; los de
la mina y el jefe son tiles del mapa. El juego abre a pantalla completa
del mapa (sin bandas del HUD) y sin contador de FPS.

Pedido típico: "escena farm_animals, 15 s" → `record_scene.py
farm_animals 15 --out <carpeta raw>`. Antes hay que compilar el build de
tráiler en la misma copia (`flutter build windows -t
lib/app/flavors/main_trailer.dart`).

Escenas incluidas: `town_small`, `town_big` (paseo por la plaza),
`town_small_still`, `town_big_still` (encuadre fijo), `farm_animals`
(cosecha y corrales), `mine_dig` (picar, bomba, ayudantes),
`boss_fight` (Rey Limo).

Al cargar la escena se prende `CleanFrame` (`core/trailer/`): sin HUD
ni contador de FPS, el mapa a ventana completa, sin nombres, carteles ni
marcas del mapa, sin recuadro de tile apuntado. En batalla: sin barra de
comandos, franja de turnos, registro, fichas ni menú; el lápiz de texto
de la escena no dibuja nada con letras (sí los números de daño), y no
hay carteles de reacción ni de mecánicas. Así no queda texto en ningún
idioma.

Antes/después del pueblo con el mismo encuadre exacto:
`town_small_still` y `town_big_still` (personaje quieto en la plaza,
zoom 1; con zoom alejado la cámara se ajusta al borde del pueblo chico
y el encuadre cambia).

### 5.1 Tomas con encuadre propio (`"scale"`)

Una escena con `"scale": [ancho, alto]` fija cuántos píxeles de pantalla
mide un píxel del mundo en horizontal y en vertical (siempre entero). El
grabador deja la ventana sin borde en 1920×1080 y la captura es el juego
tal cual: sin reescalar ni recortar.

- `--portrait`: 1080×1920 real, con su propio encuadre. Windows no
  dibuja lo que queda fuera del monitor, así que el juego se dibuja
  acostado (`ECHOES_PORTRAIT=1`) y ffmpeg lo endereza.
- `--name`: nombre del archivo. `--skip s`: descarta los primeros `s`
  segundos (por ejemplo, abrir un panel).
- El juego va sin filtro CRT (`ECHOES_CRISP=1`), con la cámara en
  píxeles enteros. El piloto espera `.go`, que escribe el grabador
  cuando ya está capturando.
- La pelea no reserva lugar para la franja de turnos.
- `ECHOES_LANG` elige el idioma y `ECHOES_SFX_LOG` anota los efectos
  que suenan: el grabador los suma al clip, sin música.
- En los paneles no se ven los textos que el juego todavía no traduce
  («Tenés N», la clase del jugador); el arma forjada usa el nombre
  traducido.
- El personaje va sin aura de ascensión y, en `hunt`, sin bendición de
  santuario (con ella el juego pierde los colores elegidos al pelear).
- `hunt` deja un solo enemigo común, con vida para caer de un golpe.

Escenas `day_*`: un día en el pueblo `day` (amanecer, pesca, huerta,
corral, camino, forja, mazmorra y noche), siempre con el mismo personaje.
`"start": "door"` empieza en la puerta de la casa del jugador.
`"place": "dungeon"` entra a la misión del jefe indicado, sin el jefe.

## 6. Piloto

`features/world/presentation/trailer/scene_pilot.dart`. Reemplaza la
entrada del teclado en `MapGame._input()` mientras corre. Pasos:

| Paso | Qué hace |
|---|---|
| `{"walk": [[x,y], ...]}` | Camina por los tiles en orden a la velocidad normal del jugador, con el rumbo suavizado (curva en las esquinas, nunca se teletransporta). Si algo lo traba 1,2 s, sigue al próximo tile. |
| `{"wait": s}` | Se queda quieto `s` segundos (mira el paisaje). |
| `{"face": "up"}` | Gira hacia un lado con un toque corto. |
| `{"farm": n, "hand": "can"}` | `n` usos de la herramienta de huerta en el tile de enfrente (con `"hand"`: hoe, seed, can). |
| `{"harvest": [[x,y], ...]}` | Camina hasta cada cultivo maduro y lo cosecha. |
| `{"go": [[x,y], ...]}` | Va a cada tile por un camino libre (rodea casas y árboles). |
| `{"water": [[x,y], ...]}` | Camina hasta cada cultivo y lo riega. |
| `{"fish": true}` | Tira la caña enfrente, espera el pique y pelea el pez hasta sacarlo. |
| `{"paint": [[x,y], ...], "hand": "stone"}` | Pinta un camino con el pincel por esos tiles. |
| `{"open": "panel"}` | Abre un panel del juego. |
| `{"press": "clave"}` | Toca un botón por su clave, o por su rótulo con `text:`. |
| `{"hunt": n}` | Camina hasta un grupo común a unos `n` tiles y empieza la pelea. |
| `{"pet": n}` | Va hasta los `n` animales más cercanos y los acaricia. |
| `{"dig": n}` | `n` golpes de pico al ritmo del pico (no más rápido); si el juego no deja picar por 2 s, sigue. |
| `{"bomb": true}` | Pone una bomba enfrente y se aleja dos tiles. |
| `{"slash": true}` | Golpe de campo (empieza la pelea con el jefe). |
| `{"loop": true}` | Al final vuelve al primer paso. |

Reglas de naturalidad: velocidad de caminata normal; pequeñas pausas
aleatorias (0,2–0,6 s) entre acciones; nunca dos veces la misma acción
sobre un tile que ya no cambia (si la roca ya se rompió, sigue).

## 7. Pruebas

- `test/game_engine/trailer/scene_spec_test.dart`: lectura de escenas
  (campos, faltantes, errores claros) y que toda escena de
  `tool/trailer/scenes/` se lea.
- `test/game_engine/trailer/town_presets_test.dart`: los presets dan
  pueblos válidos (todo pasa por `TownRules.place`), con la fuente en el
  mismo lugar en el chico y el grande, y corrales con animales.
- El piloto se verifica grabando: el `.log` de cada escena dice qué paso
  terminó, dónde, y si se trabó o el juego rechazó una acción.
