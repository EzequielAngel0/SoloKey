# SoloKey: el producto

Gestor de contraseñas **local-first** para **Android y Windows**: la bóveda vive cifrada en tus equipos, sin nube ni cuentas, y
se sincroniza entre ellos por la red local. Código abierto, licencia MIT. Decisiones de fondo: [`../adr/`](../adr/README.md).

## 1. Qué hace (2.0.0)

| Área | Qué |
|---|---|
| Primer uso | Tres pasos, con la confirmación de un grupo del código de recuperación antes de seguir |
| Acceso | Contraseña maestra (Argon2id), huella o Windows Hello atados a una llave del sistema, teclado seguro opcional, bloqueo por inactividad, borrado tras N intentos |
| Recuperación | Código de recuperación; cada tres meses pide escribirlo y, si no coincide, ofrece uno nuevo |
| Registros | Contraseñas, API keys, notas seguras, TOTP (código en vivo), llaves SSH (con generador), passkeys (solo respaldo, sin WebAuthn), archivos seguros |
| Bóveda | Búsqueda fija, filtros a la vista, copiar en un toque; los secretos se piden al revelar o copiar y se ocultan solos |
| Organizar | Carpetas jerárquicas, favoritos, ocultar y reordenar, mover varias a la vez |
| Generador | Dentro del campo de la contraseña, de 8 a 256 caracteres, sin revelarla |
| Seguridad | Resumen de salud (comprometidas, débiles, repetidas, por cambiar), HaveIBeenPwned opcional, [recordatorios de cambio](../arquitectura/ROTACION.md) |
| Mover datos | Respaldo cifrado `.skvault` selectivo y programado; importar CSV (Bitwarden, 1Password, Chrome, Firefox) y `otpauth://` |
| Entre equipos | Sync P2P cifrada en la LAN, entre celular y computadora o entre dos celulares, reconexión sin QR, desbloquear o aprobar la computadora desde el celular |
| Android | Autofill del sistema, capturas bloqueadas, lo copiado marcado como sensible |
| Windows | Bandeja, instancia única, autoarranque, barra lateral plegable, paleta Ctrl+K, atajos de teclado cambiables, Quick-Fill (Ctrl+Shift+L), captura de QR de la pantalla, instalador |
| Pantallas grandes | En tableta o plegable abierto (más de 720 de ancho), el diseño de escritorio |
| General | Español e inglés, temas claro, oscuro y del sistema, letra del sistema al 200 %, lector de pantalla y teclado |
| Desde la 1.x | La bóveda se actualiza al primer desbloqueo; si algo falla, la anterior queda intacta. Pide un código de recuperación nuevo |

Mientras no haya una auditoría externa, la app avisa que no sea la única copia de lo crítico (el código de recuperación, las
semillas de 2FA y las llaves de recuperación).

Lo que cambió versión por versión: [`../../CHANGELOG.md`](../../CHANGELOG.md).

## 2. Para quién y dónde

Una persona que quiere sus secretos en sus propios equipos: celular Android y una computadora con Windows en la misma casa u
oficina. No hay plan de multiusuario, equipos ni cuentas.

## 3. Decisiones de producto

| Decisión | Desde | Fuente |
|---|---|---|
| Sin nube, sin cuentas, sin telemetría | 2026-03 | [ADR-0001](../adr/0001-local-first-sin-nube.md) |
| Sin tarjetas bancarias, identidades ni herencia digital | 2026-06 | [ADR-0002](../adr/0002-sin-datos-personales.md) |
| El generador vive dentro del formulario, no en otra pantalla | 2026-03 | Flujo de alta sin cortes |
| La biometría solo se lanza sola si se activó; cancelar regresa a la contraseña sin reintentar | 2026-03 | Sin bucles de huella |
| Windows se entrega como instalador (Inno Setup), no como `.exe` suelto | 2026-07 | [ADR-0004](../adr/0004-un-solo-codigo-flutter.md) |
| macOS, Linux e iOS no se compilan (no hay equipo donde probarlos) | 2026-07 | [ADR-0004](../adr/0004-un-solo-codigo-flutter.md) |

## 4. Hacia dónde va

- **Passkeys propias** (WebAuthn, con exportar e importar CXF), aprobadas para después de la 2.0.0:
  [`PASSKEYS_Y_BOVEDA.md`](PASSKEYS_Y_BOVEDA.md).
- **Ideas sin aprobar**: extensión de navegador, widget de TOTP, auto-type.
