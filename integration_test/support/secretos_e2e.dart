/// Los secretos que teclean o guardan las E2E (CAL-9), en un solo lugar.
///
/// `tool/canario.dart` lee este archivo (cada `const nombre = '...';` de una linea) y los busca en el logcat y en
/// la salida de `flutter test`: si la app escribe uno en un log, la corrida sale en rojo con el nombre, nunca el
/// valor. Los de la boveda de la v1 los lee de `test/vectores/v1/vectores.json`. Un secreto nuevo en una E2E va aqui.
/// Solo comillas simples y sin escapes: el canario no interpreta Dart.
library;

const maestraVaultE2e = 'TestVault#2026';
const maestraLetra200 = 'Una-contrasena-maestra-larga#2026-para-letra-grande';
const maestraTableta = 'Una-contrasena-maestra-larga#2026-para-tableta';
const claveAntigua = 'Rio-Seco-Papel-77#';
const claveRespaldo = 'respaldo e2e';
const claveRespaldoMal = 'respaldo e3e';
const claveCsv = 'clave e2e';
const codigoRecuperacionMal = 'AAAA-BBBB-CCCC';
const semillaTotp = 'JBSWY3DPEHPK3PXP';
const numeroCliente = '0012345678901234';
const llavePrivadaVault = 'e2e-private-key';
const llavePrivadaLetra200 = 'l200-private-key';
const maestraSeguridad = 'Seguridad-Oculta#2026-e2e';
const tokenDesbloqueoWifi = 'CQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQk=';
const maestraSecretos = 'Redaccion-Nucleo#2026-e2e';
const claveSecretos = 'Banco-Redactado#2026';
const claveSecretosNueva = 'Banco-Cambiada#2027';
const pinSecretos = '4321-pin-e2e';
const llavePrivadaSecretos = 'sec007-private-key';
const fraseSecretos = 'frase-ssh-e2e';
const notaSecretos = 'combinacion de la caja 12-34';
const maestraAvisoBiometria = 'Aviso-Biometria#2026-e2e';
const semillaSecretos = 'JBSWY3DPEHPK3PXP';
