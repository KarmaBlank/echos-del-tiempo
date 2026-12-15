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
  partida real.
- Solo partida solitaria (anfitrión), como el resto del modo tráiler.

## 2. Archivo de escena

JSON en `tool/trailer/scenes/<id>.json`. Se elige con la variable de
entorno `ECHOES_SCENE=<ruta>` al abrir el build de tráiler; la escena
arranca sola en cuanto el mundo carga (con el menú de siempre: la
herramienta de grabación lo recorre, § 5). F10 la vuelve a empezar.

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
  "mine": { "lit": true, "instantDig": false, "helpers": 3, "bombs": 6 },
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
- `mine`: viaja a la primera mina del primer bioma con mina
  (`TravelAction`, como el jugador). `mine.lit` la ilumina entera,
  `mine.helpers` contrata ayudantes (con oro de la escena), `mine.bombs`
  da bombas y antorchas.
- `boss`: entra a la primera misión disponible y pone a `boss` (id de
  `kEnemies`, nunca `bestiaMagma` por pedido del dueño de esta tanda)
  delante del personaje. El piloto lo golpea (arranque con ventaja,
  como el jugador) y la pelea corre en **automático** con el equipo de
  la escena; la ULT se carga al llegar el jefe a ⅓ de vida para que el
  golpe final sea la cinemática. La escena termina con la victoria.

## 5. Grabación

`tool/trailer/record_scene.py <id> <segundos> [--vertical]`:

1. Toma `pantalla.lock` (regla de un solo juego abierto) o espera.
2. Abre `EchoesOfTheUnwritten.exe` del build de tráiler con
   `ECHOES_SCENE`, recorre el menú hasta el mundo de prueba.
3. Espera la señal "escena lista" (archivo `scene_ready` junto al
   archivo de escena) y graba la ventana a 60 fps con ffmpeg.
4. Salida en `docs/business/karmagames/raw/echoes_<id>_<fecha>.mp4`:
   1920×1080 h264. Con `--vertical` además saca un 1080×1920 recortando
   el centro (la cámara sigue al personaje, la acción queda al medio).
5. Cierra su juego (verifica exe y ruta) y borra el lock.

Los tiles de las escenas del pueblo cuentan desde la fuente; los de
la mina y el jefe son tiles del mapa. El juego abre a pantalla completa
del mapa (sin bandas del HUD) y sin contador de FPS.

Pedido típico: "escena farm_animals, 15 s" → `record_scene.py
farm_animals 15`.

Al cargar la escena el HUD se oculta y se apagan tooltips, carteles de
botín y avisos (`TrailerCheats.clean`): en pantalla solo queda el mundo.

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
| `{"pet": true}` | Acaricia al animal más cercano. |
| `{"dig": n}` | `n` golpes de pico al ritmo del pico (no más rápido); si el juego no deja picar por 2 s, sigue. |
| `{"bomb": true}` | Pone una bomba enfrente y se aleja dos tiles. |
| `{"slash": true}` | Golpe de campo (empieza la pelea con el jefe). |
| `{"loop": true}` | Al final vuelve al primer paso. |

Reglas de naturalidad: velocidad de caminata normal; pequeñas pausas
aleatorias (0,2–0,6 s) entre acciones; nunca dos veces la misma acción
sobre un tile que ya no cambia (si la roca ya se rompió, sigue).

## 7. Pruebas

- `test/game_engine/trailer/scene_spec_test.dart`: lectura de escenas
  (campos, faltantes, errores claros).
- `test/game_engine/trailer/town_presets_test.dart`: los presets dan
  pueblos válidos (sin construcciones encimadas, animales en su corral).
- `test/features/world/scene_pilot_test.dart`: el piloto llega a cada
  tile, frena suave y no repite acciones.
