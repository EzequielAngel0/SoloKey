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
assert str(reg.aaguid) == "9e5f3fa7-40d4-42b9-9c85-34a1e505c016", "el AAGUID de SoloKey"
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

# 1b) prf / hmac-secret: la bandera ED y {"hmac-secret": true} en el registro (py_webauthn los parsea al verificar) y las
#     salidas de prf, calculadas aqui con hmac y hashlib a partir del escalar de la llave, sin pasar por el nucleo.
import hmac

reg_ad = b64(d["register"]["response"]["authenticatorData"])
assert reg_ad[32] & 0x80, "falta la bandera ED en el registro con prf"
assert reg_ad.endswith(bytes.fromhex("a16b686d61632d736563726574f5")), "falta {'hmac-secret': true}"
secret = hmac.new(bytes.fromhex(d["prfScalar"]), b"SoloKey passkey prf v1", hashlib.sha256).digest()


def prf(entrada):
    sal = hashlib.sha256(b"WebAuthn PRF\x00" + entrada).digest()
    return hmac.new(secret, sal, hashlib.sha256).digest()


assert d["register"]["clientExtensionResults"]["prf"]["enabled"] is True
assert b64(d["register"]["clientExtensionResults"]["prf"]["results"]["first"]) == prf(b"entrada uno")
res = d["auth"]["clientExtensionResults"]["prf"]["results"]
assert b64(res["first"]) == prf(b"entrada uno") and b64(res["second"]) == prf(b"entrada dos")
print("prf OK: el registro declara hmac-secret y las salidas coinciden con HMAC-SHA-256 calculado aparte")

# 1c) Llave SSH en CXF: OpenSSL lee el PKCS#8 y da la misma publica de OpenSSH que el nucleo.
from cryptography.hazmat.primitives.asymmetric import ed25519

s = json.load(open("/in/cxf_ssh.json"))
cred = s["cxf"]["accounts"][0]["items"][0]["credentials"][0]
assert cred["type"] == "ssh-key" and cred["keyType"] == "ssh-ed25519" and cred["keyComment"] == "verificador"
priv = serialization.load_der_private_key(b64(cred["privateKey"]), password=None)
assert isinstance(priv, ed25519.Ed25519PrivateKey)
pub = priv.public_key().public_bytes(serialization.Encoding.OpenSSH, serialization.PublicFormat.OpenSSH).decode()
assert pub == s["publicKey"], (pub, s["publicKey"])
print("ssh-key OK: OpenSSL lee el PKCS#8 de CXF y da la misma publica")

# 1d) La ECDSA P-256: OpenSSL lee el PKCS#8 de CXF y tambien la privada OpenSSH que guarda el nucleo.
e = s["ecdsa"]
cred = s["cxf"]["accounts"][0]["items"][1]["credentials"][0]
assert cred["type"] == "ssh-key" and cred["keyType"] == "ecdsa-sha2-nistp256", cred
for priv in (
    serialization.load_der_private_key(b64(cred["privateKey"]), password=None),
    serialization.load_ssh_private_key(e["privateKey"].encode(), password=None),
):
    assert isinstance(priv, ec.EllipticCurvePrivateKey) and priv.curve.name == "secp256r1"
    pub = priv.public_key().public_bytes(serialization.Encoding.OpenSSH, serialization.PublicFormat.OpenSSH).decode()
    assert pub == e["publicKey"], (pub, e["publicKey"])
print("ssh-key ECDSA OK: OpenSSL lee el PKCS#8 y la privada OpenSSH y dan la misma publica")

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
