# Spec: Invocador (Maga) — v0.8.1

Pedido del dueño: "una línea de Invocador para el mago, y tomos con
habilidades de invocador, máximo 4 invocaciones; que sea divertido".

Código: `lib/game_engine/data/summoner_catalog.dart` (datos),
`lib/game_engine/rules/summon_rules.dart` (escalado),
`lib/game_engine/rules/battle_engine_summons.dart` (motor, `part` de
`battle_engine.dart`), `lib/features/combat/domain/summon_text.dart`
(textos), `lib/features/combat/presentation/scene/summon_sprite.dart`,
`summons_row.dart`, `lib/features/characters/presentation/grimoire_section.dart`.
Tests: `test/game_engine/summoner_test.dart`,
`test/features/combat/summons_ui_test.dart`.

## 1. Qué es una invocación

Un `Combatant` en `BattleState.summons` (no en `party`), con
`summonOwner` (id del jugador), `summonKind`, `summonTurns` y
`summonKills`. Tiene su turno en la línea de tiempo (como un enemigo,
el host lo hace actuar con `BattleEngine.enemyTurn`) y una IA por tipo.
No cuenta para ganar ni perder; si su invocador cae, se desvanece en su
turno. Familias: no tiene ("invocación").

## 2. Números

| | Valor |
|---|---|
| Máximo activas por invocador | **4** (Legión: 6); al pasarse se va la más vieja |
| Duración | **4** turnos propios (+2 Pacto Duradero, +1 afijo del Pacto / implícito; Pacto Eterno: hasta caer) |
| Vida | (MAG × 2.2 + nivel × 6 + 15% de la vida máx. del invocador) × mult. de vida × escala (`kSummonHpPerMagic`; antes de v0.49.79, × 1.5) |
| Defensa | 50% de la del invocador (`kSummonInheritDefense`): baja los golpes enemigos que se llevan y el daño de los duelistas |
| Poder (daño base) | MAG × mult. de daño × escala × (1 + % afijo + % elementales) |
| Bonos heredados | cada golpe × (1 + 50% de los bonos de daño del invocador: pasivas de daño, buffs como Coro de Ecos, Aura y, si reacciona, bono de reacción) (`kSummonInheritDamage`) |
| Velocidad | la del invocador × mult. de velocidad |
| Crítico | 5% + crítico del invocador × herencia (Herencia Arcana 30%) |
| Escala | 1 + rareza del tomo (Mágico 5%, Raro 10%, Épico 15%, Legendario 25%) + forja Poder 4%/nivel + nodos de stats; × 0.8 con Legión |
| Festín Arcano | +10% de daño por enemigo que mató (tope +50%) |

| Invocación | Elemento / estado | Vida | Daño | Vel. | IA |
|---|---|---|---|---|---|
| Elemental de Fuego | Fuego, Quemadura 2 | 0.8 | 0.9 | 1.0 | pega (prefiere al que reacciona con su elemento, si no al que no tiene su estado, si no al más herido) |
| Elemental de Agua | Agua, Mojado | 0.9 | 0.7 | 1.0 | ídem |
| Elemental de Electro | Electro, Cargado | 0.7 | 0.8 | 1.2 | ídem |
| Elemental de Hielo | Hielo, Congelación 1 | 0.9 | 0.7 | 0.9 | ídem |
| Gólem | Físico | 2.2 | 0.5 | 0.8 | escudo MAG × 0.8 (2 turnos) al aliado más herido + golpe; atrae 50% de los golpes enemigos de un objetivo (× 0.6 de daño) |
| Espíritu | Sagrado | 0.8 | 0.4 | 1.1 | cura MAG × 0.9 al más herido si está bajo 80%; si no, Marca +12% daño recibido (2 turnos) + golpe |

Sin Gólem, cada invocación atrae un golpe enemigo de un objetivo con
12% (tope 40%). Los ataques en área no las tocan. Desde v0.49.79 pasa
lo mismo en duelos: el ataque normal o la habilidad física/mágica de un
objetivo del duelista rival puede ir a una invocación del otro (log
`summon_draws`); si la habilidad no se puede usar sobre la invocación,
sigue al duelista. Una invocación vencida por un golpe se va (con
Ofrenda Volátil explota). Sus golpes usan
`_damageEnemy` con su elemento: detonan reacciones como cualquier golpe;
el estado lo aplican a nombre del invocador (cuenta para quién preparó
la reacción).

## 3. Habilidades (todas `SkillKind.support`, entrega `caster`)

| Id | Nombre | MP | Efecto |
|---|---|---|---|
| `invFuego` `invAgua` `invElectro` `invHielo` | Invocar Elemental de … | 6 | invoca uno |
| `invGolem` | Invocar Gólem | 8 | |
| `invEspiritu` | Invocar Espíritu | 7 | |
| `sacrificio` | Sacrificio | 4 | la más vieja detona su elemento: MAG × 1.6 a todos (reacciones sí); Sacrificio Ritual deja además su estado |
| `enjambre` | Llamado del Enjambre | 14 | 2 elementales al azar |
| `comandar` | Comandar | 5 | todas actúan ya (no gastan turnos) |

Entrega `SkillDelivery.caster`: por fusión solo las reciben báculo,
varita y tomo ("Solo armas de lanzador").

## 4. Tomos y ULT de arma

| Base | Nv | Habilidades | Implícito | ULT |
|---|---|---|---|---|
| Tomo del Invocador `tomo_invocador` | 6 | Fuego, Gólem, Sacrificio | +6% daño de invocaciones | la del tomo |
| Grimorio de las Mareas Vivas `grimorio_mareas_vivas` | 18 | Agua, Hielo, Comandar | +10% | la del tomo |
| Códice del Enjambre `codice_enjambre` | 30 | Electro, Enjambre, Sacrificio | +1 turno | **Marea de Espíritus** |
| Tomo del Pacto `tomo_pacto` | 36 | Fuego, Hielo, Sacrificio | +1 turno | **Avatar del Pacto** |
| Libro de los Cuatro `libro_cuatro` | 44 | Espíritu, Enjambre, Comandar | +15% | **Portal de los Cuatro** |

ULT propias (`kSummonerUltimates`, ids estables `ult_portal`,
`ult_avatar`, `ult_marea`; `kWeaponUltOf` base → ULT; `weaponBaseUlt`
para la UI). La ascensión sigue mandando sobre la ULT del arma, como
siempre.

- **Portal de los Cuatro**: invoca los 4 elementales (reemplazando a los
  más viejos), atacan ya × 1.5; al terminar cada uno detona MAG × 0.8 de
  su elemento en todos.
- **Avatar del Pacto**: consume tus invocaciones; por 3 turnos +15% de
  daño por cada una y sus estados en cada golpe tuyo.
- **Marea de Espíritus**: Gólem + 2 Espíritus, escudo 15% de tu vida
  máx. a todo el grupo (2 turnos) y tus invocaciones se llevan los
  próximos 2 golpes enemigos.

Afijos de tomo (loot.md § 9): **Evocador** (prefijo, +3–25% daño de
invocaciones, `ModStat.summonDamage`) y **del Pacto** (sufijo, +1 turno,
nivel 20+, `ModStat.summonTurns`).

## 5. Árbol: cluster Invocador (Maga)

13 nodos nuevos en el hueco entre Alquimia y el puente Galvánica (entra
por `galvanica_a1`). Ids nuevos `invocador_*`; v5/v6 sin cambios. Cada
nodo tiene su mecánica (`ProcEffectKind.summon`, la lee solo el motor de
invocaciones vía `kSummonerModOf`).

| Nodo | Tipo | Efecto |
|---|---|---|
| `invocador_s1` Vínculo / `invocador_s6` Conjuro Amplio | chico | +10% vida y daño |
| `invocador_s2` Chispa Elemental | chico | elementales +8% daño |
| `invocador_s4` Piedra Viva | chico | escudo del Gólem +15% |
| `invocador_n1` Herencia Arcana | notable | heredan 30% de tu crítico |
| `invocador_na` Ofrenda Volátil | notable | al morir o sacrificarse explotan: MAG × 0.8 de su elemento a todos |
| `invocador_nr` Sacrificio Ritual | notable | Sacrificio deja el estado en todos |
| `invocador_nb` Llamado Resonante | notable | invocar da +10 ULT |
| `invocador_nk` Festín Arcano | notable | +10% daño por muerte (tope 50%) |
| `invocador_nc` Pacto Duradero | notable | +2 turnos |
| `invocador_nd` Coro de Ecos | notable | +5% de daño propio por invocación activa |
| `invocador_kl` Legión | keystone | máx. 6, −20% stats |
| `invocador_kp` Pacto Eterno | keystone | duran hasta caer; −2,5% de tu vida máx. por invocación al empezar tu turno (nunca menos de 1) |

Legión y Pacto Eterno se excluyen. Total del árbol: 597 nodos (613 con
el recorrido de § 9).

## 6. Red

Aditivo: batalla `sum` (lista de combatientes), combatiente `smO` `smK`
`smT` `smN`. `kProtocolVersion` = **10** (v0.8.1 no juega en red con
v0.8.0).

## 7. UI

- Escena: sprites procedurales chicos delante del invocador, color del
  elemento (tokens `ProtoColors`), barra de vida y turnos (`∞` con Pacto).
- Tarjeta del grupo: fila compacta (vida · turnos) con tooltip.
- Tooltip de las habilidades: qué hace, stats con tus números y el tope.
- Tooltip del tomo: bonos a las invocaciones (desde v0.20.15 ya no
  muestra la ULT: conseguir el tomo la enseña al repertorio y se elige en
  PERSONAJE → ULT, ultimates_v2.md § 2.1).
- **GRIMORIO** (ATRIBUTOS): las que tenés (stats con tu equipo, de qué
  arma salen, trasladadas) y las que no, con "Se obtiene con: …".

## 8. Balance (v0.49.79)

Medido con `test/game_engine/summoner_balance_test.dart` (tag `perf`):
la plantilla `mag_invocador` contra las otras 20 plantillas en duelos
de `duel_lab.dart` (luchador que prueba cada acción en una copia),
200 duelos por par y nivel, lados alternados. Cada Maga se compara
contra todas las demás (sin sí misma ni el Invocador). No juega como una
persona: sirve para encontrar problemas grandes.

| Duelo (victorias) | Nv 30 antes | Nv 30 después | Nv 50 antes | Nv 50 después |
|---|---|---|---|---|
| `mag_invocador` | 72,6% | 59,9% | 66,8% | 51,6% |
| `mag_brasa` | 38,5% | 38,4% | 50,7% | 51,5% |
| `mag_cronos` | 71,7% | 64,0% | 60,8% | 51,3% |
| `mag_galvanica` | 56,2% | 56,3% | 57,5% | 58,4% |
| `mag_hielo_forja` | 65,0% | 65,2% | 64,7% | 65,6% |
| `mag_grupo` | 41,1% | 41,1% | 37,4% | 37,4% |
| Promedio de las otras Magas | 54,5% | 53,0% | 54,2% | 52,8% |

| Daño por turno propio contra 3 enemigos (proxy JcE, 20 semillas × 10 turnos) | Nv 30 antes | Nv 30 después | Nv 50 antes | Nv 50 después |
|---|---|---|---|---|
| `mag_invocador` | 88 | 116 | 111 | 120 |
| otras Magas (rango) | 55–109 | 55–109 | 31–224 | 31–224 |

- **Antes**, en duelo el Invocador era la Maga más fuerte: las
  invocaciones del rival no se podían golpear y los elementales
  encadenaban sus estados (Congelación, Mojado, Cargado) sobre el
  duelista. En JcE iba bien en daño, pero sus invocaciones no heredaban
  ningún bono del invocador y morían rápido.
- **Cambios en JcE y duelo:** vida MAG × 2.2 (antes 1.5), defensa 50%
  del invocador, golpes con 50% de los bonos de daño del invocador,
  Vínculo y Conjuro Amplio +10% (antes 6%), Legión −20% (antes 30%),
  Pacto Eterno 2,5% (antes 5%).
- **Solo en duelo:** las invocaciones pueden llevarse el golpe de un
  objetivo del rival (§ 2), su daño al duelista rival (golpes,
  Sacrificio y explosiones) es × 0.4 (`kSummonDuelDamage`; desde v0.49.81
  algunos tomos tienen la suya, § 9.6), su estado
  entra con 10% (`kSummonDuelStatusChance`), el escudo del Gólem al
  duelista es × 0.5 (`kSummonDuelShield`) y su daño recibido usa la
  escala de daño del duelo.
- **Resultado:** en Nv 50 queda en el promedio (−1,2 puntos); en Nv 30,
  +6,9 puntos (un poco fuera de ±5), pero detrás de Cronomante y Escarcha
  y forja. Ya no es la mejor Maga en ningún nivel.
- El `duel_lab` sortea la base del arma entre los dos tomos de mayor
  nivel: el Cronomante a veces lleva un tomo de invocador, por eso su
  fila también cambia. Las plantillas sin tomo de invocador no cambian.
- Pendiente: el tope de 15 pasivas en duelo (`maxPassives`) corta el
  cluster; no se tocó.

## 9. Recorrido desde nivel 1 (v0.49.80)

Pedido del dueño: que la Maga pueda jugar de Invocador desde el nivel 1,
con una línea clara de daño, de apoyo o mixta, combinable con el resto
del árbol y las habilidades de arma. Sigue siendo opcional.

### 9.1 Grimorio de Aprendiz

`grimorio_aprendiz` (`kSummonerStarterWeapon`): tomo tier 0, nivel 1,
precio 0, 4.ª base de la Maga al crear el personaje (weapon_start.md §
1; `GameCatalog.starterIds` lo toma solo por ser tier 0). Habilidades
Invocar Elemental de Fuego (daño) e Invocar Gólem (apoyo). MAG base 3 +
ESP × 0,6 (un poco debajo del Tomo de Aprendiz, 5 + 0,8: las
invocaciones ya suman acciones). El arte sale del tipo `tomo`. El Tomo
de Aprendiz no cambia.

Tienda: todos los tomos de § 4 tienen precio > 0 y ya se venden (la
tienda lista cualquier base con precio > 0), así que quien empezó con
otra arma puede cambiarse a su nivel. No hizo falta tocarla.

### 9.2 Recorrido en el árbol

16 notables nuevos en la ruta `invocador` (`kSummonerJourneyNodes`,
`kSummonerJourneyLinks`). `invocador_e1` cuelga del inicio de la Maga;
el resto está en el hueco entre Prisma, Runas y Alquimia (una arista
larga une `e1` con `h1`). Son notables para que el árbol v7 no los
fusione: el costo en puntos es exacto. Los hitos de nivel 5 y 10 son
pares excluyentes (`kSummonerJourneyExclusions`, como Legión/Pacto
Eterno), no hitos de keystone: los hitos 10/20 de keystone de clase
siguen igual. Nivel mínimo = puntos + 1.

| Nivel | Nodo | Efecto |
|---|---|---|
| 1 | Grimorio de Aprendiz | Fuego + Gólem |
| 2 | `invocador_e1` Llamado del Aprendiz | invocaciones +5% vida y daño |
| 3–4 | `invocador_h1`, `h2` Lazo de Eco | +1% vida y daño cada uno |
| 5 (elegí uno) | `invocador_v1` **Vínculo de Batalla** | elementales +15% de daño |
| | `invocador_v2` **Vínculo Protector** | escudo del Gólem +25% (`kGolemGuardShield`); al irse (vencido, sacrificado o al terminar) cura MAG × 0,5 a tu grupo |
| 6–9 | `invocador_j1`–`j4` Lazo de Eco | +1% cada uno |
| 10 (elegí uno) | `invocador_sp` **Senda del Espíritu** | aprendés Invocar Espíritu con cualquier arma |
| | `invocador_sc` **Senda del Sacrificio** | aprendés Sacrificio con cualquier arma |
| 11–14 | `invocador_k1`–`k4` Lazo de Eco | +1% cada uno |
| 15 | `invocador_rs` **Resonancia Elemental** | con dos elementales tuyos de distinto elemento activos, cada golpe de uno tiene 35% de dejar antes 1 del estado del otro y detonar la reacción (tabla de reacciones de siempre); en duelos × 0,25 (`kResonanceDuelChance`) |
| 16+ | cluster de § 5 | por Galvánica, como siempre |

- **Sendas**: dar habilidades por nodo no existía. Implementación mínima:
  `SummonMod.grantSkill` + `kSummonerNodeSkill` (mecánica → habilidad);
  el motor las agrega al combatiente después de las del arma
  (`_playerCombatant`) y el GRIMORIO las cuenta como tuyas. No pasan por
  fusión ni ocupan ranuras del arma.
- Pares con reacción entre elementales: Agua→Electro (Electrocución),
  Agua→Hielo (Congelación Súbita), Hielo→Fuego (Derretir), Electro→Agua
  (Cortocircuito). Fuego + Gólem del Grimorio no resuena.
- Todo es opcional y se combina con cualquier otra rama.
- Es del Mundo: las recompensas de la Travesía no ofrecen estos nodos
  (`RewardOfferRules.candidates`), así la Paradoja no cambia.

### 9.3 Plantillas

| Plantilla | Recorrido | Después |
|---|---|---|
| `mag_invocador` (mixto) | e1 → Vínculo de Batalla → Senda del Espíritu → Resonancia | cluster (Herencia, Llamado, Festín, Pacto Eterno) |
| `mag_invocador_dano` | e1 → Vínculo de Batalla → Senda del Sacrificio → Resonancia | Ofrenda Volátil, Coro de Ecos, Legión |
| `mag_invocador_soporte` | e1 → Vínculo Protector → Senda del Espíritu → Resonancia | Sacrificio Ritual, Piedra Viva, Pacto Eterno |

Las tres empiezan con el Grimorio de Aprendiz (el `duel_lab` lo usa
mientras no tienen un tomo de invocador a su nivel).

### 9.4 Simulación

`summoner_balance_test.dart` (tag `perf`): las 3 plantillas contra todas
las demás menos los Invocadores, 100 duelos por par y nivel (`SUMMONER_SIM_N`,
niveles con `SUMMONER_SIM_LEVELS`), y el proxy JcE: daño por turno
propio contra 3 enemigos y turnos propios que aguanta sin curarse (de 20).
"Antes" = `mag_invocador` de v0.49.79 (40 duelos por par); "después" =
v0.49.80 (100). Entre paréntesis, la diferencia con el promedio de las
otras Magas.

| Duelo | Nv 1 | Nv 5 | Nv 10 | Nv 20 | Nv 30 | Nv 50 |
|---|---|---|---|---|---|---|
| `mag_invocador` antes | 87,8% (+1,1) | 68,4% (−7,4) | 84,4% (+16,6) | 81,9% (+20,7) | 57,6% (+4,0) | 48,0% (−5,6) |
| `mag_invocador` después | 81,9% (−4,8) | 85,5% (+8,6) | 84,2% (+16,4) | 82,5% (+20,5) | 54,1% (+1,0) | 51,2% (−2,2) |
| `mag_invocador_dano` | 81,9% (−4,8) | 85,5% (+8,6) | 84,2% (+16,4) | 82,5% (+20,5) | 54,1% (+1,0) | 51,2% (−2,2) |
| `mag_invocador_soporte` | 81,9% (−4,8) | 85,5% (+8,6) | 84,4% (+16,6) | 82,2% (+20,2) | 53,3% (+0,1) | 49,8% (−3,6) |
| Promedio otras Magas | 86,7% | 77,0% | 67,8% | 62,0% | 53,1% | 53,4% |
| Mejor otra Maga | 99,3% | 87,6% | 77,8% | 69,1% | 64,8% | 66,9% |

| Daño/turno · turnos aguantados | Nv 1 | Nv 5 | Nv 10 | Nv 20 | Nv 30 | Nv 50 |
|---|---|---|---|---|---|---|
| `mag_invocador` antes | 28 · 5,8 | 46 · 7,5 | 32 · 2,0 | 41 · 2,0 | 116 · 2,8 | 120 · 2,3 |
| `mag_invocador` después | 42 · 4,7 | 89 · 6,0 | 36 · 2,1 | 46 · 2,5 | 160 · 3,3 | 188 · 2,9 |
| `mag_invocador_dano` | 42 · 4,7 | 89 · 6,0 | 36 · 2,1 | 46 · 2,5 | 160 · 3,3 | 125 · 2,1 |
| `mag_invocador_soporte` | 42 · 4,7 | 81 · 6,0 | 38 · 2,1 | 40 · 2,0 | 106 · 2,6 | 137 · 2,5 |
| otras Magas (rango) | 28–36 · 3,4–5,8 | 46–60 · 4,0–7,5 | 32–68 · 3,0–4,4 | 50–93 · 3,5–5,2 | 55–109 · 2,6–20 | 31–224 · 1,0–20 |

Primera pasada (sin ajustar): Grimorio con MAG 5 + 0,8, Lazos de Eco
+2,5% y Resonancia 100%: daño JcE 52 (Nv 1), 116 (Nv 5), 233 (Nv 30) y
239 (Nv 50), la mejor Maga en todos esos niveles. Ajustes: Grimorio 3 +
0,6, Lazos +1%, Resonancia 35%.

- **Duelos Nv 1, 30 y 50: dentro de ±5.** Nunca es la Maga más fuerte en
  esos niveles.
- **Duelos Nv 5–20: fuera de ±5 (+8,6 a +20,5)**, igual que antes de este
  cambio en 10 y 20. No viene de las invocaciones: con su daño al
  duelista en 0 (`kSummonDuelDamage = 0`), sin desvío de golpes, con la
  mitad de vida o con el escudo del Gólem al 20% el resultado no se
  mueve. En los duelos del laboratorio el Invocador casi no invoca: su
  luchador elige en cada turno la acción que más suma en el momento, y
  con pocas habilidades de arma usa siempre el combo de clase Ascua
  Fugaz (instantánea + Quemadura), que en esos niveles gana a los
  Guerreros y Paladines cuerpo a cuerpo. Es un artefacto del luchador
  del `duel_lab` (los Cronomantes con Tomo de Aprendiz muestran lo
  mismo al revés), no del kit de invocador; se dejó sin tocar y las
  constantes de duelo de § 8 no cambian. En 10 y 20 queda como la Maga
  con más victorias en el laboratorio.
- **JcE:** daño por turno arriba del rango en Nv 1, 5 y 30 (las
  invocaciones son acciones extra; el proxy suma su daño), dentro en 10,
  20 y 50. Aguante dentro del rango salvo Nv 10 (2,1 contra 3,0–4,4).

### 9.5 Luchador del laboratorio corregido (v0.49.81)

**Causa del +8 a +20 en Nv 5–20 (confirmada).** El luchador de
`duel_lab` valoraba cada invocación viva con 0,08 fijo, sin contar el
daño que haría en los turnos que le quedan. Ascua Fugaz es Instante: no
termina el turno, y con el turno ya encadenado se vuelve a usar como
acción normal (2 de MP). Con las habilidades del Grimorio y del Tomo del
Invocador valiendo casi nada, el luchador usaba Ascua Fugaz dos veces
por turno y nunca invocaba. Traza (5 duelos contra 4 plantillas por
nivel): Nv 5 `ascuaEco` 125 veces, ninguna invocación; Nv 10, 135 y
ninguna; Nv 20, 168 y 8 invocaciones. Las otras Magas casi no la usan
porque sus habilidades de arma suman más en el momento.

**¿Ascua Fugaz está pasada en el juego?** No se cambió. Forzando a cada
Maga a usar solo Ascua Fugaz y ataque (8 duelos por par), gana 83–98 %
en Nv 5 y 73–80 % en Nv 10–20, más que el kit propio de Cronomante y
Grupo, pero menos que el de Brasa. Es fuerte repetida, igual que los
otros combos de clase Instante (Brasa Fugaz, Púa Fugaz), así que es una
decisión del combo de clase entero y queda para el dueño. La Quemadura
del laboratorio no estaba sobrevalorada: pesa 0,006 por stack, menos que
su daño real; valorarla por su daño real movía los resultados de las
clases (Paladín de 49 a 30 % en Nv 30), así que se dejó como estaba.

**Cambio (solo en `duel_lab`):** cada invocación viva vale el daño que
haría al duelista rival en los turnos que le quedan (ataque ×
`kSummonDuelDamage` × turnos, tope `kSummonTurns`), sobre la vida máx.
del rival, a mitad de peso porque puede caer antes. El resto del puntaje
no cambia. Las clases quedan igual que en tournament.md § 12.5 (6
duelos por cruce de builds, laboratorio anterior → nuevo: Nv 30 Guerrero
54,3 → 53,6, Maga 51,6 → 52,6, Tirador 44,7 → 44,4, Paladín 49,4 →
49,4; Nv 40 y 50 dentro de 1 punto, cruce más desparejo igual).

`summoner_balance_test.dart`, 100 duelos por par y nivel. Entre
paréntesis, la diferencia con el promedio de las otras Magas.

| Duelo | Nv 1 | Nv 5 | Nv 10 | Nv 20 | Nv 30 | Nv 50 |
|---|---|---|---|---|---|---|
| Invocadores antes | 81,9% (−4,8) | 85,5% (+8,6) | 84,2–84,4% (+16,5) | 82,2–82,5% (+20,4) | 53,3–54,1% (+0,6) | 49,8–51,2% (−2,9) |
| `mag_invocador` / `_dano` después | 64,7% (−20,5) | 65,3% (−11,7) | 59,6% (−8,2) | 63,3% (+3,1) | 66,8% (+12,9) | 61,1% (+8,2) |
| `mag_invocador_soporte` después | 64,7% (−20,5) | 67,9% (−9,1) | 61,5% (−6,3) | 61,5% (+1,3) | 65,3% (+11,5) | 58,2% (+5,4) |
| Promedio otras Magas antes → después | 86,7 → 85,2% | 77,0 → 77,0% | 67,8 → 67,8% | 62,0 → 60,2% | 53,1 → 53,8% | 53,4 → 52,8% |
| Mejor otra Maga antes → después | 99,3 → 99,3% | 87,6 → 87,6% | 77,8 → 77,8% | 69,1 → 69,8% | 64,8 → 69,4% | 66,9 → 66,6% |

El proxy JcE no cambia (no usa el luchador de duelo).

- Ahora el Invocador invoca, y su resultado es el del kit: **abajo en Nv
  1–10, dentro en 20 y arriba en 30–50.** Nunca es la mejor Maga.
- **No cumple ±5 y no se tocaron constantes.** Se probaron (40 duelos
  por par): peso de la invocación 0,2 / 1 y horizonte 1–2 turnos (el
  patrón abajo-arriba se mantiene); Grimorio con MAG 5 + 0,8 junto con
  `kSummonDuelDamage` 0,3 (Nv 1 baja a 57 %, Nv 30 queda en 64 %). Las
  constantes del recorrido (Lazos, Vínculos, Grimorio) pesan en Nv 1–15 y
  no alcanzan al exceso de Nv 30–50, que viene del cluster y de los
  tomos (§ 5, § 8). Queda para decidir con el dueño.
- En Nv 1 el luchador invoca aunque Ascua Fugaz rinda más con el
  Grimorio: el valor futuro supone que la invocación sobrevive. Es un
  límite del luchador de un paso, no una medida del Grimorio.

### 9.6 Curva (v0.49.81)

Pedido del dueño: subir al Invocador temprano y bajarlo tarde, cada
arquetipo a ±5 del promedio de las otras Magas en Nv 1, 5, 10, 20, 30 y
50, sin ser nunca la mejor.

**Por qué por tomo.** En duelo todos pelean al nivel de duelo
(`duelLevel`, 30: `DuelRules.build`), así que una fracción por nivel del
invocador no separa temprano de tarde. Lo que cambia con el nivel es el
tomo que lleva. Se probó (40 duelos por par) y no movió Nv 1–5: Grimorio
con MAG 6 + 0,9, Llamado del Aprendiz 15%, Vínculo de Batalla 25% o
5%, vida de las invocaciones × 2; en Nv 20, Vínculo (`invocador_s1`) en 0
y `kResonanceDuelChance` 0,05 tampoco (el tope de 15 pasivas en duelo y
el nivel fijo los tapan). Por eso el ajuste es solo de duelo y el JcE no
cambia.

**Cambio (solo en duelo):** `kSummonDuelDamageByWeapon` le da a algunos
tomos su propia fracción del daño de invocaciones al duelista rival
(golpes, Sacrificio y explosiones), en lugar de `kSummonDuelDamage`
(0,4, que sigue para el resto). El `duel_lab` valora las invocaciones
con la misma fracción.

| Tomo | Fracción antes → después |
|---|---|
| `grimorio_aprendiz` (Nv 1–5) | 0,4 → 0,7 |
| `tomo_invocador` (Nv 6–29 en las plantillas) | 0,4 → 0,45 |
| `codice_enjambre` (Nv 30–43) | 0,4 → 0,15 |
| `libro_cuatro` (Nv 44+) | 0,4 → 0,35 |
| resto (Mareas Vivas, Pacto) | 0,4 |

`summoner_balance_test.dart`, 100 duelos por par y nivel (Nv 30 con
0,15: corrida aparte de 100 solo de los Invocadores). Entre paréntesis,
la diferencia con el promedio de las otras Magas.

| Duelo | Nv 1 | Nv 5 | Nv 10 | Nv 20 | Nv 30 | Nv 50 |
|---|---|---|---|---|---|---|
| `mag_invocador` / `_dano` antes | 64,7% (−20,5) | 65,3% (−11,7) | 59,6% (−8,2) | 63,3% (+3,1) | 66,8% (+12,9) | 61,1% (+8,2) |
| `mag_invocador_soporte` antes | 64,7% (−20,5) | 67,9% (−9,1) | 61,5% (−6,3) | 61,5% (+1,3) | 65,3% (+11,5) | 58,2% (+5,4) |
| `mag_invocador` / `_dano` después | 63,3% (−21,6) | 78,2% (+1,2) | 62,5% (−5,3) | 67,0% (+6,8) | 52,3% (−0,7) | 57,3% (+4,7) |
| `mag_invocador_soporte` después | 63,3% (−21,6) | 73,2% (−3,8) | 59,4% (−8,4) | 63,2% (+3,0) | 50,1% (−2,9) | 54,0% (+1,4) |
| Promedio otras Magas | 85,0% | 77,0% | 67,8% | 60,2% | 53,0% | 52,6% |
| Mejor otra Maga | 99,3% | 87,6% | 77,8% | 69,8% | 64,9% | 66,7% |

JcE (proxy de § 9.4): sin cambios (42 / 89 / 36 / 46 / 160 / 188 de
daño por turno en Nv 1 / 5 / 10 / 20 / 30 / 50 para `mag_invocador`).
Sigue arriba del rango de las otras Magas en Nv 1, 5 y 30, como en
v0.49.80; no se tocó porque los cambios de JcE probados no movían el
duelo.

- **Dentro de ±5:** Nv 5, 30 y 50; Nv 20 el de apoyo. Nunca es la mejor
  Maga.
- **Nv 10 y 20 (−5,3 a −8,4 y +3,0 a +6,8):** los dos usan el Tomo del
  Invocador y no hay nada del Invocador que esté solo en uno de los dos;
  0,45 es el punto medio (0,4: −7 / +2; 0,55: 0 / +15).
- **Nv 1 (−21,6), fuera de −8:** con el Grimorio a 1,3, Nv 1 llega a
  76% (−9) pero Nv 5 a 93% (+16). Es el límite del luchador de un paso:
  en Nv 1 invoca Fuego casi cada turno (1196 de 1292 acciones en una
  traza de 10 duelos por par) porque supone que la invocación sobrevive;
  sin invocar, con Ascua Fugaz, gana 81%. Se dejó a favor de Nv 5.

## 10. Pendiente

- Arte propio (hoy procedural; cuando haya, al manifiesto de sprites).
