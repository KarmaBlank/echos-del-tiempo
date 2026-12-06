# Reglas visuales de la UI (borrador para docs/specs/ui_visual_rules.md)

Fuentes:
- Xbox Accessibility Guidelines 101 (texto) y 102 (contraste)
- gameaccessibilityguidelines.com, contraste y tamaño de texto

Lo que no tiene norma pública lo fijamos nosotros. Esos puntos están marcados como **(propio)**.

## 1. Tamaño de texto
- **R1. Tamaño mínimo:** el texto del cuerpo mide al menos **18 px de alto en 1080p** en PC; es la norma XAG 101 para PC. El alto se mide de la punta de las ascendentes al fondo de las descendentes. En proporción da ≥ 1,67 % del alto de la ventana: 12 px en 720p y 24 px en 1440p.
- **R2. Escala de texto:** la opción de tamaño de texto escala hasta el **200 %**, y los íconos y glifos escalan junto con el texto. Nada se rompe con la escala al máximo.
- **R3. Escala tipográfica (propio):** se usan solo 4 tamaños: apagado/pequeño, cuerpo, subtítulo y título. Ningún tamaño queda fuera de la escala.

## 2. Contraste
- **R4. Texto normal:** contraste **4,5:1** como mínimo.
- **R5. Texto grande y deshabilitado:** texto grande (≥ 2× el mínimo), íconos importantes y elementos deshabilitados piden **3:1**.
- **R6. Alto contraste:** en el modo alto contraste, todo pide **7:1**.
- **R7. Texto sobre el mapa:** el texto encima del mapa lleva fondo sólido o contorno. El contraste se mide contra el peor fondo posible, no contra el promedio.

## 3. Espacio en pantalla (propio)
- **R8. Área del juego:** el mapa ocupa **≥ 75 %** del área de la ventana en 16:9.
- **R9. Nada tapa el mapa:** solo pueden ir encima los avisos breves (≤ 4 s) y los tooltips.
- **R10. Tope de las bandas:** arriba ≤ 4 % del alto, abajo ≤ 8 % del alto y una sola banda lateral ≤ 12 % del ancho.
- **R11. Ocho jugadores:** con 8 jugadores la lista del grupo entra completa, sin scroll y sin quitarle espacio al chat.

## 4. Legibilidad
- **R12. Texto que no cabe:** ningún texto se corta sin "…". Todo lo que se corta muestra el texto completo en su tooltip.
- **R13. Sin desbordes:** no se permite ningún desborde de layout, como las franjas amarillas y negras de Flutter.
- **R14. Objetivos clicables (propio):** miden ≥ 24×24 px en 720p.
- **R15. Objetos en el suelo (propio):** llevan un contorno oscuro de 1 px y un brillo de rareza visible incluso en los comunes. Se miden con contraste ≥ 3:1 contra cada suelo (pasto, piedra, mina, cueva).
- **R16. Información sin color (propio):** la información nunca depende solo del color. La rareza, por ejemplo, va también con un ícono o un texto.

## 5. Pruebas automáticas
Cada regla tiene su prueba, en `test/ui_rules/`.

| Prueba | Qué hace | Reglas |
|---|---|---|
| `text_size_test` | Monta el HUD, el inventario, PERSONAJE y el combate en 720p, 1080p y 1440p con escala de texto de 100, 150 y 200 %. Recorre cada `RenderParagraph` y falla si alguno queda por debajo del mínimo. | R1–R3 |
| `contrast_test` | Calcula el contraste de cada par texto/fondo de los tokens del sistema de diseño y de los colores de rareza y elemento. Falla por debajo de 4,5:1, 3:1 o 7:1, según corresponda. | R4–R6 |
| `hud_budget_test` | Monta el mundo con 8 jugadores en 16:9 y 16:10. Mide el rectángulo del mapa y verifica que ningún rectángulo del HUD lo intersecte. | R8–R11 |
| `overflow_test` | Monta las mismas pantallas con nombres largos y textos en todos los idiomas. Falla si aparece cualquier desborde, o un texto recortado sin "…" o sin tooltip. | R12–R13 |
| `hit_target_test` | Recorre los botones y celdas, y falla si alguno mide menos de 24×24 px. | R14 |
| `ground_item_contrast_test` | Pinta cada objeto del suelo sobre cada tipo de suelo y mide el contraste del contorno. | R15 |
| Capturas de referencia | Imágenes de cada pantalla en 720p con 1 y con 8 jugadores, para comparar a ojo entre versiones. Se guardan en `docs/preview/ui/`. | todas |

Estas pruebas corren con la suite completa: una versión que rompa una regla no se publica.
