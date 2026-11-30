# Carril C · Hecho

Lo terminado del carril C (Pantallas y flujos), una o dos líneas por ID. Lo abierto: [`../../sesiones/C.md`](../../sesiones/C.md).

| ID | Qué | Cuándo |
|---|---|---|
| Pedido de B | Sin alias de la v1: ordenar y el QR del TOTP con `showPaperSheet`, fuera dos widgets muertos; guardia de colores en 0 | 2026-11-30 |
| Pedido de A | Migración visible: "Actualizando tu bóveda" en el botón, el aviso si falla (v1 intacta) y, al entrar, el código de recuperación nuevo con confirmación de un grupo, sin poder saltarlo. E2E: `migracion_v1_test` | 2026-11-30 |
| PAN-9 | Escritorio: barra lateral como la del celular (carpetas, Seguridad con su cuenta, Sincronización con su estado, Ajustes y Bloquear abajo, se pliega), Ctrl+K con copiar a la vista y Enter que abre, Ctrl+B y Ctrl+C copian, Ctrl+F, flechas, Esc, Ctrl+/ con todos los atajos (cambiables en Ajustes) y Quick-Fill como la paleta. E2E: `vault_e2e_test` y `letra_200_test` | 2026-11-30 |
| PAN-8 | Ajustes como lista por intención (cada fila con su valor y una hoja de opciones), "Crear respaldo" e "Importar" en tres pasos (dice lo que no se entendió), archivos seguros con Abrir, Guardar y Borrar a la vista, autocompletar sin degradado; sin pantalla de passkeys. E2E: `vault_e2e_test` | 2026-11-30 |
| PAN-7 | Sincronización con el kit: estado arriba (con quién, la última vez, "Sincronizar ahora"), dispositivos, la última ronda en una fila con el historial en una hoja, y vincular abajo; QR de un uso con "Caduca en" y "QR nuevo"; aviso para volver a vincular tras la v1. E2E: `vault_e2e_test` | 2026-11-29 |
| PAN-5 | Carpetas como filtro con el kit: hoja "Administrar carpeta" (renombrar, subcarpeta, favorita, borrar sin perder nada), selector con el árbol abierto, "Elegir" para mover varias y en Windows el árbol en la barra lateral (filtra y recibe filas arrastradas). E2E: `vault_e2e_test` | 2026-11-29 |
| PAN-6 | Seguridad con el kit: abre en el resumen de salud (DIS-12) y la lista por estado (comprometidas, débiles, repetidas, por cambiar), cada conteo filtra y cada fila dice por qué; HIBP opcional abajo; "Herramientas" con generador, archivos seguros y recuperación; el aviso agrupado de rotación abre Seguridad filtrada en "Por cambiar". E2E: `vault_e2e_test` | 2026-11-29 |
| PAN-4 | Formulario crear y editar con el kit: tipo en pastillas (fijo al editar), generador bajo la contraseña, botones de QR a la vista (cámara, pantalla, pegar) y extras en "Más opciones". E2E: `vault_e2e_test` (crear, editar, autenticador, descartar) | 2026-11-29 |
| PAN-3 | Detalle por tipo con el kit (TOTP grande que se copia sin huella, campos completos con revelar y copiar a la vista, acciones como botones) e historial de contraseñas. E2E: `vault_e2e_test` (contraseña, TOTP y SSH) | 2026-11-29 |
| PAN-2 | Bóveda con el kit en celular y escritorio: búsqueda fija, filtros a la vista (tipo, carpeta con su ruta, ocultas, orden), aviso "N por revisar" y copiar en un toque (contraseña con huella); barra inferior de 3. E2E: `vault_e2e_test` | 2026-11-28 |
| PAN-1 | Acceso con el kit: primer uso en 3 pasos (maestra, confirmar un grupo del código, importar), desbloqueo con biometría primero y campo normal (teclado seguro como opción), recuperación y splash sin animación. E2E: `vault_e2e_test` (3 pasos, bloquear y desbloquear) | 2026-11-20 |
| PAN-10 | `app_es.arb` es la plantilla (sin traducción cae al inglés); 59 textos sin jerga en es y en ("Autenticador" en vez de "TOTP", sin AES, FIDO2, E2EE ni Base32). E2E: `app_boot_test` comprueba el idioma de la pantalla de acceso | 2026-11-20 |
