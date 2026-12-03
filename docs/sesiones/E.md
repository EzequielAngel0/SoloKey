# Carril E · Calidad y seguridad

Reglas y plantilla: [`README.md`](README.md). Cómo se prueba: [`../proceso/PRUEBAS.md`](../proceso/PRUEBAS.md). Decisión:
[ADR-0011](../adr/0011-pruebas-e2e-principal.md) (E2E como red principal, unitarias solo en Rust) y
[ADR-0012](../adr/0012-todo-en-podman.md) (Podman).

Hecho: [`../archive/sesiones/E_HECHO.md`](../archive/sesiones/E_HECHO.md).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | CAL-10 | Candado en `run_integration_tests.ps1`: al empezar deja un archivo en `%TEMP%` con la carpeta y la hora; si ya hay uno vivo, se niega a correr. Para qué: hoy el turno del runner de Windows se arregla por mensajes y un malentendido (2026-12-03) arrancó una corrida encima de otra sesión con el dueño | S | ☐ (dueño 2026-12-03, no bloquea la v2.0.0) | |
| 2 | CAL-11 | Revisar en el CI que cada `flutter test integration_test` de Windows pase por `Invoke-E2e` y por `tee -a e2e-windows.log` (un `dart` corto en `analyze-test-coverage`). Para qué: tres E2E nuevas (captura, biometría, intentos) entraron sin canario en una semana; así lo ve la máquina, no la memoria | S | ☐ (dueño 2026-12-03, no bloquea la v2.0.0) | |
| 3 | CAL-13 | Secretos de la corrida en el canario: el código de recuperación y las contraseñas generadas que la E2E lee de la pantalla se anotan en un archivo de la carpeta aislada que el canario también busca. Para qué: hoy el canario solo conoce los secretos fijos; lo que nace en la corrida se le escapa | S | ☐ (dueño 2026-12-03, no bloquea la v2.0.0) | |
| 4 | CAL-7 | `tool\flakes.ps1`: los rojos del CI de `develop` agrupados por job, test y causa (`gh run list` + `--log-failed`) | S | ☐ (dueño 2026-12-02, fuera del corte) | |
| 5 | CAL-14 | `tool\build.ps1`: candado o volumen de Gradle por carpeta para builds de Android a la vez. Para qué: dos sesiones compilando juntas fallan con "Timeout waiting to lock journal cache" (2026-12-02) | S | ☐ (dueño 2026-12-03, no bloquea la v2.0.0) | |
| 6 | CAL-12 | Los estados de error de Sincronización, respaldo, importar y archivos seguros en `letra_200_test`. Para qué: CAL-1 cubre esas pantallas, pero solo en su estado normal; un error largo al 200 % es donde más se desborda | M | ☐ (dueño 2026-12-03, no bloquea la v2.0.0) | |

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
| | Nada (las cinco del 2026-12-03 pasaron arriba) | | |

## No reabre

| Qué | Por qué |
|---|---|
| Correr `vault_e2e_test` a mano | Borra la bóveda real; solo con `run_integration_tests.ps1` (respalda y restaura) |
| Bajar `tool/coverage_min.txt` para que pase un cambio | Es un trinquete: solo sube (se retira cuando no queden pruebas Dart) |
| Nuevas pruebas unitarias o de widgets en Dart | ADR-0011: en la v2 solo E2E y unitarias de Rust |

## Detalle

Nada abierto con detalle (CAL-7 se explica en su fila).
