# Spec: tajo en el campo y emboscada (v0.49.63, protocolo 121)

Decisiones del dueño (02/12/2026, preguntas 2–6). Reemplaza la
iniciativa por dirección de paso de combat.md § "Iniciativa del
encuentro".

## 1. El tajo

- Un corte corto delante del personaje, **fuera de combate**. Solo en
  mazmorras y biomas salvajes (modo `field` con misión); nunca en el
  pueblo ni en las minas.
- Alcance: `EncounterRules.slashRange` (30 px) + el radio de contacto
  del enemigo (14, jefe 26). Arco: 70° a cada lado de hacia donde mira
  (`slashCos` 0.34). Un enemigo que ya lo está tocando cuenta siempre.
- Acción `SlashAction(fx, fy)` (JSON `{'t':'slash','x','y'}`): el
  cliente manda hacia dónde mira; el anfitrión valida el golpe con las
  posiciones que tiene y elige el enemigo más cercano dentro del arco.
- **Errar no cuesta nada**: sin penalidad, sin pausa. Entre dos tajos
  hay `slashCooldownMs` (450 ms desde v0.49.68) para que no sea spam.

## 2. Quién empieza

- **Tajo que pega = PRIMER GOLPE**: el que tajeó actúa primero en la
  ronda 1; después todos por agilidad.
- **Cualquier otro contacto = EMBOSCADA** (tocar sin tajear, que te
  alcancen de atrás, quedarse quieto): el **enemigo más fuerte** abre
  (`EncounterRules.strongest`: jefe, si no élite, si no el de más
  `vida máx × máx(ataque, magia)`), después todos por agilidad.
- Desde la ronda 2 el orden es el normal.
- En los modos agrupados (por fases, por bando) el más fuerte pasa al
  frente de la lista de enemigos para abrir.
- Cooperativo: los jugadores cercanos entran como hoy; el que tajeó va
  primero.
- Jefes que se pelean desde una sala o una ofrenda siguen siendo primer
  golpe.

## 3. Cliente

- Botón de acción (E / Espacio / clic izquierdo): si hay algo usable
  delante (sello, ofrenda, punto de interés, escalera) hace eso. Si no,
  **tajea**, y el cartel dice `ui.world.prompt.attack` ("[E / clic]
  Atacar").
- El corte se dibuja al instante en el cliente (arco claro que barre y
  se desvanece en `slashDrawMs`, 200 ms); el personaje no se frena.

## 3.1 Feedback (v0.49.68)

- **Barrita de recarga:** fina, arriba del personaje, se llena mientras
  dura `slashCooldownMs` y desaparece cuando el tajo está listo.
- **Golpe que conecta:** el cliente mira si el tajo alcanza a un enemigo
  visible (`EncounterRules.slashHits`, la misma regla del anfitrión) y
  dibuja un destello blanco con chispas sobre él durante 260 ms. El
  anfitrión confirma empezando la pelea.
- **Cartel al empezar la pelea:** ¡PRIMER GOLPE! en dorado o
  ¡EMBOSCADA! en rojo, grande sobre la arena; aparece, se queda y se
  desvanece en 1,8 s. No sale en duelos ni cuando la pelea abre con el
  texto de jefe o élite.

## 4. Tests

- `slashHits`: delante y en alcance pega; atrás o lejos no; tocando
  pega siempre.
- Emboscada en los 4 modos de turno: abre el enemigo más fuerte.
- `strongest`: jefe > élite > vida × ataque.
