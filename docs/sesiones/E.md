# Carril E · Calidad y seguridad

Reglas y plantilla: [`README.md`](README.md). Cómo se prueba: [`../proceso/PRUEBAS.md`](../proceso/PRUEBAS.md). Decisión:
[ADR-0011](../adr/0011-pruebas-e2e-principal.md) (E2E como red principal, unitarias solo en Rust) y
[ADR-0012](../adr/0012-todo-en-podman.md) (Podman).

Hecho: [`../archive/sesiones/E_HECHO.md`](../archive/sesiones/E_HECHO.md).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | CAL-1 | E2E con la letra al 200% (Android `font_scale` 2.0; Windows escala de texto) y los dos temas, con datos largos, por pantalla | M | ◐ acceso (PAN-1), bóveda (PAN-2) y detalle (PAN-3) en `letra_200_test`, Windows y Android; cada PAN nueva suma su recorrido | [ver](#cal-1) |

## Necesita de otros carriles

Nada: SEC-012 y los parsers de A (NUC-7, 8 y 10) ya están en el núcleo.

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
- Falta: PAN-4 a 9. C suma el recorrido de cada una (aquí o en su E2E con el mismo ayudante); E revisa que lo haga.
