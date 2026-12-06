"""Genera los respaldos viejos de la v1 (SKVE1 y VGVAULT1) para las pruebas del nucleo (NUC-7).

La v1 los escribia como `magia(8) || nonce(12) || ct || tag(16)`, AES-256-GCM con la CLAVE DE LA BOVEDA v1 y sin sal
propia (`vault_export_service.dart` de marzo y abril de 2026, commits 5b9c3d8 y da7bab7). Aqui se toma el contenido
real que escribio la v1 en `boveda/export.skvault` (SKVE2) y se cifra con la clave de la boveda de `vectores.json`:
VGVAULT1 sin `version` (como en marzo) y SKVE1 con ella.

Corre en Podman con tool/vectores_v1/respaldos_viejos.ps1; escribe /v/respaldos/.
"""
import base64, json, os
from argon2.low_level import hash_secret_raw, Type
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

v = json.load(open('/v/vectores.json', encoding='utf-8'))
e = open('/v/boveda/export.skvault', 'rb').read()
assert e[:8] == b'SKVE2\x00\x00\x00'
ek = hash_secret_raw(v['export']['password'].encode('utf-8'), e[8:40], time_cost=3, memory_cost=65536,
                     parallelism=2, hash_len=32, type=Type.ID)
plain = AESGCM(ek).decrypt(e[40:52], e[52:], None)
contenido = json.loads(plain)
key = bytes.fromhex(v['boveda']['derivedKeyHex'])

os.makedirs('/v/respaldos', exist_ok=True)
for nombre, magia, quitar_version in [('skve1.skvault', b'SKVE1\x00\x00\x00', False),
                                       ('vgvault1.skvault', b'VGVAULT1', True)]:
    c = dict(contenido)
    if quitar_version:
        c.pop('version', None)
    datos = json.dumps(c, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    nonce = os.urandom(12)
    open('/v/respaldos/' + nombre, 'wb').write(magia + nonce + AESGCM(key).encrypt(nonce, datos, None))
    print('escrito', nombre, len(datos), 'bytes de contenido')
