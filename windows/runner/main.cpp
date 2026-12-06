#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <shobjidl.h>

#include "flutter_window.h"
#include "utils.h"

// AppUserModelID estable para SoloKey. Debe coincidir con el AppUserModelID del
// acceso directo que crea el instalador (Inno Setup), para que las
// notificaciones (toasts) y el agrupado en la barra de tareas usen la identidad
// e icono correctos de "SoloKey".
// "SoloKey develop" (PLA-19) lleva el suyo: el mismo que windows/installer/SoloKey.iss con /DDevelop y notification_service.dart.
#ifdef SOLOKEY_DEVELOP
static const wchar_t kAppUserModelId[] = L"com.angelezequiel.solokey.develop";
static const wchar_t kWindowTitle[] = L"SoloKey develop";
#else
static const wchar_t kAppUserModelId[] = L"com.angelezequiel.solokey";
static const wchar_t kWindowTitle[] = L"SoloKey";
#endif

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Identidad de la app para toasts/taskbar (apps desempaquetadas).
  ::SetCurrentProcessExplicitAppUserModelID(kAppUserModelId);

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(kWindowTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
