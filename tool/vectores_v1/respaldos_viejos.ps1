<#
.SYNOPSIS
  Genera test/vectores/v1/respaldos/ (SKVE1 y VGVAULT1 de la v1) con Python dentro de Podman (NUC-7).

.DESCRIPTION
  Toma el contenido que escribio la v1 en test/vectores/v1/boveda/export.skvault y lo cifra como lo hacia la v1 en
  marzo y abril de 2026: con la clave de la boveda de vectores.json, sin sal propia. Solo hace falta si cambian
  los vectores de la v1. Contenedor desechable solokey-respaldos-viejos. Archivo en ASCII (PowerShell 5.1).

.EXAMPLE
  .\tool\vectores_v1\respaldos_viejos.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$v = (Join-Path $repo 'test\vectores\v1') -replace '\\', '/'
$s = (Join-Path $repo 'tool\vectores_v1') -replace '\\', '/'

& podman run --rm --name solokey-respaldos-viejos -v "${v}:/v" -v "${s}:/s:ro" `
  docker.io/library/python:3.12-slim bash -c `
  'pip install -q --disable-pip-version-check argon2-cffi==23.1.0 cryptography==44.0.2 2>&1 | grep -v WARNING; python -I /s/respaldos_viejos.py'
if ($LASTEXITCODE -ne 0) { Write-Host 'FALLO la generacion' -ForegroundColor Red; exit 1 }
Write-Host 'OK: test/vectores/v1/respaldos/' -ForegroundColor Green
