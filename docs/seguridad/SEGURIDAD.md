# Seguridad de SoloKey

Qué protege la app, contra qué, y lo que sigue abierto. Los controles técnicos en detalle están en
[`../arquitectura/ARQUITECTURA.md`](../arquitectura/ARQUITECTURA.md) §3 a §5; el porqué del cifrado, en
[ADR-0003](../adr/0003-cifrado-de-la-boveda.md). El modelo de amenazas de la v2, con lo que cada carril tiene que cumplir:
[`AMENAZAS_V2.md`](AMENAZAS_V2.md).

## 1. Qué cubre y qué no

| Amenaza | Cubre | Cómo |
|---|---|---|
| Roban el archivo de la bóveda o el equipo apagado | Sí | Argon2id + AES-256-GCM; sin la maestra no se abre |
| Alguien toma el equipo desbloqueado | En parte | Bloqueo por inactividad y al ir a segundo plano; revelar o copiar pide biometría o PIN |
| Capturas de pantalla y vista de apps recientes (Android) | Sí | `FLAG_SECURE` y ocultar en segundo plano (activado por defecto) |
| Portapapeles leído por otra app | En parte | Se limpia solo tras N segundos (`ClipboardService`) |
| Teclado con registro de teclas | En parte | Teclado seguro barajado para la maestra |
| Fuerza bruta de la maestra en la app | Sí | Retardos crecientes y borrado opcional tras N intentos |
| Otro equipo en la misma Wi-Fi | Sí | Mensajes de sync cifrados con `K_sync`; emparejar exige el QR |
| Malware con permisos en el equipo desbloqueado | **No** | Fuera del alcance de una app; lo dice la política de privacidad |
| Volcado de RAM con la bóveda abierta | **No** del todo | La clave se borra al bloquear; los `String` de Dart no (SEC-003) |

## 2. Hallazgos

| ID | Qué | Estado |
|---|---|---|
| SEC-001 | El código de recuperación iba al portapapeles sin limpieza | ✓ Arreglado: ya no hay `Clipboard.setData` fuera de `ClipboardService` |
| SEC-002 | El archivo temporal del export quedaba tras compartirlo | ✓ Arreglado: se borra tras el share (`vault_export_service.dart`) |
| SEC-003 | La contraseña maestra viaja como `String` (inmutable, no se puede poner a cero) | ◐ Mitigado al máximo de Dart: desde NUC-2 (2026-11-20) la bóveda se abre en el núcleo y la clave no vive en Dart (solo el `VaultHandle`; desde SEC-013, 2026-12-02, ni siquiera para la biometría). Queda el `String` que se teclea, que Dart no deja poner a cero ([ADR-0008](../adr/0008-nucleo-en-rust.md)) |
| SEC-004 | Ocultar en segundo plano venía apagado | ✓ Arreglado: `obscureOnBackground` en `true` por defecto |
| SEC-005 | El `android:label` no decía SoloKey | ✓ Arreglado |
| SEC-006 | Faltaba `allowBackup="false"` | ✓ Arreglado (también `fullBackupContent="false"`) |
| SEC-007 | El secreto TOTP quedaba en claro en el árbol de widgets | ✓ Cerrado (2026-12-03): los secretos revelados se ocultan solos y al ir a segundo plano. Desde NUC-8 (2026-11-29) el código lo calcula el núcleo desde el registro (`totp_now`) y los widgets ya no usan la semilla. Parte 1 (2026-12-03): el núcleo ya da registros redactados (`list_redacted`), un secreto a la vez (`secret`), escribe lo redactado sin perder secretos, y calcula salud y HIBP sin dar la contraseña; C (2026-12-03): detalle, nota segura, QR de exportar, copiar rápido de la lista, historial y formulario piden el valor con `revealSecret` y miran la presencia con `hasX` (`secretos_pantallas_test`). Parte 2 (2026-12-03): el repositorio lee todo redactado (lista, una credencial, historial, la agenda de rotación), la auditoría mira `hasPassword` y pide HIBP por prefijo al núcleo, y el autocompletar pide la contraseña solo de lo que rellena; `Credential.password` ya no llega a Dart salvo al revelar, copiar o editar (`secretos_test`). Lo revelado es un `String` de Dart: se suelta, no se pone a cero. Requisito de la v2 (el núcleo da el valor al revelar y se suelta al ocultar): [`AMENAZAS_V2.md`](AMENAZAS_V2.md) §RAM; **aprobado para la v2.0.0** (dueño 2026-12-02, A + C) |
| SEC-008 | La sync usa `ws://` sin TLS; la confidencialidad depende solo del cifrado por mensaje | ◐ Abierto en la v1: aceptable por el E2EE, pero se ven metadatos (tamaños, horas). ✓ Cerrado en la v2 (NUC-3, 2026-11-20): la app usa el canal Noise IK del núcleo ([ADR-0010](../adr/0010-sync-v2-canal-cifrado.md)); en claro solo el saludo `SKS2` y el descubrimiento |
| SEC-009 | **Recuperar con el código deja la bóveda ilegible**: `resetMasterPassword` deriva la clave nueva de la contraseña nueva con la sal vieja y no re-cifra nada; además cambia el código por uno nuevo que nunca se muestra y no aplica la doble codificación de la maestra | ✓ Arreglado en la v2 (NUC-2, 2026-11-20): la app recupera por el núcleo, que re-envuelve la DEK sin re-cifrar (`vault.rs`, prueba `recuperar_con_codigo_conserva_los_datos`). **En la v1.1.0 sigue roto: no usar la recuperación ahí** (reproducido: 0 de 1 credenciales legibles tras recuperar) |
| SEC-010 | `bio_master_key` es la clave de la bóveda en base64 en el almacén seguro; la biometría es solo una pantalla delante (también en el autofill) | ✓ v2 (2026-12-03): el almacén guarda una envoltura (`bio_wrapped`, A, 2026-12-02), no la DEK, y la llave de esa envoltura va sellada por una llave del sistema que exige la biometría (D: Keystore con autenticación en Android, Windows Hello en Windows; `SystemBiometricKey`); el autofill pasa por el mismo aviso. Pantallas (C, 2026-12-03): un solo aviso al desbloquear y Ajustes dice por qué no se encendió (`biometria_aviso_test`). Sigue abierto en la v1 |
| SEC-011 | Lo copiado no se marca como sensible: Android 13+ enseña la vista previa y el historial de Windows (Win+V, y su sync en la nube) lo guarda | ✓ Arreglado en la v2 (2026-12-02, D): todo lo copiado va marcado (`EXTRA_IS_SENSITIVE` en Android 13+; en Windows fuera del historial y de su nube) por `SensitiveClipboard`, y se sigue limpiando a los N segundos. En la v1 sigue abierto |
| SEC-012 | El núcleo de la v2 lee de la cabecera de la bóveda los parámetros de Argon2id y los usa sin límites | ✓ Arreglado (2026-11-20): rango acotado al crear, abrir y cambiar la maestra (piso: los de la v1; techo: 256 MiB, 8 pasadas, 8 hilos); prueba `tests/cabecera_kdf.rs` y fuzz `cabecera_kdf` en verde. El respaldo SKVE3 (NUC-7, 2026-11-29) aplica el mismo rango a los parámetros de su cabecera, que además va como AAD (fuzz `respaldo_cabecera`). Era: memoria `4294967295` KiB aborta el proceso (pide 4 TiB), iteraciones `4294967295` lo cuelgan y `8` KiB con 1 pasada se acepta (fuerza bruta barata si alguien cambia la cabecera). |
| SEC-013 | La clave de la bóveda sale del núcleo a Dart: `keyCopy` para la biometría y el autofill, y el desbloqueo remoto la envuelve en Dart (`sync_service.dart`, `_registerRemoteUnlock` y `_handleWifiUnlock`) y la entrega en base64 como texto por un `Stream` (`remote_unlock_key:`), que no se puede poner a cero | ✓ Arreglado (A, 2026-12-02): el núcleo envuelve la DEK con una llave por uso (`wrap_key`, AAD con el uso y la bóveda) y abre con `vault_open_wrapped`; fuera `key_copy` y `vault_open_with_key`. El desbloqueo por WiFi abre en el núcleo y el evento ya no lleva la clave. Pruebas en `vault.rs`, E2E `biometria_test` y `sync_v2_test` |
| SEC-014 | Tipos de Rust con secretos derivaban `Debug` (`Record` y `VaultRecord` con el JSON en claro, `SshKeyPair` con la llave privada, `OtpauthLink` con la semilla) y no había `mlock`/`VirtualLock` | ✓ Arreglado (2026-12-03, A). `Debug` a mano en esos cuatro y en `TotpNow` (el código vigente): muestran `<oculto, N bytes>`; `tests/debug_sin_secretos.rs` (en rojo antes). `Zeroizing` ya se oculta solo desde `zeroize` 1.9. La DEK de la bóveda abierta vive en `LockedKey` (`locked.rs`): página propia del tamaño del SO, `mlock` + `MADV_DONTDUMP` en Linux y Android, `VirtualLock` en Windows; si el SO no deja, abre igual sin bloquear. `tests/clave_bloqueada.rs` mide `VmLck` en Linux (en rojo sin el bloqueo); en Windows solo se compila y abre bóvedas en las E2E. Límites: no cubre la hibernación ni el volcado de Windows, ni los buffers de Argon2id ni la KEK de paso, ni lo que ya está en Dart. Es el único `unsafe` del núcleo (`#![deny(unsafe_code)]` salvo ahí y el puente generado) |
| SEC-015 | El contador de intentos fallidos vive en Dart (`brute_force_guard.dart`) y el plazo de espera se mide con la hora del sistema: atrasarla acorta la espera | ✓ Arreglado (A, 2026-12-03): la cuenta vive en el núcleo (`attempts.rs`, archivo `intentos` junto a la bóveda) y se suma antes de Argon2id; el plazo se mide con reloj monótono en memoria (reiniciar lo empieza entero; en Android se detiene con el equipo dormido: dura más, nunca menos). Con plazo, `vault_open` devuelve `lockedOut` sin derivar. Pruebas en `attempts.rs` y `api/vault.rs`, E2E `intentos_test` |
| SEC-016 | La migración deja la copia de la v1 (`respaldo-v1-<fecha>` en la carpeta de datos) sin decirlo ni dejar borrarla, y la copia lleva `recovery_encrypted_master`: el código de recuperación de la v1, que la app da por muerto tras migrar, abre los secretos de ese día | ✓ La copia ya no lleva el código (A, 2026-12-02): el núcleo solo copia `V1_BACKUP_KEYS` (`migrate_v1.rs`, prueba `la_copia_no_lleva_el_codigo_de_recuperacion_viejo`). Lo de C ✓ (2026-12-02): la bóveda avisa una vez y Ajustes dice dónde queda la copia y la borra (`migracion_v1_test`) |
| SEC-017 | Android 12+ copia los datos de la app de un equipo a otro aunque `allowBackup="false"` (`targetSdk` 36 y sin `android:dataExtractionRules`) | ✓ v2 (2026-12-03): `android:dataExtractionRules` (`res/xml/data_extraction_rules.xml`) excluye los nueve dominios en `cloud-backup` y en `device-transfer`; `tool/probar-extraccion.sh` lo comprueba en el APK con `aapt2` (en rojo sin la línea del manifiesto). Era baja: viajaba la bóveda cifrada |
| SEC-018 | En Windows nada impide capturar la ventana con un secreto a la vista (`SetWindowDisplayAffinity` con `WDA_EXCLUDEFROMCAPTURE`) | ✓ Canal (2026-12-02, D): `CaptureGuard.hold()` saca la ventana de las capturas mientras haya un secreto a la vista (`captura_test`). Pantallas (2026-12-03, C): `CaptureShield` en el detalle revelado, `SecretField` con el ojo abierto, el código de recuperación, la contraseña en grande y el QR de exportar el autenticador (`vault_e2e_test`). El código de 6 dígitos del autenticador sigue sin esto (dura 30 s) |

Los hallazgos 001 a 007 son de la auditoría del 2026-03-30 (v1.0.0); su estado se comprobó en el código el 2026-11-14. El
SEC-008 salió al revisar la arquitectura ese mismo día. SEC-009 a 011 salieron del modelo de amenazas de la v2 (SEG-1,
2026-11-15); SEC-012, del fuzz del núcleo (SEG-2, 2026-11-19). SEC-013 a 018 salieron del repaso del modelo de
amenazas contra la v2 construida (SEG-3, 2026-11-30).

## 3. Reglas que no se rompen

- Nada de secretos en logs (`print`, `debugPrint`, errores, analítica). Lint `avoid_print` activo, y el canario de las E2E (CAL-9, `tool/canario.dart`) pone rojo si un secreto de la prueba sale en la consola o el logcat.
- Solo infraestructura cifra; la clave maestra vive en RAM lo mínimo.
- Ningún cambio al formato de la bóveda sin vectores de prueba de la versión anterior.
- Las pruebas de integración van con datos aislados (`SOLOKEY_DATA_DIR`, NUC-6) y aun así solo con `run_integration_tests.ps1`.

## 4. Lo que falta

| Qué | Dónde |
|---|---|
| Cumplir los requisitos del modelo de amenazas | Cada carril, fila por fila: [`AMENAZAS_V2.md`](AMENAZAS_V2.md) |
| La llave SSH privada que genera el núcleo (NUC-9) pasa por el formulario de Dart para mostrarse y guardarse; la cripto ya no está en Dart (sin `cryptography` ni `otp`) | C, si se quiere: [`../sesiones/A.md`](../sesiones/A.md) §Necesita |
| Escaneo diario de dependencias (OSV, `pub outdated`, Dependabot) | La sesión general: `tool/escaneo-deps.ps1` (PLA-6); alertas de Dependabot encendidas, sin *security updates* automáticas, y PR de versiones contra `develop` (`.github/dependabot.yml`, PLA-7) |
| Passkeys reales (WebAuthn) | Plan y riesgos en [`WEBAUTHN.md`](WEBAUTHN.md); sin carril todavía |
