# SoloKey: el producto

Gestor de contraseñas **local-first** para **Android y Windows**: la bóveda vive cifrada en tus equipos, sin nube ni cuentas, y
se sincroniza entre ellos por la red local. Código abierto, licencia MIT. Decisiones de fondo: [`../adr/`](../adr/README.md).

## 1. Qué hace la v1 (1.1.0, 2026-07-18)

| Área | Qué |
|---|---|
| Bóveda | Contraseña maestra (Argon2id), biometría o Windows Hello, bloqueo por inactividad, código de recuperación, borrado tras N intentos |
| Registros | Contraseñas, API keys, notas seguras, TOTP (código en vivo), llaves SSH (con generador), passkeys (solo respaldo, sin WebAuthn), archivos seguros |
| Organizar | Carpetas jerárquicas con migas y árbol, favoritos, ocultar y reordenar, búsqueda |
| Generador | Longitud y juegos de caracteres, medidor de fuerza, integrado en el formulario |
| Salud | Auditoría (débiles, repetidas, viejas), HaveIBeenPwned opcional, recordatorios de rotación por credencial |
| Mover datos | Export cifrado `.skvault` selectivo, import CSV (Bitwarden, 1Password, Chrome), import `otpauth://`, respaldo programado |
| Entre equipos | Sync P2P cifrada en la LAN, reconexión sin QR, "Sincronizar ahora", desbloquear o aprobar el PC desde el celular |
| Android | Autofill del sistema, capturas bloqueadas |
| Windows | Bandeja, instancia única, autoarranque, barra lateral como la del celular (se pliega), paleta Ctrl+K (copiar sin abrir), atajos de teclado cambiables (Ctrl+B, Ctrl+C, Ctrl+F, flechas, Esc, Ctrl+/), Quick-Fill (Ctrl+Shift+L, la misma paleta), captura de QR de la pantalla, instalador |
| General | Español e inglés, temas claro, oscuro y seguir al sistema, accesibilidad (Semantics, foco por teclado) |

Lo que cambió versión por versión: [`../../CHANGELOG.md`](../../CHANGELOG.md).

## 2. Para quién y dónde

Una persona que quiere sus secretos en sus propios equipos (hoy, el dueño): celular Android y una PC con Windows en la misma
casa u oficina. No hay plan de multiusuario, equipos ni cuentas.

## 3. Decisiones de producto (no re-litigar)

| Decisión | Desde | Fuente |
|---|---|---|
| Sin nube, sin cuentas, sin telemetría | 2026-03 | [ADR-0001](../adr/0001-local-first-sin-nube.md) |
| Sin tarjetas, identidades ni herencia digital | 2026-06 | [ADR-0002](../adr/0002-sin-datos-personales.md) |
| El generador vive dentro del formulario, no en otra pantalla | 2026-03 | Flujo de alta sin cortes |
| La biometría solo se lanza sola si el usuario la activó; cancelar regresa a la contraseña sin reintentar | 2026-03 | Sin bucles de huella |
| Windows se entrega como instalador (Inno Setup), no como `.exe` suelto | 2026-07 | [`../publicacion/PUBLICAR.md`](../publicacion/PUBLICAR.md) |
| macOS, Linux e iOS diferidos (no hay hardware) | 2026-07 | PLA-2 |

## 4. Hacia dónde va

- **v2**: rediseño completo con núcleo en Rust, decidido el 2026-11-15: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md).
  Las passkeys propias (WebAuthn, con exportar/importar CXF) están aprobadas para después de la v2.0.0 (NUC-5, carril A);
  decisiones y lo que la bóveda no hará: [`PASSKEYS_Y_BOVEDA.md`](PASSKEYS_Y_BOVEDA.md).
- **Ya en `develop` hacia la v2** (pantallas, carril C): textos en español como fuente y sin jerga técnica (PAN-10); primer
  uso en tres pasos donde hay que confirmar un grupo del código de recuperación antes de seguir, y desbloqueo con el teclado
  del sistema (el teclado seguro queda como opción) (PAN-1); bóveda con búsqueda fija, filtros a la vista (tipo, carpeta con
  su ruta, ocultas, orden), aviso "N por revisar" y copiar en un toque (la contraseña pide huella o Windows Hello), con barra
  inferior Bóveda · Seguridad · Ajustes y sin pestaña de Favoritas (PAN-2);
  detalle de cada tipo con lo más usado arriba (el código TOTP se copia sin huella; los secretos se revelan y copian con huella
  y se ocultan solos a los 30 s) y las acciones como botones a la vista (PAN-3);
  formulario de crear y editar con el tipo en pastillas, "Generar" dentro del campo de la contraseña con el largo de 8 a 256
  (deslizador hasta 64 y el número escribible), los botones de QR a la vista y lo poco usado plegado abajo en "Más
  opciones", todo sin tarjetas (PAN-4, PAN-17);
  carpetas como filtro de la bóveda: se administran desde una hoja junto a su ruta, se eligen varias credenciales para
  moverlas juntas y en Windows el árbol va en la barra lateral, donde se arrastra una credencial para moverla (PAN-5);
  Seguridad abre en el resumen de salud y la lista por estado (comprometidas, débiles, repetidas, por cambiar): cada conteo
  filtra, cada fila dice por qué y abre el detalle; la búsqueda de filtraciones en línea es opcional y el aviso de rotación
  abre Seguridad filtrada en lo que toca cambiar (PAN-6);
  Sincronización con el estado arriba (con quién, la última vez y "Sincronizar ahora"), los dispositivos y lo último que se
  sincronizó (el historial en una hoja), y vincular abajo: el QR de la computadora sirve una vez y caduca a los 10 minutos,
  con la cuenta atrás a la vista y "QR nuevo"; quien venía de la v1 ve que hay que volver a vincular (PAN-7); dos celulares
  se sincronizan sin la PC: uno toca "Mostrar mi QR" y el otro lo escanea (el que lo muestra la espera solo con la pantalla
  abierta), y el desbloqueo por WiFi sigue siendo solo para la computadora (PAN-19);
  Ajustes como una lista por intención (Acceso y bloqueo, Tus datos, Entre equipos, Apariencia, Acerca de y la Zona
  peligrosa al final), cada fila con su valor y una hoja de opciones; "Crear respaldo" e "Importar" son dos flujos cortos
  por pasos que dicen lo que no se entendió; archivos seguros con Abrir, Guardar copia y Borrar a la vista; las passkeys
  viven solo en la bóveda (PAN-8);
  en Windows, la misma barra que en el celular a la izquierda (se pliega), atajos de teclado (Ctrl+K paleta, Ctrl+F buscar,
  Ctrl+B y Ctrl+C copian usuario y contraseña de la elegida, Ctrl+/ los lista) y Quick-Fill desde la paleta, que pide
  Windows Hello antes de copiar la contraseña (PAN-9);
  al desbloquear una bóveda de la v1, el botón dice "Actualizando tu bóveda"; si falla, la anterior queda intacta, y al
  entrar pide guardar el código de recuperación nuevo (el viejo ya no sirve) sin poder saltarlo; la bóveda avisa una vez
  que quedó una copia de la anterior y Ajustes, Tus datos, dice dónde está y la borra (SEC-016);
  mientras no haya auditoría externa, junto al código de recuperación y en Ajustes, Tus datos, un aviso pide no hacer de
  SoloKey la única copia de lo crítico: el código, las semillas de 2FA y las llaves de recuperación (PAN-11);
  cada tres meses, al entrar, pide escribir el código de recuperación sin mostrarlo; si no coincide, ofrece generar uno
  nuevo, y "Ahora no" lo vuelve a pedir en una semana (PAN-14);
  en una tableta o un plegable abierto (más de 720 de ancho) usa el diseño de escritorio, y el atrás del sistema cierra el
  panel del formulario (PAN-15).
- **Ideas sin aprobar** (extensión de navegador, widget de TOTP, auto-type...): [`IDEAS.md`](IDEAS.md). Una idea
  aprobada sale de ahí y entra al doc de su carril en [`../sesiones/`](../sesiones/README.md).
