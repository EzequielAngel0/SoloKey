// Segunda libreria de RP ajena al nucleo (@simplewebauthn/server), con el mismo registro y autenticacion que
// verificar.py: otra lectura del estandar (CBOR, COSE, banderas, extensiones) tiene que llegar a lo mismo.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { verifyAuthenticationResponse, verifyRegistrationResponse } from '@simplewebauthn/server'

const d = JSON.parse(readFileSync('/in/e2e.json', 'utf8'))
const expected = { expectedOrigin: d.origin, expectedRPID: d.rpId, requireUserVerification: true }

const reg = await verifyRegistrationResponse({ ...expected, response: d.register, expectedChallenge: d.registerChallenge })
assert.equal(reg.verified, true, 'registro')
const info = reg.registrationInfo
assert.equal(info.fmt, 'none')
assert.equal(info.aaguid, '9e5f3fa7-40d4-42b9-9c85-34a1e505c016', 'el AAGUID de SoloKey')
assert.equal(info.credentialDeviceType, 'multiDevice')
assert.equal(info.credentialBackedUp, true)
assert.equal(info.userVerified, true)
assert.equal(info.credential.counter, 0)
assert.equal(info.credential.id, d.register.id)
assert.equal(info.authenticatorExtensionResults?.['hmac-secret'], true, 'la extension hmac-secret del registro')
console.log('registro OK: fmt=%s aaguid=%s device_type=%s', info.fmt, info.aaguid, info.credentialDeviceType)

const auth = await verifyAuthenticationResponse({
  ...expected,
  response: d.auth,
  expectedChallenge: d.authChallenge,
  credential: info.credential,
})
assert.equal(auth.verified, true, 'autenticacion')
assert.equal(auth.authenticationInfo.newCounter, 0)
assert.equal(auth.authenticationInfo.userVerified, true)
console.log('autenticacion OK: sign_count=%d', auth.authenticationInfo.newCounter)

// Mutacion: un bit cambiado en la firma tiene que fallar.
const firma = Buffer.from(d.auth.response.signature, 'base64url')
firma[firma.length - 1] ^= 1
const alterada = structuredClone(d.auth)
alterada.response.signature = firma.toString('base64url')
const mala = await verifyAuthenticationResponse({
  ...expected,
  response: alterada,
  expectedChallenge: d.authChallenge,
  credential: info.credential,
}).then((r) => r.verified, () => false)
assert.equal(mala, false, 'la firma alterada verifico')
console.log('mutacion OK: la firma alterada no verifica')
