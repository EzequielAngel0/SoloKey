# Carril E · Calidad y seguridad

Reglas y plantilla: [`README.md`](README.md). Cómo se prueba: [`../proceso/PRUEBAS.md`](../proceso/PRUEBAS.md). Decisión:
[ADR-0011](../adr/0011-pruebas-e2e-principal.md) (E2E como red principal, unitarias solo en Rust) y
[ADR-0012](../adr/0012-todo-en-podman.md) (Podman).

Hecho: [`../archive/sesiones/E_HECHO.md`](../archive/sesiones/E_HECHO.md).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | CAL-7 | `tool\flakes.ps1`: los rojos del CI de `develop` agrupados por job, test y causa (`gh run list` + `--log-failed`) | S | ☐ (dueño 2026-12-02, fuera del corte) | |

## Necesita de otros carriles

Del repaso de amenazas (SEG-3, 2026-11-30); el detalle y el arreglo de cada uno, en
[`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 y la fila de [`AMENAZAS_V2.md`](../seguridad/AMENAZAS_V2.md). **SEC-007, 010, 011 y
013 a 018 aprobados por el dueño el 2026-12-02 y dentro del corte de la v2.0.0**: ya están, con su orden, en
[`A.md`](A.md), [`C.md`](C.md) y [`D.md`](D.md). E revisa cada uno al cerrarse (su prueba en rojo primero).

| De | Qué | Para |
|---|---|---|
| | Nada pendiente de aprobar | |

## Propuestas de la sesión (◇)

| ID | Qué | Para qué | Esf. |
|---|---|---|---|
| | Nada | | |

## No reabre

| Qué | Por qué |
|---|---|
| Correr `vault_e2e_test` a mano | Borra la bóveda real; solo con `run_integration_tests.ps1` (respalda y restaura) |
| Bajar `tool/coverage_min.txt` para que pase un cambio | Es un trinquete: solo sube (se retira cuando no queden pruebas Dart) |
| Nuevas pruebas unitarias o de widgets en Dart | ADR-0011: en la v2 solo E2E y unitarias de Rust |

## Detalle

Nada abierto con detalle (CAL-7 se explica en su fila).
