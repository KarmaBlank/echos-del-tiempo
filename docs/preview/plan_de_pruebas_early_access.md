# Plan de pruebas de juego — camino al early access

Objetivo: jugar el juego de verdad, de punta a punta, con perfiles distintos, y anotar bugs, partes confusas, tediosas o aburridas, y problemas de balance. Nada se programa sin pasar por el dueño; esto produce un informe.

## Cómo se prueba

- **Juego real (control de pantalla):** la versión publicada instalada, a 1080p y 720p. Capturas reales de cada hallazgo en `docs/release_shots/playtest/`.
- **Simulación (sin pantalla):** el arnés `test/game_engine/run_sim_harness.dart` corre cientos de partidas por build para medir tiempos, muertes, oro y botín. Sirve para balance; la sensación de juego sale de jugar a mano.
- **Registro:** cada hallazgo con pantalla, pasos para repetirlo, gravedad (bloquea / molesta / pulido) y captura. `ecos.log` adjunto si hay error.

## Recorridos

| # | Recorrido | Personaje y build | Qué se mira |
|---|-----------|-------------------|-------------|
| 1 | Primera hora de un jugador nuevo | Personaje nuevo, sin tutorial y luego con tutorial | Si se entiende qué hacer: árbol, build, atributos, pueblo, primer combate. Dónde uno se pierde. |
| 2 | Full mazmorras | Paladín "Muro sagrado" (tanque) | Progresión de mazmorras en orden hasta el último jefe. Dificultad, muertes, tiempo por mazmorra, repetición. |
| 3 | Full mazmorras, daño | Clase mágica de daño en área | Lo mismo con un personaje frágil. Si hay builds claramente mejores o inútiles. |
| 4 | Build rara | Híbrido o arma poco usada | Si las builds alternativas son viables o el juego empuja a una sola. |
| 5 | Vida de pueblo | Personaje sin combatir | Construir, granja, pesca, ayudantes, contratar, mudanzas, Fuente Rúnica. Ritmo y si hay tareas tediosas. |
| 6 | NPCs y encargos | Personaje medio | Hablar con todos, diario, encargos, amistad, aprendices, tiendas. Textos en borrador, encargos rotos, recompensas. |
| 7 | Economía | Cualquiera, 3 horas | Oro y materiales: si sobra o falta, precios de forja y mejoras, botín que no sirve. |
| 8 | Contenido final | Nivel 50 | Jefes, Coliseo, ecos, grietas, abismo, hazañas, ULT. Si hay cosas que hacer después del final. |
| 9 | Cooperativo | Dos instancias locales (anfitrión e invitado) | Unirse, combate en grupo, botín, reconexión, desincronización. |
| 10 | Opciones y accesibilidad | — | Tamaños de texto, idioma, teclado y mando, filtro de pantalla, sonido, guardar y cargar. |

## Qué se anota en cada recorrido

- **Bugs:** errores, cuelgues, cosas que no responden, textos cortados o en borrador.
- **Confuso:** pantallas o sistemas que no se entienden sin leer el código.
- **Tedioso:** clics repetidos, idas y vueltas, esperas, menús anidados.
- **Aburrido:** tramos sin decisiones, combates que se ganan solos, recompensas que no cambian nada.
- **Balance:** números de la simulación (tiempo por mazmorra, tasa de muerte, oro por hora) por build.

## Entregable

Un informe en `docs/preview/informe_pruebas.html` con:
1. Lo más grave primero (bloquea el early access).
2. Una tabla por recorrido con hallazgos, captura y propuesta de arreglo.
3. Las gráficas de balance de la simulación.
4. Una lista corta "arreglar antes del early access" y otra "después".

## Orden

Primero 1, 2 y 5 (lo que ve todo jugador nuevo), después 6, 3, 7, 8, 4, 9 y 10. Las simulaciones de balance corren en paralelo, sin ocupar la pantalla.
