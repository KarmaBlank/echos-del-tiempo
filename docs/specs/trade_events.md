# Eventos de oficio (trade_events)

Estado: aprobado (pedido del dueño, 06/12). Versión: v0.49.85; pulido
en v0.49.86. Protocolo: **131** (ver § 16).

Cerca del nivel 30 los oficios se vuelven repetitivos. Este spec suma
**eventos dinámicos** a Pesca, Minería (Herrería) y Granjero. Todos son
**host-authoritative** y **deterministas**: el anfitrión tira los dados
con una semilla derivada de `(semilla del mundo, día, sal del evento)`
y el resto de los pares solo ve el resultado en el estado del pueblo.

Reglas puras: `lib/game_engine/rules/trade_event_rules.dart`.
Catálogo: `lib/game_engine/data/trade_events_catalog.dart`.
Estado: `TradeEventsState` (`lib/game_engine/models/trade_events.dart`),
dentro de `TownState` con la clave JSON `tev` (viaja en el snapshot del
pueblo y se guarda con el mundo). Números en `kTuning[TuningId.tradeEvents]`.

## 0. Lore

Los eventos son **ecos**: cosas que el futuro inmutable ya dejó escritas
y que se cuelan en el presente. El pez legendario es un eco que "ya fue
pescado" y vuelve a nadar hasta que alguien cumpla esa pesca; la veta
madre es una vena del pasado magitec que late con el pulso de una era
anterior. Nada nombra juegos ni películas.

## 1. Tirada diaria (común)

- Una vez por día del mundo (cuando `sky.day` cambia), el anfitrión
  llama `TradeEventRules.rollDay`. Expira lo del día anterior y tira
  cada evento con `unit(seed, day, salt)` ∈ [0,1).
- **Puerta de nivel**: cada evento de oficio "grande" exige que **algún**
  jugador de la sala tenga ese oficio en nivel ≥ `minTradeLevel` (25).
- Se anuncia a toda la sala con una línea del registro y un **cartel
  grande** (`TradeEventBanner`, v0.49.86) que cada par arma al ver un
  evento nuevo en `town.tev`: el mismo `DsAnnounceBanner` del cartel de
  apertura y de subida de nivel (placa opaca, borde y título en el color
  del rol Clave), con el ícono del evento, qué es y los botones
  **MARCAR EN EL MAPA** (legendario, cardumen, veta y galería: marca el
  punto del lago o la entrada de la mina en el mapa del bioma hasta que
  termine el evento; marca local de cada jugador) y **CERRAR**. Dura 8 s;
  si nacen varios, salen en fila.
- Cada evento dura hasta el fin del día en que nació (salvo que diga
  otra cosa).

## 2. Pez legendario en balsa

- Chance diaria `legendChance` = **0.06** por mundo (uno a la vez).
- Se elige el bioma entre los que tienen un lago grande con muelle de
  balsa (`RaftRules.placeDocks`), y dentro del bioma un legendario del
  catálogo cuyas condiciones se cumplan **hoy** (clima del bioma y
  ventana horaria). Si ninguno cumple, no hay evento.
- **Catálogo**: 3 legendarios por bioma (15). Cada uno tiene: climas
  permitidos, ventana horaria (fracción del día `from..to`), aguante
  (HP) y recompensa.
- **Alcance**: solo quien está **en balsa** (`p.rafting`) dentro de
  `legendReachTiles` (6) del punto del pez puede tirar el anzuelo. La
  balsa se **construye** o se **pide prestada** en el muelle (sistema
  existente, fishing.md § 15): cualquier jugador puede subir a la del
  muelle.
- **Minijuego**: es el **mismo** minijuego de pesca (`FishingMinigame`,
  variante `legend`, v0.49.86). Si al clavar la picada el jugador está en
  balsa, en el lago del legendario, a alcance y en su ventana horaria, no
  se pide pez al anfitrión: `hookLegend()` arranca la barra legendaria,
  más alta, con zona ×`legendZoneMult` (0.6), pez ×`legendSpeedMult`
  (1.6) sobre la dificultad legendaria, rondas más largas (la barra
  llena a ×0.6) y el pez **tironea**: cada 2–4 s se lanza al otro
  extremo al doble de velocidad durante 0,6 s y vacía la barra ×1.5 (el
  marcador parpadea). Cada barra llena es una ronda ganada (`tevReel`),
  cada barra vacía una perdida (`tevSlip`); la pelea sigue hasta que el
  anfitrión saca el evento (capturado o escapado).
- **Sombra**: el pez se ve como una sombra (`vida_tev_legend_shadow`)
  que nada en círculos en su punto del lago.
- **Ronda ganada**: daño = `legendReelBase` (90) + `legendReelPerLevel`
  (4) × nivel de Pesca, × (1 + `legendHelpBonus` (0.25) × ayudantes),
  con un máximo de `legendHelpMax` (4) ayudantes. Ayudante: otro jugador
  en balsa o en la orilla a ≤ `legendHelpTiles` (8) del pez.
- **Ronda perdida**: el pez recupera `legendHealFrac` (0.15) de su
  aguante. Con `legendMaxSlips` (3) rondas perdidas el pez se escapa
  (el evento termina sin premio).
- **Captura** (aguante 0): quien dio el último tirón recibe el
  **trofeo único** (`life.trophies`, una vez por legendario) y la
  recompensa completa en créditos + XP de Pesca; los ayudantes que
  aportaron reciben `legendHelperShare` (0.4) de los créditos y XP.

| Bioma    | Aguante | Créditos |
|----------|---------|----------|
| bosque   | 900     | 2 500    |
| ruinas   | 1 100   | 3 200    |
| cavernas | 1 300   | 4 000    |
| grieta   | 1 500   | 5 000    |
| abismo   | 1 800   | 6 500    |

XP de Pesca de la captura: `legendFishXp` (600).

## 3. Veta madre compartida

- Chance diaria `veinChance` = **0.07** por mundo (una a la vez).
- Aparece en el nivel 1 de la primera mina del bioma más alto abierto
  (`openZone`), sobre un bloque de pared elegido por la semilla.
- **Aguante**: `veinHpPerTier` (500) × nivel del bioma × (1 +
  `veinHpPerPlayer` (0.5) × (jugadores − 1)).
- **Golpe** (op `tevMine`, a ≤ 2,5 casillas del bloque, que queda 2
  casillas a la derecha de la llegada del nivel): daño = poder del pico
  + `veinHitPerLevel` (2) × nivel de Herrería. El aporte de cada uno es
  la suma de su daño.
- **Fases**: `intacta` (>66 %), `agrietada` (66–33 %), `núcleo` (<33 %).
  Al pasar a cada fase cada aportante recibe 1 `gem_chrono` (Gema
  crónica).
- **Rotura**: botín = `veinRarePerTier` (6) × nivel de la rara del
  bioma + `veinGems` (4) gemas crónicas, repartido por aporte con
  **resto mayor** (nadie con aporte ≥ 10 % se queda sin nada si hay
  piezas). Cada aportante con ≥ 10 % tira `veinGeodeChance` (0.3) de
  una **Geoda del eco**. Créditos: `veinCreditsPerTier` (400) × nivel,
  repartidos por aporte.
- **En el mundo** (v0.49.86): la veta es un objeto de 32 × 32 parado en
  su casilla (`vida_tev_vein_0..2`, una grieta más por fase) con una
  barra de vida encima. Se pica como cualquier roca: golpe del pico / E
  sostenida sobre la casilla (el objetivo de la mina la incluye). El
  cliente manda `tevMine` en vez de `dig`; el anfitrión sigue chequeando
  el alcance (≤ 2,5 casillas). EVENTOS ya no tiene botón PICAR: solo
  muestra el estado y la pista "andá a la mina".

## 4. Cardumen

- Chance `shoalChance` 0.35 por día y bioma con lago. Un punto del lago;
  pescar a ≤ `shoalReachTiles` (4) suma `shoalTwin` (0.3) de sacar dos.

## 5. Peces de clima

- Con el clima del bioma igual al de la tabla, un pez existente del
  bioma pesa ×`weatherFishMult` (3) en la tirada. Lluvia → raro del
  bioma, tormenta → épico, niebla/nieve → raro. Evento implícito (no se
  anuncia; el pronóstico lo insinúa).

## 6. Galería derrumbada

- Chance `collapseChance` 0.12 por día (puerta: Herrería ≥ 25). Una
  galería con escombro de aguante `collapseHp` (300) × nivel. Golpes con
  `tevClear`. Si se despeja antes del fin del día: `collapseRare` (3) ×
  nivel de la rara del bioma por aportante y 1 gema crónica.
- Igual que la veta: un montón de escombro (`vida_tev_rubble`) en la
  misma casilla, con barra de vida, que se pica con el pico (`tevClear`).

## 7. Geodas

- La **Geoda del eco** se abre con la op `tevGeode` (en cualquier
  lugar). Tabla determinista (por semilla de la sala + contador):
  gema crónica 50 %, rara del bioma ×3 35 %, `geode_core` (núcleo de
  geoda, raro de colección) 15 %.

## 8. Cultivo gigante

- Chance `giantChance` 0.05 por día si hay parcelas listas. Una parcela
  lista se vuelve gigante; cosecharla (`tevHarvest`) da ×`giantYield` (5)
  y suma la entrada al libro. Lo cosecha cualquiera; el premio es para
  quien la cosecha y 1 unidad extra para cada otro presente.

## 9. Plagas

- Chance `pestChance` 0.08 por día. Una plaga con `pestHp` (120) que
  cae sobre una parcela con cultivo elegida por la semilla (`id` =
  clave `"x,y"`, `x`/`y` = casilla). Se dibuja ahí (`vida_tev_pest`,
  16 × 16) con barra de vida.
- **Golpe** (v0.49.86): con la **azada** en la mano, E / clic sobre la
  parcela de la plaga manda `tevClear`. El anfitrión exige estar a
  ≤ 2,5 casillas. Daño = `10 × (rareza de la azada + 1)` +
  `veinHitPerLevel` (2) × nivel de **Granjero** (no el pico). EVENTOS
  solo muestra el estado y la pista.
- **Sin limpiar** al fin del día: cada parcela plantada a ≤ 1 casilla
  de la plaga suma `pestLossFrac` (0.25) a su `blight` (`FarmPlot.bl`,
  0..1). Al cosecharla, cada unidad se conserva con chance `1 − blight`
  (rinde en promedio un 25 % menos; si no queda nada, el registro lo
  dice). Replantar la limpia.
- Limpia: `pestReward` (150) créditos a cada aportante.

## 10. Feria del pueblo

- Cada `fairEvery` (7) días (día % 7 == 0). Ese día (v0.49.86) **toda
  venta normal** en el comerciante paga ×`fairSellMult` (1.25):
  pescado (`FishingRules.sell(mult:)`), cosechas
  (`FarmingRules.sell(mult:)`) y materiales de mina (`_sellMine`), además
  de los encargos de maestría. `TradeEventRules.fairMult` da el × del
  día; el panel del comerciante muestra los precios con la feria y la
  línea "Día de feria". Hay **concursos** (§ 13).
- **Puesto de feria**: ese día se dibuja un puesto
  (`vida_tev_fair_stall`, 32 × 32) al lado del comerciante. El tile lo
  elige `TradeEventRules.fairStallTile` (v0.49.90): prueba a la izquierda
  (x−2, y+h−1), a la derecha (x+w+1, y+h−1) y abajo (x, y+h+1) y usa el
  primero libre (dentro del mapa, caminable, sin celda bloqueada,
  construcción, lugar fijo ni decoración). Si ninguno está libre, ese día
  no se dibuja el puesto (la feria sigue igual).

## 11. Cruzas

- Chance `crossChance` 0.1 por día si la huerta tiene cultivos. Aparece
  una **semilla híbrida** (`hybrid_seed`) que cualquiera reclama una
  vez (`tevClaim`). Cuenta para el libro.

## 12. Cría rara

- Chance `offspringChance` 0.06 por día si hay animales. Una cría rara;
  cada jugador reclama (`tevClaim`) una parte épica (`ap_*_2`) de esa
  especie una vez.

## 13. Concursos

- Solo el día de feria. Se registra la mejor pieza de cada jugador:
  pez más grande (cm) y mayor aporte a la veta. Al cerrar el día gana
  el mejor de cada concurso: `contestPrize` (1 000) créditos y la
  entrada del libro.

## 14. Encargos de maestría

- Tres por día, deterministas, para oficios ≥ `orderMinLevel` (30).
  Cada uno pide N de un material raro o pez del bioma más alto abierto;
  entregar (`tevOrder`) paga `orderCredits` (800) × nivel del bioma ×
  feria y XP de oficio. Uno por jugador por encargo.

## 15. Libros de colección

- Tres libros: **Legendarios** (los 15 trofeos), **Gemas** (gema
  crónica, núcleo de geoda, semilla híbrida) y **Ferias** (ganar un
  concurso de cada tipo). Cada página se marca en `life.trophies`.
  Libro completo → `tevBook` otorga `bookCredits` (5 000) una vez.

## 16. Protocolo

130: eventos de oficio. `town.tev` (estado) y las ops cozy nuevas
(`CozyOp`, agregadas al final): `tevReel`, `tevSlip`, `tevMine`,
`tevClear`, `tevGeode`, `tevClaim` (`id` = tipo de evento), `tevOrder`
(`id` = índice) y `tevBook` (`id` = libro). Se sube porque los pares
viejos no conocen las ops ni el estado.

131 (v0.49.86): la plaga tiene parcela y exige alcance, las parcelas
llevan `bl` (pérdida por plaga) y la feria cambia el precio de venta;
un anfitrión viejo no sabría ubicar la plaga.

Implementación: `session_engine_trade.dart` (tirada en el tick del
anfitrión, `tradeTick`; golpes con un mínimo de 0,25 s por jugador).
El golpe usa el pico: `10 × (nivel del pico + 1)` más el bono por nivel
de oficio (Herrería en la mina, Granjero en la plaga).

## 17. UI

Átomos/organismos existentes (`Ds*`). El anuncio va al registro de la
sala. PERSONAJE › OFICIOS › **EVENTOS** con subpestañas HOY, ENCARGOS y
LIBROS: grilla (`DsGridDetailLayout` + `DsItemCell`) y detalle a la
derecha (`DsDetailPane`, `DsBossHealthBar` con las fases y el aporte).
El legendario se pesca con la caña de siempre (§ 2); EVENTOS solo
explica cómo llegar. Íconos del manifiesto:
`ui_trade_legend`, `ui_trade_vein`, `ui_trade_event` y los materiales
`gem_chrono`, `geode`, `geode_core`, `hybrid_seed`.
