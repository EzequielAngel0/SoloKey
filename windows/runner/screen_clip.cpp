#include "screen_clip.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
// windows.h antes que shellapi.h: shellapi.h usa sus macros.
#include <windows.h>
#include <shellapi.h>

#include <cstdint>
#include <memory>
#include <string>
#include <vector>

namespace {

// El canal vive lo que la app: se crea una vez al arrancar.
std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> g_channel;

// El recorte de Windows corre en ScreenClippingHost.exe (Windows 10) o SnippingTool.exe (11).
bool ClippingInForeground() {
  HWND hwnd = GetForegroundWindow();
  if (hwnd == nullptr) return false;
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == nullptr) return false;
  wchar_t path[MAX_PATH];
  DWORD size = MAX_PATH;
  bool clipping = false;
  if (QueryFullProcessImageNameW(process, 0, path, &size)) {
    std::wstring name(path, size);
    clipping = name.find(L"ScreenClippingHost.exe") != std::wstring::npos ||
               name.find(L"SnippingTool.exe") != std::wstring::npos;
  }
  CloseHandle(process);
  return clipping;
}

// Lee el CF_BITMAP del portapapeles como BMP de 24 bits sin compresion y vacia el portapapeles.
// Devuelve un vector vacio si no hay imagen o no se pudo leer.
std::vector<uint8_t> TakeClipboardBitmap() {
  std::vector<uint8_t> bmp;
  if (!IsClipboardFormatAvailable(CF_BITMAP)) return bmp;
  if (!OpenClipboard(nullptr)) return bmp;
  HBITMAP bitmap = static_cast<HBITMAP>(GetClipboardData(CF_BITMAP));
  BITMAP info = {};
  if (bitmap != nullptr && GetObject(bitmap, sizeof(info), &info) != 0 && info.bmWidth > 0 &&
      info.bmHeight > 0) {
    const LONG width = info.bmWidth;
    const LONG height = info.bmHeight;
    const DWORD stride = ((static_cast<DWORD>(width) * 3 + 3) / 4) * 4;
    const DWORD pixels_size = stride * static_cast<DWORD>(height);
    BITMAPINFOHEADER header = {};
    header.biSize = sizeof(BITMAPINFOHEADER);
    header.biWidth = width;
    header.biHeight = height;  // positivo: filas de abajo arriba, lo normal en un .bmp
    header.biPlanes = 1;
    header.biBitCount = 24;
    header.biCompression = BI_RGB;
    header.biSizeImage = pixels_size;
    const DWORD offset = sizeof(BITMAPFILEHEADER) + sizeof(BITMAPINFOHEADER);
    bmp.resize(offset + pixels_size);
    HDC dc = GetDC(nullptr);
    const int rows = GetDIBits(dc, bitmap, 0, static_cast<UINT>(height), bmp.data() + offset,
                               reinterpret_cast<BITMAPINFO*>(&header), DIB_RGB_COLORS);
    ReleaseDC(nullptr, dc);
    if (rows == height) {
      BITMAPFILEHEADER file = {};
      file.bfType = 0x4D42;  // "BM"
      file.bfSize = static_cast<DWORD>(bmp.size());
      file.bfOffBits = offset;
      memcpy(bmp.data(), &file, sizeof(file));
      memcpy(bmp.data() + sizeof(file), &header, sizeof(header));
    } else {
      bmp.clear();
    }
  }
  // La captura puede llevar un secreto (el QR de un TOTP): no se deja en el portapapeles.
  EmptyClipboard();
  CloseClipboard();
  return bmp;
}

void Handle(const flutter::MethodCall<flutter::EncodableValue>& call,
            std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "begin") {
    const int64_t seq = GetClipboardSequenceNumber();
    const HINSTANCE launched = ShellExecuteW(nullptr, L"open", L"ms-screenclip:?clippingMode=Rectangle",
                                             nullptr, nullptr, SW_SHOWNORMAL);
    if (reinterpret_cast<INT_PTR>(launched) <= 32) {
      result->Error("launch_failed", "ms-screenclip no abrio");
      return;
    }
    result->Success(flutter::EncodableValue(seq));
    return;
  }
  if (call.method_name() == "poll") {
    const auto* arg = std::get_if<int64_t>(call.arguments());
    const auto* arg32 = std::get_if<int32_t>(call.arguments());
    if (arg == nullptr && arg32 == nullptr) {
      result->Error("bad_args", "poll espera el numero de secuencia");
      return;
    }
    const int64_t seq = arg != nullptr ? *arg : *arg32;
    if (static_cast<int64_t>(GetClipboardSequenceNumber()) != seq) {
      std::vector<uint8_t> bmp = TakeClipboardBitmap();
      if (!bmp.empty()) {
        result->Success(flutter::EncodableValue(bmp));
        return;
      }
    }
    result->Success(flutter::EncodableValue(ClippingInForeground()));
    return;
  }
  result->NotImplemented();
}

}  // namespace

void RegisterScreenClip(flutter::BinaryMessenger* messenger) {
  g_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "solokey/screen_clip", &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(Handle);
}
