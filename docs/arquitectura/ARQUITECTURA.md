# Arquitectura de SoloKey (v2)

Cómo está hecha la app **hoy** (v2.0.0). Es el documento central: los demás de esta carpeta amplían un tema y las decisiones
con su porqué están en [`../adr/`](../adr/README.md). Si algo de aquí no coincide con el código, **manda el código** y se corrige
este archivo.

## 1. Vista general

```mermaid
flowchart LR
  subgraph App["App Flutter (Android y Windows, un solo código)"]
    UI["Presentación<br/>pantallas + Riverpod"] --> APP["Aplicación<br/>casos de uso"]
    APP --> DOM["Dominio<br/>entidades freezed + contratos"]
    APP --> INF["Infraestructura<br/>cripto, bóveda, almacén seguro, sync"]
  end
  INF --> DB[("Bóveda v2 (núcleo Rust)<br/>SQLite, todo cifrado")]
  INF --> KS[("Almacén seguro del SO<br/>Keystore / DPAPI")]
  INF <-->|"WebSocket en la LAN<br/>canal Noise cifrado"| PAR["Otro dispositivo<br/>emparejado"]
```

- **Local-first, sin servidor ni cuentas** ([ADR-0001](../adr/0001-local-first-sin-nube.md)): nada sale del equipo salvo la sync
  P2P en la red local y la consulta opcional a HaveIBeenPwned (k-anonimato, solo 5 caracteres del SHA-1).
- **Solo infraestructura cifra**: presentación y dominio llaman a `ISecurityService`; nunca tocan claves ni bytes cifrados.

## 2. Capas y carpetas

| Capa | Dónde | Qué hay |
|---|---|---|
| Arranque y DI | `lib/main.dart`, `lib/app/` | `runZonedGuarded`, get_it + injectable (`app/di/`), puente get_it a Riverpod (`provider_overrides.dart`) |
| Rutas | `lib/router/` | go_router 18; guard que manda a `/unlock` si la sesión está bloqueada |
| Tema | `lib/theme/` | Tinta y papel: `app_palette.dart` (color por rol, claro y oscuro), `app_tokens.dart` (espacio, esquinas, sombra, movimiento), `app_theme.dart` (claro, oscuro y sistema; Atkinson Hyperlegible) |
| Compartido | `lib/shared/` | Widgets comunes, teclado seguro, extensiones |
| Núcleo | `lib/core/` | `domain/`, `infrastructure/` (security, vault, clipboard, rust), `services/` (respaldos, importación, auditoría, recuperación, rotación, notificaciones), `presentation/` |
| Funciones | `lib/features/<f>/{domain,application,infrastructure,presentation}` | autofill, credentials, folders, passkeys, password_generator, secure_files, settings, sync, vault_access, vault_transfer |
| Idiomas | `lib/l10n/` | ARB es/en, plantilla `app_es.arb` (español fuente); sin traducción, cae al inglés |

Reglas: modelos inmutables (freezed); un caso de uso por acción; los widgets no llaman a get_it salvo en el arranque.

## 3. Criptografía

| Pieza | Cómo | Dónde |
|---|---|---|
| Derivación de la clave | Argon2id, 64 MiB, 3 iteraciones, paralelismo 4, 32 bytes; sal de 32 bytes por bóveda. Parámetros acotados (SEC-012) | Núcleo Rust: `rust/solokey-core/src/crypto.rs` (crate `argon2`) |
| Cifrado | AES-256-GCM, nonce aleatorio de 12 bytes por operación; blob `nonce ‖ ciphertext ‖ tag` | Núcleo Rust (crate `aes-gcm`); lo que entra se pone a cero (`zeroize`) |
| Puente | `SecurityServiceImpl` llama al núcleo por `flutter_rust_bridge` 2; corre en el pool de hilos del puente y la interfaz no se bloquea. Lo carga `initRustCore()` desde `configureDependencies` | `security_service_impl.dart`, `rust_core.dart`, `lib/core/infrastructure/rust/` (generado) |
| Librerías nativas | `solokey_core.dll` (cruzada con `cargo-xwin`) y `libsolokey_core.so` por ABI (`cargo-ndk`) en `rust/dist/`, sin versionar: `.\tool\build.ps1 -Nucleo -Salida rust\dist`. CMake copia la DLL junto al `.exe` y Gradle toma `jniLibs/`; los dos fallan con un aviso si falta. El puente se regenera con `.\rust\puente.ps1` | `windows/CMakeLists.txt`, `android/app/build.gradle.kts` |
| Verificar la maestra | La clave de la bóveda (DEK) va envuelta con la de la maestra: si no abre, la maestra es incorrecta. Ni la contraseña ni su hash se guardan | Núcleo: `vault.rs` (§4.1) |
| Clave en RAM | Vive en el núcleo y no sale (SEC-013): la DEK de la bóveda abierta en una página propia bloqueada (`LockedKey`, `mlock`/`VirtualLock`, fuera de volcados en Linux y Android; si el SO no deja, sin bloquear) y lo demás en `Zeroizing`; `Debug` de los tipos con secretos los oculta (SEC-014); `SessionManager` guarda solo el `VaultHandle` y bloquear lo cierra (el núcleo pone a cero la clave y el índice). Biometría y desbloqueo por WiFi usan envolturas (§4.1) | `session_manager.dart`, `vault_store.dart` |
| Importar de otro gestor | El núcleo lee el CSV (Chrome, Bitwarden, Firefox, genérico) y el texto con `otpauth://` (`importer.rs`, límites de tamaño) y los deja en el mismo objeto que un respaldo: vista previa y `backup_import`. El formulario lee el QR con `otpauth_parse` | Núcleo; `vault_export_service.dart` (`openImport`) |
| TOTP y SSH | El núcleo da el código TOTP desde el registro (`totp.rs`, §4.1) y genera los pares Ed25519 en formato OpenSSH (`ssh.rs`, `ed25519-dalek`; las ECDSA P-256 y las RSA no se generan, solo se convierten al importar y exportar). Dart no tiene cripto propia | Núcleo; `vault_store.dart`, `ssh_key_generator_service.dart` |
| Doble sobre | Registros marcados se cifran otra vez con su propio Argon2id + AES-GCM; revelar pide re-autenticación | `double_envelope_service.dart` |
| Recuperación | Código mostrado una vez; envuelve la DEK en la cabecera. Paso 1 lo comprueba (`vaultCheckRecovery`), paso 2 pone la maestra nueva (`vaultRecover`) sin re-cifrar nada | `recovery_service.dart`, núcleo |
| Secretos fuera de la lista | El núcleo redacta (`secrets.rs`): `list_redacted` da cada credencial con sus secretos en `null` y sus rutas en `_secrets`; `secret(id, ruta)` da uno al revelar o copiar; `put` de un redactado conserva lo guardado; la sync rechaza un registro con la marca. Débil y reusada con una sola regla en `password_audit.rs`, que usan la auditoría y el aviso de la lista; HIBP por prefijo (`hibp_prefix` y `hibp_count`: la contraseña no pasa por Dart). La app lee todo redactado (`CredentialRepositoryImpl`, la agenda de rotación, la auditoría) y pide un secreto con `revealSecret`; solo guardar lee el registro entero, para la versión del historial (SEC-007) |
| Fuerza bruta | Retardos crecientes en el núcleo (SEC-015): cuenta en el archivo `intentos` junto a la bóveda, sumada antes de Argon2id; plazo con reloj monótono; con plazo `vault_open` da `lockedOut` sin derivar. El borrado tras N intentos (Ajustes) lo decide Dart con `vault_attempts` | `rust/solokey-core/src/attempts.rs`, `unlock_vault_use_case.dart` |

Por qué estos parámetros: [ADR-0003](../adr/0003-cifrado-de-la-boveda.md).

## 4. Datos

| Qué | Dónde | Cifrado |
|---|---|---|
| Credenciales, carpetas, categorías, historial | Registros de la bóveda v2 (§4.1) por `VaultStore` y los repositorios | Todo cifrado con la DEK; en claro solo id y versión |
| Archivos seguros | `blobs` de la bóveda, con el mismo id que su registro | Cifrados con la DEK; la vista previa solo en RAM |
| Agenda de rotación | `rotacion.json` en el directorio de datos (`rotation_schedule.dart`) | Sin secretos: id, vencimiento y último aviso; la lee el aviso de fondo sin la maestra |
| Ajustes y llaves | `flutter_secure_storage` (Keystore en Android, DPAPI en Windows) | Ajustes de seguridad, envoltura de la biometría (`bio_wrapped`) y su llave sellada por la llave del sistema que exige la biometría (`BiometricKeyStore` y `SystemBiometricKey`, SEC-010: Keystore en Android, Windows Hello en Windows), envoltura del desbloqueo por WiFi, `K_sync` de cada par |

Directorio de datos (`data_location.dart`): el de soporte de la app. Con `--dart-define=SOLOKEY_DATA_DIR=<ruta>` (relativa =
bajo el soporte; un release lo ignora) todo va a esa carpeta, también la v1 a migrar y un almacén en archivo (`FileSecureStorage`
en lugar del del sistema): así las E2E no tocan la bóveda real.

La v1 (drift `vault_guard_db`, esquema v10, en Documentos, más `secure_files/` en el soporte) solo se lee para migrarla; drift ya no
está en la app. **Cambiar el formato exige vectores de prueba** que demuestren que una bóveda anterior se sigue abriendo: los de
la v1 están en
[`test/vectores/v1/`](../../test/vectores/v1/LEEME.md), con sus rarezas (la maestra entra a Argon2id con doble codificación UTF-8). Por qué así: [ADR-0009](../adr/0009-formato-de-boveda-v2.md).

### 4.1 Formato de la bóveda v2 (núcleo Rust)

Lo define y lo maneja `rust/solokey-core/src/vault.rs` ([ADR-0009](../adr/0009-formato-de-boveda-v2.md)). La app lo usa
por `VaultStore` (`lib/core/infrastructure/vault/`); el handle abierto vive en `SessionManager`.

| Pieza | Cómo |
|---|---|
| Archivo | `solokey.vault` (SQLite por `rusqlite`) en el directorio de datos que pasa Flutter; `application_id` `SKV2`, `user_version` 2 |
| `header` (una fila, en claro) | Versión del formato, id de la bóveda, Argon2id y sus parámetros, sal, y la **DEK** (32 bytes aleatorios) envuelta dos veces: `key_by_master` (clave de la maestra) y `key_by_recovery` (código), más `key_check` que comprueba la DEK al abrir con una envoltura |
| Envolturas fuera de la cabecera (SEC-013) | `wrap_key(uso)` envuelve la DEK con una llave nueva de 32 bytes (AAD `solokey:v2:dek:bio` o `duk` + id de la bóveda) y devuelve envoltura y llave; `vault_open_wrapped` abre con las dos. Biometría y autofill (`bio`: la llave a `BiometricKeyStore`) y desbloqueo por WiFi (`duk`: la llave al celular). La DEK no cruza el puente |
| `records` | En claro solo `id` y `version` (del sobre, hoy 1). El resto es un sobre JSON `{kind, updatedAt, deleted, data}` con AES-256-GCM y la DEK; el AAD lleva versión e id, así que una fila copiada en otra no abre |
| `blobs` | Contenido de los archivos seguros, cifrado con la DEK y atado a su id |
| Tipos (`kind`) | `credential`, `folder`, `category`, `history`, `file`; los que empiezan por `_` son locales del equipo y la sync no los manda |
| Al abrir | Se descifran todos los sobres a un índice en RAM (`Zeroizing`); se pone a cero al cerrar |
| Maestra y código | Cambiar la maestra o recuperar con el código solo re-envuelve la DEK: no se re-cifra nada y no se pierde nada (cierra SEC-009). El código es base64 sin `=` en grupos de 4 con guiones, como en la v1 |
| Borrados | Lápida (`deleted`, `data` = `null`) para que la sync propague; `purge` borra sin rastro. `PRAGMA secure_delete` encendido |
| `data` | El JSON de la entidad de Dart en camelCase. Credencial = columnas de la v1 + su payload en un solo objeto (la carpeta sigue en `categoryId`); historial = foto del payload + `credentialId` |

**Migración única desde la v1** (`migrate_v1.rs`): verifica la maestra (con la doble UTF-8), copia la v1 entera a un directorio de
respaldo (del almacén seguro solo `V1_BACKUP_KEYS`: sin el código de recuperación de la v1, SEC-016) y la comprueba por hash, lee **la copia**, escribe la v2 en `solokey.vault.migrando` con una DEK nueva, la reabre con la
maestra y compara cada registro y cada archivo con la v1; solo entonces la renombra y retira los originales (la copia se queda). Si
algo falla, la v1 queda intacta y no hay v2. La maestra de la v2 entra en UTF-8 simple. El código de recuperación de la v1 no sirve
en la v2: la bóveda migrada nace sin código y la app pide generar uno.

En la app, la migración corre al primer desbloqueo con la maestra (`VaultStore.open`) si hay v1 y no v2. Después borra del almacén
seguro las claves de la v1 (config, metadatos, recuperación, biometría y la clave envuelta del desbloqueo por WiFi, que hay que
volver a registrar) y deja `recovery_reset_needed` si la v1 tenía código: al abrir, `VaultStore.recoveryUpdatePending` lo lee
y el guardia de rutas lleva a `RecoveryUpdateScreen` (código nuevo con confirmación de un grupo) hasta que se confirma. Si la
migración falla con la maestra correcta, el desbloqueo lo dice y la v1 queda intacta. La E2E `migracion_v1_test.dart` lo
prueba por la pantalla con esos vectores.

**Respaldo `.skvault`** (`backup.rs`): el núcleo arma, cifra, descifra e importa; Dart (`VaultExportService`) solo pasa
bytes, la contraseña y una vista previa sin secretos (tipo, carpeta y si ya existe).

| Qué | Cómo |
|---|---|
| SKVE3 (lo que se escribe) | `SKVE3\0\0\0`, KDF `1` (Argon2id), memoria, pasadas e hilos (`u32` LE), sal de 32; después `nonce ‖ ct ‖ tag` con **la cabecera como AAD**. Parámetros acotados al leer (piso 64 MiB y 3 pasadas, techo de SEC-012); máximo 64 MiB |
| Contenido | `{"formato":3,"exportedAt":ms,"credentials":[…],"folders":[…]}` con el `data` de cada registro, igual que en la bóveda |
| Lo que se lee de la v1 | SKVE2 (sal propia, Argon2id 64 MiB, 3, 2) con su contraseña; SKVE1 y VGVAULT1 (sin sal, con la clave de la bóveda v1) solo en la bóveda que salió de esa v1. Fechas ISO-8601 sin zona = hora local (`local_offset_minutes`) |
| Clave de la v1 | La migración la guarda en el registro interno `_core_v1_key` (tipo `_core`, cifrado con la DEK): no sale por `list` ni `get`, no se sincroniza y sobrevive a `clear` |
| Importar | Una transacción: credenciales y carpetas elegidas, foto en el historial (las 10 últimas); reemplazar deja lápidas. Repetidos por id o por SHA-256 de título y usuario |
| Vectores | `test/vectores/v1/respaldos/` (SKVE1, VGVAULT1) y `test/vectores/v2/` (SKVE3); fuzz `respaldo_cabecera` y `respaldo_contenido` |

**TOTP** (`totp.rs`): `totp_now(vault, id, now_ms)` lee el campo de la credencial y devuelve el código, el periodo y los
segundos que le quedan; Dart no calcula ni pasa la semilla (`VaultStore.totpNow`). El campo es base32 (SHA-1, 6 dígitos, 30 s)
o el enlace `otpauth://totp/...` entero con sus parámetros (SHA-1, 256 o 512; 6 a 8; 1 a 300 s). HMAC de RustCrypto; sin
código para lo que no es TOTP, el doble cifrado y las lápidas; fuzz `totp_campo`.

**Passkeys propias** (`passkey/`, `api/passkey.rs`; decisiones en [`WEBAUTHN.md`](../seguridad/WEBAUTHN.md) §6): el núcleo es
el autenticador. `passkey_create(vault, petición, origen, …)` genera un par ES256 (`p256`), guarda la credencial en la bóveda
y devuelve la respuesta de registro; `passkey_sign` firma una autenticación; `passkey_candidates` lista las que sirven para
una petición. La llave privada va en PKCS#8 base64url en el campo secreto `password` (cifrado y redactado como cualquier
secreto) y **nunca sale del núcleo**: Dart y el código nativo reciben JSON de WebAuthn ya firmado. Dart ve el contrato
`IPasskeyAuthenticator` (`lib/features/passkeys/`). Sin cambios en el formato de la bóveda: los datos nuevos son campos de
`passkeyMetadata` (`userHandle`, `keyFormat`).

**Exportar e importar con CXF** (`cxf.rs`, `api/cxf.rs`): archivo CXF 1.0 de la FIDO Alliance (passkeys, contraseñas, TOTP,
notas, llaves de API y llaves SSH Ed25519, ECDSA P-256 y RSA, que cambian de OpenSSH a PKCS#8 al salir y al entrar). Va **en texto plano** por definición del formato, así que
lo escribe y lo lee el núcleo por ruta (`CxfTransferService`) y el contenido no pasa por Dart. Al importar, las passkeys ya
presentes (mismo identificador de credencial) no se duplican y lo que no se reconoce se cuenta como omitido.

## 5. Sincronización P2P

| Paso | Cómo |
|---|---|
| Emparejar | El escritorio levanta un servidor WebSocket (Shelf) desde el puerto 8283 y muestra el QR v2 `{v:2, ip, port, token, pub}`: su llave estática Noise y un token de **un uso que caduca a los 10 min** (otro celular, QR nuevo). Un celular también puede ser anfitrión de otro celular, solo mientras tiene Sincronización abierta |
| Canal | Noise IK del núcleo (§5.1): el celular manda `{id, name, kind, token}` cifrado (`kind`: `computer` o `phone`) en el primer mensaje; el escritorio fija la llave del celular (`solokey_sync2_peers`) y el celular la del escritorio (`solokey_sync2_desktop`). La identidad de cada equipo vive en `solokey_sync2_identity` |
| Transporte | `ws://` binario en la LAN con **todo el canal cifrado**; en claro solo el saludo `SKS2`. Sin mDNS: IP y puerto salen del QR y se guardan para reconectar. Por conexión, una cola (`_Link.serial`) mantiene el orden de las tramas |
| Reconectar | Sin QR: el mismo IK con la llave ya fijada; latido de 20 s y reconexión automática |
| Mensajes | Byte 0 = delta del núcleo, 1 = control JSON (`remote_unlock_token`, `approval_request`, `sync_request`, `wifi_unlock`, `ping`...). Cualquiera arranca una ronda (`SyncSession.start`); el otro contesta solo (`onFrame` + `process`). Un par v1 recibe el aviso y no se mezcla nada |
| Desbloqueo remoto | El núcleo del escritorio envuelve su clave con un DUK (`wrap_key`, uso `duk`) que va al celular; el celular lo manda por el canal (`wifi_unlock`) y `SyncService` abre en el núcleo con `vault_open_wrapped` y emite `remote_unlocked` (sin clave). Ni la contraseña ni la clave pasan por Dart. Solo un anfitrión computadora registra el DUK |

Una v1 y una v2 no sincronizan: hay que actualizar los dos y volver a emparejar. Por qué así: [ADR-0006](../adr/0006-sync-p2p-en-la-lan.md) y [ADR-0010](../adr/0010-sync-v2-canal-cifrado.md).

### 5.1 Núcleo de la sync (Rust)

`rust/solokey-core/src/sync/` ([ADR-0010](../adr/0010-sync-v2-canal-cifrado.md)), **sin E/S**: Flutter mueve los bytes (WebSocket
binario y QR) y guarda la identidad del equipo y las llaves fijadas de sus pares en el almacén seguro.

| Pieza | Cómo |
|---|---|
| Patrón | `Noise_IK_25519_ChaChaPoly_SHA256` (crate `snow` 0.10.2, solo con esas tres primitivas), prólogo `SoloKey sync v2` |
| Por qué `IK` | Quien escanea el QR ya tiene la llave estática del otro: lo autentica desde el primer mensaje y nadie en medio puede suplantarlo. Su propia llave viaja cifrada en ese mensaje; el otro la acepta si trae el token de un uso del QR (emparejar) o si ya la tiene fijada (reconectar). Un patrón para los dos casos, sin certificados |
| Versión | Las dos tramas del saludo empiezan con `SKS2` + versión (2) en claro. Una trama JSON es la v1, otra versión se rechaza: los datos no se mezclan y la app dice que hay que actualizar los dos (`PeerIsV1`, `PeerVersion`) |
| Canal | Todo va cifrado y autenticado; un mensaje largo se parte en tramas de 64 KiB como mucho y se junta (tope 256 MiB). Una trama alterada o repetida se rechaza |
| Delta | Cada lado manda `Summary` (id, fecha, lápida y SHA-256 de los datos), luego un `Push` con lo que gana (y el contenido de los archivos), y aplica lo que gana del otro. Los registros `_…` no viajan |
| LWW | Gana la fecha más nueva; con la misma fecha gana la lápida y después el hash mayor. Determinista: los dos equipos eligen lo mismo (en la v1 el empate comparaba el id consigo mismo y cada equipo se quedaba con lo suyo) |
| Fechas | Se guardan tal cual las puso el equipo de origen |

## 6. Plataformas

| Plataforma | Qué tiene propio |
|---|---|
| Android | Autofill del sistema (`AutofillService`, canal `com.solokey/autofill`), `FLAG_SECURE`, WorkManager propio para la rotación (`RotacionWorker`), cámara para QR, anfitrión de la sync (`SyncHostHandler`, canal `com.solokey/sync_host`: Wi-Fi y pantalla encendida mientras el servidor corre), lo copiado marcado como sensible (`SensitiveClipboardHandler`, SEC-011), llave del Keystore que exige la biometría (`BiometricKeyHandler`, canal `com.solokey/biometric_key`, SEC-010), sin copia de los datos a la nube ni a otro equipo (`data_extraction_rules.xml`, SEC-017) |
| Windows | Instancia única, ventana y bandeja sobre `nativeapi` (`lib/app/desktop_window.dart`), autoarranque (`lib/app/autostart.dart`), Windows Hello (la llave de la biometría, `windows/runner/biometric_key.cpp`, SEC-010), atajos globales, barra lateral y teclado del escritorio (`lib/core/presentation/layouts/desktop_main_layout.dart`: los `AppShortcut` en un `Focus.onKeyEvent`, flechas y Esc), paleta Ctrl+K y Quick-Fill por portapapeles (la misma paleta, `command_palette.dart`), captura de QR de la pantalla, lo copiado fuera del historial de Win+V y la ventana fuera de las capturas con un secreto a la vista (`windows/runner/secure_window.cpp`: `SensitiveClipboard` y `CaptureGuard` en `lib/app/`, SEC-011 y 018), instalador Inno Setup y su gemelo "SoloKey develop" (`tool/build_release.ps1 -Develop`: otro `.exe`, carpeta de datos, AUMID y `AppId`; `lib/app/develop_build.dart`) |
| macOS, Linux, iOS | No se compilan |

Rotación de contraseñas (fondo en ambas plataformas, sin descifrar): [`ROTACION.md`](ROTACION.md). Un solo código para las dos:
[ADR-0004](../adr/0004-un-solo-codigo-flutter.md).
