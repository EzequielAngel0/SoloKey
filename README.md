# SoloKey

Gestor de contraseñas **local-first** para **Android y Windows**. La bóveda vive cifrada en tus equipos, sin nube ni cuentas,
y se sincroniza entre ellos por tu red local, cifrada de extremo a extremo. Código abierto, licencia MIT.

## Qué hace

- **Bóveda cifrada** con contraseña maestra (Argon2id + AES-256-GCM), biometría o Windows Hello, bloqueo por inactividad,
  código de recuperación y borrado tras varios intentos fallidos.
- **Qué guarda**: contraseñas, API keys, notas seguras, códigos TOTP, llaves SSH, passkeys de respaldo y archivos seguros.
- **Organizar**: carpetas, favoritos, búsqueda, generador de contraseñas y auditoría de seguridad (débiles, repetidas, viejas;
  verificación de brechas opcional con k-anonymity).
- **Sincronización P2P** entre el celular y la PC por la red local: emparejamiento por QR, canal cifrado y sin servidores.
  Desde el celular también se desbloquea o aprueba el inicio en la PC.
- **Mover tus datos**: exportación cifrada `.skvault` e importación de CSV (Bitwarden, 1Password, Chrome, Firefox) y de `otpauth://`.
- **Android**: autofill del sistema y capturas de pantalla bloqueadas. **Windows**: bandeja del sistema, atajos de teclado y
  paleta de comandos.
- Español e inglés, tema claro y oscuro, y usable con la letra del sistema al 200 %.

Detalle de lo que hace cada versión: [CHANGELOG.md](CHANGELOG.md) y [docs/producto/PRODUCTO.md](docs/producto/PRODUCTO.md).

## Cómo está hecha

| Capa | Tecnología |
|---|---|
| Interfaz | Flutter / Dart, Riverpod, go_router, get_it + injectable |
| Núcleo | Rust (`rust/solokey-core`): cifrado, formato de bóveda, base de datos, sync y análisis de contraseñas; puente con `flutter_rust_bridge` |
| Datos | SQLite con el contenido cifrado; configuración en el almacén seguro del sistema (Keystore, DPAPI) |
| Sync | WebSocket en la LAN con canal cifrado (Noise) y protocolo versionado |

Más en [docs/arquitectura/ARQUITECTURA.md](docs/arquitectura/ARQUITECTURA.md), las decisiones en [docs/adr/](docs/adr/README.md)
y la seguridad en [docs/seguridad/](docs/seguridad/SEGURIDAD.md).

## Compilar

Necesitas Flutter (la versión de `.github/workflows/tests.yml`) y, para Windows, Visual Studio 2022 con C++. El núcleo Rust, el
NDK de Android y la DLL de Windows se compilan en contenedores de Podman, así que no hace falta instalar Rust.

```powershell
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # modelos y DI generados
flutter gen-l10n                                           # textos
.\tool\build.ps1 -Nucleo -Salida rust\dist                 # .so de Android y solokey_core.dll (Podman)
flutter run -d windows                                     # o un dispositivo Android
```

Para los artefactos de entrega (APK, instalador de Windows con Inno Setup 6):

```powershell
.\tool\build_release.ps1 [-Target android|windows|inno|all]     # salida en dist\
```

## Pruebas

```powershell
flutter analyze                          # sin avisos
.\rust\cargo.ps1 test                    # núcleo Rust (en Podman)
.\tool\run_integration_tests.ps1         # E2E de Windows
.\tool\e2e-android.ps1                   # E2E de Android (emulador)
```

`tool\run_integration_tests.ps1` respalda y restaura tu bóveda real: las pruebas E2E borran los datos locales, no las corras con
`flutter test integration_test` a mano.

## Seguridad

Si encuentras una vulnerabilidad, no abras un issue público: escribe al autor por los datos de contacto de su perfil de GitHub.
Qué se protege y de qué: [docs/seguridad/](docs/seguridad/SEGURIDAD.md). La app avisa que, mientras no haya una auditoría
externa, no seas la única copia de tus secretos críticos.

## Licencia

MIT, ver [LICENSE](LICENSE). Puedes usar, modificar y redistribuir el código conservando el aviso de copyright; el nombre
"SoloKey" identifica a la distribución oficial.
