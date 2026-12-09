import 'package:freezed_annotation/freezed_annotation.dart';

part 'credential.freezed.dart';
part 'credential.g.dart';

enum CredentialType {
  password,
  apiKey,
  secureNote,
  totp,
  /// FIDO2 / WebAuthn Passkey
  passkey,
  /// SSH Key Pair
  sshKey,
}

@freezed
abstract class CustomField with _$CustomField {
  const factory CustomField({
    required String label,
    required String value, // stored encrypted
    @Default(false) bool isSecret,
  }) = _CustomField;

  factory CustomField.fromJson(Map<String, dynamic> json) =>
      _$CustomFieldFromJson(json);
}

/// Non-secret metadata for a FIDO2 Passkey.
///
/// The private key (PKCS#8, base64url) is stored encrypted inside the standard
/// [Credential.password] field to reuse the existing AES-256-GCM pipeline. Only the
/// core signs with it (`passkey_sign`); [userHandle] and [keyFormat] are written by the
/// core and must survive an edit of the credential (NUC-5).
@freezed
abstract class PasskeyMetadata with _$PasskeyMetadata {
  const factory PasskeyMetadata({
    /// Relying Party identifier, e.g. "example.com"
    required String rpId,

    /// Relying Party display name, e.g. "Example Inc."
    String? rpName,

    /// Base64url-encoded credential ID (the public identifier).
    required String credentialId,

    /// AAGUID of the authenticator (identifies the passkey provider).
    String? aaguid,

    /// Username / display name used at registration time.
    String? userDisplayName,

    /// Whether the passkey requires user verification (biometric/PIN).
    @Default(true) bool userVerificationRequired,

    /// Base64url user handle the service gave at registration (returned on sign-in).
    String? userHandle,

    /// `pkcs8-es256` when SoloKey owns a signing key; null for a backup-only passkey.
    String? keyFormat,
  }) = _PasskeyMetadata;

  factory PasskeyMetadata.fromJson(Map<String, dynamic> json) =>
      _$PasskeyMetadataFromJson(json);
}

/// Metadata and keys for an SSH Key.
@freezed
abstract class SshKeyMetadata with _$SshKeyMetadata {
  const factory SshKeyMetadata({
    required String privateKey, // stored encrypted
    required String publicKey,  // stored encrypted
    String? passphrase,         // stored encrypted
    @Default('Ed25519') String keyType,
  }) = _SshKeyMetadata;

  factory SshKeyMetadata.fromJson(Map<String, dynamic> json) =>
      _$SshKeyMetadataFromJson(json);
}

/// Rutas de los secretos de una credencial en el nucleo (SEC-007): lo que se pide con `revealSecret`.
abstract final class SecretPath {
  static const password = 'password';

  /// El cuerpo de una nota segura (en los demas tipos las notas no son secreto).
  static const notes = 'notes';
  static const sshPrivateKey = 'sshKeyMetadata.privateKey';
  static const sshPassphrase = 'sshKeyMetadata.passphrase';

  /// El valor del campo propio [index] (solo si `isSecret`).
  static String customField(int index) => 'customFields.$index';
}

@freezed
abstract class Credential with _$Credential {
  const Credential._();

  const factory Credential({
    required String id,
    required CredentialType type,
    required String title,
    String? username,
    String? password, // stored encrypted; holds passkey private key handle too
    String? website,
    String? notes, // stored encrypted
    @Default([]) List<CustomField> customFields,
    String? categoryId,
    String? folderId,
    @Default(false) bool isFavorite,
    @Default(false) bool isDoubleEncrypted,
    /// Hidden/archived: kept out of the main list (shown in the "Ocultas" view).
    @Default(false) bool isHidden,
    /// Manual sort order for the main list (ascending; lower = higher up).
    @Default(0) int sortOrder,
    required DateTime createdAt,
    required DateTime updatedAt,
    /// Present only when [type] == [CredentialType.passkey]
    PasskeyMetadata? passkeyMetadata,
    /// Present only when [type] == [CredentialType.sshKey]
    SshKeyMetadata? sshKeyMetadata,
    /// Rotation reminder interval: 'none', 'monthly', 'quarterly',
    /// 'semiAnnually', or 'custom'.
    @Default('none') String rotationInterval,
    /// Custom rotation period in days (used when rotationInterval == 'custom').
    int? customRotationDays,
    /// Last time a rotation notification was shown for this credential.
    DateTime? lastRotationPromptedAt,

    /// SEC-007: secretos que existen en la boveda pero no vinieron (registro redactado): su valor esta vacio
    /// aqui y se pide con `revealSecret`. Al guardar, los que sigan vacios se conservan; para borrar uno, quitarlo
    /// de aqui. Ver [SecretPath].
    @JsonKey(includeFromJson: false, includeToJson: false)
    @Default(<String>{})
    Set<String> redactedSecrets,
  }) = _Credential;

  /// Hay secreto en [path] ([SecretPath]), cargado o solo anotado.
  bool hasSecret(String path) =>
      redactedSecrets.contains(path) || (loadedSecret(path)?.isNotEmpty ?? false);

  bool get hasPassword => hasSecret(SecretPath.password);
  bool get hasSshPrivateKey => hasSecret(SecretPath.sshPrivateKey);
  bool get hasSshPassphrase => hasSecret(SecretPath.sshPassphrase);

  /// Vino del nucleo sin algun secreto.
  bool get isRedacted => redactedSecrets.isNotEmpty;

  String? _customSecret(String path) {
    final f = customFields.elementAtOrNull(int.tryParse(path.substring(13)) ?? -1);
    return f != null && f.isSecret ? f.value : null;
  }

  /// El valor de [path] que trae este objeto (vacio si vino redactado).
  String? loadedSecret(String path) => switch (path) {
        SecretPath.password => password,
        SecretPath.notes => notes,
        SecretPath.sshPrivateKey => sshKeyMetadata?.privateKey,
        SecretPath.sshPassphrase => sshKeyMetadata?.passphrase,
        _ when path.startsWith('customFields.') => _customSecret(path),
        _ => null,
      };

  factory Credential.fromJson(Map<String, dynamic> json) =>
      _$CredentialFromJson(json);
}
