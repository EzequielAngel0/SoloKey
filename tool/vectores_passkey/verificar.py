import base64
import hashlib
import json

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from webauthn import verify_authentication_response, verify_registration_response
from webauthn.helpers import base64url_to_bytes


def b64(s):
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


# 1) Registro y autenticacion reales (llave al azar) por una libreria de RP ajena al nucleo.
d = json.load(open("/in/e2e.json"))
reg = verify_registration_response(
    credential=json.dumps(d["register"]),
    expected_challenge=base64url_to_bytes(d["registerChallenge"]),
    expected_rp_id=d["rpId"],
    expected_origin=d["origin"],
    require_user_verification=True,
)
print("registro OK: fmt=%s device_type=%s aaguid=%s sign_count=%d" % (reg.fmt, reg.credential_device_type, reg.aaguid, reg.sign_count))
print("  backed_up=%s" % reg.credential_backed_up)
auth = verify_authentication_response(
    credential=json.dumps(d["auth"]),
    expected_challenge=base64url_to_bytes(d["authChallenge"]),
    expected_rp_id=d["rpId"],
    expected_origin=d["origin"],
    credential_public_key=reg.credential_public_key,
    credential_current_sign_count=0,
    require_user_verification=True,
)
print("autenticacion OK: sign_count=%d" % auth.new_sign_count)

# 2) El vector fijo de test/vectores/passkey con OpenSSL (cryptography).
v = json.load(open("/vec/asercion.json"))
pub = serialization.load_der_public_key(b64(v["publicKey"]))
r = v["response"]["response"]
msg = b64(r["authenticatorData"]) + hashlib.sha256(b64(r["clientDataJSON"])).digest()
pub.verify(b64(r["signature"]), msg, ec.ECDSA(hashes.SHA256()))
print("vector fijo OK (firma verificada con OpenSSL)")

# 3) Mutacion: un bit cambiado tiene que fallar.
bad = bytearray(msg)
bad[0] ^= 1
try:
    pub.verify(b64(r["signature"]), bytes(bad), ec.ECDSA(hashes.SHA256()))
    raise SystemExit("ERROR: la firma verifico con el mensaje alterado")
except Exception as e:
    if isinstance(e, SystemExit):
        raise
    print("mutacion OK: el mensaje alterado no verifica")
