<#
.SYNOPSIS
  PLA-26: borra las copias que deja run_integration_tests.ps1 (%USERPROFILE%\SoloKey-e2e-backup-*), solo las que ya no
  hacen falta.

.DESCRIPTION
  Una copia se borra solo si se cumplen las tres:
    1. Su nombre es exactamente SoloKey-e2e-backup-<aaaammdd>-<hhmmss> y es una carpeta (nunca toca SoloKey-respaldo-*,
       que son los respaldos completos del duenio).
    2. Tiene un MANIFEST.json valido y lo que vive hoy en la boveda real coincide con el, con hash (la misma
       comprobacion que hace run_integration_tests.ps1 al restaurar: tool\respaldo-boveda.psm1). Si la boveda cambio
       desde entonces, la copia puede ser lo unico que queda de ese estado y se deja.
    3. Ninguna E2E de Windows esta corriendo (run_integration_tests.ps1 o un flutter test de integration_test): la copia
       de una corrida en curso es lo que restaura la boveda al terminar.
  Antes de correrlo en una sesion de agente, ListAgents: una E2E de otra sesion puede estar por empezar.

  Salida: 0 = no queda ninguna copia; 2 = se dejo alguna (no coincide, sin manifiesto o hay una E2E corriendo: se dice cual
  y por que); 1 = error. Archivo en ASCII (PowerShell 5.1).

.PARAMETER Simular
  Solo dice que borraria, sin borrar nada.

.PARAMETER Carpeta
  Donde buscar las copias (por defecto %USERPROFILE%). Existe para la prueba, tool\probar-respaldo-boveda.ps1.

.EXAMPLE
  .\tool\borrar-copias-e2e.ps1 -Simular
  .\tool\borrar-copias-e2e.ps1
#>
[CmdletBinding()]
param(
  [switch]$Simular,
  [string]$Carpeta = $env:USERPROFILE
)

. (Join-Path $PSScriptRoot 'modulos-ps51.ps1')

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $repo 'tool\respaldo-boveda.psm1') -Force

# 3) Una E2E de Windows corriendo (esta propia sesion de PowerShell no cuenta).
function Get-E2eCorriendo {
  Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object {
      $_.ProcessId -ne $PID -and $_.CommandLine -and
      ($_.CommandLine -match 'run_integration_tests' -or $_.CommandLine -match 'flutter.*test.*integration_test')
    }
}

$patron = '^SoloKey-e2e-backup-\d{8}-\d{6}$'
$copias = @(Get-ChildItem -LiteralPath $Carpeta -Directory -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -match $patron })

if ($copias.Count -eq 0) {
  Write-Host "No hay copias SoloKey-e2e-backup-* en $Carpeta."
  exit 0
}

$e2e = @(Get-E2eCorriendo)
if ($e2e.Count -gt 0) {
  Write-Warning "Hay una E2E corriendo (PID $(($e2e | ForEach-Object { $_.ProcessId }) -join ', ')): no se borra nada."
  foreach ($c in $copias) { Write-Host "  se queda: $($c.FullName)" }
  exit 2
}

$quedan = 0
foreach ($c in $copias) {
  $manifestPath = Join-Path $c.FullName 'MANIFEST.json'
  if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    Write-Host "  se queda: $($c.Name) (sin MANIFEST.json)" -ForegroundColor Yellow
    $quedan++; continue
  }
  try {
    # PowerShell 5.1 entrega el arreglo del JSON como UN objeto: ForEach-Object lo desenrolla.
    $manifest = @(Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json | ForEach-Object { $_ })
    if ($manifest.Count -eq 0) { throw 'manifiesto vacio' }
    # La funcion devuelve `, $errors`: asignar (sin @()) deja el arreglo, vacio si coincide.
    $dif = Test-VaultMatchesSnapshot -Manifest $manifest
  } catch {
    Write-Host "  se queda: $($c.Name) (manifiesto ilegible: $($_.Exception.Message))" -ForegroundColor Yellow
    $quedan++; continue
  }
  if ($dif.Count -gt 0) {
    Write-Host "  se queda: $($c.Name) (la boveda de hoy no coincide: $($dif.Count) diferencia(s))" -ForegroundColor Yellow
    foreach ($d in ($dif | Select-Object -First 3)) { Write-Host "      $d" }
    $quedan++; continue
  }
  # Ultima guardia: la carpeta a borrar cuelga directo de $Carpeta y tiene el nombre esperado.
  # (Los dos lados salen de .NET, asi un nombre corto 8.3 de %TEMP% o %USERPROFILE% no da una falsa diferencia.)
  $padre = $c.Parent.FullName.TrimEnd('\')
  if ($padre -ne (Get-Item -LiteralPath $Carpeta).FullName.TrimEnd('\') -or $c.Name -notmatch $patron) {
    Write-Host "  se queda: $($c.Name) (ruta inesperada)" -ForegroundColor Yellow
    $quedan++; continue
  }
  if ($Simular) {
    Write-Host "  borraria: $($c.Name) (la boveda coincide con su manifiesto)" -ForegroundColor Cyan
    continue
  }
  Remove-Item -LiteralPath $c.FullName -Recurse -Force
  Write-Host "  borrada: $($c.Name) (la boveda coincide con su manifiesto)" -ForegroundColor Green
}

if ($quedan -gt 0) { exit 2 }
exit 0
