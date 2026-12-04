# Modelo de amenazas de la v2 (SEG-1, repasado en SEG-3)

Contra qué se defiende la v2, qué tiene que cumplir cada pieza y cómo está **en el código de la v2**. Nació como modelo de
diseño el 2026-11-15 (SEG-1, sobre la v1.1.0); el **2026-11-30 (SEG-3)** cada fila se miró contra la v2 construida
(`develop` en `db71707`) con la skill `security-audit` (modo guía). Los hallazgos con ID viven en
[`SEGURIDAD.md`](SEGURIDAD.md) §2; las decisiones, en [ADR-0008](../adr/0008-nucleo-en-rust.md),
[0009](../adr/0009-formato-de-boveda-v2.md) y [0010](../adr/0010-sync-v2-canal-cifrado.md).

## 1. Qué se protege y de quién

| Activo | Dónde vive |
|---|---|
| Contraseña maestra | Solo en la cabeza del usuario; en RAM mientras se deriva la clave |
| Clave de la bóveda (DEK, 32 B) | En el núcleo con la bóveda abierta; envuelta por la maestra y por el código de recuperación en la cabecera, y por la biometría en el almacén seguro |
| Secretos (contraseñas, TOTP, SSH, notas, archivos) | Cifrados en disco; en claro en RAM y en pantalla al revelar o copiar |
| Metadatos (qué hay, cuándo cambió, carpetas) | Cifrados en el sobre de cada registro (ADR-0009) |
| Llaves de sync de cada par | Almacén seguro del sistema |

| Atacante | Puede | No se defiende |
|---|---|---|
| Ladrón del equipo apagado o de una copia del disco | Leer todos los archivos | |
| Alguien con el equipo desbloqueado un rato | Tocar la pantalla, abrir la app | |
| Otro equipo en la misma Wi-Fi | Ver y mandar tráfico en la LAN | |
| Otra app sin privilegios en el mismo equipo | Leer el portapapeles, el historial de portapapeles, capturas | |
| Un archivo de fuera (CSV, `.skvault`, QR) hecho a propósito | Llegar a los parsers | |
| Malware con los permisos del usuario o de administrador | Todo lo que el usuario puede | **Fuera de alcance**: se dice en la política de privacidad |

## 2. Amenazas por superficie

Estado en la v2: ✓ cumplido y con prueba · ◐ en parte o sin prueba · ✗ no. **Una fila sin prueba no cuenta como ✓** (§3).
Las pruebas de Rust están en `rust/solokey-core/` (`src/**` y `tests/**`); las E2E, en `integration_test/`; el fuzz, en
`rust/solokey-core/fuzz/fuzz_targets/`.

### RAM

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| Volcado de memoria con la bóveda abierta lee la clave o la maestra | La maestra entra al núcleo como bytes y se borra tras el KDF; la clave vive solo en Rust y se borra al bloquear; Flutter nunca la recibe | ◐ Núcleo: `Zeroizing` en maestra, código y clave; `close` suelta todo. La clave ya no sale a Dart (**SEC-013** ✓ 2026-12-02): biometría, autofill y desbloqueo remoto abren con envolturas del núcleo. La maestra tecleada sigue siendo `String` (SEC-003) | `vault.rs` `crea_escribe_cierra_y_reabre` y `la_envoltura_solo_abre_su_uso_y_su_boveda` | A (+ C) |
| Un secreto revelado queda en el árbol de widgets o en el estado | Revelar pide el valor al núcleo y lo suelta al ocultar; nada de secretos en el estado de Riverpod | ✓ SEC-007 (2026-12-03): la lista, el detalle y el historial llegan redactados y `credentialsNotifierProvider` ya no guarda secretos; cada uno se pide al núcleo al revelar o copiar. Lo revelado es un `String` de Dart que se suelta, no se pone a cero | ninguna | A + C |
| Archivo de intercambio, volcado de error o `Debug` con secretos | Bloques con secretos no paginables (`mlock`/`VirtualLock`, sin fallar si no se puede); ningún secreto en errores ni en `Debug` de Rust | ✓ La DEK abierta en página bloqueada (`mlock`/`VirtualLock`, `MADV_DONTDUMP`) y `Debug` a mano sin secretos, con pruebas (SEC-014, 2026-12-03). Sin bloquear: buffers de Argon2id, KEK de paso y Dart | ninguna | A |

### Disco

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| Robo del archivo: fuerza bruta de la maestra | Parámetros en la cabecera, rango acotado, nunca por debajo de los de la v1 | ✓ (SEC-012) | `tests/cabecera_kdf.rs`; fuzz `cabecera_kdf` | A |
| Robo del archivo: se ve qué hay y cuándo cambió | Solo id y versión en claro (ADR-0009) | ✓ | `vault.rs` `en_disco_no_hay_nada_en_claro` | A |
| Manipular la BD (cambiar filas, mover un blob a otro registro) | AES-GCM con el id como AAD | ✓ (que falten filas no se detecta) | `vault.rs` `filas_intercambiadas_no_se_abren`; fuzz `boveda_archivo` | A + E |
| Restos de la v1 tras migrar | La copia previa queda cifrada como estaba; la v1 se borra solo cuando el usuario lo confirma y se dice dónde queda la copia | ✓ La migración borra la v1 sola y deja `respaldo-v1-<fecha>` en la carpeta de datos sin decirlo ni dejar borrarlo; la copia llevaba `recovery_encrypted_master` (el **código de la v1** abría los secretos de ese día): ya no (A, 2026-12-02); y la app avisa dónde queda y la borra (**SEC-016**, C, 2026-12-02) | `tests/migracion_v1.rs` (la copia) y `migracion_v1_test` (el aviso y el botón) | A + C |
| Clave de la biometría legible sin biometría | Envolverla con una llave del sistema que exija la biometría (Keystore, Windows Hello) | ◐ Ya no se guarda la DEK sino una envoltura del núcleo (`bio_wrapped`) y su llave en `BiometricKeyStore` (A, 2026-12-02); falta que D la proteja con la llave del sistema (SEC-010) | `biometria_test.dart` | A + D |
| Respaldos del sistema se llevan la bóveda | `allowBackup="false"` | ◐ Cubre la nube, pero con `targetSdk` 36 Android 12+ copia los datos de equipo a equipo igual: falta `dataExtractionRules` (**SEC-017**) | ninguna | D |

### Portapapeles y pantalla

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| Otra app lee lo copiado | Se limpia a los N segundos y al bloquear la bóveda | ◐ Hecho en código (`ClipboardService`; `clearNow` al bloquear a mano y por inactividad) | `seguridad_e2e_test` (CAL-8, Windows y Android) | C + E |
| El sistema muestra o guarda lo copiado | Android `EXTRA_IS_SENSITIVE`; Windows sin historial ni sync en la nube | ✗ Sin canal nativo (SEC-011) | ninguna | D + C |
| Capturas y apps recientes | `FLAG_SECURE` y ocultar en segundo plano; en Windows, `WDA_EXCLUDEFROMCAPTURE` con un secreto a la vista | ✓ Android (`MainActivity.kt`, sigue a "ocultar en segundo plano"); Windows con un secreto en claro a la vista (**SEC-018**: canal de D, `CaptureShield` de C) | `captura_test`, `vault_e2e_test` | D + C |

### Sync (Noise)

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| Ver tamaños, horas y forma del intercambio | Canal Noise entero; solo el descubrimiento en claro | ✓ (NUC-3) | `sync` `en_la_red_no_viaja_nada_en_claro` | A |
| Suplantar a un par ya emparejado | IK con las dos llaves estáticas fijadas | ✓ | `sync` `la_llave_del_qr_equivocada_no_completa_el_saludo` | A |
| Emparejamiento interceptado | Token de un uso que caduca, cifrado a la llave del QR | ◐ Un uso y token malo ✓; los 10 min de caducidad no tienen prueba | `sync_v2_test.dart` (token malo y reusado) | A + E |
| Repetir o reordenar mensajes viejos | Contador por sesión; un registro viejo no pisa uno nuevo | ✓ | `sync` `trama_alterada_o_repetida_se_rechaza`, `lww_reglas`; fuzz `sync_converge` | A + E |
| Mezclar v1 y v2 | Versión en el primer mensaje; v1 se rechaza claro | ✓ | `sync` `version_del_otro`; `sync_v2_test.dart` (aviso de la v1) | A + C |
| Desbloqueo remoto: la clave viaja | Envuelta, dentro de Noise, y la pide el celular a sabiendas | ✓ Lo inicia el celular con huella y solo hacia una computadora (PAN-19); el núcleo envuelve y abre, la clave no pasa por Dart (SEC-013, 2026-12-02) | `sync_v2_test.dart` (un DUK equivocado no abre, el bueno sí) | A + C |
| Mensaje enorme o malformado tumba al otro | Tamaño máximo antes de descifrar; parsers con fuzz | ✓ Tope de 256 MiB por mensaje, tras el saludo | `sync` `mensajes_raros_se_rechazan`; fuzz `sync_trama` y `sync_mensaje` | A + E |

### Migración v1 a v2

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| Se pierde un registro al convertir | Copia previa; convertir, descifrar todo y comparar antes de dar la v1 por migrada | ✓ | `tests/migracion_v1.rs` `migra_todo_y_descifra_igual`; `migracion_v1_test.dart` | A |
| Una bóveda v1 a medio escribir o corrupta | La migración se detiene y la v1 queda intacta | ✓ | `tests/migracion_v1.rs` `archivo_alterado_aborta_y_la_v1_queda_intacta`, `maestra_equivocada_no_toca_nada` | A |
| Rarezas de la v1 | Doble UTF-8 de la maestra, `category_id`, `double_enc_v1:`, historial y archivos | ✓ | `tests/vectores_v1.rs` `kdf_de_la_v1_con_doble_utf8`, `doble_sobre_de_la_v1`; `tests/migracion_v1.rs` | A |

### Lo que entra de fuera

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| CSV, `otpauth://`, QR o `.skvault` hecho para tumbar o colgar la app | Parsers en el núcleo con tamaño máximo y fuzz | ✓ | fuzz `importar_csv`, `importar_otpauth`, `totp_campo`, `respaldo_cabecera`, `respaldo_contenido` | A + E |
| Bóveda o `.skvault` con parámetros de KDF absurdos | Solo un rango acotado | ✓ (SEC-012, también SKVE3) | `tests/cabecera_kdf.rs`; fuzz `respaldo_cabecera` | A |
| Importar mete un secreto en un campo que se muestra | Nunca secretos en el título ni en campos en claro | ✓ El título sale del nombre o del host (sin usuario ni clave del enlace); el TOTP y los campos de Bitwarden van como secretos | `importer.rs` `chrome_bitwarden_firefox_y_el_generico`, `el_host_de_un_sitio` | A |

### Recuperación y bloqueo

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| Recuperar con el código borra el acceso a todo | DEK fija; maestra y código solo la envuelven; el código nuevo se muestra y se confirma | ✓ (SEC-009) | `vault.rs` `recuperar_con_codigo_conserva_los_datos`, `codigo_nuevo_invalida_el_anterior_y_se_puede_quitar`; `vault_e2e_test.dart` | A + C |
| Fuerza bruta en la app | Retardos y borrado opcional; el contador vive en el núcleo y no se reinicia cerrando la app | ✓ En el núcleo desde SEC-015 (2026-12-03): la cuenta en el archivo `intentos`, sumada antes de Argon2id; el plazo con reloj monótono (la hora del sistema no cuenta) | `attempts.rs` y `api/vault.rs` (`cargo test`); E2E `intentos_test` | A + C |
| Equipo desbloqueado y abandonado | Bloqueo por inactividad y en segundo plano | ◐ Hecho en código (`AutoLockManager`, `AppLifecycleObserver`) | `seguridad_e2e_test` (CAL-8, Windows y Android) | C + E |

### Pruebas y herramientas

| Amenaza | Requisito | v2 | Prueba | Carril |
|---|---|---|---|---|
| Una prueba borra la bóveda real | Directorio de datos aislado para las E2E | ✓ (NUC-6, CAL-4) | `tool/probar-respaldo-boveda.ps1`; `e2eCanWipe` en `support/e2e_helpers.dart` | A + E |
| Secretos en logs | Dart sin `print`; Rust sin `Debug`/`Display` de secretos, con prueba | ◐ Lint `avoid_print`; en Rust `Debug` sin secretos con prueba (SEC-014 ✓ 2026-12-03); falta el canario en las E2E | falta: CAL-9 | A + E |

## 3. Lo que se revisa al cerrar cada pieza

Cada carril, al cerrar el ID que toca una fila, vuelve aquí, cambia el estado y enlaza su prueba (cargo test, E2E o fuzz).
Una fila sin prueba no se da por cubierta. El próximo repaso completo, antes de publicar la v2.0.0.
