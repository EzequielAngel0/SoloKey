# Carril E · Hecho

Lo terminado del carril E (Calidad y seguridad), una o dos líneas por ID. Lo abierto: [`../../sesiones/E.md`](../../sesiones/E.md).

| ID | Qué | Cuándo |
|---|---|---|
| SEG-3 | Repaso de [`AMENAZAS_V2.md`](../../seguridad/AMENAZAS_V2.md) contra la v2 construida: estado y prueba por fila; hallazgos SEC-013 a 018 en `SEGURIDAD.md`, cada uno con carril | 2026-11-30 |
| SEG-2 | Fuzz del núcleo con `cargo-fuzz` en Podman (`rust/fuzz.ps1`, crate `rust/solokey-core/fuzz`), doce objetivos de lo que entra de fuera: sync (`sync_trama`, `sync_mensaje`, `sync_converge`), recuperación, cabecera y archivo de bóveda, `cabecera_kdf`, respaldo `.skvault` (`respaldo_cabecera` con los dos respaldos reales de `vectores/v1/` de semilla, `respaldo_contenido`), CSV, `otpauth://` y el campo TOTP (los de A en NUC-7, 8 y 10); los doce, 180 s cada uno, verdes (2026-11-30). Encontró SEC-012. `respaldo_cabecera` no compilaba desde NUC-10: el job `rust` del CI ahora compila los objetivos. Sin fuzz, a propósito: la doble envoltura, la migración y el descifrado del canal (cada entrada exige Argon2id o cripto válida; los cubren las pruebas de A con los vectores) | 2026-11-19 a 11-30 |
| CAL-5 | Harness E2E de la v2: Windows en CI (`windows-2022`) y en local con datos aislados (NUC-6), Android en Podman (de D, PLA-3); trinquete de cobertura del núcleo (`rust\cobertura.ps1`, `tool/coverage_rust_min.txt`, job `rust`); `PRUEBAS.md` con la red nueva; `build.ps1` ya no saca el núcleo de otra rama | 2026-11-29 |
| CAL-4 | `run_integration_tests.ps1` respalda y restaura con hash `secure_files\` y el `.dat` de la identidad actual (la regex de `Runner.rc` no la leía); falla cerrado y sale con 2 si algo no vuelve igual. Prueba: `tool\probar-respaldo-boveda.ps1` | 2026-11-15 |
| CAL-3 | `tool\ci-linux.ps1`: el CI de Linux de `tests.yml` en Podman (imagen propia `solokey-ci-linux`, cirruslabs no tiene la 3.44.4); visto en rojo con un fallo a propósito y con las comillas rotas de PowerShell 5.1 | 2026-11-15 |
| CAL-2 | Vectores de la v1 en [`vectores/v1/`](../../../vectores/v1/LEEME.md), generados con el código de la v1 en Podman y comprobados en Python; destapó la doble codificación UTF-8 de la maestra | 2026-11-15 |
| SEG-1 | Modelo de amenazas de la v2 en [`AMENAZAS_V2.md`](../../seguridad/AMENAZAS_V2.md) con requisito y carril por fila; SEC-009 (recuperación rompe la bóveda, reproducido), SEC-010 y SEC-011 en `SEGURIDAD.md` | 2026-11-15 |
