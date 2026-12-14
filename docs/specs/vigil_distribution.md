# Distribución de Ecos del Tiempo: Vigilia (instalador y auto-actualización)

Vigilia (el survivor co-op, `lib/games/survivor/`, spec `survivor.md`) se
reparte igual que los otros juegos del repo (`distribution.md`, sobre todo
§ "Dos juegos, un repo"): un instalador de Windows por usuario, sin admin,
y un aviso de actualización dentro del juego que baja e instala la versión
nueva desde GitHub Releases. Este spec dice solo lo que Vigilia tiene de
propio; el resto (verificación SHA-256, `/RELAUNCH`, runtime MSVC
app-local, seguridad) es exactamente lo de `distribution.md`.

## Qué tiene de propio

| | Ecos del Tiempo | Travesía | **Vigilia** |
|---|---|---|---|
| Flavor | `main_p2p.dart` | `main_roguelike.dart` | `main_survivor.dart` |
| Versión | `app_version.dart` (= pubspec) | `travesia_version.dart` | `lib/app/vigil_version.dart` (propia, desde 0.1.0) |
| Tag | `vX.Y.Z` | `travesia-vX.Y.Z` | `vigil-vX.Y.Z` |
| Release | el "latest" del repo | `--latest=false --prerelease` | `--latest=false --prerelease` |
| Canal | `ReleaseChannel.mundo` | `ReleaseChannel.travesia` | `ReleaseChannel.vigil` |
| Instalador | `ecos_del_tiempo.iss` | `ecos_travesia.iss` | `installer\ecos_vigilia.iss` → `EcosDelTiempo-Vigilia-Setup-X.Y.Z.exe` |
| AppId | `{4C7488FB-…}` | `{BD419CB8-…}` | `{A8CB53CE-B364-40DF-9D10-3908155A68E4}` |
| Ejecutable | `EchoesOfTheUnwritten.exe` | `EchoesOfTheUnwritten.exe` | `EchoesOfTheUnwrittenVigil.exe` |
| Nombre (ventana, accesos, desinstalar) | Echoes of the Unwritten | Echoes of the Unwritten Paradox | Echoes of the Unwritten Vigil |
| Carpeta | `%LOCALAPPDATA%\Programs\Ecos del Tiempo` | `…\Ecos del Tiempo Travesia` | `…\Ecos del Tiempo Vigilia` |
| Datos | `%APPDATA%\EcosDelTiempo` | `%APPDATA%\EcosDelTiempo-Travesia` | `%APPDATA%\EcosDelTiempo-Vigilia` (`SurvivorSaveStore`) |

- El AppId de Vigilia no se cambia nunca y no se repite en otro `.iss`.
- La partida (`vigil_save.json`) vive fuera de `{app}`: actualizar o
  desinstalar no la toca.
- Nombre público (confirmado por el dueño, 13/12/2026): "Echoes of the
  Unwritten Vigil". Vive en `AppName` del `.iss` y `$DisplayName` de
  `release.ps1`; si algún día cambia, el AppId y la carpeta no se tocan,
  así la actualización sigue cayendo encima.

## Ejecutable propio

Los tres juegos compilan el mismo `windows/` de Flutter. Para que Vigilia
tenga su `.exe` (y que el Restart Manager del instalador cierre solo
Vigilia, nunca el RPG abierto al lado), `windows/CMakeLists.txt` lee dos
variables de entorno al configurar:

- `ECHOES_BINARY_NAME`: nombre del ejecutable (sin `.exe`).
- `ECHOES_DISPLAY_NAME`: título de la ventana y nombres del recurso de
  versión (`FileDescription`, `ProductName`; `InternalName` y
  `OriginalFilename` siguen al ejecutable).

Sin ellas (`flutter run`, builds de siempre) todo queda como antes:
`EchoesOfTheUnwritten.exe`, "Echoes of the Unwritten". La línea literal
`set(BINARY_NAME "EchoesOfTheUnwritten")` tiene que seguir primera: es la
que lee `flutter run` para encontrar el exe.

`tool/release.ps1` las pone solo durante `flutter build windows` y, antes
de compilar, borra los `.exe` que haya en `build\windows\x64\runner\Release`
(la carpeta de build es la misma para todos los juegos: sin esto el
instalador de uno se llevaría el exe de otro). Después verifica que el
bundle tenga exactamente un `.exe`, el del juego.

## Publicar Vigilia

```powershell
.\tool\release.ps1 -Juego Vigilia -Version 0.1.0 -Notes "..." -DryRun   # arma el instalador, no publica
.\tool\release.ps1 -Juego Vigilia -Version 0.1.0 -Notes "..."           # publica
```

Las pruebas del release de Vigilia son solo `test/games`,
`test/core/update` y `test/i18n` (unos segundos); `flutter analyze` sigue
siendo de todo el repo. Los otros juegos corren todas en sus releases.

Con `-Juego Vigilia`: escribe solo `lib/app/vigil_version.dart` (el
pubspec no se toca; el build number del exe es el del pubspec), compila
`main_survivor.dart` con el exe propio, usa `installer\ecos_vigilia.iss`,
tag `vigil-vX.Y.Z`, título "Ecos del Tiempo: Vigilia vigil-vX.Y.Z",
capturas de `docs\release_shots\vigil-vX.Y.Z` y
`docs\release_shots\vigil-base`, y publica con `--latest=false
--prerelease`: el "latest" del repo sigue siendo de Ecos del Tiempo y su
actualizador no ve nunca a Vigilia. Commit `chore(release): vigil-vX.Y.Z`.
Como los demás, publicar exige `main` limpio y al día con `origin/main`.

## Actualización en el juego

- `ReleaseChannel.vigil` (`lib/core/update/release_channel.dart`): lista
  `GET /releases?per_page=100`, se queda con los tags `vigil-v*`, toma la
  semver más alta (prereleases incluidos, porque todos los releases de
  Vigilia salen como prerelease) y exige un instalador
  `EcosDelTiempo-Vigilia-Setup-*.exe` con su `.sha256`. Un tag de otro
  juego nunca cuenta para Vigilia, y un `vigil-v*` nunca cuenta para los
  otros dos.
- El composition root (`main_survivor.dart`) inyecta un
  `GitHubUpdateService(currentVersion: vigilVersion, channel:
  ReleaseChannel.vigil)` en `SurvivorDeps.updates`. Vigilia no usa
  `GameEdition` (no arma el stack compartido del RPG); su canal lo decide
  solo su flavor.
- Pantalla de título, debajo de los controles: `SurvivorUpdateBadge`
  (`lib/games/survivor/presentation/survivor_update_badge.dart`), que usa
  el `UpdateController` compartido:
  - sin buscar: `v0.1.0` + `BUSCAR ACTUALIZACIÓN`;
  - al día: `v0.1.0 · al día` + `BUSCAR ACTUALIZACIÓN`;
  - versión nueva: línea dorada "Versión nueva vX.Y.Z disponible" +
    `ACTUALIZAR` (baja, verifica, cierra el juego, el instalador lo
    reabre con `/RELAUNCH`);
  - descargando: porcentaje; instalando: aviso de que se cierra solo;
  - sin red o error: línea apagada + `REINTENTAR` (vuelve a buscar o
    reintenta la descarga). Nunca bloquea jugar.
  - fuera de Windows: avisa la versión nueva sin botón de instalar.
- Busca sola al abrir solo en builds release (lo que reciben los amigos);
  en desarrollo, con el botón.
- Textos: `ui.survivor.update.*` (es-AR, en; zh-Hans vacío). Los motivos
  de error del servicio compartido (en castellano, deuda previa) no se
  muestran en Vigilia: se muestra un texto genérico propio.

## Tests

- `test/core/update/release_channel_test.dart`: prefijos de los tres
  canales, sin cruces.
- `test/core/update/update_service_test.dart` § "canal Vigilia":
  elige la `vigil-v*` más alta, ignora otros juegos e instaladores ajenos.
- `test/games/survivor/survivor_update_badge_test.dart`: estados del aviso.
