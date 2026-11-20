# Informe de balance por simulación (07/12/2026)

Análisis de solo lectura para el plan de pruebas de early access. No se cambió código del juego.

**Qué se corrió**
- **Travesía (roguelike, 3 pisos):** una copia instrumentada del arnés `test/game_engine/run_sim_harness.dart`. Fueron **1200 runs**: 10 builds × dificultades 0/2/5 × 40 semillas, en unos 10 minutos de cómputo.
- **Mundo (zonas por tramo):** el medidor existente `test/game_engine/balance_measure_test.dart`.
- **Oficios:** `test/game_engine/profession_parity_sim_test.dart`.

**Builds simuladas (Travesía, juego solo)**
- `base`: la IA del arnés para cada clase. Es lo más cercano a las plantillas predefinidas, ver la limitación 1.
- `paladin:tank`: cura por debajo del 65 % de vida y se defiende por debajo del 45 %.
- `maga:aoe`: usa la habilidad de área cuando quedan 2 o más enemigos vivos.
- `<clase>:hybrid`: arma inusual. Equipa siempre el arma **más débil** según la fórmula de poder, en vez de la más fuerte.

**Limitaciones importantes (leer antes de las tablas)**
1. **Las plantillas de BUILD (`assets/data/build_templates.yaml`) no se pueden simular de punta a punta.** Planifican árbol, atributos y armas del nivel 2 al 50 en el Mundo, y no existe un arnés que juegue el Mundo completo (mazmorras en orden, cofres, forja). Las clases se midieron en Travesía y en los cortes por zona del Mundo (nivel 1/10/21/30, botín Raro +2 contra Legendario forjado).
2. En Travesía el personaje **no sube de nivel** (nivel final 1 en los 1200 runs). La curva de nivel no aplica a ese modo, y en el Mundo no hay datos de tiempo real.
3. "Minutos" es tiempo simulado de combate (ticks de 0,05 s). No cuenta mapa, menús ni animaciones fuera del combate. "Oro/h" es oro sobre horas de combate.
4. La IA nunca usa habilidades de apoyo, estado, invocación ni trampa: solo daño, cura, ULT y poción. Por eso "nunca usada" quiere decir **"una IA simple no la necesita"**, no "no sirve". Aun así es una señal de que esas habilidades no se explican solas.

---

## Hallazgos principales (los más importantes primero)

### 1. Maga: el báculo inicial es mejor que todas las armas que se consiguen
- **Dato:** `maga:hybrid` se queda los 40 runs con el Báculo de Aprendiz.
  - Es la mejor build del juego: **100 % / 85 % / 70 %** de victorias en dificultad 0/2/5.
  - `maga:base` cambia a la "mejor" arma por poder (Báculo de Rocío, tomos): 82 % / 55 % / 35 %.
  - Con el báculo inicial también recibe la mitad de daño por pelea (17 % contra 32 %) y hace un **48 % de peleas triviales**.
- **Causa probable:** el báculo inicial trae `chispa` (barata, la más usada de la maga) y `cura`. Las armas nuevas cambian esas habilidades por otras más caras y lentas, o sin cura.
- **Solución sugerida:**
  - Que toda arma de maga a partir de tier 1 conserve una habilidad de costo bajo, o que `chispa` sea innata de la clase.
  - Revisar el maná de `bola`, `llamarada` e `infierno` contra la regeneración de maná.
  - Agregar al test de balance un control: "ningún arma de nivel 1 supera a las de su tramo".

### 2. Los jefes no son un desafío: se muere en peleas comunes
- **Dato:** jefes ganados por encima del 88 % en casi todas las combinaciones, y del 100 % en dificultad 0. El 70–80 % de las muertes ocurre en nodos de **combate común**.
- En el Mundo (medidor existente), **"Jefe quebrado antes de su ULT" da 0 % en todas las filas**. La mecánica de quiebre nunca se ve contra jefes.
- **Solución sugerida:**
  - Bajar la varianza del daño en peleas comunes del piso 1 en dificultad 2 y 5. Ahí muere más el tirador: 8 a 15 muertes de 40 en el piso 1.
  - Subir la vida o las mecánicas del jefe del piso 2 y 3, apuntando a 75–85 %.
  - Revisar la barra de quiebre del jefe (`combatLimits`, `pBreakOn`) para que se pueda quebrar antes de su ULT en al menos un 20–30 % de las peleas.

### 3. Paladín: seguro pero lento, con largas rachas sin tensión
- **Dato:**
  - Sus peleas duran **4–5 minutos por piso**, contra 2,5–3,5 de las otras clases.
  - Gana el **30 % menos de oro por hora** de combate: unos 3600 contra 5300 del guerrero.
  - Encadena en promedio **6–7 peleas seguidas perdiendo menos del 10 % de vida**, la peor señal de aburrimiento después de la maga con el báculo inicial.
- **Solución sugerida:**
  - Subir un 15–20 % el daño base de `aplastar` y `juicio`, o el escalado de ataque de las mazas y martillos de escudo.
  - A cambio, bajar algo de defensa pasiva para que el ritmo se acerque al de las demás clases.

### 4. Defenderse y curar antes no rinde (build tanque)
- **Dato:** el paladín "tanque" queda **igual o peor** que el base. Victorias 75 % contra 88 % en dificultad 0, con más muertes en el piso 1 (9 contra 2). Con la defensa el daño hecho cae más de lo que se gana en vida.
- **Solución sugerida:**
  - Que Defender aumente la carga de ULT o la barra de quiebre, o devuelva maná. Así deja de ser un turno perdido.
  - Que `provocar`, `barrera` y `escudoFe` se entiendan solas con un tooltip de "reduce X de daño" (ver punto 6).

### 5. Armas fuera de la meta: castigan al guerrero y al tirador
- **Dato:** con armas "inusuales" (`hybrid`), en dificultad 5:
  - El guerrero cae de 42 % a **32 %** de victorias y se muere en el piso 1 en 24 de 40 runs.
  - El tirador cae a **30 %**, con jefe del piso 2 al 81 %.
  - En el paladín la diferencia no se nota, porque sus armas se parecen entre sí.
- **Solución sugerida:**
  - Achicar la distancia de poder entre las armas de la recompensa de un mismo piso, a ±15 %.
  - Que la recompensa muestre la comparación de poder contra el arma equipada, para que una mala elección sea visible.

### 6. Habilidades que nunca se usan
Lista de habilidades que estaban en el kit y que la IA no usó ni una vez en todos los runs:

| Clase | Poseídas en muchos runs y nunca usadas | Usadas muy poco (menos del 0,5 % de acciones) |
|---|---|---|
| Guerrero | retoEscudado (106 runs), rugidoIntimidante (72), erupcion (50), escudoAgua (40), bastionCreciente | sismo, sifon, vendaval, golpeDebilitante, rompearmaduras, giro |
| Maga | ignicionEco (360, todas), semilla (299), invGolem, detener, impulso, sacrificio, brotes, invFuego, lentitud | maldicion, quebrarArcano, plaga, ascuaEco, curaFocal |
| Paladín | selloInstante (360, todas), egidaEspinosa (189), barrera, escudoFe, provocar | bendicion, golpeDebilitante, quebrar, golpeConmocion |
| Tirador | ponzonaEco, rafaga, venenosa (240, todas), aturdir, flechaEscarcha, rafagaTriple, cadencia, disparoCargado, metralla, lluvia, flechaSanadora, ojoAguila, flechaMarcadora, flechaPerforante | balaCorrosiva, sombra, quebrar |

- Para cada clase, entre 1 y 3 habilidades dominan el 50–60 % de las acciones:
  - Guerrero: `ignea` y `tajoT`.
  - Maga: `chispa` y `bola`.
  - Paladín: `aplastar`.
  - Tirador: `certero`, con el 33 % de todas sus acciones.
- `quebrar` se usa entre el 0,1 % y el 1,4 % de las veces en todas las clases.
- **Solución sugerida:**
  - Bajar un 10–15 % el daño de `certero` y `aplastar`.
  - Darles a las habilidades de estado un daño mínimo, o un indicador de "útil ahora" contra el tipo de enemigo.
  - Revisar en particular las habilidades que estuvieron en el kit de todos los runs y no se usaron nunca (selloInstante, ignicionEco, ponzonaEco/rafaga/venenosa). Si son pasivas o reacciones, que se distingan en la UI.

### 7. Mundo: anomalías en el medidor por zonas
- **Laberinto Temporal (T3 C, nivel 30), maga:**
  - Solo hace **8–17 de daño por acción** contra comunes y élites, y necesita 20–30 acciones por pelea.
  - El guerrero, en la misma zona, hace 180–230.
  - Parece una inmunidad o resistencia mágica mal puesta en la familia de enemigos de esa zona.
  - Para el jugador es la racha más aburrida posible: peleas largas sin riesgo, con 85–100 % de vida al ganar.
- **Botín legendario peor que el raro (T3 C, guerrero):**
  - Legendario +8: 63 de daño por acción y **1/16** jefes ganados a 4 jugadores.
  - Raro +2: 182 de daño y 11/16.
  - Revisar el escalado del arma legendaria de prueba o del afijo que use a nivel 30.
- **Picos de dificultad en jefes con botín Raro +2 a 4 jugadores:**
  - Bosque Hondo (nivel 10): guerrero **0/16**, maga 4/16.
  - Fortaleza Caída (nivel 21): 4/16 para las dos clases.
  - Solo, el guerrero con el mismo botín gana 16/16 en Bosque Hondo. **El escalado del jefe por jugador está pasado de rosca.**
  - Solución: bajar el multiplicador de vida o daño del jefe por jugador extra (`groupScale` o el de jefe), de manera que 4 jugadores no rindan menos que 1.

### 8. Economía: forja y mejoras contra ingresos
- **Ingreso:**
  - Travesía: 500–850 de oro por run, unos 3000–6500 por hora de combate.
  - Mundo: comunes de 5–20 créditos por enemigo; élite ×3; jefes de 80 a 500.
- **Forja de una estadística:** `round(max(precio, 200) × 0,22 × (nivel + 1) × rareza)`.
  - Llevar un arma barata de +0 a +10 cuesta unos **2420 × rareza**: 3630 en Raro, 4840 en Épico, 7260 en Legendario.
  - Por estadística: con 2–3 estadísticas se pasa de 15 000–20 000 créditos.
- **Subir de rareza a Épico:** 6 Prismas + 800 créditos.
  - El Prisma sale con probabilidad 0,006 por batalla, ×5 en jefe: unas 170 batallas por Prisma.
  - Por condensación: 8 Cristales + 500, con Cristales a 0,025 por batalla o 20 Esquirlas + 100.
  - Total: **unas 600–1000 batallas por una subida de Raro a Épico**. Es el cuello de botella más fuerte de la economía.
- **Oficios** (paridad de equipo por hora): dentro de ±15 % en los niveles 10, 20 y 30.
  - La herrería con ayudante en nivel 20 rinde **×3,4 menos** que a mano (las otras ×1,4–1,6). El ayudante de herrería no sirve en ese tramo.
- **Solución sugerida:**
  - Duplicar `chancePrisma` (a 0,012) o bajar `upRaroPrismas` a 4, apuntando a 300–400 batallas por subida.
  - Subir la producción del ayudante de herrería en el nivel 20.

### 9. Señales de aburrimiento: dónde nada cambia
- **Racha media más larga de peleas triviales** (perder menos del 10 % de vida) en dificultad 0:
  - Maga con báculo inicial: 10,4.
  - Paladín: 6–7.
  - Maga de área: 5,8.
  - Guerrero y tirador: 2–3.
- Laberinto Temporal con maga (punto 7).
- En Travesía no hay curva de nivel. El único progreso dentro de un run son las armas y los nodos de recompensa. Si el arma inicial es la mejor (punto 1), **la maga no progresa durante todo el run**.

---

## Tabla completa: Travesía (40 runs por fila)

Columnas:
- **min combate:** minutos simulados de combate en cada piso.
- **%peleas triviales:** peleas en las que se perdió menos del 10 % de vida.
- **daño medio recibido/pelea:** fracción de la vida máxima.

| build | dif | n | victoria | piso medio | muertes p1/p2/p3 | jefe p1/p2/p3 | min combate (p1/p2/p3) | peleas | oro | oro/h combate | %peleas triviales | daño medio recibido/pelea | ULT/pociones/defensa por run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| guerrero:base | 0 | 40 | 85% | 2.90 | 0/4/2 | 100%/100%/100% | 2.5/3.8/3.1 | 32.5 | 801 | 5338 | 11% | 41% | 18.1/7.9/0.0 |
| guerrero:hybrid | 0 | 40 | 65% | 2.55 | 5/8/1 | 100%/100%/100% | 3.1/2.5/3.1 | 27.8 | 657 | 5363 | 13% | 40% | 14.9/7.1/0.0 |
| maga:aoe | 0 | 40 | 82% | 2.80 | 2/4/1 | 100%/100%/100% | 2.6/2.1/2.8 | 31.4 | 747 | 6478 | 33% | 24% | 16.5/2.3/0.0 |
| maga:base | 0 | 40 | 82% | 2.83 | 2/3/2 | 100%/100%/100% | 2.9/2.7/3.2 | 31.8 | 757 | 5491 | 22% | 32% | 20.4/4.0/0.0 |
| maga:hybrid | 0 | 40 | 100% | 3.00 | 0/0/0 | 100%/100%/100% | 1.5/1.7/3.2 | 34.9 | 841 | 8016 | 48% | 17% | 18.5/0.8/0.0 |
| paladin:base | 0 | 40 | 88% | 2.85 | 2/2/1 | 100%/100%/100% | 4.8/4.2/4.0 | 31.9 | 793 | 3840 | 29% | 30% | 24.4/4.5/0.0 |
| paladin:hybrid | 0 | 40 | 88% | 2.83 | 2/3/0 | 97%/97%/100% | 4.4/4.7/4.4 | 32.0 | 804 | 3807 | 27% | 31% | 24.7/3.6/0.0 |
| paladin:tank | 0 | 40 | 75% | 2.52 | 9/1/0 | 97%/97%/100% | 4.3/4.3/4.0 | 27.6 | 683 | 3831 | 29% | 27% | 21.1/2.8/0.0 |
| tirador:base | 0 | 40 | 78% | 2.60 | 7/2/0 | 100%/100%/100% | 3.3/3.2/2.7 | 28.5 | 676 | 5049 | 17% | 39% | 18.4/5.6/0.0 |
| tirador:hybrid | 0 | 40 | 78% | 2.60 | 8/0/1 | 100%/100%/100% | 3.2/3.8/3.1 | 28.4 | 696 | 4785 | 14% | 41% | 19.8/6.8/0.0 |
| guerrero:base | 2 | 40 | 72% | 2.75 | 0/10/1 | 100%/100%/100% | 2.5/3.6/3.1 | 30.1 | 736 | 5273 | 9% | 43% | 17.2/8.5/0.0 |
| guerrero:hybrid | 2 | 40 | 50% | 2.23 | 11/9/0 | 100%/100%/100% | 2.9/2.2/3.3 | 22.7 | 541 | 5257 | 10% | 42% | 12.8/6.4/0.0 |
| maga:aoe | 2 | 40 | 70% | 2.70 | 2/8/2 | 100%/97%/100% | 2.8/2.0/2.9 | 29.4 | 711 | 6230 | 26% | 28% | 16.9/3.4/0.0 |
| maga:base | 2 | 40 | 55% | 2.58 | 4/9/5 | 100%/96%/96% | 2.9/2.4/3.3 | 27.3 | 656 | 5428 | 18% | 35% | 18.1/5.0/0.0 |
| maga:hybrid | 2 | 40 | 85% | 3.00 | 0/0/6 | 100%/100%/94% | 1.5/1.8/3.5 | 34.5 | 824 | 7282 | 39% | 21% | 20.2/1.6/0.0 |
| paladin:base | 2 | 40 | 78% | 2.62 | 6/3/0 | 92%/97%/100% | 5.0/4.5/4.5 | 29.5 | 732 | 3582 | 27% | 33% | 23.6/4.8/0.0 |
| paladin:hybrid | 2 | 40 | 70% | 2.65 | 4/6/2 | 95%/100%/97% | 4.6/4.5/4.7 | 29.3 | 722 | 3550 | 23% | 35% | 23.6/5.1/0.0 |
| paladin:tank | 2 | 40 | 70% | 2.50 | 8/4/0 | 94%/97%/100% | 4.9/4.6/4.3 | 27.5 | 680 | 3510 | 25% | 31% | 22.4/4.3/0.0 |
| tirador:base | 2 | 40 | 65% | 2.45 | 8/6/0 | 97%/100%/100% | 3.3/2.9/2.9 | 25.8 | 597 | 4793 | 14% | 43% | 17.4/6.3/0.0 |
| tirador:hybrid | 2 | 40 | 57% | 2.38 | 10/5/2 | 94%/100%/100% | 3.2/3.6/3.0 | 25.2 | 598 | 4561 | 10% | 45% | 17.9/6.9/0.0 |
| guerrero:base | 5 | 40 | 42% | 2.30 | 5/18/0 | 100%/100%/100% | 2.5/2.8/3.3 | 23.0 | 545 | 5193 | 6% | 47% | 12.7/8.1/0.0 |
| guerrero:hybrid | 5 | 40 | 32% | 1.73 | 24/3/0 | 100%/100%/100% | 2.4/2.5/3.7 | 15.7 | 361 | 4754 | 6% | 49% | 9.8/6.0/0.0 |
| maga:aoe | 5 | 40 | 45% | 2.30 | 11/6/5 | 97%/100%/95% | 2.7/2.3/3.3 | 23.8 | 537 | 5175 | 20% | 36% | 15.8/4.6/0.0 |
| maga:base | 5 | 40 | 35% | 2.20 | 11/10/5 | 97%/95%/88% | 2.8/2.5/3.7 | 22.2 | 502 | 4733 | 14% | 41% | 16.3/5.5/0.0 |
| maga:hybrid | 5 | 40 | 70% | 2.92 | 0/3/9 | 100%/97%/90% | 1.5/2.0/3.9 | 33.1 | 783 | 6526 | 28% | 26% | 21.8/3.2/0.0 |
| paladin:base | 5 | 40 | 50% | 2.17 | 13/7/0 | 90%/100%/100% | 5.2/4.2/4.7 | 22.2 | 526 | 3052 | 20% | 38% | 20.2/5.2/0.0 |
| paladin:hybrid | 5 | 40 | 60% | 2.42 | 7/9/0 | 92%/96%/100% | 4.9/4.3/5.1 | 26.1 | 631 | 3282 | 15% | 41% | 22.6/5.5/0.0 |
| paladin:tank | 5 | 40 | 50% | 2.17 | 13/7/0 | 90%/95%/100% | 5.8/4.9/4.9 | 22.4 | 525 | 2734 | 20% | 36% | 22.8/5.2/0.0 |
| tirador:base | 5 | 40 | 40% | 2.05 | 15/8/1 | 89%/100%/100% | 3.2/2.6/2.9 | 19.6 | 434 | 4310 | 13% | 46% | 13.9/6.8/0.0 |
| tirador:hybrid | 5 | 40 | 30% | 2.00 | 13/14/1 | 96%/81%/92% | 3.1/2.9/3.3 | 18.9 | 436 | 4232 | 8% | 50% | 13.9/6.9/0.0 |

## Plan de prueba sugerido para early access
1. Probar la maga con el Báculo de Aprendiz contra las armas de tier 1–2 en Travesía, en dificultad 2. Confirmar el punto 1.
2. Jefe de Bosque Hondo y de Fortaleza Caída con 4 jugadores y botín Raro +2. Confirmar el escalado por grupo del punto 7.
3. La maga en Laberinto Temporal. Revisar las resistencias de la familia de enemigos.
4. Medir con jugadores reales el tiempo de pelea del paladín y su sensación de ritmo.
5. Contar los Prismas por hora en el Mundo para validar la estimación de 600–1000 batallas.

## Cómo reproducir
- El driver es una copia instrumentada del arnés: le agrega la política de cada build, el conteo de habilidades, el daño por pelea y el tiempo por piso.
- Se copia en `test/tmp_sim/` y se corre así:

```
SIM_SEEDS=40 SIM_DIFFS=0 SIM_CFG=maga:hybrid,... SIM_OUT=<archivo.jsonl> flutter test test/tmp_sim/sim_test.dart
```

- Después hay que borrar la carpeta.
