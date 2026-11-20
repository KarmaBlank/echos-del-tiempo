# Análisis del juego (01/12/2026, versión v0.49.60, solo el RPG)

**Es solo un análisis: no se cambió nada del juego.** Se hizo leyendo el código. Nadie jugó para comprobarlo. Yo revisé los 4 errores de abajo en el código; el resto es del análisis del agente. El detalle, las cuentas y lo que no se pudo revisar están en `analisis-juego-parte1-detalle.md` y `analisis-juego-parte2-detalle.md`.

## 1. Errores para corregir primero (confirmados en el código, sin reproducir)

1. **Mineros:** si una veta da 1 unidad, reciben 0 y la gastan igual. Por eso nunca sacan gemas ni raros.
2. **Ayudantes y puesto:** se detienen si no hay jugadores en el pueblo, también cuando todos duermen.
3. **Luz:** el brillo de cueva se dibuja afuera. Es la causa más probable del brillo del bosque.
4. **Encuentros de exploración:** se reparten por orden alfabético. Chance diaria calculada: Abismo y Bosque 85 %, Cavernas 39 %, Grieta 12 % y Ruinas 3 %.

**Sin confirmar:**
- Al dormir, los mineros rinden menos y su pico podría apuntar a otro bloque.
- Los relojes de las salas quedan distintos después de dormir. No se sabe si se nota.
- La IA de los compañeros no tiene un paso para invocar. Podría afectar a los tomos que ya existen.
- En la parte revisada, el anfitrión no controla la velocidad ni las paredes cuando un jugador se mueve. No se revisó toda la red ni se comprobó un problema. Hay que revisarlo antes de hacer monturas.

El arreglo de misiones seguidas y marcas de NPC está listo en `fix/profile-lost-marks`, sin publicar.

## 2. Ajustes a lo que ya existe, por orden

| # | Ajuste | Tamaño |
|---|---|---|
| 1 | Explicar por qué se detienen mineros y ayudantes de animales, y mostrar los golpes de los mineros | S/M |
| 2 | Dormir solo de noche, pantalla que se oscurece y ventanas de noche. Personajes acostados, aparte | S + M |
| 3 | Primera casa: bajar el costo y mostrar el total antes de invitar. Hoy son 1130 de oro, 45 cosechas y 15 esquirlas si se fabrican las tablas | S |
| 4 | Picos: que se note la mejora. Bombas: que respeten la dureza de la roca | S cada uno |
| 5 | Eventos: revisar cuándo y dónde aparecen, y mostrar un "!" cerca | S/M |
| 6 | Vecinos: color de casa y pedidos propios; menos entregas. Hoy son 12 de 17 pasos de sus cadenas (71 %) y todas las órdenes repetidas | S/M |
| 7 | Menús: agrupar las 9 pestañas de PERSONAJE y aclarar los nombres. No se revisaron todos | S/M |
| 8 | Frases y salidas nocturnas distintas en cada mundo | S/M |

## 3. Ideas nuevas: ¿ayudan?

| Idea | Recomendación | Tamaño |
|---|---|---|
| **Maga con tomo** | **Sí, ya está aprobada.** Hace falta un tomo de nivel 1, guardar la elección y enseñarle a la IA a invocar. Falta decidir si "un elemental" es un solo tipo o una sola invocación activa | M; M/L con límite de una activa o cambios de IA |
| **Tutorial por oficio** | **Sí.** Una vez para Pesca, Granjero y Herrería. Recomiendo que sea por cuenta | M |
| **Más premios que no sean armas** | **Sí.** Empezar con decoraciones que se descubren, como las luces que ya existen | S/M |
| **Puzles en mazmorras** | **Sí, opcionales.** Empezar con uno que se adapte al grupo. El cofre dorado para pedir ayuda sería otro tipo, con un mínimo fijo de personas | M/L; cofre grupal L |
| **Puzles en minas** | **Después.** La roca irrompible sirve de base, pero falta revisar por dónde pasan los mineros y no romper las minas guardadas | L |
| **Charlas en grupo** | **Sí.** La invitación al tutorial, que no tiene tiempo límite, puede servir de base. Falta definir empates, ausentes y quién opina | M/L; decisiones permanentes L |
| **Historias donde muere un NPC** | **Solo en una historia escrita y con su diseño.** Afecta servicios, premios, eventos, torneo y casas. Además, hoy el juego dice que los vecinos nunca se van. Lo más seguro es empezar con decisiones que no los quiten | L, riesgo alto |
| **Ánimo del pueblo** | **Sí, como pidió el dueño:** tener felices a los vecinos para subir de nivel el pueblo. Faltan las reglas. Hoy no se encontró un ánimo general | Sin estimar |
| **Patios y vida procedural** | **Por pasos.** Primero rutinas y frases aprobadas; después, los patios. Las historias importantes, escritas con el lore aprobado | M a L |
| **Montura terrestre** | **Todavía no.** Cruzar un bioma entero lleva unos 43 s en L, y ya hay piedras. En pueblo, minas y pisos comunes no hace falta por distancia. Primero hay que probar si los viajes aburren | M/L |
| **Volar** | **No por ahora.** Puede saltear paredes, secretos y contenido | L |
| **Museo** | **Necesita su propio diseño.** Ya hay registros de enemigos, peces, cultivos, comidas y minerales | Sin estimar |
| **Trampas en mazmorras comunes** | **Con cuidado.** Solo se encontraron trampas de daño en las 3 Pruebas | M para reutilizar el Pulso |

**Solo armas:** tiene razón en gran parte sobre el combate, pero no en todo el juego. Son cuentas para nivel 1, sin contar oro, XP ni algunos extras. Las armas son el 73 % de lo contado en peleas comunes, el 82 % en élites y el 56 % en jefes. En cofres de mazmorra son cerca del 40 %, y en cofres del exterior, el 17 %. Entre los 39 logros no hay armas directas. Antes de sacar armas, hay que medir cuáles se usan, se venden o se desarman: quitarlas también afecta el oro y los materiales.

## 4. Lo que hay que probar jugando

- Cuánto tarda alguien nuevo en divertirse, y si los oficios dan demasiada XP de personaje al principio.
- Si las esperas, los viajes o las armas repetidas aburren.
- Si el brillo corregido es el que vio el dueño.
- Si las bombas convienen en una salida real.
- El final del juego: no hay datos suficientes para decir si falta contenido.

## 5. Orden recomendado

1. Corregir los 4 errores, por partes y con pruebas.
2. Mejorar los avisos de mineros y ayudantes.
3. Mejorar dormir.
4. Ajustar los eventos, los picos y las bombas, y la primera casa.
5. Hacer la Maga con tomo y las demás tareas ya aprobadas, en su orden.
6. Con su diseño y el OK del dueño: tutoriales, vecinos, una historia corta de prueba, un puzle adaptable y decoraciones para descubrir.

**Este informe no aprueba nada.** Publicar también necesita el OK del dueño.
