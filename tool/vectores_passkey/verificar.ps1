<#
.SYNOPSIS
  Comprueba las passkeys del nucleo con una libreria de WebAuthn ajena (py_webauthn) y OpenSSL, dentro de Podman.

.DESCRIPTION
  1) Con cargo (Podman) deja en build\passkey_e2e un registro y una autenticacion reales del nucleo (llave al azar).
  2) py_webauthn verifica el registro (attestation none, AAGUID en ceros, banderas de passkey sincronizable) y la
     autenticacion con la llave publica que salio del registro, como lo haria un servicio.
  3) OpenSSL (cryptography) verifica la firma del vector fijo de test\vectores\passkey y que un mensaje alterado falla.
  Contenedor desechable solokey-verificar-passkeys. Archivo en ASCII (PowerShell 5.1).

.EXAMPLE
  .\tool\vectores_passkey\verificar.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
& (Join-Path $repo 'rust\cargo.ps1') test -p solokey-core --test passkey_vectores -- --ignored generar_registro_para_verificador
if ($LASTEXITCODE -ne 0) { Write-Host 'FALLO al generar el registro' -ForegroundColor Red; exit 1 }

$e2e = (Join-Path $repo 'build\passkey_e2e') -replace '\', '/'
$vec = (Join-Path $repo 'test\vectores\passkey') -replace '\', '/'
$s = (Join-Path $repo 'tool\vectores_passkey') -replace '\', '/'

& podman run --rm --name solokey-verificar-passkeys -v "${e2e}:/in:ro" -v "${vec}:/vec:ro" -v "${s}:/s:ro" `
  docker.io/library/python:3.12-slim bash -c `
  'pip install -q --disable-pip-version-check --root-user-action=ignore webauthn==3.0.1 cryptography==51.0.1 2>&1 | grep -v WARNING; python -I /s/verificar.py'
if ($LASTEXITCODE -ne 0) { Write-Host 'FALLO la verificacion de passkeys' -ForegroundColor Red; exit 1 }
Write-Host 'OK: las passkeys del nucleo las verifica un servicio ajeno' -ForegroundColor Green
