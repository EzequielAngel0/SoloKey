; Instalador de SoloKey (escritorio Windows) — Inno Setup 6.
; Empaqueta la salida portable de dist/windows en un SoloKey-<ver>-setup.exe.
;
; Compilar:  ISCC.exe /DMyAppVersion=1.0.0 windows\installer\SoloKey.iss
; (build_release.ps1 -Target inno lo hace automaticamente, tras compilar Windows.)
;
; AppUserModelID en los accesos directos = el mismo que fija el runner nativo
; (windows/runner/main.cpp: SetCurrentProcessExplicitAppUserModelID), para que
; los toasts de notificacion salgan con icono y titulo "SoloKey".

#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

; Carpeta con el build portable de Windows (exe + DLLs + data). build_release.ps1
; la pasa con /DSourceDir=<ruta del Release>; por defecto apunta al build local.
#ifndef SourceDir
  #define SourceDir SourcePath + "\..\..\build\windows\x64\runner\Release"
#endif

#define MyAppPublisher "Angel Ezequiel Barbosa Lomeli"
; "SoloKey develop" (PLA-19, /DDevelop, build_release.ps1 -Develop): otra app que se instala junto a la publicada.
; Todo lo que la identifica cambia: AppId, nombre, .exe, AUMID y activador (los mismos que main.cpp y
; notification_service.dart con SOLOKEY_DEVELOP).
; El activador COM de los avisos (PLA-17) es _kWindowsActivatorGuid de lib/core/services/notification_service.dart.
#ifdef Develop
  #define MyAppGuid "F43A42B0-839B-4E74-B1AC-4001F14CFB5D"
  #define MyAppName "SoloKey develop"
  #define MyAppExeName "SoloKey-develop.exe"
  #define MyAppId "com.angelezequiel.solokey.develop"
  #define MyActivatorGuid "7eab4bfc-b0ce-486b-8a1e-33e7aabef124"
  #define MyOutputName "SoloKey-develop-" + MyAppVersion + "-setup"
#else
  #define MyAppGuid "8570E795-279E-4AB7-89D1-3427F181D82F"
  #define MyAppName "SoloKey"
  #define MyAppExeName "SoloKey.exe"
  #define MyAppId "com.angelezequiel.solokey"
  #define MyActivatorGuid "83b37c09-441c-4fac-a098-7efee4487cb0"
  #define MyOutputName "SoloKey-" + MyAppVersion + "-setup"
#endif

[Setup]
AppId={{{#MyAppGuid}}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
OutputDir={#SourcePath}\..\..\dist
OutputBaseFilename={#MyOutputName}
SetupIconFile={#SourcePath}\..\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; Instalacion per-user (sin UAC). La boveda queda en el %APPDATA% del usuario,
; misma ubicacion que al correr el .exe portable.
PrivilegesRequired=lowest
; Actualizaciones en sitio: mismo AppId => Inno reemplaza solo los binarios en
; {app} y NUNCA toca la boveda en %APPDATA%, asi que las credenciales se
; conservan (Drift migra el esquema solo al abrir la version nueva).
;
; NOTA: NO usamos CloseApplications/Restart Manager. SoloKey vive en la bandeja
; con la ventana oculta y reintercepta WM_CLOSE (prevent-close => se oculta en
; vez de salir), por lo que el Restart Manager solo cierra ventanas visibles y
; deja vivo el proceso en segundo plano, que sigue bloqueando el .exe/DLLs. En
; su lugar el [Code] de abajo hace taskkill /F del proceso antes de copiar.

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
; Regla de firewall entrante para el servidor de sync (vinculacion/sync con el
; celular en la red local). Opt-in: agrega la regla con una unica elevacion UAC.
Name: "firewall"; Description: "Permitir sincronizacion con el celular en la red local (regla de firewall)"; GroupDescription: "Red local:"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "*.pdb,*.msix"; Flags: ignoreversion recursesubdirs createallsubdirs

; PLA-12: acceso que dejaba local_notifier (AUMID "SoloKey") apuntando al exe con que se abrio la
; primera vez; si ese exe ya no existe, la barra de tareas muestra un icono generico. La app ya no lo crea.
[InstallDelete]
Type: files; Name: "{userprograms}\{#MyAppName}.lnk"

; PLA-17: flutter_local_notifications registra el AUMID para los avisos (nombre, icono y su activador COM) y
; los ajustes de aviso de Windows. No se crean aqui (los escribe la app); al desinstalar se borran.
[Registry]
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\{#MyAppId}"; Flags: uninsdeletekey dontcreatekey
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\PushNotifications\Backup\{#MyAppId}"; Flags: uninsdeletekey dontcreatekey
; Tocar un aviso con la app cerrada: Windows arranca el .exe como servidor COM del activador (el mismo GUID que
; _kWindowsActivatorGuid de notification_service.dart) y la app, al iniciar, recibe el toque.
Root: HKCU; Subkey: "Software\Classes\CLSID\{{{#MyActivatorGuid}}"; ValueType: string; ValueName: ""; ValueData: "{#MyAppName}"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\CLSID\{{{#MyActivatorGuid}}\LocalServer32"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"""; Flags: uninsdeletekey

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; AppUserModelID: "{#MyAppId}"
Name: "{userdesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; AppUserModelID: "{#MyAppId}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
// Cierra a la fuerza cualquier instancia de SoloKey (incluida la que vive
// oculta en la bandeja, que reintercepta WM_CLOSE y no saldria sola), para
// liberar el .exe/DLLs antes de reemplazarlos. Es seguro: la app persiste cada
// cambio de forma transaccional (SQLite/Keystore) y la clave en RAM es efimera.
procedure KillRunningApp;
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /T /IM {#MyAppExeName}', '',
    SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

// Se ejecuta justo antes de copiar archivos (tras pulsar "Instalar").
function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  KillRunningApp;
  Result := '';
end;

// Al desinstalar: recordar que la boveda NO se borra y ofrecer exportar un
// respaldo cifrado (.skvault) ANTES de continuar. El respaldo restaurable solo
// puede hacerlo la app (necesita la contrasena maestra para descifrar), por eso
// abrimos SoloKey en vez de copiar archivos crudos (los secretos viven cifrados
// en el Keystore de Windows, no solo en la carpeta de datos).
function InitializeUninstall(): Boolean;
var
  Answer, ResultCode: Integer;
begin
  Answer := MsgBox(
    'Antes de desinstalar SoloKey:' + #13#10 + #13#10 +
    'Tus credenciales y archivos cifrados NO se eliminan al desinstalar.' + #13#10 +
    'Para conservarlos de forma restaurable, exporta un respaldo desde la app:' + #13#10 +
    'Ajustes > Transferir datos > Exportar (.skvault).' + #13#10 + #13#10 +
    'SI: abrir SoloKey ahora para exportar (se cancela la desinstalacion).' + #13#10 +
    'NO: desinstalar de todos modos.' + #13#10 +
    'CANCELAR: no desinstalar.',
    mbConfirmation, MB_YESNOCANCEL);

  if Answer = IDYES then
  begin
    // Abrir la app para exportar y cancelar esta desinstalacion; el usuario
    // vuelve a desinstalar cuando termine su respaldo.
    ShellExec('open', ExpandConstant('{app}\{#MyAppExeName}'), '', '',
      SW_SHOW, ewNoWait, ResultCode);
    Result := False;
    exit;
  end;

  if Answer = IDCANCEL then
  begin
    Result := False;
    exit;
  end;

  // IDNO: continuar. Matamos el proceso para no dejarlo bloqueando la carpeta.
  KillRunningApp;
  Result := True;
end;

// Regla de firewall ENTRANTE basada en el programa (cubre el rango de puertos
// dinamico 8283+ del servidor Shelf). El instalador es per-user (sin admin), asi
// que elevamos SOLO este paso con 'runas' (un UAC). Si el usuario cancela, el
// sync sigue siendo posible cuando Windows muestre su propio aviso de firewall.
procedure AddFirewallRule;
var
  ResultCode: Integer;
begin
  ShellExec('runas', ExpandConstant('{sys}\netsh.exe'),
    ExpandConstant('advfirewall firewall add rule name="{#MyAppName} Sync" dir=in action=allow program="{app}\{#MyAppExeName}" enable=yes profile=private,domain'),
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('firewall') then
    AddFirewallRule;
end;

// Limpia la regla al desinstalar (elevado; si se cancela, no es critico).
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ResultCode: Integer;
begin
  if CurUninstallStep = usUninstall then
    ShellExec('runas', ExpandConstant('{sys}\netsh.exe'),
      ExpandConstant('advfirewall firewall delete rule name="{#MyAppName} Sync"'),
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;
