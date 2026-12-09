# Passkeys propias y lo que NO hará la bóveda

SoloKey debe poder **reemplazar a un gestor comercial** también en las passkeys (decidido el 2026-11-22). Aquí solo están las
decisiones; el plan técnico está en [`../seguridad/WEBAUTHN.md`](../seguridad/WEBAUTHN.md) y empieza después de la 2.0.0.

| # | Decisión | Por qué |
|---|---|---|
| 1 | La meta es la **dirección B** de WEBAUTHN §3: que SoloKey cree, guarde y firme sus propias passkeys | Es lo que hace útil a un gestor. La dirección A (solo usar las del sistema) ya la cubren el navegador y el sistema |
| 2 | Orden: Fase 0, luego **Fase 2 (proveedor en Android 14+)**, luego la parte de proveedor de la Fase 3 (Windows) | La Fase 1 (cliente) aporta poco. Android tiene la API estable desde hace más tiempo |
| 3 | En Windows, el **plugin de passkeys de Windows 11** (24H2 o posterior), solo cuando su API esté estable | Revisar la madurez de la API antes de empezar |
| 4 | Exportar e importar passkeys con el **formato de intercambio de la FIDO Alliance** (CXF). CXF 1.0 ya es *Proposed Standard* (errata del 2026-03-09), así que se construyó | Que las passkeys no queden atrapadas en SoloKey ni en otro gestor |
| 5 | **No** habrá un volumen o una unidad cifrada al estilo VeraCrypt | Exige un controlador del kernel firmado por plataforma. Los **archivos seguros** ya cubren guardar documentos |
| 6 | Mientras no haya una **auditoría externa**, la app avisa que no sea la única copia de los secretos críticos | Un error en la cripto o en la sincronización no debe dejar a nadie sin acceso. Se quita al pasar la auditoría (`kExternalAuditPassed`) |

## Detalle

- **Lo que no cambia de WEBAUTHN.md**: la llave privada nunca sale en claro; la cripto vive en el núcleo y en el código nativo;
  las privadas sincronizan por el mismo canal cifrado; `signCount` con una política entre dispositivos; en un sistema viejo se
  queda el modo "respaldo" actual.
- **Cuándo se reabre la fila 5**: solo si un sistema operativo ofrece un volumen cifrado sin un controlador propio.
