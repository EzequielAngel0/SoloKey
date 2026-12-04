# SoloKey 2.0.0: notas de la versión (borrador)

Borrador para la página de Releases de GitHub. Texto para personas, sin jerga; lo técnico está en
[`../../CHANGELOG.md`](../../CHANGELOG.md). **No se ha publicado nada**: `main`, la etiqueta y la release son del dueño
(DEC-10, solo la v2.0.0).

---

## Antes de actualizar (léelo)

| Si usas | Haz esto antes | Por qué |
|---|---|---|
| **Android** (viene de la 1.x) | **Exporta un respaldo desde la 1.x** (Ajustes, Exportar) y guárdalo fuera del celular | La 2.0.0 ya no lee lo que la 1.x guardó en el almacén seguro de Android. Si no lo hiciste, la app lo avisa al abrir y te lleva a importar el respaldo. Detalle: [`PUBLICAR.md`](PUBLICAR.md) §"Android desde la 1.x" |
| **Windows** (viene de la 1.x) | Exporta también un respaldo (Ajustes, Exportar) | Es la red de seguridad si algo sale mal; en Windows no hay pérdida de configuración |
| **PC y celular juntos** | **Actualiza los dos** y vuelve a emparejarlos con un **QR nuevo** | La sincronización cambió de protocolo: una 1.x y una 2.0.0 **no sincronizan entre sí**. El QR sirve una sola vez y caduca a los 10 minutos |

## Qué pasa con tu bóveda

- La primera vez que desbloqueas con la 2.0.0, **tu bóveda se migra sola** al formato nuevo. Escribe tu contraseña maestra como
  siempre.
- Antes de migrar, la app **deja una copia de la bóveda anterior** en una carpeta `respaldo-v1-...` junto a tus datos. Si algo
  falla, la bóveda vieja queda intacta. Esa copia se puede ver y borrar desde la app cuando ya no la quieras.
- El **código de recuperación de la 1.x no sirve** en la 2.0.0: al terminar la migración la app te pide generar uno nuevo y
  guardarlo.
- La biometría y el desbloqueo por Wi-Fi hay que **volver a activarlos** una vez.
- Cómo funciona por dentro: [`ARQUITECTURA.md`](../arquitectura/ARQUITECTURA.md) §4.1.

## Qué trae la 2.0.0

- **Una bóveda nueva y más resistente**: el cifrado y el formato viven ahora en un núcleo aparte escrito en Rust, con las claves
  fuera de lo que ve la interfaz. Cambiar la contraseña o recuperar con el código ya no vuelve a cifrar todo ni arriesga datos.
- **Las contraseñas no viajan por la lista**: la app solo pide un secreto cuando lo revelas o lo copias.
- **Más defensa contra adivinar la maestra**: retardos que crecen con cada intento fallido.
- **Biometría con la llave del sistema** (Android y Windows Hello).
- **Sincronización con canal cifrado de punta a punta** entre tu PC y tu celular, en tu red local, sin nube.
- **Diseño nuevo, "Tinta y papel"**: liso, sin tarjetas, con la letra Atkinson Hyperlegible, tema claro, oscuro o el del sistema,
  y legible con la letra del sistema al 200 %. El único color es el estado de seguridad.
- **Español como idioma principal** (con inglés), y **sin sonidos ni vibraciones** dentro de la app.
- **Windows**: instalador, bandeja, instancia única, avisos con su icono y ventana protegida de capturas cuando hay un secreto a la
  vista.
- **Android**: autocompletar, avisos de rotación de contraseñas con un programador propio y sin copia de tus datos a la nube.
- Respaldos `.skvault` con cifrado nuevo, e importación desde Chrome, Bitwarden, Firefox y archivos CSV.

Lo que cambió en seguridad, una por una: [`../seguridad/SEGURIDAD.md`](../seguridad/SEGURIDAD.md).

## Descargas

| Archivo | Para qué |
|---|---|
| `SoloKey-2.0.0-setup.exe` | Windows (instalador; se instala encima de la 1.x) |
| `SoloKey-2.0.0-universal.apk` | Android, cualquier celular |
| `SoloKey-2.0.0-<abi>.apk` | Android, el que corresponde a tu procesador (más ligero) |
| `SHA256SUMS.txt` | Para comprobar que lo descargado no cambió |

> Los APK van firmados con la llave de entrega del proyecto (PLA-1). Para comprobar la firma:
> [`PUBLICAR.md`](PUBLICAR.md) §"Firma de Android".
