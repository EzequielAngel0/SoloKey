# Changelog

Registro de cambios de SoloKey, por versión. Formato inspirado en [Keep a Changelog](https://keepachangelog.com/es/) y
versionado [SemVer](https://semver.org/lang/es/). Las notas de cada versión también están en la página de Releases.

## [2.0.0] - 2026-12-06

Rehecha por dentro y por fuera. **Tu bóveda de la 1.x se migra sola** al primer desbloqueo con la contraseña maestra, sin perder
nada, y un archivo de vectores de prueba (`vectores/`) demuestra que las bóvedas de la v1 se siguen abriendo.

### Añadido

- **Núcleo en Rust** (`rust/solokey-core`): el cifrado, el formato de la bóveda, la base de datos, los intentos fallidos, el
  análisis de contraseñas y la sincronización salen de Dart. La clave de la bóveda ya no pasa por Dart y los secretos se ponen
  a cero en memoria de forma garantizada.
- **Formato de bóveda nuevo y versionado**, con los metadatos cifrados y la clave de la bóveda envuelta por la contraseña
  maestra y por el código de recuperación.
- **Biometría atada al sistema**: la llave de la biometría se sella con el Keystore de Android (con autenticación) o con
  Windows Hello, y se invalida si cambian las huellas. Un solo aviso al desbloquear.
- **Sincronización con el canal entero cifrado** (protocolo Noise) y protocolo versionado. Un equipo con la 1.x y otro con la
  2.0 no se mezclan: la app lo dice claro.
- **Nuevo diseño "Tinta y papel"**: sin tarjetas, el color solo indica el estado de seguridad, letra Atkinson Hyperlegible,
  tema claro, oscuro o el del sistema, y sin sonidos ni vibraciones dentro de la app. Funciona con la letra del sistema al 200 %.
- **Primer uso en tres pasos**, bóveda con búsqueda fija y filtros a la vista, escritorio en tres paneles, tableta y plegables.
- **Aviso de que no seas la única copia** de tus secretos críticos mientras no haya una auditoría externa.
- Los secretos revelados se ocultan solos y al pasar a segundo plano; el portapapeles se marca como sensible; en Windows la
  ventana no sale en capturas ni grabaciones de pantalla.
- **"SoloKey develop"**: una segunda app, con su propia bóveda, que se instala junto a la publicada para probar sin tocar tus datos.
- Rotación de contraseñas con un aviso agrupado y sin nombres, en segundo plano en ambas plataformas.

### Cambiado

- Los intentos fallidos y el plazo de espera los cuenta el núcleo con un reloj que no se puede atrasar.
- Android ya no copia tus datos a la nube ni a otro equipo.
- Español como idioma fuente de los textos y sin jerga técnica.

### Arreglado

- Desbloquear con Windows Hello o la huella salía como "fallida o no configurada" aunque abría la bóveda: la llave se ponía a
  cero con una lista de solo lectura y eso lanzaba un error después de abrir. Ahora se copia antes.

## [1.1.0] — 2026-07-18

### Añadido

**Companion de escritorio (Windows) + Sincronización P2P E2EE**

- Servidor de sync en LAN (WebSocket sobre Shelf) con emparejamiento por QR
  (IP + puerto + token de un solo uso) e intercambio de claves **ECDH X25519**
  → `K_sync` por dispositivo; canal cifrado AES-256-GCM, multi-peer.
- **Delta-sync bidireccional** con resolución de conflictos Last-Write-Wins
  determinista (timestamp + desempate por UUID) para credenciales y carpetas.
- **Reconexión sin QR** (resume autenticado por challenge HMAC con `K_sync`
  persistida), heartbeat, auto-sync periódico y reconexión automática (M1/R1).
- **Desbloqueo remoto del PC** desde el celular vía token DUK: la clave
  maestra viaja envuelta por el canal E2EE; la contraseña maestra nunca se
  transmite ni almacena. Variante push: el PC pide aprobación al celular con
  notificación local, sin FCM (M3).
- **Botón "Sincronizar ahora" en el escritorio**: `sync_request` E2EE a los
  celulares conectados; la ronda es bidireccional.
- **Sincronización de archivos seguros** en el mismo delta (manifest + LWW +
  re-cifrado por dispositivo vía `ISecureFileRepository.applySynced`);
  protocolo retrocompatible (claves opcionales en los mensajes).
- Resumen "qué se sincronizó" (`SyncSummary` + historial persistido cifrado) y
  notificación nativa "N cambios sincronizados"; la bóveda se refresca sola
  tras aplicar un delta (invalidación de providers).
- Escritorio: instancia única, bandeja del sistema con acciones rápidas,
  autoarranque minimizado, Windows Hello (PIN/huella/rostro), atajos globales
  remapeables, command palette, master-detail responsivo, sidebar por
  secciones, drag & drop de credenciales al árbol de carpetas y persistencia
  de ventana/pestaña/sidebar.
- **Captura de QR desde la pantalla en Windows** para dar de alta TOTP
  (screen_capturer + zxing2), además del escaneo por cámara en Android.

**Bóveda y UX**

- Rediseño visual Graphite Pro + rediseño UX pantalla por pantalla (lotes
  L0–L9): detalle por tipo con TOTP en vivo (anillo 30 s), carpetas con
  breadcrumbs/árbol, salud inline, security score, estados vacíos del kit.
- Archivos seguros: cifrado en reposo, preview de imágenes descifradas solo en
  RAM con zeroing, límite de tamaño, dedupe de nombres, drag & drop,
  **búsqueda/orden (recientes/nombre/tamaño)/notas** (pipeline puro
  `visibleSecureFiles`).
- Ocultar/archivar y reordenar credenciales (migración Drift v10:
  `isHidden`/`sortOrder`, viajan en el sync); mover a carpeta desde la card.
- Transferencia: export cifrado `.skvault` selectivo (por tipo/carpeta/ids),
  import CSV (Bitwarden/1Password/Chrome) con aviso de duplicados, import de
  autenticadores `otpauth://`, backup programado y aviso de respaldo al
  desinstalar en Windows.
- Llaves SSH (tipo + metadatos + generador) y cifrado de doble sobre por
  registro (Argon2id + AES-256-GCM; revelar exige re-autenticación).
- Notificaciones nativas de rotación de contraseñas con cooldown de 24 h,
  acciones (cambiar/posponer), chequeo en background (WorkManager en Android,
  daemon de bandeja en escritorio) sin tocar el payload cifrado.
- i18n completa **es/en** (UI + capa de servicios, incluidos isolates de
  fondo), accesibilidad (Semantics, tooltips, foco por teclado) y temas
  dark/light/dim/oled con densidad configurable.

**Calidad e infraestructura**

- Red de pruebas de 0 → **510 tests** (pirámide unit → widget behavioral →
  e2e con backup/restore verificado por hash y gate `E2E_ALLOW_WIPE`).
- **Ratchet de cobertura** (piso actual 63.4 % sin generados) aplicado en
  hooks de pre-commit (analyze + suite) y pre-push (suite + gate).
- Script único de release (`build_release.ps1`): APKs universal + split por
  ABI, instalador Inno Setup, zip portable, `SHA256SUMS.txt` y log.
- Licencia **MIT**, documentación de portfolio y plantillas legales
  (privacidad/términos) para la landing.

### Corregido

- Vinculación por QR en Windows: el fallo de mDNS/Bonjour ya no impide
  generar el QR; selección de IP no virtual y regla de firewall opt-in (B2).
- Procesos duplicados de escritorio al reabrir (instancia única, B1).
- Export agrupaba por `folderId` muerto en vez de `categoryId` (B3).
- Icono de la barra de tareas de Windows con AUMID explícito
  (`WM_SETICON` + propiedades Relaunch* en el property store).
- El switch de verificación de filtraciones (HIBP) no persistía al salir de la
  pantalla (ahora vive en `AppSecuritySettings.hibpCheckEnabled`).
- Recovery codes: colisión de `base64Url` con guiones al decodificar.
- Errores de desbloqueo tipados y localizados (sin strings hardcodeados).

### Seguridad

- Zeroing verificado por tests en desbloqueo remoto y export/import.
- Guard anti fuerza bruta con backoff exponencial y wipe opcional tras N
  intentos; contador de intentos restantes en la pantalla de desbloqueo.
- Auditoría: HIBP con k-anonymity (opt-in), exclusión de SSH/passkeys de los
  chequeos de debilidad; favicons estrictamente opt-in (antes se filtraba el
  dominio de cada credencial con sitio web).
- Refactors de decisiones sensibles a funciones puras testeables
  (auto-bloqueo al volver de fondo, ruteo de taps de notificación).

## [1.0.0] — 2026-03-31 (Beta)

Primera versión pública (solo APK Android, beta):

- Bóveda local cifrada: Argon2id (64 MB, t=3, p=4) + AES-256-GCM en isolates;
  clave maestra solo en RAM con zeroing al bloquear; verificación sin
  almacenar la clave.
- Credenciales (password/API key/nota/TOTP), carpetas jerárquicas, favoritos,
  búsqueda reactiva, generador con distribución natural.
- Auditoría de seguridad (débiles/duplicadas/antiguas), recovery code de 32 B
  (hash SHA-256), auto-bloqueo por inactividad/fondo, FLAG_SECURE, limpieza
  de portapapeles temporizada.
- Autofill nativo de Android, teclado seguro anti-keylogger con layout
  barajado, autenticación biométrica contextual al copiar/revelar.
