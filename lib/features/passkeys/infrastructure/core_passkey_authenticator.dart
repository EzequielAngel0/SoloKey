import 'dart:typed_data';

import 'package:injectable/injectable.dart';

import '../../../core/infrastructure/rust/api/error.dart';
import '../../../core/infrastructure/rust/api/passkey.dart' as core;
import '../../../core/infrastructure/vault/vault_store.dart';
import '../domain/passkey_authenticator.dart';

/// [IPasskeyAuthenticator] sobre el núcleo Rust (`passkey.rs`): las llaves se crean y se firman allá.
@LazySingleton(as: IPasskeyAuthenticator)
class CorePasskeyAuthenticator implements IPasskeyAuthenticator {
  CorePasskeyAuthenticator(this._store);

  final VaultStore _store;

  @override
  Future<List<PasskeyInfo>> candidates({
    required String requestJson,
    required String origin,
  }) => _run(() async {
    final found = await core.passkeyCandidates(
      vault: _store.handle,
      requestJson: requestJson,
      origin: origin,
    );
    return [
      for (final s in found)
        PasskeyInfo(
          id: s.id,
          credentialId: s.credentialId,
          rpId: s.rpId,
          rpName: s.rpName,
          userName: s.userName,
          userDisplayName: s.userDisplayName,
          createdAt: DateTime.fromMillisecondsSinceEpoch(s.createdAt),
        ),
    ];
  });

  @override
  Future<PasskeyRegistration> register({
    required String requestJson,
    required String origin,
    required bool userVerified,
    Uint8List? clientDataHash,
  }) => _run(() async {
    final c = await core.passkeyCreate(
      vault: _store.handle,
      requestJson: requestJson,
      origin: origin,
      clientDataHash: clientDataHash,
      userVerified: userVerified,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    return PasskeyRegistration(id: c.id, responseJson: c.responseJson);
  });

  @override
  Future<String> authenticate({
    required String id,
    required String requestJson,
    required String origin,
    required bool userVerified,
    Uint8List? clientDataHash,
  }) => _run(
    () => core.passkeySign(
      vault: _store.handle,
      id: id,
      requestJson: requestJson,
      origin: origin,
      clientDataHash: clientDataHash,
      userVerified: userVerified,
    ),
  );

  Future<T> _run<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on CoreFailure catch (e) {
      throw PasskeyException(_reason(e.code));
    }
  }

  static PasskeyFailure _reason(FailureCode code) => switch (code) {
    FailureCode.passkeyExcluded => PasskeyFailure.excluded,
    FailureCode.passkeyRpMismatch => PasskeyFailure.rpMismatch,
    FailureCode.passkeyUvRequired => PasskeyFailure.userVerificationRequired,
    FailureCode.notFound => PasskeyFailure.notFound,
    FailureCode.unsupported => PasskeyFailure.unsupported,
    FailureCode.corrupt => PasskeyFailure.invalidRequest,
    FailureCode.closed => PasskeyFailure.vaultLocked,
    _ => PasskeyFailure.other,
  };
}
