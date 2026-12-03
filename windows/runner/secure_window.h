#ifndef RUNNER_SECURE_WINDOW_H_
#define RUNNER_SECURE_WINDOW_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// Proteccion de lo que se ve y se copia en Windows. `window` es la ventana principal (la de nivel superior).
//
// Canal "com.solokey/clipboard" (SEC-011):
//   copySensitive({text})  copia el texto fuera del historial del portapapeles (Win+V) y de su sync en la
//                          nube: formatos ExcludeClipboardContentFromMonitorProcessing,
//                          CanIncludeInClipboardHistory = 0 y CanUploadToCloudClipboard = 0.
//   isSensitive()          true si lo que hay en el portapapeles lleva esas marcas (para la E2E; no lee el texto).
//
// Canal "com.solokey/security" (SEC-018):
//   setExcludeFromCapture({enable})  SetWindowDisplayAffinity con WDA_EXCLUDEFROMCAPTURE (Windows 10 2004+;
//                                    antes, WDA_MONITOR: la ventana sale negra) o WDA_NONE.
//   isExcludedFromCapture()          true si la afinidad no es WDA_NONE (para la E2E).
void RegisterSecureWindow(flutter::BinaryMessenger* messenger, HWND window);

#endif  // RUNNER_SECURE_WINDOW_H_
