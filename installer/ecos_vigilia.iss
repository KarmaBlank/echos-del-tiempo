; Instalador de Ecos del Tiempo: Vigilia (Inno Setup 6), el survivor co-op
; del repo. Ver docs/specs/vigil_distribution.md.
;
; Lo compila tool/release.ps1 -Juego Vigilia:
;   ISCC.exe /DAppVersion=0.1.0 /DSourceDir=<bundle Release> /DRuntimeDir=<DLLs MSVC>
;            /DOutputDir=<dist> installer\ecos_vigilia.iss
;
; - Instalación por usuario, sin admin: %LOCALAPPDATA%\Programs\Ecos del Tiempo Vigilia.
;   Otra carpeta, otro AppId, otro ejecutable, otros accesos y otra entrada
;   de desinstalación que los demás juegos: conviven instalados.
; - AppId FIJO, propio de Vigilia: NO CAMBIARLO NUNCA (es lo que hace que
;   una versión nueva se instale encima de la anterior) y nunca igualarlo
;   al de otro .iss (pisaría a ese juego).
; - Ejecutable propio (EchoesOfTheUnwrittenVigil.exe): release.ps1 lo
;   compila con ECHOES_BINARY_NAME (windows/CMakeLists.txt). Así el
;   Restart Manager del instalador cierra solo Vigilia, nunca el RPG.
; - La partida guardada vive en %APPDATA%\EcosDelTiempo-Vigilia (fuera de {app}):
;   ni la actualización ni la desinstalación la tocan.
; - Parámetro propio /RELAUNCH: en modo silencioso, abre el juego al
;   terminar (lo usa el auto-actualizador).

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef AppVersionNumeric
  #define AppVersionNumeric AppVersion
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif
#ifndef RuntimeDir
  #define RuntimeDir "..\dist\runtime"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

#define AppName "Echoes of the Unwritten Vigil"
; Sin ":" (no vale en rutas de Windows).
#define AppDirName "Ecos del Tiempo Vigilia"
#define AppExe "EchoesOfTheUnwrittenVigil.exe"

[Setup]
AppId={{A8CB53CE-B364-40DF-9D10-3908155A68E4}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=KarmaBlank
AppPublisherURL=https://github.com/KarmaBlank/echos-del-tiempo
AppUpdatesURL=https://github.com/KarmaBlank/echos-del-tiempo/releases
VersionInfoVersion={#AppVersionNumeric}
VersionInfoProductName={#AppName}
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#AppDirName}
DisableDirPage=yes
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
OutputDir={#OutputDir}
OutputBaseFilename=EcosDelTiempo-Vigilia-Setup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
; Cierra el juego si está abierto (Restart Manager) — también en /VERYSILENT
; con /CLOSEAPPLICATIONS. No lo reabre el RM: lo hace [Run] con /RELAUNCH.
CloseApplications=force
CloseApplicationsFilter=*.exe,*.dll
RestartApplications=no

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[InstallDelete]
; Una actualización reemplaza el bundle entero: sin restos de la versión
; anterior (assets renombrados, plugins que ya no están).
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "*.lib,*.exp,*.pdb,*.ilk"; Flags: ignoreversion recursesubdirs createallsubdirs
; Runtime de MSVC app-local (msvcp140, vcruntime140, vcruntime140_1): el
; .exe y los plugins lo importan y no todas las PCs tienen el redist.
Source: "{#RuntimeDir}\*.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; Instalación con ventana: casilla "Ejecutar Echoes of the Unwritten Vigil".
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
; Actualización silenciosa pedida por el juego: lo vuelve a abrir.
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: ShouldRelaunch

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
function HasParam(const Name: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), Name) = 0 then
    begin
      Result := True;
      Exit;
    end;
end;

function ShouldRelaunch(): Boolean;
begin
  Result := WizardSilent() and HasParam('/RELAUNCH');
end;

