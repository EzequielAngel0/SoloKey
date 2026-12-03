# Carril E · Calidad y seguridad

Reglas y plantilla: [`README.md`](README.md). Cómo se prueba: [`../proceso/PRUEBAS.md`](../proceso/PRUEBAS.md). Decisión:
[ADR-0011](../adr/0011-pruebas-e2e-principal.md) (E2E como red principal, unitarias solo en Rust) y
[ADR-0012](../adr/0012-todo-en-podman.md) (Podman).

Hecho: [`../archive/sesiones/E_HECHO.md`](../archive/sesiones/E_HECHO.md).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | CAL-1 | E2E con la letra al 200% (Android `font_scale` 2.0; Windows escala de texto) y los dos temas, con datos largos, por pantalla | M | ◐ falta lo de PAN-12 de C (formulario, Seguridad, Sync, carpetas, respaldo e importar, archivos seguros); E revisa al cerrarlo | [ver](#cal-1) |
| 2 | CAL-8 | E2E de lo de seguridad que no se ve: portapapeles que se borra, bloqueo por inactividad | M | ☐ (dueño 2026-11-30) | [ver](#cal-8) |
| 3 | CAL-9 | Canario de secretos en los logs de las E2E | S | ☐ (dueño 2026-11-30) | [ver](#cal-9) |

## Necesita de otros carriles

Del repaso de amenazas (SEG-3, 2026-11-30); el detalle y el arreglo de cada uno, en
[`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 y la fila de [`AMENAZAS_V2.md`](../seguridad/AMENAZAS_V2.md). **SEC-010, 011 y
013 a 018 aprobados por el dueño el 2026-12-02 y dentro del corte de la v2.0.0**: ya están, con su orden, en
[`A.md`](A.md), [`C.md`](C.md) y [`D.md`](D.md). E revisa cada uno al cerrarse (su prueba en rojo primero).

| De | Qué | Para |
|---|---|---|
| A + C | SEC-007 (sin aprobar): el núcleo da el secreto al revelar o copiar y la lista solo lleva lo que se ve | Sin contraseñas en el estado de Riverpod |

## Propuestas de la sesión (◇)

| ID | Qué | Para qué | Esf. |
|---|---|---|---|
| CAL-7 | `tool\flakes.ps1`: los rojos del CI de `develop` agrupados por job, test y causa (`gh run list` + `--log-failed`) | Saber qué E2E es frágil sin revisar corrida por corrida (el 2026-11-30, a mano: 9 de 40 rojos, casi todos `vault_e2e` en Android) | S |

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

### CAL-8

- Qué: E2E en Android y Windows de lo que protege sin que se vea: lo copiado se borra a los N segundos y al bloquear (hoy
  `_expectClipboard` solo mira que llegue), y el bloqueo por inactividad bloquea de verdad (hoy solo se cambia el ajuste).
- Si alguna no se cumple, es un hallazgo `SEC-0xx` para C; la E2E entra en rojo marcada y pasa a verde con su arreglo.

### CAL-9

- Qué: al terminar cada E2E, buscar en el logcat (Android, `tool\build.ps1 -E2e` y `e2e-android`) y en la salida de
  `flutter test` (Windows) la maestra y las contraseñas que usa la prueba; si aparece alguna, rojo con dónde salió.
- Para qué: la regla "cero secretos en logs" hoy solo la cuida el lint `avoid_print`; un `debugPrint`, un `toString` o un
  error del núcleo con el valor no lo ve nadie.
- Probar que falla: meter a propósito un `debugPrint` con la maestra y verlo en rojo.
