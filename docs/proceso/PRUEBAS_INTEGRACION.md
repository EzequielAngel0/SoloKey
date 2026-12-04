# Pruebas de integración de UI en SoloKey (`integration_test`)

Cómo se prueba **la interfaz real** de SoloKey de punta a punta —sin que nadie abra la
app a mano— y cómo llevar el mismo patrón a móvil y a la ventana de escritorio.

> SoloKey es **local-first sin backend**: no hay API, staging ni túnel. El "servidor"
> contra el que corre la app es la **base de datos cifrada local (Drift/SQLite)** más el
> **Keystore (Android) / DPAPI (Windows)**. Por eso el "estado limpio" de una prueba es
> una **bóveda nueva**, no un seed remoto. La sincronización es **P2P E2EE en la LAN**
> (dispositivo↔dispositivo), no cliente↔servidor.

## El punto clave: por qué NO es Playwright

**Playwright automatiza navegadores** (Chromium/Firefox/WebKit): encuentra elementos por
selectores del **DOM** y dispara eventos del navegador. Sirve para webs.

SoloKey es una **app Flutter nativa** (Android + Windows): no hay DOM ni navegador.
Flutter pinta sobre un canvas propio; Playwright no "ve" nada dentro. El equivalente
oficial es **`integration_test`** de Flutter: en vez de manejar un navegador, **maneja el
árbol de widgets** de la app real desde dentro del mismo proceso.

```
Web                  →  Playwright        →  navegador       →  DOM
SoloKey (nativa)     →  integration_test  →  app real        →  árbol de widgets
```

Cuando corres `flutter test integration_test -d windows`, Flutter **compila la app y lanza
el ejecutable real de Windows**; el código de la prueba la conduce por dentro
(`WidgetTester`). La app se abre sola, crea/desbloquea la bóveda y opera: no es una
simulación, es el binario real hablando con la **DB cifrada real** y el Keystore/DPAPI del
dispositivo.

## `integration_test` vs. un widget test normal

Ya existen widget/unit tests en `test/` (ver el prompt [`95_PRUEBAS.md`](../archive/v1/prompts/95_PRUEBAS.md)).
No son lo mismo:

| | `test/*_test.dart` (unit/widget) | `integration_test/*_test.dart` |
|---|---|---|
| Dónde corre | En la VM de Dart, **sin dispositivo** (`flutter test`) | En un **dispositivo real** (`-d windows`/emulador/teléfono) |
| App | Widgets sueltos o una pantalla con `ProviderScope` + overrides | La app **completa** vía `app.main()` |
| Estado / datos | **Fakes/overrides** en memoria (sin DB ni Keystore reales) | **Reales**: DB cifrada local + Keystore/DPAPI del dispositivo |
| Binding | `TestWidgetsFlutterBinding` | `IntegrationTestWidgetsFlutterBinding` |
| Qué valida | Que un widget se pinte / una rama de lógica | Que el **recorrido** funcione extremo a extremo |
| Velocidad | Milisegundos | Segundos a minutos (compila + lanza) |

Regla práctica: el widget test protege una pantalla o una regla; el `integration_test`
protege un **recorrido de usuario** (setup → bloquear → desbloquear → crear → buscar →
revelar → bloquear) que solo se rompe cuando varias piezas —cripto, persistencia,
navegación, guard de bloqueo— dejan de encajar.

## Qué se necesita

1. **Dependencia** (aún **no** está en [`pubspec.yaml`](../../pubspec.yaml); agrégala a
   `dev_dependencies`):
   ```yaml
   dev_dependencies:
     flutter_test:
       sdk: flutter
     integration_test:      # el motor E2E
       sdk: flutter
   ```
   El resto ya está en el proyecto (`flutter_secure_storage`, `drift`, `local_auth`, …).
2. **Flutter en el PATH** y, para `-d windows`, el **toolchain de escritorio Windows**
   (Visual Studio con "Desktop development with C++"): compila C++ nativo del runner.
3. **La carpeta `windows/` del proyecto** (ya existe). ⚠️ Trampa clásica de Flutter:
   `**/windows/flutter/` suele estar en `.gitignore`, así que en un clon/worktree fresco
   puede faltar `windows/flutter/CMakeLists.txt` y el build revienta con *"install FILES
   given directory"*. Se regenera con `flutter create --platforms=windows .` en la raíz.
4. **NO hay stack que levantar.** Al ser local-first, la prueba no depende de red; solo
   necesita un **estado de bóveda conocido** (ver "Datos", abajo).

## Cómo correrlo (uso)

```powershell
# Escritorio Windows (la app se abre y se conduce sola):
flutter test integration_test -d windows

# Android (emulador o telefono por USB):
flutter devices                         # copia el id del dispositivo
flutter test integration_test -d emulator-5554
```

> ⚠️ En **Windows corre UN archivo por invocación** (la instancia única del `main()`
> bloquea la 2.ª app). Lanzar la carpeta entera (`flutter test integration_test -d
> windows`) falla al abrir el segundo test. Usa la ruta del archivo, p. ej.
> `flutter test integration_test/vault_e2e_test.dart -d windows …` (ver *Anti-flaky*).

### Con backup automático (equipo con vault real)

Como el e2e destructivo borra el vault REAL de Windows (DB en `Documents` + secure
storage DPAPI), en una máquina con datos reales corre el runner que **siempre hace
backup antes y restaura después** (snapshot con hash → tests → restore en `finally`):

```powershell
.\run_integration_tests.ps1                 # app_boot + migracion_v1 + vault_e2e ×2 (anti-flaky), con backup/restore
.\run_integration_tests.ps1 -SkipDestructive # app_boot + migracion_v1 (solo la carpeta aislada)
.\run_integration_tests.ps1 -Solo vault_e2e_test.dart -Veces 5  # un archivo N veces seguidas (cazar un flake, CAL-6)
```

El script cierra cualquier `SoloKey.exe` abierto, snapshotea `vault_guard_db.sqlite`
y los `flutter_secure_storage.dat` conocidos en `%USERPROFILE%\SoloKey-e2e-backup-<ts>`,
corre los tests y **restaura verificando hash** (deja el vault byte-idéntico). Aun
así, ejecútalo solo cuando tengas ese backup a mano. La copia se borra con `.\tool\borrar-copias-e2e.ps1` (`-Simular` antes), que lo hace solo si la bóveda coincide con su manifiesto y no corre ninguna E2E (PLA-26).

**Última corrida validada (2026-07-04, Windows):** `app_boot` verde; `vault_e2e`
(setup→recovery→unlock) **2/2 verdes**; vault real restaurado y verificado por SHA-256
(DB y secure storage idénticos al estado previo).

Los `--dart-define` son la **configuración** de la corrida. SoloKey no tiene URL de API;
los defines aquí son **seams de prueba** que la propia suite puede introducir para lo que
no se puede automatizar:

| Define | Para qué | Por qué |
|---|---|---|
| `TEST_DISABLE_BIOMETRIC=1` | Saltar el auto-prompt biométrico del desbloqueo | `integration_test` no puede tocar los diálogos nativos de `local_auth`; el flujo se conduce por la **contraseña maestra**. El seam solo desactiva el *auto-prompt*, no debilita la cripto. |
| `TEST_MASTER_PASSWORD=...` | (opcional) contraseña de la bóveda de prueba | Evita hardcodearla en el test; úsala solo en builds de test. |

> Regla: los seams se limitan a `--dart-define` de test y **nunca** exponen claves ni
> abren puertas traseras en release.

## Cómo se implementa (anatomía de un E2E de SoloKey)

### 1. Arranque: la app real, estado limpio

```dart
import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solokey/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();   // motor E2E, no el de widget tests

  testWidgets('setup -> bloquear -> desbloquear -> crear -> buscar -> revelar', (tester) async {
    await resetVault();         // estado limpio = boveda NUEVA (ver "Datos")
    await app.main();           // lanza la app COMPLETA
    await waitFor(tester, find.byType(/* SetupScreen o UnlockScreen */));
    // ...conduce el flujo real...
  });
}
```

`app.main()` es la clave: importas el `main.dart` real con un alias y lo ejecutas. A
partir de ahí es la app de verdad, no un montaje de prueba.

### 2. Esperar por CONDICIÓN, nunca `pumpAndSettle`

SoloKey tiene **timers que nunca "asientan"**: el `Timer.periodic(1s)` de la tarjeta TOTP
(`_TotpVisualizer`), el temporizador de auto-bloqueo (`AutoLockManager`/
`AppLifecycleObserver`) y el daemon de sync en escritorio. `pumpAndSettle` espera a que no
haya frames pendientes → **cuelga o time-out**. Bombea frames y revisa un finder:

```dart
Future<void> waitFor(WidgetTester tester, Finder finder,
    {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));   // avanza un frame
    if (finder.evaluate().isNotEmpty) return;               // ¿ya aparecio?
  }
  fail('No aparecio a tiempo: $finder\nTextos visibles: ${_visibleTexts(tester)}');
}
```

Al fallar, imprime **los textos visibles** — diagnóstico barato del estado en que se
quedó. `waitForAny` es la variante que ramifica entre varios estados posibles (setup vs.
unlock, biometría vs. contraseña) y devuelve el índice del que apareció.

### 3. Encontrar y tocar widgets

- **Por texto localizado**: la UI es i18n, así que resuelve la clave del `.arb` en vez de
  hardcodear (`AppLocalizations.of(context)`), o usa iconos/tipos estables:
  `find.byIcon(Icons.lock_rounded)`, `find.byType(CredentialCard)`.
- **Por tipo**: `find.byType(SoloFilterChip)`, `find.byType(CredentialListWidget)`.
- **Campos por etiqueta** (más estable que por posición):
  ```dart
  Finder _fieldByLabel(String label) => find.byWidgetPredicate(
        (w) => w is TextField && (w.decoration?.labelText ?? '') == label);
  ```
- **Tap seguro en hojas/listas que scrollean** (el botón puede quedar bajo el borde y el
  tap se pierde en silencio):
  ```dart
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(finder);
  }
  ```
- **Escribir siempre con `escribir` (o `enterByLabel`) de `support/e2e_helpers.dart`, nunca con `enterText`**
  (CAL-6, 2026-11-30). En `integration_test` no hay teclado de prueba registrado: `enterText` manda el texto con el
  cliente `-1`, que el framework entrega a la conexión de teclado abierta, sea del campo que sea, y sin conexión se
  pierde. `showKeyboard` solo la abre si el probador cree que el campo cambió (`binding.focusedEditable`): al volver
  al mismo campo tras perder el foco, el texto no llega (comprobado en Windows con una prueba temporal: la forma
  vieja pierde la segunda escritura). Tampoco sirve escribir mientras la pantalla del campo entra o sale: la ruta
  que se anima hacia atrás no acepta toques ni foco y el toque cae en la de abajo (rojo de `e2e-android` del
  2026-11-30). `escribir` espera la ruta quieta y arriba, fuerza la conexión, comprueba lo que quedó (hasta tres
  intentos) y al fallar dice el largo, nunca el valor.
- **En el celular, la letra grande deja filas sin construir** (CAL-1, 2026-11-30). Al 200 % solo caben dos o
  tres filas y la lista es perezosa: `find.text` no ve las de abajo, y `ensureVisible` tampoco, porque la fila no
  existe. `scrollUntilVisible` sobre el primer `Scrollable` tampoco sirve: suele ser la fila horizontal de filtros
  (y con el orden a mano la lista es un `ReorderableListView`). Hay que tomar el `Scrollable` vertical y mover su
  `position` hasta que la fila aparezca, como en `_tocarElemento`. Para volver de una ruta, el atrás del sistema
  (`tester.binding.handlePopRoute()`): el detalle de la v2 no tiene `BackButton`, así que `tester.pageBack()` falla.

### 4. El desbloqueo: contraseña maestra, no biometría

Al desbloquear, `UnlockScreen` lanza biometría automáticamente y ofrece **fallback a
contraseña maestra**. `integration_test` no puede tocar el diálogo nativo de `local_auth`,
así que corre con `--dart-define=TEST_DISABLE_BIOMETRIC=1` (para saltar el auto-prompt) y
conduce el flujo por la contraseña. Así el test valida el **flujo de derivación de clave
Argon2id + verificación** de verdad, sin puertas traseras.

### 5. Leer ESTADO del widget para decidir

En vez de hardcodear "la credencial 3", lee la lista y elige por título —robusto ante
corridas previas:

```dart
final titles = tester.widgetList<CredentialCard>(find.byType(CredentialCard))
    .map((c) => c.credential.title);
final target = titles.firstWhere((t) => t.contains('GitHub'));
await tapVisible(tester, find.text(target));
```

### 6. Aserciones que prueban el resultado REAL

No basta con "no crasheó". La prueba exige que el dato **sobreviva el ciclo cifrado**: que
la credencial creada **reaparezca tras bloquear y desbloquear** (o sea: se persistió
cifrada y se descifró bien), y que al revelar/copiar salga el valor correcto:

```dart
// crear -> bloquear -> desbloquear -> debe seguir ahi (round-trip cifrado real)
await waitFor(tester, find.text('GitHub'));
// revelar exige auth (por contrasena, con el seam biometrico desactivado)
await tapVisible(tester, find.byIcon(Icons.visibility_rounded));
await waitFor(tester, find.textContaining(expectedUsername));
```

> **Zero-Print también en E2E:** no vuelques el secreto revelado al log; asserta contra un
> valor esperado que ya conoces, no imprimas el descifrado.

## Datos: siempre bóveda nueva, nunca datos ajenos

Como no hay backend, el "seed" es **crear la bóveda dentro del propio test**. Antes de
`app.main()`, garantiza estado limpio:

- Borra la **DB local** (el archivo de Drift bajo `path_provider`) y limpia el
  **secure storage** (`FlutterSecureStorage().deleteAll()`), o reutiliza
  `WipeVaultUseCase` si aplica.
- El primer recorrido crea la bóveda (`SetupScreen`) con una contraseña conocida
  (`TEST_MASTER_PASSWORD`), de modo que los siguientes pasos son repetibles.

La suite **escribe de verdad** (crea la bóveda, guarda credenciales cifradas en la DB
local), pero todo vive **en el dispositivo de prueba** y se borra al reiniciar el estado.
No hay nada remoto que tocar.

> **Desde NUC-6 (2026-11-20)** las corridas van con `--dart-define=SOLOKEY_DATA_DIR=<carpeta>`
> (relativa = bajo el soporte de la app; un release la ignora): la bóveda, la v1 a migrar y
> un almacén en archivo viven ahí, y `resetVault` solo borra esa carpeta (sin la bandera no
> hace nada y las pruebas que borran se omiten). El aviso de abajo es de la v1.
>
> ⚠️ **`resetVault` es DESTRUCTIVO y apunta al MISMO almacenamiento que la app real
> de escritorio** (secure storage + `Documents/vault_guard_db.sqlite`). En una
> máquina con una bóveda real **borraría los datos del usuario**. Por eso el helper
> `resetVault()` y el test `vault_e2e_test.dart` están **gateados tras
> `--dart-define=E2E_ALLOW_WIPE=1`**: sin ese define, `resetVault` es un **no-op** y
> el recorrido feliz se **omite** (`skip`). Aun con el define, `resetVault` copia
> cada archivo a un `.e2e-backup` antes de borrar. **Corre el e2e destructivo solo en
> un equipo/emulador desechable.** El `app_boot_test.dart` NO borra nada (solo
> verifica que el arranque llega a Setup o Unlock) y es seguro en cualquier equipo.

## Qué NO se puede automatizar (y cómo sortearlo)

- **Biometría (`local_auth`)**: los diálogos nativos no son automatizables → conduce por
  contraseña maestra + seam `TEST_DISABLE_BIOMETRIC`.
- **Diálogos de permisos del SO** (Android 13+: `POST_NOTIFICATIONS`): concédelos al
  instalar (`adb shell pm grant <pkg> android.permission.POST_NOTIFICATIONS`) o diseña el
  camino feliz para no pedirlos en medio del recorrido.
- **Cámara / escaneo QR** (`mobile_scanner`, TOTP en móvil): la cámara del emulador no lee
  un QR real → cubre esa rama con **widget test** + entrada manual de la semilla en el E2E.
- **`FLAG_SECURE` / screen protection**: no bloquea la automatización, pero **impide
  screenshots** (tenlo presente si capturas en Android).
- **Sync P2P de 2 dispositivos**: dos instancias de la app en una máquina es frágil. Desde
  NUC-3, `sync_v2_test.dart` corre el `SyncService` real contra un par hecho con la API del
  núcleo en loopback (los dos papeles: escritorio y celular); la lógica del canal y del delta
  la cubre `cargo test`. Celular contra PC de verdad queda manual.

## Anti-flaky (regla del repo)

Cambios a esta suite deben pasar **dos corridas seguidas en verde** antes de commitear. Lo
que la hace estable:

- Esperas **siempre por condición** (`waitFor`/`waitForAny`), cero `sleep` sueltos.
- Estado limpio al inicio (bóveda nueva: DB borrada + secure storage limpio).
- Decisiones leídas del propio estado (credencial elegida por título de la lista), no
  hardcodeadas por índice.
- Tiempo determinista donde importe (TOTP/rotación): inyecta el instante, no dependas del
  reloj de pared.
- **Windows: corre UN archivo por invocación.** `main()` usa
  `WindowsSingleInstance.ensureSingleInstance`, así que lanzar toda la carpeta
  (`flutter test integration_test -d windows`) falla al abrir la 2.ª app
  ("Unable to start the app on the device"): la primera instancia bloquea la
  segunda. Ejecuta cada archivo por separado
  (`flutter test integration_test/vault_e2e_test.dart -d windows ...`) y mata
  cualquier `SoloKey.exe` colgado entre corridas.

## En CI

Desde CAL-5 (2026-11-15) las E2E son la red principal ([ADR-0011](../adr/0011-pruebas-e2e-principal.md)) y Windows corre en
cada push: job `e2e-windows` de `tests.yml` en `windows-2022`, que trae Visual Studio 2022 (el del release; con el 18 de `windows-latest` dos plugins no compilan) y no tiene bóveda real que
borrar. Android en CI espera a la imagen con emulador de D (PLA-3); mientras, va a demanda en local.

## Referencias

- Prompt que construye toda la suite (unit → widget → integración) en un chat:
  [`95_PRUEBAS.md`](../archive/v1/prompts/95_PRUEBAS.md).
- Reglas, arquitectura y gates del proyecto: [`00_CONTEXTO_COMPARTIDO.md`](../archive/v1/prompts/00_CONTEXTO_COMPARTIDO.md).
- Docs oficiales de Flutter: [Integration testing](https://docs.flutter.dev/testing/integration-tests).
