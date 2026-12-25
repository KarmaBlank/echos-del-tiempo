# Ecos del Tiempo: Vigilia (survivor co-op)

Estado: **primera versión jugable** (2026-12-13). Juego propio del
monorepo, separado del RPG y de Paradoja: sus reglas, su protocolo y su
guardado son suyos; comparte sprites, textos (i18n) y la red P2P.

- Código: `lib/games/survivor/` (motor en Dart puro en `engine/`).
- Arranque: `flutter run -d windows -t lib/app/flavors/main_survivor.dart`.
- Pruebas: `test/games/survivor/`.

## 1. Idea

Survivor de acción en tiempo real, 1 a 4 jugadores. Cada jugador solo
**se mueve**: las armas atacan solas. Oleadas de ecos crecen durante diez
minutos; si al menos un héroe sigue en pie al alba, gana el grupo. Morir
no es perder del todo: cada partida deja esencia para mejoras
permanentes (§ 9), así que siempre se avanza.

Lore: una vigilia en la frontera del tiempo. Los ecos del pasado
magitec cruzan hacia el futuro y los héroes los contienen hasta el alba.

## 2. Partida

- Dura `runSeconds` = 600 s. Llegar a 600 s = **victoria**.
- Todos los héroes caídos a la vez = **derrota**.
- Arena cuadrada de ±1400 px; la cámara sigue al héroe local (zoom ×2).

## 3. Enemigos

### 3.1 Catálogo
`SurvivorCatalog.foes`: cada enemigo usa un sprite existente de
`enemies:` del manifest. El índice en la lista es su id en la red.

### 3.2 Oleadas
- Ritmo de aparición: `(0.9 + t/34) × (0.6 + 0.4·n)` por segundo
  (n = jugadores), tope de 320 vivos.
- Cada minuto se suman tipos (`waves`); los más nuevos salen algo más.
- Vida: `base × (1 + t/180 + (t/220)²) × (1 + 0.45·(n−1))`.
- Aparecen en un anillo de ~420×300 px alrededor de un héroe en pie.

### 3.3 Movimiento
Van hacia el héroe en pie más cercano. Se separan entre sí con una
grilla espacial (celdas de 32 px) para no apilarse. Los golpes los
empujan (salvo jefes).

### 3.4 Jefes y cofres
- 300 s: Gólem del Reloj. 540 s: Devorador de Eras.
- Vida de jefe: `base × (1 + 0.6·(n−1))`.
- Al morir sueltan 12 gemas y un **cofre**: cada héroe gana 2 mejoras.

## 4. Armas y mejoras

### 4.1 Armas (automáticas, nivel 1–5, hasta 4 por héroe)
| Arma | Sprite | Comportamiento |
|---|---|---|
| Espada | `espada` | Tajo en arco hacia donde mira; nivel 4 corta también atrás |
| Báculo | `baculo` | Proyectiles que persiguen al más cercano |
| Hacha | `hacha` | Sale hacia arriba y cae; atraviesa todo |
| Lanza | `lanza` | Línea recta, atraviesa 2+nivel enemigos |
| Tomo | `tomo` | Libros que orbitan; golpean al mismo enemigo cada 0.5 s |
| Dagas | `dagas` | Abanico hacia el más cercano |

Arma inicial por héroe: guerrero espada, maga báculo, paladín hacha,
tirador dagas.

### 4.2 Pasivas (nivel 1–5)
Vitalidad (+20 vida), Agilidad (+8 % velocidad), Fuerza (+12 % daño),
Espíritu (−7 % recarga), Destreza (+12 % alcance/área), Imán (+28 de
radio para recoger).

### 4.3 Subir de nivel
- La experiencia es **del grupo** (gemas). Para pasar de nivel L:
  `(5 + 7L + 0.35·L²) × (1 + 0.5·(n−1))`.
- Cada subida da a **cada** héroe una elección entre 3 opciones al azar
  (armas nuevas o mejores, pasivas). Sin opciones: poción (+30 % vida).
- **No pausa**: se elige con 1·2·3 o con el mouse mientras se juega.

## 5. Ecos

Cada 60 s cada héroe en pie deja un **eco**: repite sus últimos 60 s de
movimiento y dispara su primera arma al 50 % de daño. Máximo 3 por
héroe. Recompensa moverse bien: el eco vuelve a pasar por tu recorrido.

## 6. Caer y levantarse

- Daño por contacto continuo, con tope de `34 % de la vida máxima` por
  segundo (el daño de los enemigos crece ×(1 + t/300)): una multitud
  hiere mucho pero siempre deja ~3 s para escapar.
- Vida 0 = **caído**. Un aliado parado a ≤ 42 px durante 3 s lo levanta
  con 50 % de vida (el progreso baja lento si se aleja).

## 7. Motor

`SurvivorEngine` (Dart puro): `setInput`, `pick`, `step(dt)` y
`toSnapshot()`. Solo lo corre el anfitrión.

## 8. Red

### 8.1 Transporte
La misma sala P2P del RPG: WebRTC data channels con señalización en
Firestore (`rooms/{code}`); Firestore solo arma la conexión.
`WebRtcSurvivorTransport` reutiliza `WebRTCNetSession.openRoom` /
`joinRoom` / `closeTransport`. Sin Firebase configurado el juego
arranca igual, solo para un jugador.

### 8.2 Mensajes (JSON por el canal)
| De → a | `t` | Campos |
|---|---|---|
| cliente → host | `hello` | `g: "vigil"`, `v: 1`, `n` nombre, `h` héroe, `m` mejoras permanentes |
| host → cliente | `welcome` | `id` (`p1`…`p3`) |
| host → cliente | `reject` | `r` clave de texto (`wrong_game`, `room_full`, `in_progress`) |
| host → todos | `lobby` | `ph` fase, `s` asientos `[id, nombre, héroe]` |
| cliente → host | `hero` / `in` / `pick` | héroe en la sala / eje x,y / opción |
| host → todos | `s` | snapshot (§ 8.3), 15 por segundo |

Una sala de otro juego o versión se rechaza (`g`/`v`). El host nunca
confía en el id que viene en un mensaje: usa el del enlace.

### 8.3 Snapshot
Listas compactas de enteros: héroes `p`, enemigos `e` (con uid), tiros
`pr`, gemas `g`, ecos `ec` y marcas visuales `m` (tajo, muerte, número
de daño, cofre) desde el cursor del lector (`mc`).

### 8.4 Cliente
Interpola enemigos y aliados entre snapshots y **predice** su propio
héroe (se mueve ya con su entrada y se corrige hacia la posición del
host; salta si se aleja más de 90 px).

## 9. Progreso permanente

Guardado en `%APPDATA%\EcosDelTiempo-Vigilia\vigil_save.json`.

- **Esencia** por partida, ganes o pierdas:
  `bajas/4 + minutos×10 + jefes×50 (+150 si ganás)`. Una muerte a los
  2 minutos ya alcanza para la primera mejora.
- **Altar de ecos**: 5 mejoras de 5 niveles, costo `15 × (nivel+1)²`:
  Filo eterno (+5 % daño), Corazón de reloj (+10 vida y regeneración),
  Paso ligero (+3 % velocidad), Mente clara (−2 % recarga), Atracción
  (+10 de radio).
- **Héroes**: guerrero gratis; maga 60, paladín 150, tirador 260.
- Pantalla final: esencia ganada y "te faltan N para X" (lo más barato).
- Las mejoras viajan en el `hello`: cada jugador lleva las suyas.

## 10. Sensación

Números de daño, destello blanco al golpear, chispas al morir, sacudida
de pantalla al recibir daño o al matar un jefe, aviso de jefe y de
cofre, flechas en el borde hacia aliados caídos y jefes fuera de vista.

## 11. Arte

Cero arte nuevo: héroes (`characters:`), enemigos (`enemies:`), armas e
íconos (`items:`, `ui:`) salen del manifest vía `SpriteCatalog`. Tajos,
chispas y el suelo son trazos de canvas. Un test verifica que todos los
ids existan en el manifest.

## 12. Pendiente

- Sonido (reusar los SFX del repo).
- Mando (el paquete `gamepads` ya está).
- Elegir idioma (hoy arranca en es-AR; el texto en inglés ya existe).
- Pasar catálogo y balance a datos editables.
- Llevarlo a `games/vigil/` cuando avance la migración del monorepo.

## 13. Versión 2 (manda sobre las secciones anteriores donde choquen)

### 13.1 Héroes (§ 1.1)
Ocho héroes; cada uno trae arma inicial, un **rasgo** que cambia cómo se
juega y una **habilidad activa** (ESPACIO, con recarga). Se desbloquean
con esencia (`HeroDef.cost`).

| Héroe | Arma | Rasgo | Activa (s) |
|---|---|---|---|
| guerrero | espada | furia: +2,5% daño por enemigo cerca (máx +50%) | embestida 6 |
| maga | báculo | afinidad: estados x2, combos +50% | nova de escarcha 10 |
| paladín | martillo | baluarte: −25% daño, levanta x2 | égida 14 |
| tirador | dagas | ráfaga: +1 proyectil | voltereta 5 |
| berserker | hacha | sed de sangre: cura 1,5 por baja, hasta +80% daño con poca vida | frenesí 15 |
| cronomante | tomo | cronos: eco cada 25 s, 100% daño, hasta 4 | retroceso 12 |
| elementalista | prisma | caos: 35% de sumar un elemento al azar, combos +25% | tormenta 12 |
| trampero | cristal | trampas: minas x2 y +30% radio | red 10 |

### 13.2 Mapas (§ 3.0)
Cinco mapas en cadena (bosque, ruinas, cavernas, grieta, abismo). El mapa
*i* se abre al vencer al jefe final del *i−1*. Cada uno tiene su bioma de
árboles, sus oleadas, dificultad (x1,0 a x2,3, que también multiplica la
esencia) y jefes a los 2, 4, 6 y 8 minutos. A los 10 minutos llega el
**jefe final**: la partida se gana solo al matarlo.

### 13.3 Nivel y eventos (§ 3.4–3.5)
- El nivel (140 × 104 tiles) es pasto abierto con la estética del bioma
  (su tema dibuja los tiles con el `TileLayerCache` del mundo): marco de
  árboles, cordilleras cortas de montaña que nunca cierran un anillo,
  bosquecitos con árboles separados (siempre hay hueco para pasar),
  algunos lagos chicos, caminos y tierra. Sale solo de `sd` + `mp`.
  Nada del mundo que parezca usable (portales, santuarios, cofres).
- Los enemigos comunes siguen un campo de camino (BFS de 8 direcciones
  desde los héroes, se rehace cada 0,3 s) y rodean montañas y lagos;
  nunca atraviesan nada. Los jefes van derecho. No nacen en bolsones
  cerrados que no conectan con el inicio.
- Cofre en el mapa cada 100 s (desde el minuto 1, máx 1): +1 mejora y
  25% de vida para todos. Cofre de jefe: +1 mejora.
- Élites desde 1:30 (1,2%, máx 2 vivos): vida x6, tamaño x1,4, daño
  x1,5; 50% de dejar cofre si no hay otro.
- Grietas desde el minuto 1: zonas rojas que avisan 1,6 s y explotan.
- Asedios a 3:00, 5:00, 7:00 y 9:00: un anillo de enemigos encierra al grupo.

### 13.4 Elementos, combos y evoluciones (§ 4.4)
Cada arma tiene elemento (fuego, escarcha, rayo, eco). Estado de 3 s:
fuego quema, escarcha frena 45%, rayo +25% daño recibido, eco marca.
Dos elementos distintos en el mismo enemigo disparan un combo:
vapor (fuego+escarcha, área), sobrecarga (fuego+rayo, explosión que
contagia fuego), estallido (escarcha+rayo, % de vida y congela),
resonancia (eco+cualquiera, el golpe se repite a los 0,5 s).
Arma en nivel 5 + su pasiva compañera → opción de **evolución** (nivel 6):
x1,5 daño, +1 proyectil, −20% recarga, +25% área y un segundo elemento.

### 13.5 Altar (§ 9)
12 mejoras con costo `base × (nivel+1)²`: filo, corazón, paso, mente,
atracción, sabiduría (+8% XP grupal), codicia (+15% esencia), segunda
mirada (cambiar opciones, tecla R), segunda vida (levantarse solo),
arsenal (arma extra al empezar), ecos rápidos (−8 s), maestría elemental
(+25% combos).

### 13.6 Red
Mensajes nuevos del cliente: `act` (habilidad) y `rr` (cambiar opciones).
El lobby lleva `mp` (mapa elegido por el anfitrión). El snapshot suma
`mp`, `sd` (semilla del nivel), `fb`, `hz` (grietas), `ch` (cofres), y
por enemigo élite + máscara de estados; las marcas cubren combos, rayos
encadenados, golpes, minas y habilidades para dibujar los efectos.

### 13.7 Pausa y subida de nivel compartida
- ESC (o P): cualquier jugador pausa la sala entera; cualquiera reanuda
  (mensaje `pz` con `on`). El snapshot lleva `pz` = id de quien pausó.
- La experiencia es del grupo. Al subir de nivel (o abrir un cofre) la
  partida **se detiene** hasta que todos eligieron; `pw` lleva los
  segundos que quedan. A los 30 s se elige la primera opción por los que
  faltan, así nadie traba la sala.

### 13.8 Más mejoras
- Armas hasta nivel 8; la evolución (nivel 9) se abre con el arma en 8 y
  su pasiva compañera. Pasivas hasta nivel 5.
- Armas nuevas: rifle (riel de rayo perforante), bombas (artillería de
  fuego en arco), fragmentos (el golpe vuelve a explotar a los 1,2 s),
  contraataque (onda de escarcha al recibir daño), pararrayos (se planta
  y electrocuta lo cercano), vórtice (remolino helado que atrae).
- Pasivas nuevas: armadura (−6% daño), crecimiento (+6% XP grupal),
  cantidad (+1 proyectil en nivel 2, +2 en nivel 5).

### 13.9 Efectos
Partículas del cliente por elemento (`survivor_particles.dart`): fuego =
lenguas de llama amarillo→rojo que suben y dejan humo; escarcha =
esquirlas de hielo, copos y bloque de hielo sobre el congelado; rayo =
chispas y arcos quebrados con núcleo blanco; eco = anillos menta. Cada
proyectil deja estela de su elemento y cada combo tiene su estallido.
La habilidad va abajo al centro, grande, con tooltip; armas, pasivas y
habilidad muestran nombre, nivel y qué hacen al pasar el mouse.

### 13.10 Eventos de la partida y señales
- A los 1:30, 2:30, 4:30, 5:30, 7:30, 8:30 y 9:30 empieza un evento; cada
  tipo sale una vez antes de repetir (orden por semilla). Snapshot: `ev`
  [tipo, segundos], `cc` cofre maldito, `al` altar [x, y, %], `zn` cerco
  [x, y, radio]; el tesoro es un enemigo con el bit 32.
  - Lluvia de estrellas (9 s): explosiones cortas alrededor del grupo.
  - Cofre maldito (40 s): +3 mejoras para todos y una horda con élites.
  - Tesoro fugitivo (22 s): élite dorado que huye y no daña; al morir
    suelta 16 gemas grandes y un cofre.
  - Cerco de fuego (24 s): un anillo se cierra de 560 a 230 px; afuera
    quema.
  - Altar del alba (45 s): estar a 80 px lo carga en 18 s y atrae
    enemigos; completo da 45 s de +30% daño y +15% velocidad a todos.
- Flechas en el borde de la pantalla, con la distancia en metros (1 tile
  = 1 m), apuntan a jefes, caídos, cofres, eventos y señales.
- Botón del medio del mouse: señal para todo el grupo (mensaje `pg`),
  5 s, con el color del jugador.

### 13.11 Música y sonido
Las piezas sintetizadas del juego principal, rotando por mapa (tema del
bioma, su variante de mazmorra, los tres temas de batalla, el overworld y
el bioma siguiente) cada 75 s y en cada evento; con jefe vivo suena el
arreglo de jefe del bioma y con el final, el tema final. Los efectos salen
de las marcas, con un mínimo entre repeticiones y un tono al azar.

### 13.12 Opciones
Botón OPCIONES en el título y en la pausa: volumen general, música,
efectos (se oye al arrastrar), silencio y pantalla completa (canal del
runner `ecos/window`). Se guardan en `audio.json` y `display.json` en la
carpeta del guardado. Precios con el ícono de esencia y tooltip que
explica cómo se gana.

### 13.13 Logros
Contadores de por vida en el guardado (`stats`) y logros hechos (`done`),
en `engine/survivor_achievements.dart`. Seis armas empiezan bloqueadas
(rifle, bombas, fragmentos, contraataque, pararrayos, vórtice): el jugador
manda las suyas en el hello (`lk`) y el motor nunca se las ofrece ni las
da el Arsenal. Tres héroes (Cronomante, Elementalista, Trampero) necesitan
su logro antes de poder comprarse. Otros tres dan esencia. La fila del
jugador suma combos y reanimaciones dadas; el snapshot, `ew` (eventos
superados). Un guardado viejo arranca sus contadores desde sus récords.

| Logro | Meta | Premio |
|---|---|---|
| Cosechador | 1000 bajas | Rifle |
| Cazajefes | 8 jefes | Bombas |
| Alquimista | 150 combos | Fragmentos |
| Nadie queda atrás | 3 reanimaciones | Contraataque |
| Vigía | 5 eventos | Pararrayos |
| Primer alba | 1 victoria | Vórtice |
| Ascenso | nivel 30 en una partida | Cronomante |
| Forjador | 3 evoluciones | Elementalista |
| Veterano | ganar en Vigilia II o más | Trampero |
| Constante | 10 partidas | +300 esencia |
| Marea roja | 1500 bajas en una partida | +400 esencia |
| Más allá del abismo | ganar el último mapa | +800 esencia |

### 13.14 Niveles de vigilia
Cada mapa tiene Normal y Vigilia I–V. Ganar un nivel abre el siguiente en
ese mapa (`tiers` en el guardado). Cada nivel: +40% vida de enemigos,
+20% daño de contacto, +12% de aparición y +30% de esencia. El anfitrión
elige el nivel con el mapa (`tr` en el lobby y el snapshot).

### 13.15 La sala sigue y los compañeros se ven
Al terminar una partida el anfitrión puede jugar OTRA VEZ (mismos héroes)
o VOLVER A LA SALA (`backToLobby`: todos al lobby, con el código, para
cambiar héroe, mapa o nivel; entra gente nueva). SALIR del anfitrión dice
CERRAR SALA cuando hay otros. Tras cada partida cada jugador vuelve a
mandar su altar y sus desbloqueos (`me`), así lo ganado vale en la
siguiente sin rehacer la sala.

Los compañeros fuera de pantalla tienen flecha con su color de grupo,
la cara de su héroe y la distancia.

Toda vida de enemigo, jefes incluidos, se multiplica por
`SurvivorCatalog.foeLife` (2×).

El altar del alba se dibuja con pedestal, cristal relleno con brillo,
suelo iluminado con ondas y una columna de luz por encima de la horda.

### 13.16 Armas suaves en línea
Cada proyectil lleva un id estable en el snapshot (campo 7 de `pr`). El
cliente lo interpola entre snapshots igual que enemigos y héroes
(posición y ángulo por el camino corto). Los orbes cerca del héroe propio
se corren con la predicción local para no quedar atrás. Un snapshot sin
id (anfitrión viejo) se dibuja como antes.

### 13.17 Tamaño de la interfaz
Toda la app se dibuja en un lienzo lógico y se agranda con la ventana:
escala `min(ancho/1480, alto/830)` entre 1 y 2,5 (1,3 en 1920×1080). El
mapa de la partida usa zoom `2 / escala`, así se ve la misma porción de
mundo; solo crecen textos, paneles y botones. El botón de actualizar
queda arriba a la derecha del título.

### 13.18 Tesoro fugitivo
Al terminar el evento, los fugitivos que queden se marcan `vanished` y se
quitan en el siguiente barrido, sin botín. Nunca se sacan de la lista de
enemigos mientras se recorre (eso congelaba la partida al matar uno). Al
empezar el evento se quita cualquier fugitivo viejo: uno por vez.

### 13.19 Red fluida (protocolo 2)
- **Dos carriles.** El cliente abre, además del canal `game` (ordenado y
  confiable), un canal `fast` sin orden ni reintentos. Las instantáneas
  van por `fast`: una perdida no frena a las que siguen. Todo lo demás
  (sala, elecciones, pausa, ping) sigue por `game`. Si `fast` no está
  abierto, la instantánea va por `game`. Un enlace con más de 48 KB en
  cola se saltea instantáneas hasta vaciarse.
- **Una instantánea por jugador, de lo que tiene cerca.** Enemigos,
  proyectiles, gemas y grietas a más de 640 × 340 unidades de su héroe no
  se mandan. Héroes, ecos, cofres y objetos del evento van siempre.
- **Formato compacto.** Enemigos en filas planas de 6 (`e2`: id, tipo,
  x, y, vida %, banderas = destello | élite·2 | estado·4). Gemas en ternas
  planas (`g2`), solo en una de cada dos instantáneas; la que no las trae
  conserva las anteriores.
- **Sello y marcas.** Cada instantánea lleva `q` (reloj del anfitrión en
  ms) y repite las marcas de los tres últimos envíos, con `m0` = índice
  de la primera. El cliente descarta instantáneas más viejas que la
  última y marcas que ya mostró.
- **Colchón de 150 ms.** El cliente dibuja 150 ms en el pasado y desliza
  enemigos, proyectiles y otros héroes entre las dos instantáneas que
  rodean ese momento (`SnapshotBuffer`). El reloj de reproducción sigue
  al del anfitrión y absorbe atrasos de a poco; un salto de más de
  500 ms se toma de golpe. Menús, vida y elecciones salen de la
  instantánea más nueva. El héroe propio sigue predicho y se corrige
  contra la posición más nueva del anfitrión.
- Medido con 4 héroes en el minuto 7: de unos 14,5 KB a unos 9 KB por
  instantánea en promedio.

### 13.20 Embestida, combos y orientación
- **Embestida y voltereta recorren el camino.** La embestida cruza 130
  unidades en 0,16 s y la voltereta 150 en 0,2 s, moviéndose cuadro a
  cuadro (la embestida quema a cada enemigo que toca una vez). El héroe
  deja imágenes que se desvanecen (fuego en la embestida, crema en la
  voltereta). El cliente las predice al apretar, sin esperar al
  anfitrión, y no corrige su posición hasta 0,35 s después.
- **Un arma no se combina consigo misma.** Los estados que pone un arma
  de dos elementos quedan marcados como suyos: su otro elemento no los
  dispara. Sí los dispara otra arma o un compañero.
- **Un combo por enemigo cada 0,5 s.**
- **Jefes:** el quiebre les hace un golpe fijo (3 × base), no un
  porcentaje de su vida, y no los congela. Cada congelamiento seguido
  (nova, trampa) dura la mitad del anterior; se olvida uno cada 4 s.
- **Los enemigos miran hacia donde caminan.** El motor manda la bandera
  `64` (camina a la izquierda) en el estado; un paso casi vertical no
  cambia el lado. El manifiesto marca con `faces: left` los dibujos que
  miran a la izquierda.
- **Cofres de Ecos:** los del mapa usan `chest_wood` y el maldito
  `chest_gold`; al abrirse se ve su versión abierta (dorada si es de
  jefe).

### 13.21 Desafío (fase 2)

**Roles de enemigos.** Mismos sprites, comportamientos distintos:
- Caminante: va derecho al héroe más cercano.
- Jauría (lobo, araña, murciélago de hielo, siervo espectral): rápidos,
  vienen en grupo y cortan el paso.
- Tirador (esqueleto, ojo del abismo, elemental de escarcha, vigilante
  del vacío): se queda a 150–230 px. Avisa con un "!" rojo 0,55 s y
  escupe un tiro lento a donde estaba el héroe.
- Acorazado (caballero caído, gólem de magma, guardián del reloj,
  cristal de hielo): de frente recibe 35 % del daño, de espaldas 150 %.
- Bombardero (alma errante, salamandra): al morir deja un círculo rojo
  que explota a 1 s.
- Invocador (necrófago, eco sombra): llama a 3 enemigos débiles cada
  6 s y se aleja.

**Élites.** Además de la vida, traen un rasgo que se ve en el color del
aura:
- Veloz (rayo): +60 % velocidad.
- Escudo (blanco): escudo de media vida que se recarga si no lo golpean.
- Vampiro (rojo): se cura al pegar.
- Divisor (verde): al morir se parte en tres más chicos.

**Jefes.** Cada jefe tiene tres ataques, todos avisados antes de pegar.
El tercero llega con la furia, a media vida.
- Salto: marca rojo donde cae.
- Embestida: carril rojo con flechas.
- Anillo: tiros con huecos para pasar.
- Charcos: persiguen despacio y queman.
- Invocación: una ola de élites.
- Altares: mientras quede uno, el jefe es inmune. Pararse encima 1,8 s
  lo rompe, y en el borde aparece una placa urgente.
- Guarda: durante 7 s solo le hace daño un elemento.

Cada jefe tiene un elemento débil (×1,5) y uno que resiste (×0,5). Se
ven bajo su barra junto con FURIA, la guarda o INMUNE. La tabla está en
`SurvivorCatalog.bossKits`.

**Niveles de Vigilia.** Cada nivel suma una regla a las anteriores. Se
ven en el tooltip del nivel.
- I: tiradores desde el principio.
- II: jefes con su tercer ataque desde el inicio.
- III: élites con dos rasgos.
- IV: los charcos de jefe duran el doble.
- V: cualquier enemigo puede dejar un charco al morir.

**Red.**
- Disparos enemigos: `ShotKind.spit`.
- Charcos `pl`: x, y, radio, vida %.
- Carriles `ln`: x1, y1, x2, y2, ancho, aviso %.
- Altares de jefe `ba`: x, y, progreso %.
- Jefes `bs`: uid, débil, resiste, guarda, fase, altura, inmune.
- Bits del enemigo: rasgos de élite (128–1024), apuntando (2048),
  escudo (4096).

Protocolo 6.

### 13.22 Interfaz, sala y música (fase 4)

**Música.** Vigilia tiene un tema propio (`vigil.calm`, `vigil.horde`,
`vigil.boss`, `lib/core/audio/music/tracks/vigil_theme.dart`): una sola
melodía de ocarina en Re dórico, 112 bpm, 16 compases, en tres capas
con la misma tonalidad, tempo y largo, así el cambio suena a la misma
pieza que crece. Calma al empezar; horda desde el minuto 3 o mientras
hay un evento; jefe mientras hay un jefe vivo. Ganar toca el alba
(`jingle.vigilDawn`, la primera frase en Re mayor). Ya no rota entre
piezas del mundo.

**HUD.** Todo menos la barra de experiencia vive en una zona segura de
16:9 centrada (`survivorSafeWidth`): en pantallas ultra anchas el mapa
se ve más ancho pero los paneles no se van a los bordes.
- Arriba al centro, una placa: reloj, nivel, bajas, nivel de vigilia y
  cuánto falta para el alba.
- Arriba a la izquierda, el grupo con su vida.
- Abajo a la izquierda, armas (32 px) y pasivas (24 px) con puntos de
  nivel; un arma lista para evolucionar (nivel máximo y su pasiva
  pareja) lleva marco dorado.
- Abajo al centro, la vida grande con números y, debajo, la habilidad.
- En el mapa, cada héroe lleva un aro a los pies con el color de su
  jugador (rojo un instante al recibir daño), una barra de vida bajo
  los pies y, los compañeros, su nombre en su color.
- La barra del jefe va debajo de la placa del reloj.

**Escala.** La interfaz se arma para 1480×830 y se achica hasta 0,8
(1280×720 entra entera) o crece hasta 2,5.

**Indicadores fuera de pantalla.** Una placa en el borde con el ícono
del objetivo (cara del compañero, jefe, corredor del tesoro, cofre,
cofre maldito, altar), el color del objetivo, la distancia en metros y
una flecha hacia afuera. Compañero caído y jefe laten. Las placas se
quedan entre la placa del reloj y el panel de armas, sin taparlos.

**Subida de nivel.** Cada tarjeta: ícono grande con marco, nombre,
etiqueta NUEVO / NV n / EVOLUCIÓN, puntos de nivel (los que tiene en
menta, el que gana en dorado), qué hace y, chico, a qué evolución lleva
(un arma: con qué pasiva evoluciona; una pasiva: qué evolución abre
para un arma que ya tenés). Ancho según el texto, entre 220 y 290.

**Sala.** El título ya no tiene héroes ni altar: solo nombre, mapa, SALIR DEL JUEGO,
nivel y cómo jugar (solo, crear, unirse). Solo también pasa por la sala.
En la sala, a la izquierda: código con botón de copiar, los asientos
(héroe, nombre y estado ANFITRIÓN / LISTO / ELIGIENDO), mapa y nivel
(los elige el anfitrión) y los botones. A la derecha, la tienda con dos
pestañas, Héroes y Altar, cada una grilla con el detalle del elegido a
la derecha: cada jugador gasta su esencia ahí, elige héroe y lo que
compra llega al anfitrión (`me`). LISTO viaja como `rd`; la fila de
cada asiento en `lobby` suma `ready` (0/1). Empezar limpia los LISTO.
El anfitrión puede empezar aunque falte alguno; ve cuántos están listos.
Protocolo 4: las versiones anteriores no entran a estas salas.

**Capturas.** `tool/shots/vigil_screens_shots_test.dart` saca título,
sala, partida, embestida y subida de nivel en 1280×720, 1366×768,
1280×1024, 1920×1080, 2560×1440 y 3440×1440.

### 13.23 Variedad (fase 3)

**Espacios.** Cinco armas y cuatro pasivas (antes seis y sin tope). Lo
que queda afuera es lo que hace distintas dos partidas.

**Sorteo con peso.** Cada carta de subida se sortea por peso: mejorar
algo que ya tenés pesa 3, algo nuevo pesa 1, una pasiva rara 0,45 y
una épica 0,2. Nunca salen lo descartado, lo bloqueado ni el arma
insignia de otro héroe.

**Descartar.** Cada héroe puede descartar 2 cartas por partida (botón
DESCARTAR bajo la carta). La carta no vuelve a salir y se repone con
otra. Mensaje `bn` con el índice.

**Pasivas con condición.**
- Adrenalina (rara): después de la habilidad, 2 + 0,5 × nivel segundos
  de daño doble.
- Chispa (rara): cada 12 − 2 × nivel bajas, una explosión de rayo donde
  cayó el enemigo.
- Último aliento (épica): con menos de media vida, +8 % velocidad y
  +10 % daño por nivel.

**Afinidad.** Cuando un arma llega a nivel 5, la próxima subida ofrece
cuatro cartas: fuego, escarcha, rayo o eco (tecla 4 para la cuarta),
y una quinta de robo de vida (§ 13.25).
El arma pega con ese elemento desde ahí. Elegir su propio elemento
suma +20 % de daño. El prisma no elige: ya los tiene todos.

**Evolución con eje** (las armas con familia eligen formas, § 13.37). Con el arma al máximo y su pasiva compañera
**al máximo** (§ 13.24), la subida ofrece tres ejes:
- DAÑO: ×1,9 daño, ×1,15 área, ×0,85 recarga.
- VELOCIDAD: ×1,3 daño, ×1,15 área, ×0,55 recarga.
- ÁREA: ×1,3 daño, ×1,6 área, ×0,85 recarga.

El arma evolucionada suma su segundo elemento y **fusiona** los dos en
cada golpe (como mucho cada 0,4 s por enemigo):

| Fusión | Elementos | Efecto |
|---|---|---|
| Vapor | fuego + escarcha | nube que frena y quema |
| Plasma | fuego + rayo | salta a 2 enemigos y los incendia |
| Cristal | escarcha + rayo | congela; si ya estaba congelado, estalla |
| Eco ígneo | eco + fuego | el golpe se repite 1 s después |
| Pausa | eco + escarcha | congela un instante (menos a jefes) |
| Resonancia | eco + rayo | rebota ×1,3 a otro enemigo |
| Puro | el mismo dos veces | el efecto propio, doble |

La carta de afinidad avisa qué fusión dará y la de evolución la explica.

**Héroes con arma insignia.** Sus armas no salen para nadie más.
- **Nigromante** (`maga_nigromante`, la maga con túnica oscura;
  900 de esencia). No ataca. Esbirros sin vida (3 + nivel/2) muerden a
  los enemigos cerca de ella y vuelven siempre. Usan su daño, área y
  recarga. Habilidad **Horda**: 3 esbirros más durante 8 s.
- **Ingeniera** (`tirador_francotirador`, 900 de esencia). Planta una
  torreta a sus pies cada 3,5 s (2 + nivel/3 a la vez; la más vieja se
  va). Las torretas a más de 560 px se desarman. Disparan 25 % más
  rápido si ella está cerca. Habilidad **Sobrecarga**: el doble de
  rápido durante 5 s.

Esbirros y torretas viajan con los disparos (`ShotKind.minion` y
`ShotKind.turret`), con su id para suavizarlos.

**Desbloqueos al ganar.**
- 1 victoria: Adrenalina.
- 2: Nigromante.
- 3: Chispa.
- 4: Ingeniera.
- Ganar en Vigilia I o más: Último aliento.

Las pasivas bloqueadas viajan en la misma lista que las armas (`lk`).

**Protocolo 5.** La fila del héroe suma afinidades, descartes restantes
y ejes. Las versiones anteriores no entran a estas salas.

Fase 2 (§ 13.21) les subió vida (115 y 125), daño y alcance de
esbirros para que sigan a la par.

**Capturas.** `tool/shots/vigil_variety_shots_test.dart` saca a los dos
héroes nuevos y las cartas de afinidad, evolución y descarte en
1280×720 y 1920×1080.

### 13.24 Evolución clara y todo al máximo

**Evolución solo con la pasiva al máximo.** La carta de evolución sale
recién cuando el arma está en nivel 8 **y** su pasiva compañera en
nivel 5. Antes, con la pasiva en nivel 1, ya salía y no coincidía con
el texto. El marco dorado del arma en el HUD sigue la misma regla.

**Íconos en las pistas.** Toda pista de evolución lleva el ícono de lo
que nombra al lado del texto:
- carta de arma y carta de afinidad: "Evoluciona con [ícono] Vitalidad
  al máximo";
- carta de pasiva: "Lleva a [ícono del arma] Bastión Ardiente";
- tooltip del arma y de la pasiva en el HUD: la misma línea.

Así, al subir de nivel, se reconoce la pasiva por su dibujo.

**Tooltip del arma evolucionada.** Dice qué tiene: +50 % de daño, más
área y el elemento que suma; el eje que eligió (DAÑO, VELOCIDAD o ÁREA);
y la fusión de sus dos elementos con su efecto.

**Con todo al máximo.** Cuando no queda nada por subir, cada subida,
cofre o cofre maldito ofrece tres cartas en vez de la poción de siempre:
- **Poción guardada**: se guarda (hasta 3) y se toma con **Q** o con
  clic en el HUD; cura 40 %. Con la vida llena no se gasta. Con 3
  guardadas no sale.
- **Desborde**: +5 % de daño hasta el final del nivel; se acumula.
- **Poción**: cura 30 % ya, como antes.

La segunda vida del Altar pasó a mostrarse con el ícono de eco para no
confundirse con las pociones.

**Protocolo 7.** La fila del héroe suma pociones guardadas y desbordes
(campos 27 y 28); mensaje `po` para tomar una poción. Las versiones
anteriores no entran a estas salas.

### 13.25 Robo de vida

**Quinta carta de afinidad.** Cuando un arma llega a nivel 5, además de
fuego, escarcha, rayo y eco sale **Robo de vida** (tecla 5). No es un
elemento: el arma conserva el suyo y además cada golpe cura al héroe una
parte del daño, que crece con el rango (§ 13.26).

**Tope.** Lo robado por segundo tiene un tope en % de la vida máxima,
que también crece con el rango (el mejor rango de robo del héroe). Sin
tope, con muchas bajas el héroe no podría morir.

**Evolución y fusión.** El arma evoluciona igual que cualquiera: suma su
segundo elemento y fusiona **su propio elemento** con ese. No existe
"robo de vida + fuego": una espada con robo sigue siendo de fuego, se
fusiona como fuego (Plasma con rayo) y además roba vida.

**Qué roba.** Roban los golpes y los disparos de esa arma, incluidos
esbirros y torretas si la tienen. También el Contraataque y los
orbes del tomo. No roban los ecos ni los golpes extra de una fusión.

**HUD.** La carta va con borde rojo. El tooltip del arma suma la línea
la línea de rango (§ 13.26) con un corazón.

**Protocolo 8.** En la fila del héroe, el robo viaja como afinidad
`arma:9` (`SurvivorCatalog.leechAffinity`). Las versiones anteriores no
entran a estas salas.

**Capturas.** `tool/shots/vigil_leech_shots_test.dart`: las cinco cartas
y el tooltip, en 1280×720 y 1920×1080.

### 13.26 Rangos de afinidad

**Las afinidades suben con el arma.** Al elegirla (arma nivel 5) la
afinidad es **rango 1** y gana un rango por cada nivel del arma: 6 → 2,
7 → 3, 8 → 4 y evolucionada → 5. Así una build de un solo elemento se
arma subiendo esa arma.

**Bono por repetir.** Dos armas con la misma afinidad (mismo elemento, o
las dos con robo de vida) suben +1 rango cada una; tres o más, +2. Tope:
rango 7 (`SurvivorCatalog.affinityRank`).

**Qué da cada rango** (r = rango; sin afinidad queda el estado normal):

| Afinidad | Efecto | Rango 1 | Rango 5 | Rango 7 |
|---|---|---|---|---|
| Fuego | quemadura por segundo, en % del golpe que la prendió (se suma a la quemadura normal) | 15 % | 47 % | 63 % |
| Escarcha | frenado | 45 % | 65 % | 75 % |
| | chance de congelar 1 s por golpe | 10 % | 50 % | 70 % |
| | frío por segundo, en % del golpe (el doble congelado) | 6 % | 30 % | 42 % |
| Rayo | daño extra que recibe el electrizado | 25 % | 45 % | 55 % |
| Eco | el golpe resuena al instante por este % extra | 10 % | 42 % | 58 % |
| Robo de vida | curación por golpe | 3 % | 10 % | 13,5 % |
| | tope por segundo (vida máxima) | 1,5 % | 5 % | 6,75 % |

Cada enemigo guarda el efecto más fuerte que recibió mientras dure el
estado; al terminarse o al gastarse en un combo, se borra. Los jefes
siguen protegidos del congelamiento (cada uno dura la mitad del
anterior). Las armas que eligen su propio elemento siguen con +20 % de
daño.

**Qué lleva el rango.** Los golpes y los disparos del arma, igual que el
robo de vida (§ 13.25): esbirros, torretas, Contraataque y orbes del
tomo incluidos. No los ecos ni los golpes extra de una fusión.

**Que se vea.** El jugador nunca ve la palabra "rango": ve qué hace la
afinidad, con números cortos.
- Tooltip del arma: lo que hace hoy ("Escarcha: frena 50 % · congela
  30 % de los golpes · el frío hace 18 % del golpe por segundo").
- Carta de subir un arma con afinidad: "Escarcha al subir" y una fila
  por número con el valor de hoy, la flecha verde (`icon_up`) y el valor
  nuevo en verde ("Frena 50 % ▲ 55 %").
- Carta de afinidad: lo que hace al elegirla y "Mejora con cada nivel
  del arma".

**Protocolo 9.** No cambia la fila del héroe (el cliente calcula el
rango con los niveles y afinidades que ya viajan), pero cambian las
reglas: las versiones anteriores no entran a estas salas.

### 13.27 Más formas de crecer: escudos, intercambio, Altar y árbol

**Espejo y Broquel (pasivas).** Escudos que giran alrededor del héroe y
nunca golpean. Uno en nivel 1, dos en nivel 3 y tres en nivel 5
(`SurvivorCatalog.shieldCount`).
- **Espejo** gira lejos (46 px) y devuelve los proyectiles enemigos
  que toca: vuelven al doble de velocidad como disparo del héroe, de eco,
  con daño `(14 + 8 × nivel) × poder`.
- **Broquel** gira cerca (32 px) y empuja a los enemigos que toca, sin
  daño (no a los jefes; a las élites menos). Un mismo enemigo no puede
  ser empujado de nuevo antes de 0,6 s.
- El host y el cliente calculan dónde está cada escudo con la misma
  fórmula (`SurvivorEngine.shieldSpots`).

**Intercambio.** Con los lugares de arma o de pasiva llenos, una oferta
puede traer algo nuevo (35 % reemplaza la tercera carta; siempre si
hay menos de tres o todo está al máximo): carta `x:w:hacha`. Al
elegirla se muestra qué sale (`d:w:espada:w:hacha`) más **Volver**. Lo
que entra llega con la mitad de los niveles de lo que sale (mínimo 1);
lo que sale pierde su afinidad, robo, eje y mascotas. La carta `x:`
muestra la descripción propia de lo que entra. Al elegirla, arriba de
las cartas aparece un encabezado con lo que entra (ícono, nombre,
descripción y con qué evoluciona). Cada carta `d:` es lo que sale, con
su nivel ("SALE · NV 8"), el nivel con que entra lo nuevo y lo que se
pierde: su evolución, el camino a ella si ya estaba al máximo, o su
afinidad. Las cartas
de intercambio dicen con qué evoluciona lo que entra (la pasiva compañera
de un arma, o el arma que lleva más lejos una pasiva). Si lo que sale es
la pasiva compañera de un arma que cargás sin evolucionar, la carta
avisa que esa arma ya no va a poder evolucionar.

**Altar: 6 mejoras más** en tres subtabs (Poder, Supervivencia,
Partida): Coraza (−4 % de daño recibido por nivel, 5), Horizonte (+5 %
de área, 5), Raíz elemental (+1 rango a todas las afinidades, 2),
Persistencia (estados +15 %, 3), Reserva (1 poción guardada por nivel
al empezar, 2) y Destierro (+1 descarte, 2).

**Árbol de cada héroe.** Pestaña ÁRBOL del menú, se paga con esencia
(150 / 400 / 1000 por fila). Tres ramas de tres nodos; cada nodo
necesita el de arriba. Va con el estilo del héroe:
- **Arma** (su arma inicial): Filo propio (+15 % de daño), Práctica
  (empieza en nivel 2) y Firma (+15 % más y +1 rango de afinidad).
- **Habilidad:** dos habilidades de otros héroes para **equipar en
  lugar de la propia** (`HeroDef.alternates`) y Maestría (−20 % de
  recarga; al usarla, las armas recargan). Horda y Sobrecarga dependen
  de su arma y no se intercambian.
- **Esencia:** dos pasos de **su propio rasgo** (por ejemplo, el
  Paladín recibe 35 % menos de daño y luego +20 % de vida; la
  Cronomante saca ecos cada 20 s y luego puede tener 5) y un nodo final
  propio (`HeroDef.capstone`): Arena del alba (+30 % a jefes y élites),
  Guantelete elemental (+10 % por cada otra arma del mismo elemento),
  Égida espejada (un escudo más; lo devuelto pega el doble y el empujón
  congela), Engranaje oxidado (6 armas), Hueso sediento (todas las
  armas roban 2 %, el robo +1 rango), Estalactita quieta (bajo 30 % de
  vida, los enemigos cerca se detienen 3 s, una vez por minuto) y
  Manecilla perdida (5 pasivas).

El guardado tiene `tree` (héroe → nodos) y `actives` (héroe →
habilidad equipada). La partida recibe todo en el mapa `meta` como
`t:<nodo>` y `act:<habilidad>` junto a las mejoras del Altar.

**Pantalla más calma.** Solo tiemblan los momentos grandes (muerte de
jefe, cofre de jefe, aparición de jefe), con 2 s de descanso entre uno
y otro. Golpes recibidos, combos y grietas ya no hacen temblar.

**Evoluciones que se notan.** Al evolucionar: estallido dorado con
partículas del elemento nuevo, sonido y cartel "¡Espada evolucionó en
…!". Los disparos de un arma evolucionada se ven un 35 % más grandes,
con un halo de su segundo elemento que late.

**Protocolo 10.** La fila del héroe suma la habilidad equipada (29),
los rangos extra por arma (30) y la Égida (31).

### 13.28 Un árbol más hondo y un Altar más grande

**Árbol de cinco filas.** Cada rama tiene ahora cinco filas que cuestan
300 / 700 / 1500 / 3000 / 5000 de esencia. Las filas 3 y 5 son una
**elección**: dos opciones que cambian cómo se juega. Se pueden comprar
las dos, pero solo una está activa (la última comprada, o la que se
active con ACTIVAR). Para abrir una fila alcanza con tener cualquier
nodo de la fila de arriba. El guardado suma `off` (héroe → opciones
compradas y apagadas). A la partida solo viajan los nodos activos.

| Fila | Arma (su arma inicial) | Habilidad | Esencia (su rasgo) |
|---|---|---|---|
| 1 | Filo propio: +15 % | Habilidad A equipable | Rasgo I |
| 2 | Práctica: empieza en nivel 2 | Habilidad B equipable | Rasgo II |
| 3 | Golpe pesado (−30 % de ritmo, +60 % de daño) **o** Mano ligera (+33 % de ritmo, −15 % de daño) | Rapidez (−25 % de recarga) **o** Estela (+25 % de daño 5 s tras usarla) | Al frente (+25 % a enemigos a menos de 140 px) **o** Distancia (+25 % a más de 220 px) |
| 4 | Firma: +15 % y +1 rango | Maestría: al usarla, las armas recargan y cura 8 % | Nodo final propio del héroe |
| 5 | Solista (solo el arma inicial: nunca ofrece armas nuevas ni el arma extra de Arsenal; a cambio, +60 %) **o** Evolución libre (evoluciona sin la pasiva compañera) | Carga de sangre (cada baja −0,25 s de recarga) **o** Doble carga (guarda dos usos) | Filo de vidrio (+35 % de daño, −25 % de vida) **o** Roca (+40 % de vida, −12 % de velocidad) |

Golpe pesado y Mano ligera también cambian el ritmo de esbirros y
torretas si son el arma inicial. Con Doble carga, el uso listo queda
guardado mientras se carga el siguiente. El HUD muestra la habilidad
lista mientras haya uno guardado.

**Altar: diez mejoras por subtab.** Se suman doce, casi todas cambian
la forma de jugar:
- **Poder:** Eco final (6 % por nivel de que la baja explote y lastime
  alrededor), Primer golpe (+25 % por nivel al primer golpe de cada
  enemigo), Postura (quieto 1 s: +10 % de daño por nivel hasta moverse).
- **Supervivencia:** Barrera (un golpe sin efecto cada 30 / 22 / 15 s),
  Cosecha (cada gema cura 0,25 por nivel), Espinas (al recibir un
  golpe, los enemigos pegados reciben daño), Segundo aliento (4 s sin
  daño: +1 de vida por segundo por nivel), Paso ágil (+0,2 s de
  invulnerabilidad tras un golpe por nivel), Lazo (levantar aliados
  +30 % más rápido por nivel).
- **Partida:** Ventaja (una mejora para elegir al empezar, por nivel),
  Visión (una carta más en cada oferta) y Botín (élites y jefes: 25 %
  por nivel de dar una poción guardada).


**Protocolo 11.** Los nodos nuevos llegan al anfitrión en `meta`; para jugar juntos todos necesitan esta versión.

### 13.29 Cuatro armas que trabajan con las otras

Se desbloquean con logros nuevos:

| Arma | Logro | Qué hace | Sinergia |
|---|---|---|---|
| Reloj de arena | Relojero: 10 evoluciones | Onda alrededor que frena (escarcha) | Lo que frena recibe +20 % de todo 3 s (`SFoe.sand`) |
| Látigo de cadena | Azote: 5000 bajas | Latigazo largo a los dos costados | Tira a los enemigos hacia el héroe |
| Guadaña | Segador: 2500 bajas en una partida | Giro alrededor; +hasta 50 % con las bajas de la partida | +30 % a enemigos con un estado |
| Péndulo | Incansable: 25 partidas | Pesa que sale y vuelve (golpea a la ida y a la vuelta) | Si golpea a un enemigo con estado, estalla alrededor |

**Solista** (árbol, fila 5) quedó en: solo el arma inicial, nunca se
ofrecen armas nuevas ni el arma extra de Arsenal; a cambio, +60 %.

### 13.30 Cincuenta armas

Veinticinco armas más, armadas desde una tabla (`WeaponSpec` en el
catálogo) sobre cinco estilos: **disparo** (a los más cercanos, puede
perseguir), **arco** (cae y estalla), **zona** (daña cada 0,5 s a quien
la pisa), **onda** (alrededor del héroe) y **corte** (adelante, y atrás
con dos o más). Cada una tiene una sinergia (`WeaponSynergy`). Su número
de disparos, daño y recarga suben con el nivel. Al evolucionar suman uno
más, su segundo elemento, y la onda se repite. Los ejes de evolución
valen igual que en las demás.

Todas se desbloquean con un **Sello** (logro) más avanzado. La pantalla
de logros tiene subtabs (Armas, Héroes, Otros) y se desplaza.

Para que tantas armas no tapen las mejoras de lo que ya llevás, todas
las armas nuevas posibles comparten un peso fijo en la oferta (6 en
total).

| Arma | Estilo | Elemento → evolución | Sinergia | Sello |
|---|---|---|---|---|
| Sable hundido | corte | escarcha → rayo | +35 % a enemigos con rayo | kills 2500 |
| Arco vivo | disparo | fuego → eco | +50 % bajo 30 % de vida | kills 10000 |
| Dagas de forja | disparo | rayo → escarcha | +35 % a enemigos con escarcha | kills 20000 |
| Hacha de forja | arco | fuego → escarcha | +35 % a enemigos con escarcha | kills 40000 |
| Mosquete (evoluciona con Adrenalina) | disparo | rayo → fuego | +50 % bajo 30 % de vida | bosses 20 |
| Ballesta hundida | disparo | escarcha → eco | +25 % con cualquier estado | bosses 40 |
| Tomo hundido | zona | eco → rayo | contagia su elemento | bosses 80 |
| Tomo vivo | onda | eco → escarcha | cura al golpear | combos 400 |
| Bastón vivo | zona | escarcha → eco | deja arena (+20 %) | combos 1000 |
| Lanza viva | corte | eco → fuego | +35 % a enemigos con fuego | revives 10 |
| Martillo de guerra (evoluciona con Última trinchera) | onda | rayo → escarcha | +35 % a enemigos con escarcha | revives 25 |
| Maza viva (evoluciona con Broquel) | corte | fuego → rayo | +50 % bajo 30 % de vida | events 15 |
| Farol | zona | fuego → eco | contagia su elemento | events 30 |
| Lámpara reliquia (evoluciona con Espejo) | disparo | eco → fuego | +25 % con cualquier estado | wins 6 |
| Farol de balsa | onda | escarcha → rayo | deja arena (+20 %) | wins 10 |
| Pico de brasa | arco | fuego → rayo | contagia su elemento | runs 40 |
| Pico de escarcha | arco | escarcha → fuego | contagia su elemento | runs 60 |
| Engranaje | disparo | rayo → eco | +35 % a enemigos con eco | evolutions 20 |
| Escarcha viva | disparo | escarcha → fuego | +35 % a enemigos con fuego | evolutions 35 |
| Arena del alba | zona | eco → escarcha | deja arena (+20 %) | bestLevel 40 |
| Chile volcánico | arco | fuego → rayo | +35 % a enemigos con rayo | bestLevel 50 |
| Flor de eco | onda | eco → rayo | contagia su elemento | bestKills 3500 |
| Taladro de eco | disparo | eco → fuego | +50 % bajo 30 % de vida | bestTier 3 |
| Veta de aceite | zona | fuego → escarcha | +35 % a enemigos con fuego | bestTier 4 |
| Plano arcano (evoluciona con Chispa) | onda | rayo → eco | contagia su elemento | lastMapWins 3 |

Los disparos de estas armas llevan el índice de su arma (`wpn`) en la
fila de la red, y se dibujan con el sprite del arma.

**Protocolo 12.**

**Pasivas raras como compañeras.** Cinco armas de la tabla evolucionan
con una pasiva especial: Mosquete con Adrenalina, Plano arcano con
Chispa, Martillo de guerra con Última trinchera, Lámpara reliquia con
Espejo y Maza viva con Broquel.

**La compañera siempre llega.** Las pasivas compañeras que les faltan a
las armas que llevás (sin evolucionar) pesan el doble en la oferta. Si
pasan dos ofertas seguidas sin ninguna, la tercera trae la del arma más
avanzada (`SurvivorCatalog.partnerPity = 3`). Si los espacios de pasivas
están llenos, viene como intercambio. Las descartadas o bloqueadas no
cuentan.

**Esbirros cerca.** Solo persiguen enemigos que estén a menos de
`minionLeash` (140 px × alcance) de su héroe. Si quedan lejos, vuelven
más rápido. Sin enemigos, giran pegados al héroe.

**Legión (evolución de Esbirros).** El doble de esqueletos. Los impares
disparan desde un anillo detrás de los que muerden, a los enemigos
cercanos. Los que muerden estallan al morder (36 px, 50 % del golpe).

**Qué suma la evolución.** Las cartas de afinidad dicen la fusión con lo
que hace ("Al evolucionar suma Plasma: salta a dos enemigos y los
incendia"). La carta de evolución de Esbirros explica la Legión.

### 13.31 Online más fino, pociones, Solista por huecos y un árbol de verdad

**Cristales online.** Los cristales no tienen id. El cliente empareja
cada cristal con el más cercano del snapshot anterior (mismo tamaño,
hasta 60 px, grilla de 48 px) y lo desliza. Mientras alguno vuela hacia
un héroe (`gemsFlying`), el host manda los cristales en todos los
snapshots, no uno sí y uno no.

**Jefes siempre a la vista.** Los jefes viajan en todos los snapshots
aunque estén fuera del área de interés, así el HUD muestra su barra y la
flecha al borde de la pantalla desde cualquier distancia.

**Pociones de vida.** Aparecen a 220–440 px de un héroe al azar, cada
`potionEvery` (50 s) dividido por la cantidad de jugadores, con un tope
de 1 + jugadores en el piso. Las agarra el primero que pasa con vida
incompleta y lo cura como una poción guardada (40 %). Con la vida llena
se pasa por encima sin tomarla. Un ping (botón del medio) sobre una
poción muestra su ícono en la flecha de todos. Viajan en `po`.

**Menos zonas.** Las grietas salen cada `max(10, 20 − t/60)` s (antes
`max(6, 14 − t/60)`), de a `1 + (jugadores+1)/2 + t/300` (antes
`1 + jugadores + t/200`). Los charcos al morir en Vigilia alta bajan de
12 % a 8 %.

**PASAR.** Debajo de las ofertas normales hay un botón PASAR: no se
elige nada y se gasta la elección (`pick` con `passIndex = -2`). No
aparece en afinidades, evoluciones ni en el segundo paso de un
intercambio.

**Solista** (árbol, fila 5): el arma inicial gana +15 % (`loneEach`)
por cada hueco de arma vacío. Las armas se siguen ofreciendo; cada una
que entra le saca un 15 %. No hay forma de sacar un arma. En el HUD el
arma inicial muestra un punto menta cuando algún nodo del árbol la
potencia, y su tooltip dice qué nodos y cuánto da Solista.

**Árbol con nodos menores.** Entre cada fila del árbol hay un nodo menor
por rama (12 en total), con 5 niveles. Cada nivel cuesta
`minorCosts[fila] × (nivel)` (120/260/520/1000). La fila de arriba lo
abre, y él abre la fila siguiente. Se guardan en `ranks` y viajan como
`t:<nodo>: nivel`.

| Rama | Nodo | Por nivel |
|---|---|---|
| Arma | Afilar | arma inicial +4 % de daño |
| Arma | Compás | arma inicial recarga 3 % más rápido |
| Arma | Furia | todas las armas +2 % de daño |
| Arma | Precisión | todas las armas recargan 2 % más rápido |
| Habilidad | Foco | habilidad recarga 4 % más rápido |
| Habilidad | Respiro | la habilidad cura 2 % de la vida |
| Habilidad | Recolector | +8 % de alcance de recolección |
| Habilidad | Fervor | 4 s con +4 % de daño tras la habilidad |
| Esencia | Vigor | +5 % de vida máxima |
| Esencia | Zancada | +2 % de velocidad |
| Esencia | Cuero duro | −3 % de daño recibido |
| Esencia | Remiendo | +0,25 de vida por segundo |

La pantalla dibuja el árbol de verdad: el héroe en la raíz, tres ramas
que suben y se abren, ramas curvas que se iluminan (menta) hasta donde
está comprado y quedan tenues donde ya se puede comprar.

**Protocolo 13.**

### 13.32 PASAR aparte, segunda vida a elección y zoom en el árbol

**Elección de nivel.** Debajo de las cartas hay un panel "ESPERANDO A
· n s" con el ícono y el nombre de cada jugador que falta elegir. Debajo
de ese panel, y aparte de las cartas, van los botones de la sala:
RE-TIRAR y PASAR, en tamaño normal.

**Segunda vida (Altar).** Ya no se usa sola al caer. Caído, el jugador
aprieta ESPACIO (o el botón "ESPACIO: levantarte (n)") y se levanta con
media vida, 2 s de invulnerabilidad y una onda que empuja. Los
compañeros pueden revivirlo como siempre. Si caen todos, cada uno que
tenga una la usa solo y la partida sigue.

**Zoom del árbol.** Solo el árbol se acerca y se mueve: rueda del mouse
o botones − / +, arrastrar para moverse, y CENTRAR para volver (escala
0,6–2,5).


### 13.33 Maestría de héroe y héroes con regla propia (parte 1)

**Maestría.** Cada héroe junta experiencia propia por partida:
bajas/10 + segundos/10 + 20 por jefe + 150 si gana. El nivel n pide
50·n·(n+1) en total (máximo 20). La fila k del árbol pide maestría
0, 3, 6, 10, 15 y los nodos menores de la fila k, 1, 4, 8, 12. Una
partida guardada de antes recibe la maestría justa para lo que ya
compró. Se ve en la cabecera del árbol y en la pantalla final.

**Eco solo del Cronomante.** El resto de los héroes ya no deja ecos ni
ve el aviso. La mejora del Altar que aceleraba los ecos pasa a ser
**Repetición**: cada 40/30/20 bajas el arma principal dispara una vez
más.

**Reglas propias.** El rasgo de cada héroe es una regla que cambia cómo
se juega; los nodos del rasgo la mejoran. Se ve sobre la vida en el
HUD (fila del héroe, índice 34).

- **Guerrero, Racha:** cada baja seguida +2% de daño (máx. 25). Un golpe
  la corta; con 3 s sin bajas pierde una cada 0,4 s. Nodo I: +3%.
  Nodo II: un golpe la deja a la mitad.
- **Maga, Canalizar:** quieta carga 0,25/s (nodo I 0,4/s) hasta 1; al
  moverse gasta 0,6/s. Daño ×(1 + carga), nodo II ×(1 + 1,5·carga).
  Ya no alarga estados ni mejora combos.
- **Paladín, Juramento:** recibe 25% menos (nodo I 35%), levanta al
  doble de rápido. Los enemigos a menos de 220 px lo eligen a él; los
  aliados a menos de 160 px reciben 12,5% menos (nodo I 17,5%).
- **Tirador, Puntería:** elige antes de la partida su arma (dagas, arco
  largo o rifle; las bloqueadas, en gris) y esa arma, solo esa, dispara
  hacia el mouse. Lo demás que junte dispara solo. Sigue disparando un
  proyectil más con todas.

**Red.** Protocolo 14: el mensaje de movimiento lleva `ax`/`ay` (hacia
dónde apunta el mouse, solo si se movió); la elección del Tirador viaja
como `sw:<arma>` en los datos del jugador; la fila del héroe suma el
arma inicial (índice 35).

### 13.34 Héroes con regla propia (parte 2)

El Cronomante ya es el único con ecos (§ 13.33). El resto:

- **Berserker, Sangre:** cada baja lo cura y con poca vida pega más,
  como antes; ahora, si pasa 2 s sin matar pierde 2% de su vida máxima
  por segundo (nunca baja de 1). El HUD muestra el daño extra.
- **Elementalista, Reacción:** sin elemento al azar. Cada combo que
  provoca le acerca la habilidad 1 s (nodo I 1,5 s) y deja un campo de
  60 px que pega tres veces (0, 0,5 y 1 s) un 30% del combo; un campo
  cada 0,5 s como mucho. Combos +25% (nodo II +50%). El HUD cuenta sus
  combos.
- **Trampero, Trampas:** sus minas no se ponen solas: cada vez que
  tocaría tirar una, guarda una carga (hasta 3). Con clic izquierdo
  la tira donde apunta, a 320 px como mucho. Las minas de otros héroes
  siguen saliendo solas.
- **Ingeniera, Ingeniería:** igual con sus torretas: se cargan (hasta 3)
  y se ponen con clic. Si hay demasiadas, se va la más vieja.
- **Nigromante, Almas:** cada baja le da un alma (30, nodo I 40); cada
  alma suma 2% de daño a sus esbirros. Horda gasta todas: un esbirro
  más cada 5 mientras dura.

**Red.** Protocolo 15: nuevo mensaje `{'t':'pl','x','y'}` (dónde poner
la mina o torreta, en unidades del mundo desde el héroe). La fila del
héroe usa el índice 34 para cada regla (cargas, almas, daño, combos).

### 13.35 Armas propias, solo de su héroe

El arma con la que arranca cada héroe (espada, báculo, martillo, dagas,
hacha, tomo, prisma, minas, esbirros y torretas) nunca se le ofrece a
otro héroe, ni al subir de nivel, ni en el intercambio, ni como arma
inicial al azar del Arsenal. El arco largo y el rifle que puede elegir
el Tirador (§ 13.33) siguen abiertos para todos.

### 13.36 Cursor propio de los héroes que usan el mouse

Los héroes que apuntan o colocan con el mouse cambian el cursor del
sistema por uno propio en pixel art mientras dura la partida:

- **Tirador (Puntería):** una mira ámbar (`ui.icon_crosshair`).
- **Trampero y Francotirador/Ingeniera (Trampas, Ingeniería):** cuatro
  esquinas con un punto al centro (`ui.icon_place`), donde cae la mina o
  la torreta.

El cursor se dibuja dentro de la pantalla de juego (arte de 16 px a 4x,
por encima del HUD, sin tomar clics), así que también sale en capturas y
grabaciones. Los demás héroes usan el cursor normal.

### 13.37 Formas de evolución

Los ejes DAÑO / VELOCIDAD / ÁREA (§ 13.23) cambiaban solo números, y
VELOCIDAD les ganaba a los otros dos. Ahora la evolución ofrece tres
**formas**, que cambian cómo pelea el arma. Cada arma tiene una
**familia** según cómo ataca, y cada familia tiene sus tres formas.

En números las formas valen lo mismo: ×1,5 daño, ×1,25 área y ×0,8
recarga. La excepción es Latido: ×1,1 daño, ×0,95 área y ×0,5 recarga.

| Familia | Armas a mano | Formas |
|---|---|---|
| Disparo | báculo, hacha, lanza, dagas, ancla, ballesta, fragmento, péndulo, y las de tabla `missile` | **División**: al primer golpe se parte en tres (45 % del daño cada uno). **Lanza**: atraviesa todo, ×1,35 velocidad, ×1,15 vida. **Rebote**: salta al enemigo más cercano a 230 px que no tocó, hasta 3 veces. |
| Arco | bomba, cristal (mina), y las `lob` | **Racimo**: al estallar suelta 4 bombitas (45 % del daño, 55 % del radio). **Cráter**: deja una zona de 2,5 s (30 % del daño por tic) donde cayó. **Sismo**: 0,3 s después, una segunda onda de 1,6× el radio (50 % del daño) que empuja lejos. |
| Zona | pararrayos, vórtice, y las `zone` | **Escolta**: la zona camina hacia su héroe. **Remolino**: arrastra a 140 px/s hacia el centro a los que están a 1,3× el radio; a los jefes no. **Detonación**: al terminar estalla con 1,3× el radio y 3,5× el daño. |
| Onda | martillo, escudo, reloj de arena, guadaña, y las `pulse` | **Empuje**: tira a todos (menos jefes) hasta el borde de la onda. **Implosión**: 0,4 s después, una onda de 1,3× el radio los trae 60 % hacia el centro y les pega 60 % del daño. **Latido**: solo números (ver arriba). |
| Corte | espada, látigo, y las `slash` | **Giro**: suma los cuatro cortes en diagonal (círculo completo). **Ola**: el corte sale volando (430 px/s, 0,75 s, atraviesa, 80 % del daño). **Combo**: cada tercer golpe, cuatro cortes de 1,7× alcance y 2,5× daño. |

Las armas sin familia mantienen los ejes de antes: tomo, varita,
prisma, rifle, réplica y las insignia.

**Cómo se ven.**
- Todo disparo en vuelo deja una **estela** del color de su elemento,
  que termina en el color de la evolución. Lanza deja una estela larga
  con un núcleo blanco.
- División lleva tres puntitos adelante. Rebote lleva dos chispas
  girando y, al saltar, una estrellita del elemento.
- Racimo lleva tres bombitas alrededor. Sismo lleva un borde pesado de
  tierra.
- Cráter se ve como un charco brillante con burbujas. Escolta, con
  flechas girando en el borde. Remolino, con una espiral que se cierra.
  Detonación, con un anillo que parpadea.
- Implosión es un anillo que se cierra (`MarkKind.implode`). Ola es una
  medialuna (`ShotKind.wave`).

**Red.** La forma viaja en `evoAxis` (`arma:forma`) y en cada disparo,
como décimo valor de su fila `pr`, después del arma. Protocolo 16.

### 13.38 Rendimiento del dibujo

Ninguna de estas reglas cambia lo que se ve: con el mismo escenario, la
pantalla queda igual píxel a píxel.

- **El mundo se repinta solo en cada frame.** El HUD se reconstruye
  cuando cambia lo que muestra, es decir la vista sin el mundo: sin
  enemigos, disparos, gemas, marcas ni posiciones de héroes, y con el
  reloj en segundos enteros. Con cartas, pausa o pantalla final se
  reconstruye en cada frame, como antes.
- **Cada pieza del HUD tiene su clave.** Las piezas son la barra de
  experiencia, el reloj, el grupo, las armas, la vida, la habilidad y el
  jefe. La clave se arma con los datos que muestra esa pieza (la fila
  del héroe sin los campos que no usa). Si la clave no cambió, la pieza
  devuelve el mismo widget y no se reconstruye (`_Keep`).
- **Lo que se anima solo va en su propia capa por frame.** Son los
  carteles y el desvanecido del combo, cada uno en su lugar del HUD.
- **El texto del mundo se arma una vez y se reusa.** Cada texto se
  compone una sola vez por texto, tamaño y color (el color de 8 bits que
  igual muestra la pantalla). Son los números de daño y los nombres.
  Tope: 1200 textos guardados.
- **Las partículas recortan su tope una vez por frame.** El recorte
  saca las mismas partículas y en el mismo orden que antes.
- **Medidores en `tool/bench`.** `vigil_perf.dart` (nativo) mide la
  simulación y la red del anfitrión. `vigil_paint_test.dart` mide un
  frame con 4 héroes en una horda densa.

### 13.39 Elementos nuevos: agua, veneno y sagrado

Vigilia suma los tres elementos de Echoes of the Unwritten que le
faltaban. Ninguna arma los trae de base: **salen solo de una fusión**
(§ 13.40). La afinidad (§ 13.26) sigue ofreciendo los cuatro de siempre.

| Elemento | Estado (3 s) |
|---|---|
| Agua | **Mojado**: frena 20 %, no hace daño |
| Veneno | **Veneno**: se apila hasta 5; cada pila hace (2 + t/60) por segundo, x2 a jefes; cada golpe suma una y renueva los 3 s |
| Sagrado | **Consagrado**: el enemigo que muere con el estado cura 1 de vida a los héroes a 140 px (cada héroe, una vez cada 0,3 s) |

Reacciones nuevas, en cualquier orden, sin cambiar las de § 13.4:

| Par | Reacción | Efecto |
|---|---|---|
| Agua + rayo | **Electrocución** | aturde 0,6 s (regla de jefes de la congelación) y pega base × 1,5 |
| Agua + escarcha | **Congelación súbita** | congela 1,5 s |
| Veneno + fuego | **Explosión tóxica** | estallido de 70 px por base × (1 + 0,25 por pila); gasta las pilas |
| Eco + cualquiera | Resonancia | la de siempre |
| Agua + fuego, sagrado + cualquiera (salvo eco), veneno + escarcha/rayo/agua | ninguna | los dos estados conviven; no se gasta ninguno |

Un arma con dos elementos (evolucionada o fusionada) que reúne un par
con reacción la dispara al golpear, como las de § 13.23, con su espera
de 0,4 s. "Puro" de un elemento nuevo: veneno suma dos pilas, agua frena
35 %, sagrado dura el doble.

### 13.40 Fusión de armas

- **Cuándo.** Cada 2 minutos de partida (2:00, 4:00…) el héroe gana una
  fusión pendiente. Puede tener una sola guardada, y fusiona como mucho
  tantas veces como ranuras de arma tiene (5, o 6 con el engranaje).
- **Qué se fusiona.** Dos armas que lleva, de nivel 2 o más, que no
  estén evolucionadas ni fusionadas. Las armas propias que no disparan
  solas (esbirros y torreta) no se fusionan.
- **La oferta.** Con una fusión pendiente y al menos un par posible, la
  próxima subida de nivel ofrece hasta 3 pares (los de más nivel
  sumado) y **Más tarde**. Más tarde guarda la fusión pendiente y saca
  la oferta normal en su lugar; la próxima oferta de fusión llega con
  el próximo tic de 2 minutos.
- **Orden.** Afinidad pendiente, fusión, evolución. La fusión va antes
  de evolucionar porque un arma evolucionada ya no se fusiona; la
  afinidad va primero porque decide el elemento de la mezcla.
- **Receta fija.** El arma de índice menor del catálogo es la **base** y
  la otra el **acompañante**. La receta de un par es siempre la misma,
  para todos los jugadores y todas las versiones.
- **Resultado.** El arma fusionada ocupa la ranura de la base y libera
  la del acompañante. Su nivel es el mayor de los dos y sube con la
  base. La base dispara como siempre. El acompañante dispara a la vez,
  con su propia forma, al nivel de la base y con su recarga x1,6. Los
  dos llevan el elemento de la fusión.
- **Elemento de la fusión** (con la afinidad de cada arma, si la tiene):

  | Par | Resultado |
  |---|---|
  | igual + igual | ese elemento, puro (dos veces) |
  | sin elemento + X | X |
  | fuego + escarcha | **agua** (el hielo se derrite) |
  | fuego + eco | **veneno** (el tiempo acelerado pudre lo que quema) |
  | rayo + eco | **sagrado** (la luz del eco) |
  | fuego + rayo, escarcha + rayo, escarcha + eco | los dos elementos (reaccionan al golpear) |

- **Evolución.** Una fusionada evoluciona como su base (pasiva
  compañera de la base, formas de la familia de la base). Si su
  elemento es uno solo, la evolución le suma el segundo elemento de la
  base. El acompañante no cambia de forma.
- **Evolución, más tarde.** Toda oferta de evolución trae una cuarta
  carta, **Más tarde**: esa arma no evoluciona todavía (así se puede
  fusionar) y la subida da su oferta normal. Vuelve a ofrecerse desde el
  próximo tic de 2 minutos, después de la fusión si la hay, aunque ya no
  queden fusiones. Solo pospone esa arma. El tooltip del HUD lo dice y el
  marco dorado se apaga mientras espera. Protocolo 19: las pospuestas
  van al final de la fila del héroe.
- **Nombre.** "{base} {mezcla}": la mezcla sale del elemento de la
  fusión (por ejemplo, Espada del deshielo).
- **Recetario.** El perfil guarda los pares que fusionó alguna vez. En
  la oferta, un par conocido muestra nombre y elemento; uno nuevo
  muestra "?". El menú tiene **Recetario**: la cuadrícula de recetas
  descubiertas, con filtro por arma, y el detalle a la derecha.
- **Red.** La fila del héroe suma dos campos al final: las fusiones
  (`base:acompañante:elemento:elemento`) y `fusiones hechas × 2 + 1 si
  hay una esperando`. El estado de los enemigos suma tres bits (13
  mojado, 14 veneno, 15 consagrado). Protocolo 17.
- **Cómo se ve.** El agua deja charco con ondas y gotas, el veneno
  tiñe de verde con charco violeta y burbujas, y lo sagrado pone una
  aureola dorada sobre la cabeza. En el HUD, el arma fusionada muestra
  al acompañante chico en la esquina, con el marco del color de su
  elemento. Una fusión lista se avisa bajo las armas, solo si la
  próxima subida la va a ofrecer (hay un par posible, no se dejó para
  más tarde y no queda una afinidad por elegir).

### 13.41 Elegir siempre

Con todo al máximo (§ 13.24), cada carta de Poción guardada, Desborde y
Poción lleva debajo **ELEGIR SIEMPRE**. Desde ahí, esa mejora se toma
sola en cada subida o cofre y la partida no se detiene por ese héroe.

- Vale por héroe y por partida; en cooperativo cada uno decide lo suyo.
- Solo actúa sobre las ofertas con todo al máximo, también si traen una
  carta de cambio. Niveles pendientes, afinidades, evoluciones y
  fusiones se siguen preguntando.
- Poción guardada sin lugar (3 guardadas): toma Desborde. Al gastar una
  poción vuelve a guardar.
- Bajo las armas, el HUD muestra "Siempre: {mejora}"; un clic lo quita.
- **Protocolo 18.** Mensaje `al` (`o`: mejora o nulo) y un campo más al
  final de la fila del héroe (0 = pregunta).
