# Spec: el final — Héroes de la Era

Mockup aprobado por el dueño: docs/preview/ui_final.html. Jefe:
bosses.md (Devorador de Eras, zona 10, Corazón del Tiempo). Portal del
Eco: endgame.md § 1 (se sigue desbloqueando igual).

## 1. Qué es

La historia es vencer al Devorador. La primera vez que la party lo vence
en un mundo sale una secuencia corta y el mundo **sigue**: la partida no
termina, no hay que borrarla, no hay selector de dificultad.

## 2. Disparo y registro (motor, Dart puro)

### 2.1 Una vez por mundo
- `EndingRules.due(town, zone, won:)`: misión ganada de la zona 10
  (`ZoneRules.maxZone`) y `TownState.ending == null`.
- El anfitrión, en `missionEnd`, arma el `EraEnding` y lo guarda en
  `TownState.ending` (JSON `end`, viaja en `farmJson` y en el save).
  Nunca se borra; `EndingRules.apply` deja el primero.
- Emite `EraEndedEvent(ending)` (viaja por la red como `eraEnded`).
- La misión termina como cualquier victoria: vuelta de victoria con el
  botín y LISTO. Nada más se cierra.

### 2.2 Héroes
- `FightTally` (solo anfitrión, `SessionEngine.fightTally`) cuenta por
  batalla, con los eventos de cada paso: daño a enemigos (por
  `sourceId` o el actor de la última `ActionEvent`), curación de vida a
  la party (actor de la última acción) y golpe final (quien dio el último
  golpe al último enemigo noqueado).
- Héroes = los de la party de la pelea final (en co-op, todos los que
  participaron; compañeros de la party sola incluidos), en su orden.
- Una línea destacada por héroe como mucho, en este orden: **Más daño**,
  **Golpe final**, **Más curación**, cada una a un héroe distinto. Quien
  no tiene ninguna no muestra línea.
- `EraEnding`: `day` (día del mundo, `sky.day`), `bosses` (10) y los
  `EraHero` (`id`, nombre, clase, nivel, ascensión, línea y número).
- **Tiempo de juego:** el juego no lo mide; la línea lo omite.

## 3. Estatua de los héroes

- Lugar nuevo del pueblo `TownSpot.heroes` (`@heroes`, tile `E`,
  3 × 1), solo en un mundo con final (`TownPlan` lo suma a los lugares).
- Aparece sola al norte de la fuente (esquina = fuente + (−1, −3)); si
  está ocupado, en el hueco libre más cercano. El anfitrión congela esa
  posición como marca al registrar el final.
- Se mueve con EDITAR PUEBLO (`TownRules.moveLandmark`, siempre con
  marca propia). No se borra (los lugares no son construcciones).
- Dibujo: pedestal de piedra (tile) + los sprites de los héroes del
  manifiesto con filtro gris piedra (`ActorPainter.stoneHero`) + placa
  "Día N: nombres" bajo el nombre.

## 4. Ecos del punto de inflexión

No existía el término en el código. Interpretación: son los eventos de
historia atados a la amenaza del Devorador, el "momento" que el futuro
inmutable venía anunciando. Hoy es uno: `lore_oren_future` ("Oren vio el
final. No se puede cambiar."). Se marcan con el parámetro
`preEnding: 1` (catálogo y JSON del editor), y con
`WorldEventContext.eraEnded` la tirada no los elige más
(`EndingRules.eventAllowed`). Uno activo al llegar el final termina en
sus días. Las grietas de eco, visitantes, caravanas, élites errantes,
encargos, pesca y colecciones siguen igual.

## 5. Cielo del Corazón del Tiempo

Con final, el fondo de vacío del tema `corazon` pasa a `corazon_calm`
(amanecer azul, estrellas blancas) en el mapa (`voidGradient`,
`VoidPainter`). Diálogos de NPC sobre la victoria: no hechos (opcional).

## 6. Pantallas (UI)

Plantilla `DsCeremonyTemplate` (scrim + placa centrada: subtítulo,
título, cuerpo, botones). Textos en `ui.endgame.ending.*` (es-AR, en,
zh-Hans). Títulos en fuente pixel con `retroText` (sin tildes).

1. **HÉROES DE LA ERA** (`EraHeroesScreen`): al llegar `EraEndedEvent`
   (anfitrión y clientes). Tarjetas `EraHeroCard` (sprite, nombre,
   clase · nivel, línea), resumen "Días jugados · Jefes vencidos 10/10",
   VER CRÉDITOS / VOLVER AL PUEBLO. Los dos marcan LISTO de la vuelta de
   victoria; lo demás se ve ya en el pueblo.
2. **Créditos** (`EraCredits`): suben despacio (24 s) sobre el pueblo
   (el mapa vivo de fondo con un velo); SALTEAR abajo a la derecha. Con
   REDUCIR MOVIMIENTO quedan quietos y centrados. El pueblo se ve con la
   hora real del mundo (no se fuerza el día).
3. **LA ERA CAMBIÓ** (`EraChangedNotice`): las tres líneas del mockup y
   SEGUIR, al volver al pueblo (después de los créditos si se pidieron).
4. **Volver a verlo:** DIARIO › COLECCIÓN › FINAL DE LA ERA (gris sin
   final). Repite HÉROES (con CERRAR) y los créditos; no toca la sala.

## 7. Red y guardado

- `TownState.ending` viaja en el pueblo; `EraEndedEvent` en `ev`.
  Protocolo **135**.
- El save no se cierra: monstruos, élites errantes, encargos, pesca,
  granja y colecciones siguen.

## 8. Pendiente

- Layout YAML del editor de pantallas para estas pantallas (no se hizo).
- Líneas de NPC sobre la victoria.
- Nombre del lugar en el mapa ("ESTATUA DE LOS HÉROES") sale del
  catálogo de lugares en es-AR, como los demás lugares del pueblo.
