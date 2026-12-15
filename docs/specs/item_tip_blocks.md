# Spec: Ficha de arma por bloques (editable en el Editor)

Pedido del dueño (12/12): la ficha del mouse de un arma muestra lo justo y
lo necesario, y lo que tiene explicación va **subrayado**: al pasar el
mouse por encima se lee el detalle. La forma de la ficha se edita en el
Editor, sin tocar Dart.

Complementa ui_style.md § "Tooltips cortos" y ui_minimal.md § 8.4: el
texto de cada bloque sigue a TEXTOS (resumido / completo); los bloques
deciden **qué** se ve y **en qué orden**.

## 1. Principios

1. Orden fijo que se aprende una vez: nombre → tipo → cifras → requisitos
   → separador → mods → resto.
2. El color dice qué es cada cosa (rareza, mod, elemento): sin etiquetas
   de sección como `Implícito:`, `PREFIJOS` ni `Mods 2/4`.
3. Sin línea de contadores (`Mods 2/4 · Pasiva · 3 habilidades`).
4. Una línea por mod, frase corta.
5. Lo que tiene más explicación (habilidades, elemento, peso, pasiva) va
   subrayado: el detalle aparece al pie de la ficha mientras el mouse
   está sobre la palabra.
   - El pie es fijo (v0.13.4): la explicación y la ayuda van debajo del
     cuerpo, fuera de su scroll, así que siempre se ven aunque la ficha
     no entre entera (si falta alto, scrollea el cuerpo).
   - Sin fijar la ficha se puede leer: si el mouse sale de la casilla
     hacia la ficha (cruzando la separación entre las dos), la ficha
     queda abierta y toma el mouse hasta que el puntero sale de ella;
     ahí se cierra. Las casillas que quedan debajo no la reemplazan
     mientras tanto. Un salto directo de la casilla a otra casilla la
     cambia al instante, como siempre (la ficha sigue sin capturar el
     mouse mientras está sobre su casilla).
   - Cada trozo de la palabra lleva el hover (el párrafo solo detecta el
     trozo de texto bajo el mouse, no el `<term>` que lo envuelve).
6. Todo texto pasa por i18n (`ui.inventory.tip.*`).

## 2. Bloques

| id | Qué muestra | Término subrayado |
|---|---|---|
| `header` | Nombre (título) y `Nv` del objeto | — |
| `kind` | Rareza (su color) · tipo y peso · tipo de daño; `EQUIPADA` | peso → qué cambia |
| `stats` | `ATQ 39 · MAG 12` (con tus atributos si la equipás) o la base | — |
| `requirements` | `Requiere: Nv 10 FUE 11` verde / rojo | — |
| `separator` | Línea fina | — |
| `implicit` | Mods implícitos de la base, en gris | — |
| `mods` | Un mod por línea (los fijos de un único en clave) | — |
| `element` | `Elemento Fuego` | el elemento → su efecto |
| `passive` | Pasiva del arma | `Pasiva` → nada (es el texto) |
| `skills` | Nombres de las habilidades en una línea | cada nombre → qué hace |
| `weight` | Peso y forja en una línea gris | — |
| `origin` | Oficio, afinidad y obra maestra | — |
| `flavor` | Historia del único | — |

Un bloque vacío para un arma (sin pasiva, sin elemento…) no ocupa línea.

## 3. Archivo

`assets/layouts/item_tip.tip.json`, lo lee solo `ItemTipLayoutCatalog`
(`lib/core/tip_layout/`). Sin archivo o ilegible: la ficha por defecto de
§ 4.

```json
{
  "version": 1,
  "blocks": [
    {"id": "header", "place": "main"},
    {"id": "requirements", "place": "main", "when": "unmet"},
    {"id": "flavor", "place": "detail"},
    {"id": "origin", "place": "hidden"}
  ]
}
```

- `place`: `main` (a la vista), `detail` (dentro del plegable `MÁS
  DETALLE`) o `hidden`.
- `when` (solo `requirements`): `always` o `unmet` (solo si falta algo).
- El orden del array es el orden de la ficha. Un id desconocido se ignora;
  un bloque que falta en el archivo va oculto.

## 4. Por defecto

`header`, `kind`, `stats`, `requirements` (unmet), `separator`,
`implicit`, `mods`, `element`, `passive`, `skills` a la vista; `weight`,
`origin`, `flavor` en `MÁS DETALLE`.

## 5. Editor → FICHAS

Lista de bloques a la izquierda (subir / bajar, a la vista / detalle /
oculto, y `when` de requisitos); a la derecha la ficha en vivo con armas
de ejemplo (Común, Mágico, Raro, Épico, Legendario). GUARDAR escribe el
JSON en el repo; DESCARTAR vuelve a lo guardado.

## 6. Pendiente

- Subrayar también palabras clave dentro de los mods (Quemadura,
  Congelado…).
- Llevar los bloques a las demás fichas (ecos, pilas, comparar).
