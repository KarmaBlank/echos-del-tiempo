# Guía de la primera mazmorra (playtest v0.49.95)

## 1. Por qué

Un personaje nuevo entraba al pueblo sin nada seguido: SEGUIDOS decía
"No seguís ningún encargo" y no había ninguno. La guía le da un primer
objetivo claro hasta vencer al jefe de la zona 1.

## 2. Qué es

- Reglas puras: `game_engine/rules/first_dungeon_guide_rules.dart`
  (`FirstDungeonGuide`). Sin estado guardado ni cambio de protocolo: el
  paso sale de dónde está el jugador, y el fin de `unlockedZone` (sube al
  vencer al Rey Limo). Los personajes que ya pasaron la zona 1 no la ven.
- Pasos (`FirstDungeonStep`), en orden:
  1. `fountain`: en el pueblo, ir a la Fuente rúnica y abrir MAPA DE VIAJE.
  2. `travel`: con MAPA DE VIAJE abierto, elegir el Bosque.
  3. `enter`: en el Bosque, entrar a Pradera Esmeralda.
  4. `stairs`: en la mazmorra (antes del último piso), despejar y bajar.
  5. `boss`: último piso, vencer al Rey Limo.
  En otra mazmorra (la de un amigo) vuelve a `fountain`.
- No es el tutorial (combat_tutorial.md): no fuerza nada, no abre
  carteles ni bloquea; es solo una pista seguida.

## 3. Dónde se ve

- HUD, bloque DIARIO (`TrackedQuestsHud(guide:)`): primero, con el título
  `Guía · Pradera Esmeralda`, el paso actual y el siguiente (apagado);
  tooltip con la explicación. Mientras está, no sale la línea "Ningún
  encargo seguido". Clic abre el DIARIO. En la mazmorra el HUD muestra
  los objetivos de la misión de siempre (escalera, jefe).
- DIARIO › SEGUIDOS: una entrada `tracked-guide` (`guideEntry`) con los
  5 pasos y los anteriores tildados; cuenta en la insignia de la pestaña.
- Mapa: en el Bosque, la entrada de la zona 1 lleva la marca de rumor
  (`guideMarkSpots`) mientras el paso es `enter`.
- Textos: `ui.world.guide.*` (es-AR, en, zh-Hans).

## 4. Pendiente

- Marca en el minimapa del pueblo sobre la Fuente rúnica (el pueblo no
  tiene capa de marcas todavía).
- Ocultarla a mano (hoy termina sola al vencer al Rey Limo).
