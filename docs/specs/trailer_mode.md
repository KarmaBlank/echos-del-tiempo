# Spec: Modo tráiler (herramienta de grabación, solo desarrollo)

Pedido del dueño (10/12): "un modo test en donde puedas cambiar todo
fácilmente" para grabar el tráiler con gameplay real y fluido (sin
chocar contra árboles, pesca con picada y sacada, granja, animales,
ULT). Mockup aprobado: `docs/preview/mockup_trailer_mode.png`.

## 1. Alcance

- Composition root propio: `lib/app/flavors/main_trailer.dart`
  (`flutter run -d windows -t lib/app/flavors/main_trailer.dart`).
  Igual que `main_dev.dart` más `FeatureFlags.trailerMode = true`.
- **Nunca** en el build publicado: el release usa `main_p2p.dart`, que
  deja `trailerMode` en `false`; sin la flag no hay tecla, panel ni
  truco.
- Solo en partida **solitaria** (el jugador es el anfitrión): los trucos
  cambian el estado del anfitrión directamente; no hay acción de red
  nueva ni cambio de protocolo.

## 2. Panel (F9)

Organismo `TrailerPanel` (`features/world/presentation/panels/
trailer_panel.dart`), arriba a la derecha sobre el mundo, no modal: el
juego sigue corriendo. F9 abre y cierra (`world_screen._onKey`).
Pestañas con grilla de 4 columnas de `DsButton` compactos; el activo va
dorado (`selected`). Estado de presentación en `TrailerUi` (sin
persistencia: al cerrar el juego todo vuelve a la normalidad).

| Pestaña | Controles |
|---|---|
| MUNDO | Estación (4) · Hora (amanecer, día, atardecer, noche; otro clic la suelta) · Clima (despejado, lluvia, tormenta, nieve; otro clic lo suelta) · ATRAVESAR · CLIC: IR · IR A (lago gigante, mina, mazmorra del exterior actual) |
| CAMARA | Alejar / acercar (mismo zoom del mundo, sus topes) · Ocultar HUD |
| PESCA | Pica ya · Saca solo |
| GRANJA | Semillas · Crecer ya · +5000 oro |
| PELEA | ULT 100% |

Quedan fuera por ahora (se ven en el armado del video): cámara fija y
cámara lenta; elegir enemigo o jefe; dar animales directo (con el oro se
compran en el establo / gallinero del pueblo, que ya tiene que existir).

## 3. Trucos

Los del motor son estáticos en `game_engine/rules/trailer_cheats.dart`
(`TrailerCheats`); los que tocan el estado van por
`SessionController.trailer*`, que solo actúan con
`FeatureFlags.trailerMode` y como anfitrión (`debugTown` / `_setAll`).

### 3.1 Estación, hora y clima
- Estación: el día del mundo salta a la misma posición dentro de la
  estación elegida (`seasonIndex × seasonDays + díaDeEstación`).
- Hora: `holdClock` (fracción del día completo) fija el reloj; el
  `_skyTick` del anfitrión lo vuelve a poner cada cuadro (el día no
  avanza mientras esté fija).
- Clima: `TrailerCheats.weather` gana en `WeatherRules.current` y
  `SkyRules.now`, en el pueblo y en los biomas (donde haya cielo).

### 3.2 Atravesar
`TrailerCheats.noclip`: `WorldRules.stepPlayer` mueve sin chocar, y ni
el cliente ni el anfitrión frenan en cercos.

### 3.3 Teletransporte
`trailerTeleportTile(tx, ty)` → `teleport` al centro del tile. Con
CLIC: IR, el clic izquierdo en el mapa lleva ahí. IR A usa el
`BiomeLayout` del exterior actual (muelle de balsas, primera mina,
primera entrada de mazmorra).

### 3.4 Pesca
- Pica ya: la picada llega a los 1,2 s, con un solo señuelo, sin
  tormenta que la arruine.
- Saca solo: el controlador clava la picada sola y la zona sigue al pez,
  así la barra se llena (se ve la pelea y el pez sale del agua).

### 3.5 Granja
Semillas: 10 de cada cultivo de la estación actual. Crecer ya: toda
parcela sembrada queda lista (`grow = growSec`). +5000 oro.

### 3.6 Pelea
ULT 100%: toda la party de la pelea actual con la ULT lista.
