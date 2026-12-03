#ifndef RUNNER_BIOMETRIC_KEY_H_
#define RUNNER_BIOMETRIC_KEY_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// SEC-010: la llave del sistema que exige Windows Hello.
//
// Una credencial de Windows Hello (KeyCredentialManager, RSA dentro del TPM o del almacen de Hello) firma un
// reto al azar; la firma (RSA PKCS#1 v1.5, determinista) pasa por SHA-256 y esa es la llave AES-256-GCM que
// sella los datos. Sin el gesto de Hello (PIN, huella o cara) no hay firma y no hay llave. Sin estado: el
// sobre lo guarda Dart (BiometricKeyStore).
//
// Sobre: 'S' 'K' 'H' 1 | reto (32) | iv (12) | cifrado | tag (16).
//
// Canal "com.solokey/biometric_key":
//   seal({data, name, title})  crea la credencial `name` (reemplaza la anterior), pide Hello y devuelve el sobre.
//   open({blob, name, title})  pide Hello y devuelve los datos; null si la persona cancela.
//   delete({name})             borra la credencial.
// Errores: UNAVAILABLE (Hello sin configurar), INVALIDATED (no existe la credencial), AUTH_ERROR, BAD_BLOB.
//
// Hello se pide en un hilo aparte (las llamadas de WinRT no pueden esperar en el hilo de la interfaz) y la
// respuesta vuelve al hilo de la ventana con kBiometricKeyMessage: FlutterWindow::MessageHandler la pasa a
// HandleBiometricKeyMessage.
constexpr UINT kBiometricKeyMessage = WM_APP + 0x51;

void RegisterBiometricKey(flutter::BinaryMessenger* messenger, HWND window);
void HandleBiometricKeyMessage(WPARAM wparam, LPARAM lparam);

#endif  // RUNNER_BIOMETRIC_KEY_H_
