# Passkeys propias y lo que NO hará la bóveda

Decisiones del dueño del 2026-11-22: SoloKey debe poder **reemplazar a un gestor comercial** también en las passkeys. Este archivo
solo guarda las decisiones. El plan técnico ya existe y no se copia aquí: [`../seguridad/WEBAUTHN.md`](../seguridad/WEBAUTHN.md)
(NUC-5, carril A, después de la v2.0.0).

| # | Decisión | Por qué | Carril |
|---|---|---|---|
| 1 | La meta de NUC-5 es la **dirección B** de WEBAUTHN §3: que SoloKey cree, guarde y firme sus propias passkeys | Es lo que hace útil a un gestor. La dirección A (solo usar las del sistema) ya la cubren el navegador y el SO | A |
| 2 | Orden: Fase 0, luego **Fase 2 (proveedor en Android 14+)**, luego la parte de proveedor de la Fase 3 (Windows) | Saltar la Fase 1 (cliente RP), que aporta poco. Android tiene la API estable desde hace más tiempo | A + D |
| 3 | En Windows, el **plugin de passkeys de Windows 11** (24H2 o posterior), solo cuando su API esté estable | El equipo del dueño ya tiene la versión necesaria. Revisar la madurez de la API antes de empezar (WEBAUTHN §5, Fase 3) | D |
| 4 | Exportar e importar passkeys con el **formato estándar de intercambio de la FIDO Alliance** (CXF), cuando salga de borrador | Que las passkeys no queden atrapadas en SoloKey ni en otro gestor | A |
| 5 | **No** habrá un volumen o una unidad cifrada al estilo VeraCrypt | Exige un controlador del kernel firmado por plataforma, un trabajo y un riesgo fuera del alcance. Los **archivos seguros cifrados** ya cubren guardar documentos | (no reabre) |
| 6 | Mientras no haya una **auditoría externa**, la app avisa que no sea la única copia de los secretos críticos (llaves de recuperación, semillas) | Un error en la cripto o en la sincronización no debe dejar a nadie sin acceso. El aviso se quita cuando pase la auditoría | A + C |

## Detalle

- **Lo que no cambia de WEBAUTHN.md**: la llave privada nunca sale en claro; la cripto vive en data/infra
  (`IPasskeyAuthenticator`); las privadas sincronizan con el mismo sobre E2EE; `signCount` con una política entre dispositivos, y
  cae al modo "respaldo" actual si el sistema es viejo.
- **Cuándo se reabre la fila 5**: solo si un sistema operativo ofrece un volumen cifrado sin un controlador propio. Hoy ninguno lo
  hace para una app de terceros.
- **Aprobadas por el dueño el 2026-11-30**: la fila 4 entra en NUC-5 ([`A.md`](../sesiones/A.md), después de la v2.0.0) y la
  fila 6 es PAN-11 (✓ 2026-11-30: `SingleCopyNotice`; al pasar la auditoría, `kExternalAuditPassed = true` lo quita).
