# Coliseo: cómo quedó (01/12/2026)

**No está publicado.** Todo el trabajo está en la rama `feat/coliseum`, sin PR. La última versión publicada sigue siendo la v0.49.60.

| Etapa | Estado |
|---|---|
| A. Bandos | Hecha |
| B. Duelos | Hecha |
| C. Red y reconexión | Hecha y probada con varios clientes simulados |
| D. Torneo, NPC, premios y guardado | Hecha |
| E. Pantallas | Hecha. Falta ver las letras en chino dentro del juego |
| F. Balance y prueba real | Simulada, pero **no cumple todas las metas**. Faltan tus decisiones y la prueba con personas |

## Qué quedó hecho

**C. Red.** Con varios clientes simulados comprobé que:
- las claves privadas no aparecen en los datos del pueblo ni en los perfiles que reciben los clientes;
- quien mira no puede jugar ni rendirse por otro;
- la pausa frena el tiempo del turno;
- quien se desconecta puede volver a su luchador;
- si el anfitrión se va, la pelea no se decide y vuelve a empezar al abrir el mundo;
- un duelo no cambia el bestiario, y una pelea de PRUEBA no deja premios pendientes.

**D. Torneo.** Inscripción individual, 8 lugares, NPC en los que sobran, sorteo, premios y guardado.

**E. Pantallas.**
- DIARIO > TORNEO tiene ESTADO, LLAVE y PREMIOS.
- También están la pantalla del duelo, el aviso para pelear o mirar, el título, el trofeo y el modo PRUEBA.
- En esta rama, este torneo reemplaza al anterior. Si un mundo ya tenía la fecha aceptada, la conserva.

## Errores que encontré y corregí (no estaban publicados)

1. **Premio doble:** al cargar el personaje o unirse a una sala, se borraba el recibo del premio. El premio se podía cobrar otra vez, y el título y el trofeo se perdían al reiniciar.
2. A quien miraba le aparecía "Tu turno".
3. Los golpes al rival usaban los efectos y sonidos de cuando te pegan a vos. Al ganar podía salir "+₵0".
4. Un cliente sin clave guardada veía INSCRIBIRSE como si pudiera usarlo.
5. DIARIO marcaba la inscripción como pendiente a quien no podía entrar, y a los eliminados les seguía apareciendo LISTO.

## Balance final

1000 duelos por lado en cada cruce de clases distintas. No cambié los valores de R3 que aprobaste. En **negrita**, lo que no cumple.

| Niveles 30 / 40 / 50 | Meta | Como está ahora | Con daño creciente |
|---|---|---|---|
| Llegan al límite de turnos | menos de 10 % | 8,0 / **10,4** / **10,6** % | 2,1 / 1,3 / 3,0 % |
| Turnos por luchador | 6 a 14 | **5,96** / 6,5 / 6,7 | **5,7** / 6,0 / 6,4 |
| Victorias por clase | 40 a 60 % | 40,0 a 58,7 % | 40,7 a 57,8 % |
| Cruce más desparejo | hasta 70 % | **70,8 %** | 69,4 % |
| Nivel 40 o 50 contra 30 | hasta 65 % | **65,5 %** (Tirador) | **65,5 %** (Tirador) |
| Nivel 50 con Maestría 20 contra 30 | hasta 65 % | **65,4 %** (Tirador) | **65,4 %** (Tirador) |

Estos números reemplazan a los que te mostré antes. Con más peleas aparecieron tres metas que no se cumplen por poco.

- **Las builds no están parejas.** Estos son los resultados en el nivel 50, sin daño creciente:
  - Las builds ganan entre 4 % y 82 %. Penitente (`pal_eclipse`) es la peor, también con la IA del juego (0 %). Es probable que sea por tener muchas habilidades de apoyo y poco daño, pero no lo confirmé.
  - En otros casos depende mucho de cómo juega la IA. `gue_quiebre` pasa de 11 % a 62 % con la IA del juego. No alcanza para decir que cada una de esas builds está mal.
  - En las dos peores, usar solo 1 pasiva o 1 nodo de ascensión no lo corrige.
- **Los NPC tampoco están parejos.** Greta perdió sus 1000 peleas contra otros NPC, y Runa ganó el 84 %.
- **Empezar puede ayudar mucho.** Lo medí con la misma clase y build, un nivel 40 o 50 contra un 30, sin daño creciente. En Tirador gana quien empieza el 67–70 %. En el total de cruces entre clases es 50 %. No lo medí entre personajes del mismo nivel.

**Una tanda descartada:** en mi primera simulación final, a cada luchador le tocaba empezar siempre o nunca, por un error mío. La repetí entera con el lado y el inicio repartidos. Ese error no afecta las mediciones con las que aprobaste R3, porque usaban otra prueba.

## Pruebas

- **Pruebas completas:** pasaron todas en la última corrida. En la anterior falló solo una de la azada, que depende de una espera real de 400 ms. Sola pasó 4 de 4 veces, así que lo más probable es que fuera por la PC ocupada. Las simulaciones finales no cambiaron el código del juego.
- **Peleas normales:** siguen dando exactamente los mismos resultados que las referencias, que no volví a grabar.
- **Capturas:** las pruebas dibujan las pestañas y el duelo en 1280×720 y 1920×1080, en los tres idiomas, sin errores de tamaño. Los avisos, solo en 1280×720. Miré a mano una parte, no todas. Para el chino, las pruebas no tienen la fuente: **no pude revisar cómo se ven las letras**. El trofeo lo vi en PREMIOS, no colocado en la casa.

## Lo que nadie probó

- **La prueba con al menos 3 PC por internet no se hizo.** Tiene que incluir un duelo entre compañeros, alguien mirando, una reconexión, que el anfitrión cierre el juego y un torneo completo.
- Nadie jugó el Coliseo a mano, ni solo ni en grupo. Tampoco nadie escuchó los sonidos.
- Nadie probó a mano todo lo de las versiones v0.49.45 a v0.49.60.

## Otro error, en la versión publicada

Al cargar el personaje o unirse a una sala, **se pierden las misiones que estabas siguiendo y las marcas de lo que ya viste de los NPC**. Lo encontré leyendo el código, no lo reproduje en el juego. No lo toqué porque es aparte del Coliseo.

## Lo que necesito que decidas

Si estás de acuerdo con todo lo recomendado, respondé **"todas las recomendadas"**.

**Del Coliseo**
1. **¿Activo el daño creciente** desde la ronda 12, +30 % por ronda? Recomiendo que **sí**. Corrige el límite y el cruce más desparejo, pero los duelos en el nivel 30 quedan en 5,7 turnos, un poco por debajo de la meta.
2. **¿Reviso las builds y los NPC más desparejos?** Recomiendo que **sí**. Empezaría por Penitente y Greta, y te mostraría las opciones antes de cambiar algo.
   - También mediría el inicio entre personajes del mismo nivel y vería cómo cumplir las metas que quedan afuera por poco.

**Del resto del juego**

3. **Relaciones con NPC:** ¿escribo el diseño? Recomiendo que **sí**, y lo verías antes de que programe algo.
4. **¿Una casa por jugador?** Recomiendo que **sí**, si hacemos las relaciones.
5. **¿Hago que los postes de luz del pueblo iluminen?** Recomiendo que **sí**. El farolito que se compra ya ilumina.
6. **¿Las cosechas van directo a la bolsa, sin avisos de botín en el pueblo?** Recomiendo que **sí**. Ya no saltarían al piso.
7. **¿Los Ecos son por personaje o por mundo?** Recomiendo **por personaje**, como ahora.
8. **¿Cambio los nombres de los niveles de renombre?** Recomiendo **dejarlos**.
9. **PASAR / ESPERAR / TERMINAR TURNO:** recomiendo **mostrar solo las opciones útiles**, cada una con una explicación corta.
10. **Pista del pozo de la mina:** ¿brillo o carrito? Recomiendo **un brillo suave**.
11. **Santuarios:** hoy dan oro y un material raro. ¿Sumo una bendición corta, de 2 minutos? Recomiendo que **sí**, y primero te propondría los efectos.
12. **¿Las cavernas secas siempre tienen algo?** Recomiendo que **sí**: vetas, hongos, un élite o restos con botín.
13. **¿La Maga puede empezar con bastón o con un tomo que invoque un elemental?** Recomiendo que **sí**. Además, cuando dijiste "en el pastel", ¿quisiste decir "en el árbol"? Esto último respondelo aparte.
14. **¿Corrijo las misiones seguidas y las marcas de NPC que se pierden?** Recomiendo que **sí**, en una rama aparte. Te aviso antes de publicarlo.

Con "todas las recomendadas" no publico el Coliseo. Para publicarlo todavía faltan la prueba con 3 PC, o que me digas claramente que la saltee, y tu aprobación final.
