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
