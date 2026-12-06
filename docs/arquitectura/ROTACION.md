# Recordatorios de cambio de contraseña

Cada credencial (contraseña, API key o llave SSH) decide si avisa y cada cuánto. Por defecto no avisa: así no se acumulan
alertas de cuentas que no importan. El aviso funciona con la bóveda cerrada y **sin descifrar nada**.

## Intervalos

| Opción | Días desde el último cambio |
|---|---|
| No recordar (por defecto) | nunca |
| Mensual | 30 |
| Cada 3 meses | 90 |
| Cada 6 meses | 180 |
| Personalizado | los que se escriban (30 si no se escribe un número) |

## De dónde lee el aviso

El título y las fechas de cada credencial van cifrados en la bóveda, así que la tarea de fondo lee `rotacion.json`, un archivo
en el directorio de datos que se rehace al desbloquear y al guardar (`lib/core/services/rotation_schedule.dart`). Por cada
credencial con rotación guarda solo su id, cuándo vence y cuándo se avisó. Si la contraseña cambia, también al sincronizar desde
otro equipo, el vencimiento se recalcula y el aviso anterior se olvida.

## El aviso

| Qué | Cómo |
|---|---|
| Texto | Uno agrupado y sin nombres: cuántas toca cambiar |
| Acciones | Cambiar contraseña, o posponer 3 días todas las del aviso |
| Al tocarlo | Una sola abre su detalle; varias abren Seguridad filtrada. Con la bóveda bloqueada, primero pide desbloquear |
| Repetición | Como mucho una vez cada 24 horas por credencial |

## Cuándo corre

| Plataforma | Cómo | Límite |
|---|---|---|
| Android | `RotacionWorker` (WorkManager, cada 24 horas) levanta un motor de Flutter sin pantalla con `rotationEntrypoint`, con un tope de 3 minutos | El sistema puede retrasarlo u omitirlo por ahorro de batería |
| Windows | Al arrancar y cada 6 horas mientras la app sigue abierta o en la bandeja (`startDesktopDaemon`) | Con la app cerrada no hay aviso, y un aviso viejo no la arranca |

En Windows, `flutter_local_notifications` registra el AppUserModelID `com.angelezequiel.solokey` (con nombre, icono y
activador) en `HKCU\Software\Classes\AppUserModelId`; el desinstalador borra esa clave.

## Archivos

| Pieza | Archivo |
|---|---|
| Agenda sin secretos | `lib/core/services/rotation_schedule.dart` |
| Notificaciones | `lib/core/services/notification_service.dart` |
| Navegación al tocar el aviso | `lib/core/services/notification_navigation.dart` |
| Punto de entrada de fondo y temporizador de Windows | `lib/main.dart` |
| Trabajo de Android | `android/app/src/main/kotlin/com/angelezequiel/solokey/RotacionWorker.kt` |
