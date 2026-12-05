# Pendientes del dueño

**Lo que solo tú puedes hacer o decidir.** Lo de las sesiones está en [`PENDIENTES_AGENTE.md`](PENDIENTES_AGENTE.md).
Cuando cierres algo, la sesión general lo quita de aquí. **Actualizado: 2026-12-04** (DEC-1 a DEC-10 de la v2 decididas: ADR
[0008 a 0013](adr/README.md)).

## ▶ Ahora

| ID | Qué | Para qué | Cómo |
|---|---|---|---|
| DUE-3 | Respaldar la carpeta `%USERPROFILE%\SoloKey-firma` (llave de firma de Android, generada por D el 2026-11-20) fuera del equipo y del repo, con su contenido completo (los cuatro archivos) | Sin ella ningún celular puede actualizar SoloKey sin desinstalar (y desinstalar borra la bóveda), ni se puede publicar en la tienda | Cópiala a una memoria USB o a tu gestor de respaldos cifrado; `key.properties` lleva la contraseña de la llave en claro, guárdala como un secreto. Detalle: [`publicacion/PUBLICAR.md`](publicacion/PUBLICAR.md) §"Firma de Android" |
| DUE-7 | Exportar la bóveda desde la app, en Windows **y** en el celular, y guardar los `.skvault` fuera del equipo | El respaldo de archivos del 2026-11-15 solo se restaura en esta PC con tu usuario de Windows (DPAPI) y no incluye el celular. El export se abre en cualquier equipo con tu contraseña | En la app: Ajustes, Exportar. Respaldo de archivos ya hecho: `%USERPROFILE%\SoloKey-respaldo-20261114-235706` (con `LEEME.txt` y huellas) |
| DUE-11 | **Lista (PLA-27 ✓ 2026-12-04)**: pasar la checklist de la v2 en la PC y en el emulador (`SoloKey_E2E`), anotando ✅ o ❌ por fila | Es lo último que falta para publicar la v2.0.0; lo que falle va a su carril | [`proceso/PRUEBAS_EN_DISPOSITIVOS.md`](proceso/PRUEBAS_EN_DISPOSITIVOS.md) (la de la v2, lista desde PLA-27). Sin tocar tu bóveda real (DUE-9). **Antes, la general genera los builds de `develop`** (`build_release.ps1`; fila 0.3 de la checklist): copia antes `dist\SoloKey-1.1.0-*` fuera de `dist\`, porque el build la vacía y la fila 2.1 usa el APK 1.1.0 |
| DUE-9 | **No abrir un build de develop (ni de una rama) con tu bóveda real** en Windows ni en el celular | Desde NUC-2 (2026-11-20) migra la v1 a la v2 al desbloquear: deja copia previa, pero la v1.1.0 instalada ya no la abriría | Usa la v1.1.0 instalada para tu día a día; para probar la v2, el emulador o una carpeta aislada (`--dart-define=SOLOKEY_DATA_DIR=...`). Antes de pasarte a la v2, haz DUE-7 |

## Cuando puedas

| ID | Qué | Para qué | Cómo |
|---|---|---|---|
| DUE-4 | Revisar las plantillas legales antes de publicarlas | Llevan notas para ti y campos entre corchetes | [`legal/PRIVACIDAD.md`](legal/PRIVACIDAD.md) y [`legal/TERMINOS.md`](legal/TERMINOS.md); idealmente con asesoría legal |
| DUE-2 | (Opcional) Probar la sync de la v1 con la PC y el celular (R1, M1, M3) | La v2 reescribe la sync (ADR-0010); sirve solo si quieres confiar en la v1 mientras tanto | [`archive/v1/PRUEBAS_EN_DISPOSITIVOS_V1.md`](archive/v1/PRUEBAS_EN_DISPOSITIVOS_V1.md) |

## En espera (sin fecha)

| ID | Qué | Lo destraba |
|---|---|---|
| DUE-5 | Cuentas de tienda (Google Play 25 USD una vez; Apple 99 USD al año) | Decidir publicar en tiendas ([`publicacion/PUBLICAR.md`](publicacion/PUBLICAR.md)) |
| DUE-6 | Mac o iPhone para empaquetar macOS e iOS | Tener el hardware (PLA-2) |
| DUE-10 | Al instalar la v2.0.0: actualizar la PC **y** el celular y volver a emparejarlos con un QR nuevo (el QR sirve una vez y 10 min) | Que salga la v2.0.0 (una v1 y una v2 no sincronizan; NUC-3) |
