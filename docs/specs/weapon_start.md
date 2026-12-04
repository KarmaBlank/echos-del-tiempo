# Spec: elegir el arma inicial (v0.49.63)

Decisiones del dueño (02/12/2026, preguntas 10–12).

## 1. Armas base

Cada clase tiene 3 armas base (tier 0, nivel 1, precio 0; la Maga 4
desde v0.49.80). La primera
es la de siempre (`ClassDef.startWeaponId`); las otras son nuevas.

| Clase | Base | Habilidades |
|---|---|---|
| Guerrero | Espada de Bronce · **Hacha de Bronce** · **Lanza de Bronce** | giro/embestida · sismo/rompearmaduras · perforar/barrido |
| Maga | Báculo de Aprendiz · **Tomo de Aprendiz** · **Varita de Aprendiz** · **Grimorio de Aprendiz** (v0.49.80, summoner.md § 9) | chispa/cura · chispa/detener · misil/silencio · invFuego/invGolem |
| Paladín | Espada y Escudo de Novicio · **Maza y Escudo de Novicio** · **Martillo y Escudo de Novicio** | estocada/golpeEscudo/sanar · golpeEscudo/sanar · aplastar/sanar |
| Tirador | Arco Corto · **Rifle de Chispa** · **Dagas de Bronce** | venenosa/ráfaga/certero · aturdir/ráfagaTriple · tajoGemelo/dagaSaltarina |

- Números un poco debajo del arma tier 1 del mismo tipo (mismas
  habilidades, implícito más chico).
- El arte sale por tipo de arma (`<tipo>_head/_grip`): no hacen falta
  sprites nuevos.
- `GameCatalog.starterIds(clase)`: la predeterminada primero, después
  las demás tier 0 de la clase.

## 2. Elección y arma inicial del personaje

- El creador muestra pestañas con las 3 bases de la clase elegida (por
  defecto la de siempre) y sus habilidades. `CharacterRules.create(...,
  weaponId:)`; un id que no es base de esa clase usa la predeterminada.
- "Arma inicial" de un personaje (`ProgressionRules.startId/startUid`):
  la primera base de su clase que tiene; si no tiene ninguna, la
  predeterminada (que `normalize` le agrega). Se usa para equipar de
  respaldo y en reiniciar puntos o cambiar de clase.
- Protegida: no se suelta, da ni sacrifica la última base de su clase
  que le quede.
- Cualquier clase puede equipar cualquier arma si cumple nivel y
  atributos (`canEquip`, sin cambios).

## 3. Tienda

- Todas las bases de todas las clases se ven en la tienda y son
  **gratis** (precio 0, una por personaje como cualquier arma).
- Antes las de precio 0 decían "No está a la venta"; ahora eso queda
  solo para precio 0 que no sea tier 0.

## 4. Tests

`test/game_engine/weapon_start_test.dart`: bases por clase, creación
con la elegida, respaldo a la predeterminada, tienda gratis.
