# Spec: ánimo del pueblo (v0.49.63, protocolo 121)

Decisiones del dueño (02/12/2026, preguntas 8, 9, 36–42). Reemplaza el
"descontento" de overworld_biomes.md § 10.4.

## 0. Principios

- El jugador eligió invitar a cada vecino: es su pueblo y lo maneja él.
  **Para subir de nivel el pueblo, los vecinos tienen que estar
  contentos.**
- Todo sigue siendo opcional (roles.md § 0): **solo cuenta lo que el
  grupo aceptó**. Un pedido u orden que nadie aceptó nunca baja el ánimo.
- **Solo cuentan los días jugados**: el ánimo cambia en el cambio de día
  del mundo, que solo corre con la sala abierta. Si nadie juega, nada
  baja.
- Las charlas no cuentan: los vecinos hablan entre ellos (eso es solo
  ambiente, sin efecto).

## 1. Valor y niveles

`ResidentState.mood` (JSON `md`, 0–100; sin el campo = `moodStart`, 60).
Solo para los que viven en el pueblo (`invited`).

| Nivel | Desde | Texto |
|---|---|---|
| Triste | 0 | `ui.town.mood.sad` |
| Normal | `moodNormal` 25 | `ui.town.mood.normal` |
| Contento | `moodContent` 50 | `ui.town.mood.content` |
| Feliz | `moodHappy` 75 | `ui.town.mood.happy` |

**Ánimo del pueblo** = promedio de los vecinos que viven ahí (sin
vecinos: contento, no frena nada).

## 2. Aceptar pedidos y órdenes (protocolo 121)

- Botón **ACEPTAR** en la ficha del vecino, para su **pedido de mejora**
  (§ 10.4) y para su **orden de entrega** (roles.md § 3). Acción
  `TownAction(TownOp.accept, id: vecino, n: 0 pedido / 1 orden)`, la
  valida el anfitrión. Lo acepta el grupo (es del mundo), no una persona.
- Guarda el día de aceptación: `ra` (pedido) y `oa` (orden) en
  `ResidentState`; 0 = sin aceptar. Un pedido u orden nuevo empieza sin
  aceptar.
- Plazo: `moodRequestDays` (7) para un pedido de mejora y
  `moodOrderDays` (3) para una orden, contados desde que se aceptó. La
  ficha muestra "Aceptado · quedan N días".
- Entregar una orden o cumplir un pedido sin aceptarlo sigue valiendo
  igual que antes (recompensa completa) y también sube el ánimo.

## 3. Qué lo cambia (una vez por día del mundo)

| Motivo | Cambio | Clave |
|---|---|---|
| Pedido o orden aceptado y vencido | − por día y por cada uno | `moodOverdue` 8 |
| Pedido de mejora cumplido | + | `moodRequest` 15 |
| Orden entregada | + | `moodOrder` 6 |
| Rumores: una grieta del eco abierta hace `moodEvilDays` (2) días o más y sin pelear | − por día, a todos | `moodEvil` 3 |
| Le falta lugar para su patio (solo si quiere uno) | − por día | `moodYard` 2 |
| Sin nada de lo anterior ese día | se acerca a `moodStart` | `moodDrift` 2 |

- Patio: ningún vecino quiere uno todavía (los patios no existen); la
  regla queda lista para cuando se hagan.
- Topes 0 y 100.
- Cada motivo de hoy queda en `ResidentState.why` (JSON `mw`, lista de
  claves de texto, la del último día) para mostrar **por qué** y **cómo
  mejorarlo**.

## 4. Consecuencias

### 4.1 Frena la subida del pueblo

- `TownState.tierReached` (JSON `tr` en `farmJson`): el nivel del pueblo
  ya alcanzado. El nivel que se ve y se usa (vestido, textos, eventos) es
  ese, no el que dan los puntos.
- En cada cambio de día: si los puntos dan un nivel más alto y el ánimo
  del pueblo está en **contento o más**, `tierReached` sube **un**
  nivel. Si no, se queda y la FUENTE RÚNICA dice "El pueblo no crece:
  los vecinos no están contentos" con los motivos.
- **Nunca baja**: no se pierden niveles, edificios ni vecinos.
- Partidas viejas: `tierReached` arranca en el nivel que dan los puntos
  (nadie pierde lo que tiene).

### 4.2 Menos beneficio

Triste `moodSadDays` (5) días seguidos (`ResidentState.sad`, JSON `sd`,
días seguidos en triste): su beneficio baja un nivel (`ResidentRules.tier`,
nunca debajo de la base). Reemplaza a `unhappy` (que se lee de las
partidas viejas y se descarta).

### 4.3 Aviso de que se va (fase 2, sin programar)

Triste `moodLeaveDays` (10) días seguidos: avisa que se va en la
próxima estación (unos 7 días). Si su ánimo sube de triste antes, se
queda. Si se va, su casa queda vacía y él vuelve a su bioma, con misiones
para convencerlo de volver (textos del lore del dueño, se muestran antes
de programar). **Esta fase no está en v0.49.63.**

## 5. Pantalla

- Ficha del vecino: chip con el nivel de ánimo (color de texto de la
  jerarquía, no de rareza), y en el detalle los motivos de hoy con cómo
  mejorarlos ("Aceptaste su pedido y venció: cumplilo para que mejore").
- HABITANTES: ánimo de cada uno en su casilla y el del pueblo arriba.
- FUENTE RÚNICA: ánimo del pueblo y si frena la subida.

## 6. Red y guardado

- Todo vive en `TownState` y viaja en `farmJson` (host decide).
- Protocolo 121 por `TownOp.accept`.
- Balance → Pueblo: todas las claves `mood*`.

## 7. Tests

- Sin aceptar, un pedido viejo no baja nada; aceptado y vencido, baja.
- Cumplir sube; el ánimo vuelve solo hacia 60.
- Solo cambia en días del mundo (sin día nuevo, nada).
- `tierReached` sube de a uno con ánimo contento, se frena triste y
  nunca baja; partida vieja arranca en su nivel.
- Triste 5 días: beneficio un nivel menos.
- JSON ida y vuelta; `u` viejo se ignora.
