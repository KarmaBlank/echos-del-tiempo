# Reforma de UI — sistema de diseño y recorrido del jugador

Spec unificada (aprobada). Parte A: sistema de diseño. Parte B: arquitectura de información (las 12 decisiones aprobadas con la opción recomendada). Mockups en `docs/preview/ui_reform/`; reglas visuales en `ui_visual_rules.md`.

---

# Parte A — Sistema de diseño

# Propuesta: marco de UI del mundo con el sistema de diseño que ya tenemos

Borrador para el dueño. Nada está programado. Se basa en el código de `echos-release` (rama `perf/ui-phase0`), leído sin tocarlo, y en las reglas R1–R16 de `ui_visual_rules.md`.

**Idea en una línea:** el mapa queda en el centro y ocupa el 78 % de la ventana (1128×640 de 1280×720). La UI va en tres bandas con marco: arriba 24 px, a la izquierda 150 px y abajo 52 px. Todo se arma con átomos, moléculas y organismos que **ya existen**. Solo se agregan un template, tres organismos de banda y una molécula, y ninguno copia a otro componente.

---

## 1. Lo que queda como está

| Pieza | Nivel | Archivo | Uso en el marco |
|---|---|---|---|
| `DsSpace` (xs 4, sm 8, md 16, lg 24, xl 32; ×1,5 en AMPLIO) | token | `lib/app/design/ds_tokens.dart` | Todo el aire de las bandas (xs dentro, sm entre bloques) |
| `DsColors` (superficies, bordes, foco, peligro, MP…) | token | `ds_tokens.dart` | Colores de las bandas (superficie = `panel`, borde = `panelBorder`) |
| `DsTextColor` / `DsTextRole` (title, subtitle, body, detail, key) | token | `ds_tokens.dart` | Jerarquía del texto, sin cambios de rol |
| `DsText` (title, subtitle, body, detail, meta, key, accent, heading) | token | `ds_tokens.dart` | Todos los textos de las bandas |
| `DsMetrics` (`minHeightCompact` 32, `tooltipMaxWidth`) | token | `ds_tokens.dart` | Ranuras de la barra rápida y tope de los tooltips |
| `UiTheme` / `UiSlot` (tabla por tema) | token | `lib/app/theme/ui_theme.dart` | Los tres temas se mantienen. Solo cambian los hex de la § 2 |
| `ProtoColors` | token | `lib/app/theme/proto_colors.dart` | Sin cambios |
| `VisionPalette` (hp, mp, rarezas por daltonismo) | token | `lib/app/theme/vision_palette.dart` | Relleno de las barras de vida y MP |
| `RetroType` + `RetroTextScaler` (VT323 / Press Start 2P / Atkinson, grilla de 8, `windowFactor`) | token | `lib/app/theme/retro_type.dart` | Sin cambios de familia. Hay un ajuste de rol en la § 3 |
| `RetroPanel` | átomo | `lib/app/theme/retro_panel.dart` | Marco de cada banda |
| `RetroBar` | átomo | `lib/app/theme/retro_bar.dart` | Barras de vida y MP (finas y propias) |
| `MinHitTarget` | átomo | `lib/app/theme/min_hit_target.dart` | Garantiza R14 (≥ 24×24) en cada ícono de banda |
| `DsBadge`, `DsMark`, `DsTag`, `DsChip` | átomo | `lib/app/design/ds_components.dart` | Contadores de cantidad, nivel y estado |
| `DsSpriteIcon` | átomo | `ds_sprite_icon.dart` | Glifos de herramientas (vía `SpriteCatalog`, nunca hardcodeados) |
| `DsTooltip` / `DsTooltipCard` | molécula | `ds_components.dart` | Texto completo de todo lo que se corta con "…" (R12) |
| `DsToast` | molécula | `ds_components.dart` | Avisos breves sobre el mapa (≤ 4 s, R9) |
| `DsProgress` | molécula | `ds_progress.dart` | Progreso de los objetivos |
| `DsRichText` | molécula | `ds_components.dart` | Líneas del chat y de los objetivos |
| `Minimap` | organismo | `lib/features/world/presentation/hud/minimap.dart` | Pasa entero a la banda lateral |
| `DayClock` | organismo | `hud/day_clock.dart` | Pasa entero a la banda superior |
| `DsLayoutHost` / `DsRegions` / `DsLayoutHooks` | template base | `lib/app/design/ds_layout_host.dart` | El nuevo template se apoya en él (§ 6) |
| `LayoutScreenSpec` / `LayoutValidator` / `LayoutCatalog` / overrides | infraestructura | `lib/core/layout/*` | Sin cambios de formato (§ 6) |
| `DsRegistry` + galería | herramienta | `lib/app/design/registry/`, `gallery/` | Se registran ahí las piezas nuevas |

---

## 2. Revisión de la paleta (contraste WCAG real)

Las superficies salen de `UiTheme.table`. Los colores de texto salen de `DsTextColor.table`. "Deshabilitado" es `textDisabled` = detalle con alfa 0,55 mezclado sobre cada superficie.
**AZUL** es el tema por defecto del código y el que usa la maqueta. **ALTO CONTRASTE** es el tema por defecto del jugador desde v0.8.2.

### 2.1 AZUL (panel `#121936`, fondo `#0B0E1A`, botón `#22305A`)

| Rol | Hex | Panel | Fondo | Botón | Regla | Estado |
|---|---|---|---|---|---|---|
| Título | `#FFFFFF` | 17,24 | 19,23 | 12,82 | R4 | ✅ |
| Subtítulo | `#B0BEE8` | 9,34 | 10,42 | 6,94 | R4 | ✅ |
| Cuerpo | `#E8ECFF` | 14,67 | 16,37 | 10,91 | R4 | ✅ |
| Detalle | `#A0A8C8` | 7,33 | 8,18 | 5,45 | R4 | ✅ |
| Clave | `#FF70C8` | 6,90 | 7,70 | 5,13 | R4 | ✅ |
| Deshabilitado (detalle ×0,55) | `#606886` / `#5D637A` / `#677296` | 3,14 | 3,23 | **2,70** | R5 (3:1) | ❌ sobre botón |

### 2.2 ALTO CONTRASTE (panel = fondo = botón `#000000`)

| Rol | Hex | Contraste | Regla | Estado |
|---|---|---|---|---|
| Título | `#FFFFFF` | 21,00 | R6 | ✅ |
| Subtítulo | `#B0BEE8` | 11,38 | R6 | ✅ |
| Cuerpo | `#FFFFFF` | 21,00 | R6 | ✅ |
| Detalle | `#B4B4D8` | 10,46 | R6 | ✅ |
| Clave | `#FF8AD8` | 9,88 | R6 | ✅ |
| Deshabilitado | `#636377` | **3,58** | R6 pide 7:1 | ❌ (ver nota) |

> Nota: el texto deshabilitado tiene que verse más apagado que el detalle. Si se le exige 7:1, queda casi igual al detalle (10,5). La propuesta es que en ALTO CONTRASTE pida **4,5:1** y vaya siempre con el gris de botón deshabilitado (regla de botones deshabilitados). Esta excepción queda escrita en R6.

### 2.3 Rarezas, elementos y estados (como texto: panel / botón en AZUL; negro en ALTO CONTRASTE)

| Color | Hex | Panel | Botón | AC (negro) | Estado |
|---|---|---|---|---|---|
| Físico | `#DFE6E9` | 13,66 | 10,15 | 16,63 | ✅ |
| Fuego | `#FF7B29` | 6,66 | 4,95 | 8,12 | ✅ |
| Hielo | `#74B9FF` | 8,31 | 6,18 | 10,13 | ✅ |
| Veneno | `#7BED9F` | 11,87 | 8,82 | 14,46 | ✅ |
| Sagrado | `#FFF3B0` | 15,35 | 11,41 | 18,70 | ✅ |
| Agua | `#3FA9F5` | 6,74 | 5,01 | 8,21 | ✅ |
| Electro | `#C39BFF` | 7,76 | 5,77 | 9,45 | ✅ |
| Común | `#DCDCDC` | 12,57 | 9,35 | 15,31 | ✅ |
| Mágico | `#7896FF` | 6,24 | 4,64 | 7,61 | ✅ |
| Raro | `#FFD23C` | 11,93 | 8,87 | 14,54 | ✅ |
| Épico | `#BE6EFF` | 5,64 | **4,19** | **6,86** | ❌ botón (R4) y AC (R6) |
| Legendario | `#FF8C28` | 7,42 | 5,51 | 9,03 | ✅ |
| Dorado (foco) | `#D3AC4F` | 8,03 | 5,97 | 9,78 | ✅ |
| Requisito OK | `#9CFF2E` | 13,76 | 10,23 | 16,76 | ✅ |
| Requisito falta | `#FF2E63` | 4,78 | **3,55** | **5,82** | ❌ botón y AC |
| MP (texto) | `#1E90FF` | 5,33 | **3,96** | **6,49** | ❌ botón y AC |

### 2.4 Rellenos de barra contra el fondo de barra

Son elementos gráficos (R5, 3:1). En ALTO CONTRASTE se les aplica R6 (7:1).

| Barra | Relleno | AZUL (`#222A48`) | AC (`#333333`) | Estado |
|---|---|---|---|---|
| Vida | `#2ED573` | 7,29 | **6,55** | ❌ AC |
| MP | `#1E90FF` | 4,35 | **3,90** | ❌ AC |

### 2.5 Ajustes mínimos (mismo tono, solo más claro)

| Falla | Ahora | Propuesto | Resultado |
|---|---|---|---|
| AZUL: deshabilitado sobre botón | detalle ×0,55 | color fijo `#707A9D` (`textDisabled` deja de usar alfa) | 3,03 sobre botón; más alto en panel y fondo |
| AC: deshabilitado | `#636377` | `#73738A` (con la excepción de 4,5:1) | 4,55 |
| Épico | `#BE6EFF` | `#C378FF` (AZUL) / `#BF71FF` (AC) → uno solo: **`#C378FF`** | 4,55 sobre botón / ≈ 7,6 en AC |
| Requisito falta | `#FF2E63` | AZUL `#FF648B`; AC `#FF5983` → uno solo: **`#FF648B`** | 4,55 / ≈ 7,9 |
| MP texto | `#1E90FF` | **`#389DFF`** (AZUL); en AC se usa `ice` `#B8DCFF`, que ya existe | 4,54 |
| Barra de vida AC | `#2ED573` | **`#4ADB85`** (solo en la tabla AC de `VisionPalette`) | 7,08 |
| Barra de MP AC | `#1E90FF` | **`#8CC6FF`** (solo en la tabla AC) | 7,00 |

Ningún rol cambia de tono. El test `ds_text_roles_test` (que separa los roles de los colores de elemento y rareza) sigue valiendo.

---

## 3. Tamaños de letra (alto real en px)

Datos del cálculo: `RetroTextScaler.scale` con dpr 1, VT323 por defecto y `windowFactor` (1080p ⇒ ×1,5).
- Los dos tamaños de lectura (`small` y `body`) se dibujan a `bodySize` × factor.
- Los de Press Start van a la grilla de 8 (`snap`).
- El alto que cuenta para R1 va de la ascendente a la descendente. En VT323 es ≈ 0,9 em y en Press Start 2P es 1 em (glifos de 8×8).
- Al 200 % supongo que el factor de texto se multiplica por el de ventana (×2 a 720p, ×3 a 1080p).

R1 pide ≥ 12 px a 720p y ≥ 18 px a 1080p.

| Tamaño (nominal) | Familia | 720p 100 % | 720p 200 % | 1080p 100 % | 1080p 200 % | R1 |
|---|---|---|---|---|---|---|
| `small` 10 (detalle/meta) | VT323 20 px | **18** | 36 | **27** | 54 | ✅ |
| `body` 11 (cuerpo) | VT323 20 px | **18** | 36 | **27** | 54 | ✅ |
| `label` 9 (subtítulo, botones, pestañas) | Press Start 2P | **8** | 24 | **16** | 32 | ❌ 720p y 1080p al 100 % |
| `glyph` 8,5 (símbolos) | Press Start 2P | 8 | 24 | 16 | 32 | ❌ (ícono: se mide con R5, pero también queda chico) |
| `title` 16 | Press Start 2P | 16 | 24 | 24 | 32 | ✅ |
| `heading` 24 | Press Start 2P | 24 | 32 | 32 | 40 | ✅ |
| `display` 32 | Press Start 2P | 32 | 40 | 40 | 48 | ✅ |

**Fallas:** `label` y `glyph` al 100 %. **Cambio mínimo:** en el `target` de `RetroTextScaler`, `label` y `glyph` pasan a apuntar a **14** en vez de `small` (10). Con `snap` quedan en 16 px a 720p y 24 px a 1080p, ambos ✅. Con "Títulos en la fuente de lectura" ya pasan, porque VT323 ×1,6 ≈ 16. Así la escala sigue siendo de 4 tamaños (R3): detalle 18, cuerpo 18, subtítulo 16 y título 16/24. Para no romper los anchos fijos de las bandas, el subtítulo de 16 px se usa solo en encabezados de bloque. En las bandas, las etiquetas cortas van en `DsText.detail`.

---

## 4. Lo que cambia, por nivel atómico

### 4.1 Variantes compactas (un parámetro en el MISMO componente, nunca una copia)

| Componente | Archivo | Parámetro nuevo | Qué hace |
|---|---|---|---|
| `RetroPanel` | `theme/retro_panel.dart` | `density: DsDensity.compact` | Borde de 2 px (4 en AC) y padding `DsSpace.xs`. Es el marco de las bandas |
| `RetroBar` | `theme/retro_bar.dart` | `thickness` (3 / 6 px) | Barra fina en la fila de grupo y barra propia de 6 px |
| `DsChip` | `ds_components.dart` | `DsChip.status(icon, text, tone)` | Es el átomo **StatusChip** (tiempo, oro, conexión). No es una clase nueva: es el mismo chip con ícono obligatorio (R16) |
| `DsTooltip` | `ds_components.dart` | `whenTruncated: true` | Solo aparece si el texto se cortó con "…" (R12) |
| `Minimap` | `hud/minimap.dart` | `size` según el ancho de la banda | Hoy tiene tamaño propio; pasa a tomar el de la banda |
| `DsTextColor` | `ds_tokens.dart` | sin parámetro nuevo | `textDisabled` pasa a hex fijo (§ 2.5) |

### 4.2 Piezas nuevas

| Pieza | Nivel | Contenido | Reemplaza o fusiona |
|---|---|---|---|
| **PartyRow** | molécula | Avatar 16 + nombre (`DsText.body`, "…") + nivel (`DsBadge`) + `RetroBar` fina de vida. Alto 20 px. Con 8 filas ocupa 160 px (R11) | Fusiona `CompactPlayerBox`, `_PlayerBox` y `_AwayBox` de `world_hud.dart` y el `PartyBox` del mundo. **PartyBox** sigue solo en combate y luego se evalúa si pasa a usar PartyRow |
| **QuickSlot** | molécula | `MinHitTarget` + `DsSpriteIcon` (herramienta) + número de tecla (`DsBadge`) + contador. El seleccionado lleva el borde de foco dorado | Las casillas de `ToolHud` y `potion_shortcuts` (era la "barra 1–8" que no se entendía: ahora muestra el glifo de la herramienta) |
| **WorldTopBand** | organismo | `DayClock` + StatusChips (oro, misión activa) + menú. 24 px | `_TopRowLayout`, `_MissionBar`, `save_indicator` (pasa a chip) |
| **WorldSideBand** | organismo | Lista de PartyRow ×8, `Minimap`, objetivos (`DsProgress` + `DsRichText`). 150 px | `_Objectives`, `TrackedQuestsHud`, `Minimap` flotante |
| **WorldBottomBand** | organismo | Chat de 2 líneas, barra de QuickSlot ×8 y barras propias (vida, MP y una línea de XP de 2 px). 52 px. Con VT323 de 20 px reales, 3 líneas de chat ocupan 60 px y no entran: el máximo de 3 líneas solo vale si la banda se agranda | `_MessageLog` + `chat_box` (fusionados), `ToolHud`, `potion_shortcuts`, el `_PlayerBox` propio |
| **WorldFrameLayout** | template | Rectángulo del mapa centrado más 3 regiones (top / side / bottom) sobre `DsLayoutHost`. Calcula el rectángulo del mapa y garantiza R8/R10 | El `Stack` de `Positioned` de `WorldHud` |

### 4.3 Qué queda SOBRE el mapa (R9)

Solo `DsToast` (≤ 4 s) y tooltips:
- `loot_feed`, `ActionNotice`, `_LevelUpBanner`, `unused_points_notice` y `update_notice` pasan a ser `DsToast`.
- `ToolPrompt`, `map_hover_tip` y `_CanvasLabel` son tooltips o etiquetas del mundo con contorno (R7).
- `pause_banner` y `tutorial_invite` son modales. No cuentan, porque el juego está pausado o esperando respuesta.
- `exploration_lines` y `departure_cinematic` forman parte del mundo, no son HUD.
- Se eliminan los `_Toggle` sueltos: pasan al menú de la banda superior.

### 4.4 Regla explícita

**Ningún componente nuevo dibuja algo que ya dibuje otro.**
- PartyRow usa `RetroBar` y `DsBadge`.
- Las bandas usan `RetroPanel`.
- Al mudar cada pieza se borra su versión vieja en el mismo PR (igual que la regla de migración de `editor_layout.md` § 4).
- `DsRegistry` falla si dos especificaciones apuntan al mismo widget.

---

## 5. Tests que lo hacen cumplir

| Test | Archivo propuesto | Reglas |
|---|---|---|
| El alto de cada `DsText` × {720p, 1080p} × {100 %, 200 %} es ≥ 1,67 % del alto | `test/design/type_floor_test.dart` | R1, R2 |
| Solo existen 4 tamaños en uso (`DsText.*` ⊂ escala) | `test/design/type_scale_test.dart` | R3 |
| Contraste de cada rol / rareza / elemento / barra contra cada superficie y por tema (tabla de la § 2) | `test/design/contrast_matrix_test.dart` | R4, R5, R6 |
| Etiquetas del mundo: contraste del contorno contra el peor suelo | `test/world/world_label_contrast_test.dart` | R7, R15 |
| `WorldFrameLayout` a 1280×720: área del mapa ≥ 75 %, bandas dentro de sus topes | `test/world/world_frame_layout_test.dart` | R8, R10 |
| Con el HUD completo, ningún widget que no sea `DsToast` o tooltip se cruza con el rectángulo del mapa | mismo archivo | R9 |
| 8 PartyRow entran sin scroll y el chat conserva sus 2 líneas | `test/world/party_row_test.dart` | R11 |
| Nombres largos: `TextOverflow.ellipsis` + tooltip con el texto completo | mismo archivo | R12 |
| Matriz 1280×720 / 1920×1080 × texto 100–200 % × 3 temas: sin errores de desborde | `test/world/world_bands_overflow_test.dart` | R13 |
| Todo lo clicable de las bandas mide ≥ 24×24 | `test/design/hit_target_test.dart` | R14 |
| La rareza y los estados llevan ícono o texto además del color | `test/design/no_color_only_test.dart` | R16 |
| Layout por defecto validado y migración de overrides viejos (§ 6) | `test/core/layout/world_hud_layout_test.dart` | R8–R10 |

---

## 6. Editor de layouts

### 6.1 Cómo funciona hoy (`docs/specs/editor_layout.md`, `lib/core/layout/`)

| Concepto | Dónde vive | Qué es |
|---|---|---|
| Pantalla | `LayoutScreenSpec` (código) | Id (`stash`, `inventory`, `battle`…), sus **regiones** (`LayoutRegionSpec`: eje, alineación, espaciado) y sus **slots** |
| Slot | `LayoutSlotSpec` | `id`, builder, `movable`, `hideable`, `allowedRegions`, `group`, `interactive` |
| Fijo / movible | `movable: false` | Lo atado a la lógica o a la geometría (grillas, tablero). El validador rechaza moverlo o reordenarlo: de ahí sale "Es fijo: no se puede mover" |
| Perillas | `LayoutParamSpec` | Números de presentación (mín, máx, paso). El YAML guarda solo los que pisan el defecto |
| Archivo | `assets/layouts/<pantalla>.layout.yaml` + `layout_manifest.yaml` | `version`, slots con región y orden, reglas por corte (`breakpoints`) |
| Prioridad de carga | `LayoutCatalog` | Override local (`overrides/layouts/…`, flavor admin/dev) → asset del repo → defecto en código |
| Validación | `LayoutValidator` | Un layout inválido no se guarda. Si un override inválido se carga en el juego, se ignora y se usa el siguiente |
| Render | `DsLayoutHost` | Elige el corte y arma Row/Column/Wrap. En el Editor, `DsLayoutHooks` envuelve los slots para arrastrarlos |

El log `[layout] stash: override inválido… Es fijo: no se puede mover` sale de esto. Un override local viejo movía un slot que ahora es fijo. El juego lo ignoró y usó el layout del repo. Esto es lo esperado: no rompe nada. Hay que borrar o volver a guardar ese override.

Hoy `world_hud` aparece en `layout_previews.dart` (Editor → LAYOUT, "HUD DEL MAPA") **sin** `.layout.yaml`: todavía es un árbol hecho a mano. Esta propuesta es su migración.

### 6.2 Cómo se registra el marco nuevo

`WorldFrameLayout` es un `DsLayoutFrame` de `DsLayoutHost`: no es un host nuevo. La pantalla `world_hud` declara:

| Región | Eje | Organismo que la pinta | Se puede apagar |
|---|---|---|---|
| `top` | row | WorldTopBand | Sí, con la perilla `band_top` (0/1) |
| `side` | column | WorldSideBand | Sí, con `band_side` (0/1) y `side_width` (120–200, paso 10) |
| `bottom` | row | WorldBottomBand | Sí, con `band_bottom` (0/1) |
| `overlay` | stack | Solo DsToast y tooltips | No (es del código) |

Cuando una banda se apaga, el mapa crece. El template recalcula el rectángulo y R8 se sigue cumpliendo con más margen.

| Slot | Región por defecto | `movable` | `hideable` | `allowedRegions` | Perilla de tamaño |
|---|---|---|---|---|---|
| `world.clock` | top | ✅ | ✅ | top, side | — |
| `world.status_chips` (grupo) | top | ✅ | ✅ | top, bottom | — |
| `world.menu` | top | ❌ fijo | ❌ | — | — |
| `world.party` (grupo de PartyRow) | side | ✅ | ✅ | side, bottom | `party_rows` 4–8 |
| `world.minimap` | side | ✅ | ✅ | side, top | `minimap_size` 90–150 |
| `world.objectives` | side | ✅ | ✅ | side, bottom | `objective_lines` 1–4 |
| `world.chat` | bottom | ✅ | ✅ | bottom, side | `chat_lines` 2–3 |
| `world.quickbar` (grupo de QuickSlot) | bottom | ✅ (orden) | ❌ | bottom | — |
| `world.self_bars` | bottom | ✅ | ❌ | bottom, side | — |

Las perillas de tamaño las acota el código. Con el máximo de una perilla, la banda sigue dentro de su tope (R10). El validador lo comprueba con el mismo test de la § 5.

### 6.3 Qué queda fijo

- **El rectángulo del mapa**: siempre centrado y ≥ 75 %. No es un slot.
- **La región `overlay`** y la regla de que encima del mapa solo van avisos y tooltips (R9).
- **`world.menu`**, para no perder el acceso a la pausa y los ajustes.
- **Que la barra rápida y las barras propias no se puedan ocultar**, porque juegan.
- **Los topes de cada banda** (R10) y el alto de cada PartyRow (R11).

### 6.4 Jugadores vs. Editor

Hoy los overrides solo existen en el flavor admin/dev. Para que el **jugador** mueva, oculte o achique piezas, se propone usar el **mismo** `LayoutDoc` y el mismo validador. Se guardaría en los ajustes del jugador (`GameSettings.layoutOverrides['world_hud']`) con prioridad jugador → override del Editor → repo → código. No se crea otro formato ni otra pantalla. El modo "Mover HUD" reutiliza `DsLayoutHooks`, igual que el Editor.

### 6.5 Migración de layouts guardados

- `world_hud.layout.yaml` nace en `version: 2`, y su defecto reproduce la propuesta.
- Los overrides viejos de otras pantallas no se tocan.
- Si existe algún override de `world_hud` `version: 1` (de pruebas del Editor), `LayoutCatalog` le aplica una tabla de renombres (ids viejos → `world.*`) y descarta los que ya no existen. Si después sigue sin validar, se ignora con el mismo aviso de hoy. No hay pérdida silenciosa: el Editor muestra "override migrado" o "descartado".
- La posición absoluta que hoy guardan las piezas flotantes del HUD no se migra. Pasan a su banda por defecto.

---

## 7. Implementación del marco (parte 5)

- **Template** `WorldFrameLayout` (`app/design/ds_world_frame.dart`): `WorldFrameGeometry` calcula el rectángulo del mapa y de cada banda con la escala de la UI (`RetroType.factorOf`). Cada banda crece con la escala pero nunca pasa su tope (R10), así que el mapa siempre queda ≥ 75 % (R8) con cualquier tamaño de texto.
- **Pantalla `world_hud`** (`hud/world_hud_layout.dart`): `WorldHudLayout.spec` (v2) con las regiones, los slots y las perillas de § 6.2, y `WorldHudFrame`, que arma cada banda como `RetroPanel(density: compact, edge: …)` (borde solo del lado del mapa). En una banda horizontal la primera pieza va al principio y el resto al final; el chat toma lo que sobra. Toda pieza se achica (`FittedBox`) antes que desbordar (R13).
- **El mapa en su rectángulo**: `WorldScreen` pone el `GameWidget` y todas las capas de puntero (clic, rueda, herramienta, pesca, edición) dentro de `Positioned.fromRect(mapRect)`. Las posiciones locales son las del lienzo, así que `tileAtScreen` y `worldToScreen` no cambian. Batalla, resultado, la Travesía y los editores de pueblo y casa usan la ventana entera: ahí `TownEditOverlay.sideWidth` / `dockWidth`, `TownStripCards` y `MapGame` siguen midiendo la ventana como antes.
- **Organismos**: `HudMenu`, `HudStatus` (`DsChip.status`), `HudClock`, `HudParty` (`PartyRow`), `HudMinimap`, `HudObjectives`, `HudChat` (`ChatBox.band`), `HudQuickbar` (`QuickSlot`: pociones 1 y 2, Llama L y las manos de la herramienta) y `HudSelfBars`; encima del mapa, `HudNotices` (avisos ≤ 4 s, el cartel `[E]`, la votación y la invitación).
- **Rendimiento**: cada pieza es un `HudPiece` que escucha al controlador y se arma solo si cambia su clave (lo que muestra). `WorldScreen` arma `WorldHud` una vez. Con 8 jugadores caminando (`eight_player_hud_perf_test`): antes `WorldHud` 1,00 por tick; ahora `WorldHud` 0,00, cada banda ≤ 0,05 y `PartyRow` 0,00. Solo el minimapa y los avisos siguen al jugador cada tick.
- **Botones de banda**: `DsButtonSize.band` (una línea de texto, 4 × 1 px de aire) para la banda de 24 px.
- **Objetivos**: una línea cada uno, cortada con "…" y el texto entero en su tooltip (`DsTruncatedText`); doble clic abre el DIARIO, en ese encargo si es uno seguido (`SessionController.openQuest`).
- **Banda izquierda (v0.49.90)**: el minimapa es cuadrado y ocupa todo el ancho de la banda (la perilla `minimap_size` solo vale sin ancho acotado); arriba, el nombre del lugar sobre el mapa (`mapPlaceTitle`, el mismo del mapa grande); zoom `+` y `−` chicos en la esquina superior derecha, encima del mapa; abajo a la izquierda la etiqueta `M mapa` (`DsChip`). El botón grande `MAPA [M]` se fue: clic en el minimapa abre el mapa. El DIARIO es un seguidor de encargos sin caja: encabezado `DIARIO` con la tecla `J`, y por encargo su título (rol título) y sus pasos debajo (juntar con el avance, entregar); lo hecho en gris tachado. Hasta 3 encargos y después `+N más`. Sin encargos: una sola línea, "Ningún encargo seguido. Abrí el diario con J y marcá uno."
- **Grupo**: sin cajas desplegadas; H agrega la barra de maná a cada fila y el detalle (clase, arma, vida, maná, XP y oro) va en el tooltip de la fila. Con más miembros que `party_rows`, el último renglón es `+N más` con sus nombres.
- **Migración**: `LayoutScreenSpec.version` y `renames`; `LayoutCatalog` migra un archivo de versión vieja antes de validarlo y deja en el log "migrado" con lo descartado. Si después no valida, se ignora con el aviso de siempre.

---

# Parte B — Recorrido del jugador (UX journey)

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
| PERSONAJE › ULT | subpestaña ULT de ÁRBOL (CLASE \| ULT, insignia NUEVO) + slot en barra rápida | FUSIONA |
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
