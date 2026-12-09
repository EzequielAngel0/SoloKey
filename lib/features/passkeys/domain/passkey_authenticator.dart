import 'dart:typed_data';

/// Por qué no se pudo atender una petición de passkey.
enum PasskeyFailure {
  /// El servicio ya tiene una de las passkeys que la petición excluye.
  excluded,

  /// El servicio no corresponde al origen de la petición.
  rpMismatch,

  /// La petición exige verificar al usuario y no se verificó.
  userVerificationRequired,

  /// No hay una passkey que SoloKey pueda firmar para esa petición.
  notFound,

  /// La petición no admite ES256, el único algoritmo que SoloKey crea.
  unsupported,

  /// La petición no se puede leer.
  invalidRequest,

  /// La bóveda está bloqueada.
  vaultLocked,
  other,
}

class PasskeyException implements Exception {
  const PasskeyException(this.reason);

  final PasskeyFailure reason;

  @override
  String toString() => 'PasskeyException($reason)';
}

/// Una passkey que SoloKey puede firmar, sin la llave: para elegir cuál usar.
class PasskeyInfo {
  const PasskeyInfo({
    required this.id,
    required this.credentialId,
    required this.rpId,
    required this.createdAt,
    this.rpName,
    this.userName,
    this.userDisplayName,
  });

  /// Id del registro en la bóveda.
  final String id;

  /// Identificador de la credencial (base64url).
  final String credentialId;
  final String rpId;
  final String? rpName;
  final String? userName;
  final String? userDisplayName;
  final DateTime createdAt;
}

/// Una passkey recién creada.
class PasskeyRegistration {
  const PasskeyRegistration({required this.id, required this.responseJson});

  /// Id del registro nuevo en la bóveda.
  final String id;

  /// `RegistrationResponseJSON` para el servicio (no lleva secretos).
  final String responseJson;
}

/// El autenticador WebAuthn de SoloKey (NUC-5, dirección B de `WEBAUTHN.md`): crea, guarda y firma passkeys.
///
/// La llave privada nunca llega a Dart: vive cifrada en la bóveda y la firma ocurre en el núcleo Rust. Quien llama
/// (el proveedor de passkeys de Android, luego el de Windows) debe haber verificado antes el origen del que pide (para
/// una app nativa, `assetlinks.json`), pedido la biometría y pasar el resultado en `userVerified`.
///
/// `origin` es `https://sitio` o, para una app de Android, `android:apk-key-hash:...`. `clientDataHash` solo si un
/// navegador ya armó `clientDataJSON` (32 bytes): se firma ese hash y el JSON de la respuesta va vacío.
abstract interface class IPasskeyAuthenticator {
  /// Las passkeys que sirven para [requestJson] (`PublicKeyCredentialRequestOptionsJSON`) hecha desde [origin].
  Future<List<PasskeyInfo>> candidates({
    required String requestJson,
    required String origin,
  });

  /// Crea una passkey para [requestJson] (`PublicKeyCredentialCreationOptionsJSON`) y la guarda en la bóveda.
  Future<PasskeyRegistration> register({
    required String requestJson,
    required String origin,
    required bool userVerified,
    Uint8List? clientDataHash,
  });

  /// Firma [requestJson] con la passkey [id] y devuelve `AuthenticationResponseJSON`.
  Future<String> authenticate({
    required String id,
    required String requestJson,
    required String origin,
    required bool userVerified,
    Uint8List? clientDataHash,
  });
}
