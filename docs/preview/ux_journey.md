# Recorrido de la experiencia: hoy → propuesta

Análisis de solo lectura sobre `echos-release` (rama en curso, sin tocar). Fuentes: `lib/features/*/presentation`, `WorldPanel` (`session_view.dart`), teclas de `session_controller.dart`, `CharacterTab`, `ArmoryTab`, `ForgeHallTab`, `SmithTab`, `EcoPortalTab`, `AscensionTab`, `SettingsTab`, y los paneles de NPC. Los clics de hoy son estimados leyendo el código (sin abrir el juego): conviene confirmarlos con una partida.

Leyenda de estado: **MANTIENE** · **MUEVE** · **FUSIONA** · **ELIMINA** · **NUEVO**.

---

## 1. Inventario actual

### 1.1 Título y entrada

| Pantalla | Cómo se llega | Pestañas / pasos | Plantilla |
|---|---|---|---|
| Título | Inicio | JUGAR · OPCIONES · NOTAS DEL PARCHE · SALIR | lista de botones |
| Modo | JUGAR | SOLO · COOP (ANFITRIÓN / UNIRSE + código de sala) | tarjetas + formulario |
| Personaje | paso "personaje" | elegir guardado o crear (clase, nombre) | carrusel + formulario |
| Configuración (título) | OPCIONES | SONIDO · PANTALLA · ACCESIBILIDAD · JUEGO · CONTROLES | pestañas + formulario |

### 1.2 HUD del mundo (siempre visible)

Reloj/día/clima, oro, minimapa, encargos seguidos, chat, pociones (1 vida · 2 maná), herramienta activa, aviso de puntos sin gastar, loot feed, botones: ALIJO (B), DIARIO (J), PARTY (P), PERSONAJE (Tab/C), MAPA (M). Esc = pausa/configuración.

### 1.3 PERSONAJE (Tab / C; I abre en EQUIPAMIENTO) — 9 pestañas

| Pestaña | Subpestañas | Plantilla |
|---|---|---|
| ATRIBUTOS | — | formulario + CONFIRMAR |
| OFICIOS | HABILIDADES (árbol por oficio) · INVENTARIO (bolsas Pesca/Granjero/Herrería, 40 casillas) | árbol / grilla |
| EQUIPAMIENTO | ordenar · limpiar · menú de acciones | grilla + detalle |
| ÁRBOL | — | lienzo de nodos |
| ULT | — | lista + detalle |
| FILTRO | reglas de loot | lista de reglas (texto) |
| BUILD | metas | lista |
| BESTIARIO | — | grilla + ficha |
| HAZAÑAS | — | lista de filas |

### 1.4 Otros menús por tecla

| Panel | Tecla | Pestañas | Plantilla |
|---|---|---|---|
| MAPA grande | M | (Tab cambia capa) | lienzo |
| ALIJO de la cuenta | B | — | transferencia (dos grillas) |
| DIARIO | J | SEGUIDOS · EVENTOS · COLISEO · un tab por NPC · OFICIOS (diario por oficio) | lista + detalle |
| PARTY (solo) | P, en pueblo | — | selector |
| Pausa / CONFIGURACIÓN | Esc | 5 pestañas + CONTINUAR / TÍTULO / SALIR | pestañas + formulario |
| Llama errante | L | — | acción |

### 1.5 NPC y objetos del pueblo ([E] al acercarse)

| Panel | Pestañas | Plantilla |
|---|---|---|
| ARMERÍA | COMPRAR · VENDER · CONSUMIBLES | grilla + detalle |
| FORJA | MEJORAR · CONDENSAR · FUSIÓN · HERRERÍA (FUNDIR · FORJAR · HERRAMIENTAS) | craft por pasos |
| TALLER DE OFICIOS | herramientas | grilla |
| COCINA del pueblo | RECETAS · COMIDAS · COLECCIÓN | grilla + detalle |
| AGROPECUARIO (trader) | COMPRAR/VENDER × PESCA/CULTIVO/MINA/GRANJA (8 combinaciones) + buscador | grilla |
| PUESTO propio | MÍO · EQUIPO · REGISTRO | grilla |
| FUENTE RÚNICA | lista de acciones: EDITAR PUEBLO · CONTRATAR granjero/pescador/ganadero · TABLÓN · VIAJE · CASAS · ENCARGOS | menú vertical |
| ASIGNAR CASAS / HABITANTES | — | lista + detalle |
| Tablón de misiones → PREPARACIÓN → VOTO → RESULTADOS | — | tarjetas |
| Ayudante (huerta) | SEMILLAS · TAREAS · MEJORAS · COFRE (otros: MEJORAS · COFRE) | grilla |
| Corral / granero | animales · heno | grilla |
| Pozo de loot perdido | — | grilla |
| Portal del Eco | ZONAS · ECOS · ATLAS · ABISMO | lista + ficha / árbol |
| Portal de Eco de zona | — | ficha |
| Estatua del Tiempo | PRUEBAS · ASCENSIÓN | árbol |
| Altar de Ofrenda | — | ficha |
| Piedras de viaje (bioma / mina), Mapa de viaje | — | mapa |
| Casa: cocina, soporte de armas, editar casa | — | overlay de edición |
| Editar pueblo | paleta · caminos · piezas | overlay |
| Habitante de bioma / pescador / NPC de mina / aprendiz / NPC de datos / evento | charla + encargo o tienda | diálogo + tarjetas |
| Mineros de un nivel | picos · mejoras | grilla |
| COLISEO (vía DIARIO o NPC) | ESTADO · LLAVES · PREMIOS | lista / llave |

### 1.6 Combate, mazmorra, planificador

| Pantalla | Cómo | Pestañas | Plantilla |
|---|---|---|---|
| Combate | encuentro | ventana de comandos (páginas; Q/Tab cambia; P) | menú de comandos |
| Mazmorra | misión | HUD + mapa con niebla | mapa |
| Resultados | fin de misión | resumen · loot | tarjetas |
| Planificador de builds | BUILD en PERSONAJE | feed + plan | lista |

**Conteo actual:** ~44 pantallas/paneles distintos; **≈ 62 pestañas** (9 PERSONAJE + 2 OFICIOS + 5 ajustes + ≥5 DIARIO + 3 ARMERÍA + 4 FORJA + 3 HERRERÍA + 3 COCINA + 2+4 AGRO + 3 PUESTO + 4 AYUDANTE + 4 PORTAL + 2 ESTATUA + 3 COLISEO + menú de fuente con 8 entradas).

---

## 2. Propuesta: dónde queda cada cosa

Principio: el MENÚ (banda superior) solo tiene lo que es **del personaje o de la cuenta**. Lo que es **de un lugar** se abre en el NPC u objeto. Lo que se hace **muchas veces por minuto** va a la barra rápida o a las bandas.

### 2.1 Estructura nueva

- **Banda superior:** MENÚ · día/reloj/clima · oro.
- **Banda izquierda:** party ×8 (clic = ficha del compañero) · minimapa (clic = MAPA) · objetivos (clic = DIARIO en ese encargo).
- **Banda inferior:** chat 2 líneas · barra rápida 1–8 (pociones, comida, herramienta, Llama, cualquier ítem arrastrado) · barras propias.
- **MENÚ (5 entradas, antes 9 pestañas + 5 botones):**
  1. **PERSONAJE** — subtabs: EQUIPO (grilla + detalle, con atributos en el detalle del personaje) · ÁRBOL (clase + ULT como nodo especial) · OFICIOS (filtro por oficio: árbol y bolsa en la misma vista).
  2. **INVENTARIO** — una sola grilla con filtros: armas · consumibles · materiales de oficio · ALIJO (filtro "cuenta"). Las bolsas de oficio y el alijo dejan de ser paneles aparte.
  3. **DIARIO** — filtros: SEGUIDOS · EVENTOS · POR NPC · OFICIOS · COLISEO (estado). BESTIARIO y HAZAÑAS entran como filtros "COLECCIÓN".
  4. **MAPA**.
  5. **AJUSTES** — 5 subtabs + CONTINUAR / TÍTULO / SALIR. FILTRO de loot pasa a JUEGO.

### 2.2 Tabla antes → después

| Hoy | Después | Estado |
|---|---|---|
| PERSONAJE › ATRIBUTOS | PERSONAJE › EQUIPO, panel derecho | FUSIONA |
| PERSONAJE › EQUIPAMIENTO | PERSONAJE › EQUIPO | MANTIENE |
| PERSONAJE › ÁRBOL | PERSONAJE › ÁRBOL | MANTIENE |
| PERSONAJE › ULT | nodo ULT dentro de ÁRBOL + slot en barra rápida | FUSIONA |
| PERSONAJE › OFICIOS › HABILIDADES | PERSONAJE › OFICIOS (filtro por oficio) | MUEVE (de subtab a filtro) |
| PERSONAJE › OFICIOS › INVENTARIO | INVENTARIO, filtro "oficio" | MUEVE |
| PERSONAJE › FILTRO | AJUSTES › JUEGO › Loot | MUEVE |
| PERSONAJE › BUILD | botón ★ en EQUIPO + planificador desde ÁRBOL | MUEVE |
| PERSONAJE › BESTIARIO | DIARIO › filtro COLECCIÓN | MUEVE |
| PERSONAJE › HAZAÑAS | DIARIO › filtro COLECCIÓN | MUEVE |
| ALIJO (B) | INVENTARIO › filtro CUENTA (transferencia solo en el pueblo) | FUSIONA |
| Botón PARTY (P) | banda izquierda: clic en la party | MUEVE |
| Botón MAPA | clic en el minimapa (M sigue) | MUEVE |
| DIARIO › tab por NPC | DIARIO › filtro POR NPC (desplegable) | MUEVE (tabs → filtro) |
| DIARIO › COLISEO | estado en DIARIO; inscribir/llave/premios en el NPC del Coliseo | MUEVE |
| Pociones 1/2 | barra rápida 1–8 | FUSIONA |
| Herramienta activa (tool_hud) | barra rápida | FUSIONA |
| Llama errante (L) | barra rápida (L sigue) | FUSIONA |
| ARMERÍA › CONSUMIBLES | ARMERÍA › COMPRAR, filtro consumibles | FUSIONA |
| ARMERÍA › VENDER | MANTIENE + "vender" contextual en el menú del ítem cerca de cualquier comerciante | MANTIENE |
| FORJA › HERRERÍA (subtabs de 2.º nivel) | FORJA plana: MEJORAR · CONDENSAR · FUSIÓN · FUNDIR · FORJAR · HERRAMIENTAS como filtros de una grilla de recetas | FUSIONA |
| TALLER DE OFICIOS | FORJA › HERRAMIENTAS (mismo catálogo) | FUSIONA |
| AGROPECUARIO: 2 barras de tabs (modo × rubro) | 1 barra COMPRAR · VENDER + filtro de rubro | MUEVE (tabs → filtro) |
| COCINA › RECETAS/COMIDAS/COLECCIÓN | grilla de recetas con filtro (cocinables · todas · colección) | MUEVE (tabs → filtro) |
| FUENTE RÚNICA (8 entradas apiladas) | grilla de 4 acciones: EDITAR PUEBLO · CASAS Y HABITANTES · CONTRATAR · VIAJE | FUSIONA |
| FUENTE › TABLÓN / ENCARGOS | se quitan (TABLÓN es su propio objeto; ENCARGOS = DIARIO) | ELIMINA (duplicado) |
| ASIGNAR CASAS + HABITANTES | un panel CASAS Y HABITANTES (grilla de casas + detalle del habitante) | FUSIONA |
| Aprendiz (diálogo) | diálogo + ficha del aprendiz en CASAS Y HABITANTES | MUEVE |
| Ayudante: 4 tabs | MANTIENE (contextual, ya está en el objeto) | MANTIENE |
| Portal del Eco: 4 tabs | MANTIENE (contextual) | MANTIENE |
| Estatua: 2 tabs | MANTIENE | MANTIENE |
| PUESTO propio: 3 tabs | MANTIENE | MANTIENE |
| Prompt [E] en el mundo | [E] + anillo contextual (2–4 acciones del objeto: ej. cama → DORMIR / GUARDAR) | NUEVO |
| — | Ficha de detalle (doble clic) común a ítem, NPC, enemigo | NUEVO |
| — | Tooltip fijable (clic) en cualquier celda | NUEVO |

**Conteo después:** ~36 pantallas (−8) y **≈ 34 pestañas/subtabs** (−28; el resto pasa a filtros dentro de la misma grilla). Botones sueltos del HUD: 5 → 1 (MENÚ).

### 2.3 Clics para acciones comunes

| Acción | Hoy | Después | Cómo después |
|---|---|---|---|
| Vender un ítem (estando en el NPC) | 4 (E · VENDER · ítem · confirmar) | 3 (E · ítem · VENDER en el detalle) | VENDER es el filtro por defecto si cargás venta; acción en el detalle |
| Cambiar equipo | 3 (I · ítem · equipar; o arrastrar) | 2 (I · doble clic en ítem) | doble clic = equipar en EQUIPO |
| Cocinar | 4 (E cocina · RECETAS · receta · COCINAR) | 3 (E · receta · COCINAR) | filtro "cocinables" por defecto |
| Comer | 3 (I · comida · usar) | 1 (tecla de la barra rápida) | barra rápida |
| Ver un encargo | 3 (J · tab NPC · encargo) | 1 (clic en objetivos de la banda izquierda) | abre DIARIO en ese encargo |
| Plantar | 2 (acercarse + R, elegir semilla en ayudante) | 1–2 (semilla en barra rápida + clic) | barra rápida |
| Dormir | 2 (E cama · confirmar) | 2 (E · DORMIR en anillo) | igual, pero visible |
| Fundir mineral | 5 (E forja · HERRERÍA · FUNDIR · receta · confirmar) | 3 (E · receta · FUNDIR) | forja plana con filtros |
| Mirar el Coliseo | 2 (J · COLISEO) | 1 (clic en objetivo del torneo) | banda izquierda |
| Asignar casa a un habitante | 4 (E fuente · CASAS · casa · NPC) | 3 (E fuente · CASAS Y HABITANTES · arrastrar) | grilla + detalle |
| Ver bestiario de un enemigo | 3 (Tab · BESTIARIO · enemigo) | 1 (doble clic sobre el enemigo / su tooltip) | ficha de detalle común |

Ahorro medio: **≈ 40 %** de clics en las 11 acciones (36 → 21).

---

## 3. Recorridos clave

### 3.1 Primera hora (jugador nuevo)
- **Hoy:** Título → JUGAR → SOLO/COOP → crear personaje → pueblo con 5 botones + HUD lleno → invitación al tutorial → buscar el tablón → PREPARACIÓN → combate → resultados → aviso de puntos → Tab → ATRIBUTOS → CONFIRMAR → ÁRBOL. (~9 pantallas, aprende 5 teclas.)
- **Después:** Título → JUGAR → modo → personaje → pueblo con marco limpio (solo MENÚ) → objetivo "Ir al tablón" en la banda izquierda (clic = ruta en el minimapa) → misión → combate → resultados → el aviso de puntos abre PERSONAJE › EQUIPO con el punto resaltado. (~7 pantallas, 2 teclas: E y Esc.)

### 3.2 Bucle diario de oficios (minar → forjar → vender)
- **Hoy:** Piedra de viaje → mina → G/U en estación → volver → Tab › OFICIOS › INVENTARIO para revisar → E FORJA › HERRERÍA › FUNDIR → FORJAR → E AGROPECUARIO › VENDER › MINA → ítem → confirmar. (~15 clics, 3 paneles, 2 niveles de tabs.)
- **Después:** mina (pico en barra rápida) → INVENTARIO filtro "mina" (o tooltip) → E FORJA, filtro FUNDIR → FORJAR → E AGRO, VENDER ya filtrado por lo que llevás → ítem → VENDER. (~9 clics, 2 paneles, sin tabs anidadas.)

### 3.3 Preparar una mazmorra con amigos
- **Hoy:** P (party) → Tab › EQUIPAMIENTO → BUILD → ARMERÍA › CONSUMIBLES → E tablón → misión → PREPARACIÓN → VOTO (Y/N).
- **Después:** clic en la party (banda izquierda: ver equipo de cada amigo con tooltip) → I › EQUIPO (★ de la build en las celdas) → ARMERÍA › COMPRAR filtro consumibles → arrastrar pociones a la barra rápida → E tablón → PREPARACIÓN → VOTO. Una pestaña menos y sin ir al planificador aparte.

### 3.4 Casa y aprendices
- **Hoy:** E fuente → EDITAR PUEBLO / CASAS / HABITANTES (3 entradas apiladas) → hablar con el aprendiz en el mundo (diálogo aparte) → casa: editar con overlay; cocina y soporte de armas por separado.
- **Después:** E fuente → CASAS Y HABITANTES (grilla de casas; detalle: habitante, aprendiz, amistad, fusión) → editar casa desde el detalle de tu casa. El diálogo del aprendiz se mantiene en el mundo, pero su ficha vive en un solo lugar.

### 3.5 Coliseo
- **Hoy:** J → COLISEO (ESTADO · LLAVES · PREMIOS) → caminar al Coliseo → inscribirse en el NPC → combate → volver a J para ver la llave.
- **Después:** objetivo del torneo en la banda izquierda (clic = ESTADO) → NPC del Coliseo: INSCRIBIR · LLAVE · PREMIOS → combate → la llave se ve en el NPC o en el tooltip del objetivo.

---

## 4. Decisiones del dueño (opción recomendada primero)

1. **¿INVENTARIO separado de PERSONAJE?** (a) Sí: MENÚ con INVENTARIO propio que absorbe ALIJO y bolsas de oficio · (b) dejarlo como subtab de PERSONAJE.
2. **ATRIBUTOS:** (a) en el panel derecho de EQUIPO · (b) subtab propia.
3. **ULT:** (a) nodo especial del ÁRBOL + slot de barra rápida · (b) subtab propia en PERSONAJE.
4. **BESTIARIO y HAZAÑAS:** (a) filtro COLECCIÓN en DIARIO · (b) pestaña COLECCIÓN propia en el MENÚ · (c) quedar en PERSONAJE.
5. **FILTRO de loot:** (a) AJUSTES › JUEGO · (b) acción en INVENTARIO.
6. **ALIJO fuera del pueblo:** (a) visible pero solo lectura, transferir solo en el pueblo · (b) oculto fuera del pueblo.
7. **TALLER DE OFICIOS:** (a) fusionar en FORJA › HERRAMIENTAS y el NPC del taller abre la forja filtrada · (b) mantener panel propio.
8. **Fuente rúnica:** (a) 4 acciones en grilla, sin TABLÓN ni ENCARGOS duplicados · (b) dejar las 8.
9. **Anillo contextual [E]:** (a) sí, 2–4 acciones por objeto · (b) solo el prompt actual.
10. **Barra rápida 1–8:** (a) libre, arrastrás lo que quieras; 1 y 2 vienen con pociones por defecto · (b) fija.
11. **Coliseo:** (a) gestión en el NPC, DIARIO solo muestra estado · (b) todo en DIARIO como hoy.
12. **Teclas sueltas (B, P, L):** (a) conservarlas como atajos de lo nuevo · (b) quitarlas.
