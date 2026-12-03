# Spec: aprendices de los vecinos (aprobado)

Pedido del dueño (P18 "B", P19 "A", P20 "por ahí va", 02/12/2026). Nada de
esto está aprobado para programar: se muestra primero.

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
| **Kael** | Pone un **muñeco de práctica** en el pueblo. Una vez por semana, **reparto de pasivas gratis**. |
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
