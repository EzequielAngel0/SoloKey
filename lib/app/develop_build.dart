/// "SoloKey develop" (PLA-19): `--dart-define=SOLOKEY_DEVELOP=1` (`build_release.ps1 -Develop`). Es otra app que se
/// instala junto a la publicada sin tocarla: otro nombre, otro `.exe` (`windows/CMakeLists.txt`), otra carpeta de
/// datos y otro almacen seguro (salen del `ProductName` de `Runner.rc`), otro AUMID, activador de avisos, credencial de
/// Windows Hello, candado de instancia unica y entrada de arranque con Windows. Sin la bandera nada cambia.
const bool kDevelopBuild = String.fromEnvironment('SOLOKEY_DEVELOP') == '1';

/// Nombre visible de la app.
const String kAppName = kDevelopBuild ? 'SoloKey develop' : 'SoloKey';
