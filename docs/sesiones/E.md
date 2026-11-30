# Carril E · Calidad y seguridad

Reglas y plantilla: [`README.md`](README.md). Cómo se prueba: [`../proceso/PRUEBAS.md`](../proceso/PRUEBAS.md). Decisión:
[ADR-0011](../adr/0011-pruebas-e2e-principal.md) (E2E como red principal, unitarias solo en Rust) y
[ADR-0012](../adr/0012-todo-en-podman.md) (Podman).

Hecho: [`../archive/sesiones/E_HECHO.md`](../archive/sesiones/E_HECHO.md).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | CAL-1 | E2E con la letra al 200% (Android `font_scale` 2.0; Windows escala de texto) y los dos temas, con datos largos, por pantalla | M | ◐ falta lo de PAN-12 de C (formulario, Seguridad, Sync, carpetas, respaldo e importar, archivos seguros); E revisa al cerrarlo | [ver](#cal-1) |
| 2 | CAL-6 | Quitar el flake de escribir en `vault_e2e` (`_type` deja el texto viejo) | S | ☐ (dueño 2026-11-30) | [ver](#cal-6) |
| 3 | CAL-8 | E2E de lo de seguridad que no se ve: portapapeles que se borra, bloqueo por inactividad | M | ☐ (dueño 2026-11-30) | [ver](#cal-8) |
| 4 | CAL-9 | Canario de secretos en los logs de las E2E | S | ☐ (dueño 2026-11-30) | [ver](#cal-9) |

## Necesita de otros carriles

Del repaso de amenazas (SEG-3, 2026-11-30); el detalle y el arreglo de cada uno, en
[`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 y la fila de [`AMENAZAS_V2.md`](../seguridad/AMENAZAS_V2.md). Aún no están
aprobados en el doc de cada carril: los decide el dueño.

| De | Qué | Para |
|---|---|---|
| A + C | SEC-016: sacar el código de recuperación de la v1 de la copia previa (A) y avisar dónde queda con un botón para borrarla (C) | Que el código viejo no abra los secretos del día de la migración |
| A + C | SEC-013: envolver y abrir con el DUK y la biometría dentro del núcleo, sin devolver la clave | Que la clave no pase por Dart |
| A + C | SEC-007: el núcleo da el secreto al revelar o copiar y la lista solo lleva lo que se ve | Sin contraseñas en el estado de Riverpod |
| A | SEC-014: `Debug` que oculte los secretos, con prueba, y `mlock` donde se pueda | Que un error o un volcado no los muestre |
| A + C | SEC-015: contador de intentos en el núcleo, sin la hora del sistema | Que atrasar el reloj no acorte la espera |
| D | SEC-017: `dataExtractionRules` en el manifiesto | Que Android no copie la bóveda a otro equipo |
| D + C | SEC-018 (captura en Windows), SEC-011 (portapapeles sensible) y SEC-010 (biometría de verdad, con A) | Lo que el sistema ve o guarda |

## Propuestas de la sesión (◇)

| ID | Qué | Para qué | Esf. |
|---|---|---|---|
| CAL-7 | `toollakes.ps1`: los rojos del CI de `develop` agrupados por job, test y causa (`gh run list` + `--log-failed`) | Saber qué E2E es frágil sin revisar corrida por corrida (el 2026-11-30, a mano: 9 de 40 rojos, casi todos `vault_e2e` en Android) | S |

## No reabre

| Qué | Por qué |
|---|---|
| Correr `vault_e2e_test` a mano | Borra la bóveda real; solo con `run_integration_tests.ps1` (respalda y restaura) |
| Bajar `tool/coverage_min.txt` para que pase un cambio | Es un trinquete: solo sube (se retira cuando no queden pruebas Dart) |
| Nuevas pruebas unitarias o de widgets en Dart | ADR-0011: en la v2 solo E2E y unitarias de Rust |

## Detalle

### CAL-1

- Hecho (2026-11-29): `integration_test/letra_200_test.dart` con `RevisionLetraYTemas` (`support/e2e_helpers.dart`): letra x2,
  claro y oscuro, español e inglés, datos largos y los errores a la vista; falla con pantalla, tema, idioma y textos visibles.
  Visto en rojo de verdad: destapó la caída en español de PLA-10 (arreglada por D), y con un desborde metido a propósito
  en el desbloqueo. Corre en `run_integration_tests.ps1`, `e2e-windows` y `tool\build.ps1 -E2e` (verde en Windows y en
  Android, 2026-11-30).
- Falta (2026-11-30): formulario, Seguridad, Sincronización, carpetas, respaldo e importar y archivos seguros. Lo suma C en
  PAN-12 (aprobado al dueño para C); E revisa al cerrarlo que cada una pase por `RevisionLetraYTemas` con datos largos y sus
  errores, y entonces CAL-1 queda ✓. Hoy cubre primer uso, desbloqueo, recuperación, practicar el código, bóveda, detalle,
  Ajustes y escritorio (paleta, atajos, barra plegada y Quick-Fill).

### CAL-6

- Qué pasa: `_typeAndSubmit` (`vault_e2e_test.dart`, editar "Correo" a "Correo personal") a veces deja el texto viejo aunque
  `_type` ya reintenta con foco nuevo. Dejó rojo `e2e-android` en el merge de DIS-15 (run 46504392776); la corrida siguiente,
  verde con el mismo test.
- Cómo: reproducirlo en el emulador de Podman (`tooluild.ps1 -E2e -Pruebas integration_test/vault_e2e_test.dart` varias
  veces), ver si el campo pierde la conexión de teclado al volver del detalle, y escribir sin depender del foco (`showKeyboard`
  del campo, o esperar a que el `TextInput` esté conectado) en `support/e2e_helpers.dart` para todas las E2E.
- Ya hecho por C (rama de PAN-19): `_tapButton` espera a que `viewInsets.bottom` llegue a 0 antes de tocar; no repetirlo.
- Listo cuando: 5 corridas seguidas de `vault_e2e` verdes en Android y en Windows.

### CAL-8

- Qué: E2E en Android y Windows de lo que protege sin que se vea: lo copiado se borra a los N segundos y al bloquear (hoy
  `_expectClipboard` solo mira que llegue), y el bloqueo por inactividad bloquea de verdad (hoy solo se cambia el ajuste).
- Si alguna no se cumple, es un hallazgo `SEC-0xx` para C; la E2E entra en rojo marcada y pasa a verde con su arreglo.

### CAL-9

- Qué: al terminar cada E2E, buscar en el logcat (Android, `tooluild.ps1 -E2e` y `e2e-android`) y en la salida de
  `flutter test` (Windows) la maestra y las contraseñas que usa la prueba; si aparece alguna, rojo con dónde salió.
- Para qué: la regla "cero secretos en logs" hoy solo la cuida el lint `avoid_print`; un `debugPrint`, un `toString` o un
  error del núcleo con el valor no lo ve nadie.
- Probar que falla: meter a propósito un `debugPrint` con la maestra y verlo en rojo.
