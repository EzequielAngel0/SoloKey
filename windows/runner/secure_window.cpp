#include "secure_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <cstring>
#include <memory>
#include <string>

#ifndef WDA_EXCLUDEFROMCAPTURE
#define WDA_EXCLUDEFROMCAPTURE 0x00000011
#endif

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using flutter::MethodCall;
using flutter::MethodResult;

// Los canales viven lo que la app: se crean una vez al arrancar.
std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_clipboard;
std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_security;
HWND g_window = nullptr;

const EncodableValue* Arg(const MethodCall<EncodableValue>& call, const char* key) {
  const auto* map = std::get_if<EncodableMap>(call.arguments());
  if (map == nullptr) return nullptr;
  auto it = map->find(EncodableValue(key));
  return it == map->end() ? nullptr : &it->second;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int size = MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring wide(size, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), wide.data(), size);
  return wide;
}

// Pone un DWORD en el portapapeles (ya abierto) con el formato registrado `name`.
bool SetDwordFormat(const wchar_t* name, DWORD value) {
  const UINT format = RegisterClipboardFormatW(name);
  if (format == 0) return false;
  HGLOBAL mem = GlobalAlloc(GMEM_MOVEABLE, sizeof(DWORD));
  if (mem == nullptr) return false;
  void* p = GlobalLock(mem);
  if (p == nullptr) { GlobalFree(mem); return false; }
  std::memcpy(p, &value, sizeof(DWORD));
  GlobalUnlock(mem);
  if (SetClipboardData(format, mem) == nullptr) { GlobalFree(mem); return false; }
  return true;  // el portapapeles es ahora el dueno de la memoria
}

// Copia `text` como CF_UNICODETEXT con las marcas que lo sacan del historial y de la nube.
bool CopySensitive(const std::wstring& text) {
  // Con OpenClipboard(nullptr), EmptyClipboard deja el portapapeles sin dueno y SetClipboardData falla.
  // Otro proceso puede tenerlo abierto un instante: se reintenta.
  bool open = false;
  for (int i = 0; i < 10 && !(open = OpenClipboard(g_window) != 0); ++i) Sleep(10);
  if (!open) return false;
  bool ok = EmptyClipboard() != 0;
  if (ok) {
    const SIZE_T bytes = (text.size() + 1) * sizeof(wchar_t);
    HGLOBAL mem = GlobalAlloc(GMEM_MOVEABLE, bytes);
    void* p = mem == nullptr ? nullptr : GlobalLock(mem);
    if (p == nullptr) {
      if (mem != nullptr) GlobalFree(mem);
      ok = false;
    } else {
      std::memcpy(p, text.c_str(), bytes);
      GlobalUnlock(mem);
      if (SetClipboardData(CF_UNICODETEXT, mem) == nullptr) { GlobalFree(mem); ok = false; }
    }
  }
  // Basta con que exista el primer formato para quedar fuera del historial y de la nube; los otros dos
  // son los que mira el historial de Windows 10 1809+ y se ponen tambien.
  ok = ok && SetDwordFormat(L"ExcludeClipboardContentFromMonitorProcessing", 0);
  ok = ok && SetDwordFormat(L"CanIncludeInClipboardHistory", 0);
  ok = ok && SetDwordFormat(L"CanUploadToCloudClipboard", 0);
  CloseClipboard();
  return ok;
}

bool ClipboardIsSensitive() {
  const UINT exclude = RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing");
  const UINT history = RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
  if (!IsClipboardFormatAvailable(exclude) || !IsClipboardFormatAvailable(history)) return false;
  if (!OpenClipboard(g_window)) return false;
  bool sensitive = false;
  HANDLE h = GetClipboardData(history);
  if (h != nullptr && GlobalSize(h) >= sizeof(DWORD)) {
    const void* p = GlobalLock(h);
    if (p != nullptr) {
      DWORD value = 1;
      std::memcpy(&value, p, sizeof(DWORD));
      sensitive = value == 0;
      GlobalUnlock(h);
    }
  }
  CloseClipboard();
  return sensitive;
}

bool SetExcludeFromCapture(bool enable) {
  if (!enable) return SetWindowDisplayAffinity(g_window, WDA_NONE) != 0;
  if (SetWindowDisplayAffinity(g_window, WDA_EXCLUDEFROMCAPTURE)) return true;
  // Antes de Windows 10 2004 no existe WDA_EXCLUDEFROMCAPTURE: la ventana sale negra en la captura.
  return SetWindowDisplayAffinity(g_window, WDA_MONITOR) != 0;
}

}  // namespace

void RegisterSecureWindow(flutter::BinaryMessenger* messenger, HWND window) {
  g_window = window;

  g_clipboard = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "com.solokey/clipboard", &flutter::StandardMethodCodec::GetInstance());
  g_clipboard->SetMethodCallHandler(
      [](const MethodCall<EncodableValue>& call, std::unique_ptr<MethodResult<EncodableValue>> result) {
        if (call.method_name() == "copySensitive") {
          const auto* text = Arg(call, "text");
          const auto* utf8 = text == nullptr ? nullptr : std::get_if<std::string>(text);
          if (utf8 == nullptr) { result->Error("NO_TEXT", "falta text"); return; }
          std::wstring wide = Utf8ToWide(*utf8);
          const bool ok = CopySensitive(wide);
          SecureZeroMemory(wide.data(), wide.size() * sizeof(wchar_t));
          if (ok) {
            result->Success(EncodableValue(true));
          } else {
            result->Error("CLIPBOARD_ERROR", "no se pudo copiar");
          }
        } else if (call.method_name() == "isSensitive") {
          result->Success(EncodableValue(ClipboardIsSensitive()));
        } else {
          result->NotImplemented();
        }
      });

  g_security = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "com.solokey/security", &flutter::StandardMethodCodec::GetInstance());
  g_security->SetMethodCallHandler(
      [](const MethodCall<EncodableValue>& call, std::unique_ptr<MethodResult<EncodableValue>> result) {
        if (call.method_name() == "setExcludeFromCapture") {
          const auto* enable = Arg(call, "enable");
          const bool on = enable != nullptr && std::get_if<bool>(enable) != nullptr && std::get<bool>(*enable);
          if (SetExcludeFromCapture(on)) {
            result->Success();
          } else {
            result->Error("AFFINITY_ERROR", "SetWindowDisplayAffinity fallo");
          }
        } else if (call.method_name() == "isExcludedFromCapture") {
          DWORD affinity = WDA_NONE;
          GetWindowDisplayAffinity(g_window, &affinity);
          result->Success(EncodableValue(affinity != WDA_NONE));
        } else {
          result->NotImplemented();
        }
      });
}
