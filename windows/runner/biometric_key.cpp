#include "biometric_key.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
// windows.h antes que bcrypt.h: bcrypt.h usa sus tipos.
#include <windows.h>
#include <bcrypt.h>

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Security.Credentials.h>
#include <winrt/Windows.Security.Cryptography.h>
#include <winrt/Windows.Storage.Streams.h>

#include <cstdint>
#include <cstring>
#include <memory>
#include <optional>
#include <string>
#include <thread>
#include <vector>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using flutter::MethodCall;
using flutter::MethodResult;
using winrt::Windows::Security::Credentials::KeyCredential;
using winrt::Windows::Security::Credentials::KeyCredentialCreationOption;
using winrt::Windows::Security::Credentials::KeyCredentialManager;
using winrt::Windows::Security::Credentials::KeyCredentialStatus;
using winrt::Windows::Security::Cryptography::CryptographicBuffer;
using Bytes = std::vector<uint8_t>;

constexpr uint8_t kMagic[4] = {'S', 'K', 'H', 1};
constexpr size_t kChallengeLen = 32;
constexpr size_t kIvLen = 12;
constexpr size_t kTagLen = 16;
constexpr size_t kHeaderLen = sizeof(kMagic) + kChallengeLen + kIvLen;

std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;
HWND g_window = nullptr;

// Lo que vuelve del hilo de Hello al de la ventana.
struct Reply {
  std::unique_ptr<MethodResult<EncodableValue>> result;
  std::optional<Bytes> data;  // con valor: success(bytes)
  bool cancelled = false;     // success(null)
  std::string error;          // si no: error(code)
};

void Wipe(Bytes& b) {
  if (!b.empty()) SecureZeroMemory(b.data(), b.size());
  b.clear();
}

const EncodableValue* Arg(const MethodCall<EncodableValue>& call, const char* key) {
  const auto* map = std::get_if<EncodableMap>(call.arguments());
  if (map == nullptr) return nullptr;
  auto it = map->find(EncodableValue(key));
  return it == map->end() ? nullptr : &it->second;
}

std::wstring NameArg(const MethodCall<EncodableValue>& call) {
  const auto* v = Arg(call, "name");
  const auto* s = v == nullptr ? nullptr : std::get_if<std::string>(v);
  std::string name = s == nullptr || s->empty() ? std::string("SoloKey") : *s;
  const int size = MultiByteToWideChar(CP_UTF8, 0, name.data(), static_cast<int>(name.size()), nullptr, 0);
  std::wstring wide(size, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, name.data(), static_cast<int>(name.size()), wide.data(), size);
  return wide;
}

bool Random(uint8_t* out, size_t len) {
  return BCRYPT_SUCCESS(BCryptGenRandom(nullptr, out, static_cast<ULONG>(len), BCRYPT_USE_SYSTEM_PREFERRED_RNG));
}

bool Sha256(const Bytes& in, uint8_t out[32]) {
  return BCRYPT_SUCCESS(BCryptHash(BCRYPT_SHA256_ALG_HANDLE, nullptr, 0, const_cast<uint8_t*>(in.data()),
                                   static_cast<ULONG>(in.size()), out, 32));
}

// AES-256-GCM. encrypt: in = claro, out = cifrado, tag se escribe. decrypt: in = cifrado, tag se comprueba.
bool AesGcm(bool encrypt, const uint8_t key[32], const uint8_t* iv, const uint8_t* in, size_t len,
            uint8_t* out, uint8_t* tag) {
  BCRYPT_KEY_HANDLE k = nullptr;
  if (!BCRYPT_SUCCESS(BCryptGenerateSymmetricKey(BCRYPT_AES_GCM_ALG_HANDLE, &k, nullptr, 0,
                                                 const_cast<uint8_t*>(key), 32, 0))) {
    return false;
  }
  BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO info;
  BCRYPT_INIT_AUTH_MODE_INFO(info);
  info.pbNonce = const_cast<uint8_t*>(iv);
  info.cbNonce = static_cast<ULONG>(kIvLen);
  info.pbTag = tag;
  info.cbTag = static_cast<ULONG>(kTagLen);
  ULONG written = 0;
  NTSTATUS st = encrypt
      ? BCryptEncrypt(k, const_cast<uint8_t*>(in), static_cast<ULONG>(len), &info, nullptr, 0, out,
                      static_cast<ULONG>(len), &written, 0)
      : BCryptDecrypt(k, const_cast<uint8_t*>(in), static_cast<ULONG>(len), &info, nullptr, 0, out,
                      static_cast<ULONG>(len), &written, 0);
  BCryptDestroyKey(k);
  return BCRYPT_SUCCESS(st) && written == len;
}

// El dialogo de Hello de una app de escritorio puede salir detras de la ventana: se busca y se trae al
// frente unos segundos (lo mismo que hace KeePassXC).
void BringHelloToFront() {
  std::thread([] {
    for (int i = 0; i < 60; ++i) {
      HWND hello = FindWindowW(L"Credential Dialog Xaml Host", nullptr);
      if (hello != nullptr) {
        SetForegroundWindow(hello);
        return;
      }
      Sleep(50);
    }
  }).detach();
}

// Pide Hello sobre `challenge` y deja en `key` el SHA-256 de la firma. Devuelve "" o el codigo de error
// ("CANCELLED" si la persona cancelo).
std::string DeriveKey(const KeyCredential& credential, const uint8_t* challenge, uint8_t key[32]) {
  BringHelloToFront();
  auto signed_ = credential.RequestSignAsync(
      CryptographicBuffer::CreateFromByteArray(winrt::array_view<const uint8_t>(challenge, challenge + kChallengeLen)))
      .get();
  switch (signed_.Status()) {
    case KeyCredentialStatus::Success:
      break;
    case KeyCredentialStatus::UserCanceled:
    case KeyCredentialStatus::UserPrefersPassword:
      return "CANCELLED";
    case KeyCredentialStatus::NotFound:
    case KeyCredentialStatus::SecurityDeviceLocked:
      return "INVALIDATED";
    default:
      return "AUTH_ERROR";
  }
  winrt::com_array<uint8_t> sig;
  CryptographicBuffer::CopyToByteArray(signed_.Result(), sig);
  Bytes signature(sig.begin(), sig.end());
  SecureZeroMemory(sig.data(), sig.size());
  const bool ok = Sha256(signature, key);
  Wipe(signature);
  return ok ? "" : "AUTH_ERROR";
}

void Seal(const std::wstring& name, Bytes data, Reply& reply) {
  if (!KeyCredentialManager::IsSupportedAsync().get()) { reply.error = "UNAVAILABLE"; Wipe(data); return; }
  BringHelloToFront();
  auto created = KeyCredentialManager::RequestCreateAsync(name, KeyCredentialCreationOption::ReplaceExisting).get();
  if (created.Status() == KeyCredentialStatus::UserCanceled ||
      created.Status() == KeyCredentialStatus::UserPrefersPassword) {
    reply.cancelled = true;
    Wipe(data);
    return;
  }
  if (created.Status() != KeyCredentialStatus::Success) { reply.error = "AUTH_ERROR"; Wipe(data); return; }

  Bytes blob(kHeaderLen + data.size() + kTagLen);
  std::memcpy(blob.data(), kMagic, sizeof(kMagic));
  uint8_t* challenge = blob.data() + sizeof(kMagic);
  uint8_t* iv = challenge + kChallengeLen;
  if (!Random(challenge, kChallengeLen) || !Random(iv, kIvLen)) { reply.error = "AUTH_ERROR"; Wipe(data); return; }

  uint8_t key[32];
  const std::string err = DeriveKey(created.Credential(), challenge, key);
  if (err == "CANCELLED") { reply.cancelled = true; Wipe(data); return; }
  if (!err.empty()) { reply.error = err; Wipe(data); return; }
  const bool ok = AesGcm(true, key, iv, data.data(), data.size(), blob.data() + kHeaderLen,
                         blob.data() + kHeaderLen + data.size());
  SecureZeroMemory(key, sizeof(key));
  Wipe(data);
  if (!ok) { reply.error = "AUTH_ERROR"; return; }
  reply.data = std::move(blob);
}

void Open(const std::wstring& name, const Bytes& blob, Reply& reply) {
  if (blob.size() < kHeaderLen + kTagLen || std::memcmp(blob.data(), kMagic, sizeof(kMagic)) != 0) {
    reply.error = "BAD_BLOB";
    return;
  }
  if (!KeyCredentialManager::IsSupportedAsync().get()) { reply.error = "UNAVAILABLE"; return; }
  auto opened = KeyCredentialManager::OpenAsync(name).get();
  if (opened.Status() == KeyCredentialStatus::NotFound) { reply.error = "INVALIDATED"; return; }
  if (opened.Status() != KeyCredentialStatus::Success) { reply.error = "AUTH_ERROR"; return; }

  const uint8_t* challenge = blob.data() + sizeof(kMagic);
  const uint8_t* iv = challenge + kChallengeLen;
  const size_t len = blob.size() - kHeaderLen - kTagLen;
  uint8_t key[32];
  const std::string err = DeriveKey(opened.Credential(), challenge, key);
  if (err == "CANCELLED") { reply.cancelled = true; return; }
  if (!err.empty()) { reply.error = err; return; }
  Bytes out(len);
  uint8_t tag[kTagLen];
  std::memcpy(tag, blob.data() + kHeaderLen + len, kTagLen);
  const bool ok = AesGcm(false, key, iv, blob.data() + kHeaderLen, len, out.data(), tag);
  SecureZeroMemory(key, sizeof(key));
  if (!ok) { Wipe(out); reply.error = "BAD_BLOB"; return; }  // credencial nueva u otro sobre
  reply.data = std::move(out);
}

// Corre `work` en un hilo MTA y devuelve la respuesta al hilo de la ventana.
template <typename Work>
void RunAsync(std::unique_ptr<MethodResult<EncodableValue>> result, Work work) {
  auto* reply = new Reply();
  reply->result = std::move(result);
  std::thread([reply, work = std::move(work)]() mutable {
    try {
      winrt::init_apartment(winrt::apartment_type::multi_threaded);
      work(*reply);
    } catch (...) {
      reply->error = "AUTH_ERROR";
    }
    if (!PostMessage(g_window, kBiometricKeyMessage, 0, reinterpret_cast<LPARAM>(reply))) {
      // Sin ventana (la app se cerro): nadie espera la respuesta.
      if (reply->data) Wipe(*reply->data);
      delete reply;
    }
  }).detach();
}

}  // namespace

void HandleBiometricKeyMessage(WPARAM, LPARAM lparam) {
  std::unique_ptr<Reply> reply(reinterpret_cast<Reply*>(lparam));
  if (reply->data) {
    reply->result->Success(EncodableValue(*reply->data));
    Wipe(*reply->data);
  } else if (reply->cancelled) {
    reply->result->Success();
  } else {
    reply->result->Error(reply->error.empty() ? "AUTH_ERROR" : reply->error);
  }
}

void RegisterBiometricKey(flutter::BinaryMessenger* messenger, HWND window) {
  g_window = window;
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "com.solokey/biometric_key", &flutter::StandardMethodCodec::GetInstance());
  g_channel->SetMethodCallHandler(
      [](const MethodCall<EncodableValue>& call, std::unique_ptr<MethodResult<EncodableValue>> result) {
        const std::wstring name = NameArg(call);
        if (call.method_name() == "seal" || call.method_name() == "open") {
          const bool seal = call.method_name() == "seal";
          const auto* v = Arg(call, seal ? "data" : "blob");
          const auto* bytes = v == nullptr ? nullptr : std::get_if<Bytes>(v);
          if (bytes == nullptr) { result->Error("BAD_ARGS", seal ? "falta data" : "falta blob"); return; }
          Bytes input = *bytes;
          if (seal) {
            RunAsync(std::move(result), [name, input](Reply& r) mutable { Seal(name, std::move(input), r); });
          } else {
            RunAsync(std::move(result), [name, input](Reply& r) { Open(name, input, r); });
          }
        } else if (call.method_name() == "delete") {
          RunAsync(std::move(result), [name](Reply& r) {
            try {
              KeyCredentialManager::DeleteAsync(name).get();
            } catch (...) {
              // No existia: nada que borrar.
            }
            r.cancelled = true;  // success(null)
          });
        } else {
          result->NotImplemented();
        }
      });
}
