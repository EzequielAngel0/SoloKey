<#
.SYNOPSIS
  Cobertura de lineas del nucleo Rust (CAL-5, ADR-0011) con cargo-llvm-cov, dentro de Podman.

.DESCRIPTION
  Corre cargo test instrumentado y falla si la cobertura de lineas baja del piso de tool/coverage_rust_min.txt
  (un trinquete: solo sube). Se excluye src/frb_generated.rs (lo escribe flutter_rust_bridge).
  El CI corre lo mismo en el job rust de .github/workflows/tests.yml.
  Imagen: localhost/solokey-cobertura:<version> (rust/cobertura/Containerfile).
  Limpieza: podman rmi localhost/solokey-cobertura:<version>
            (comparte los volumenes solokey-cargo-registry y solokey-cargo-target con rust/cargo.ps1)
  Archivo en ASCII (PowerShell 5.1).

.EXAMPLE
  .\rust\cobertura.ps1
  .\rust\cobertura.ps1 -Archivos      # tabla por archivo
#>
[CmdletBinding()]
param(
  [switch]$Archivos,
  [switch]$Reconstruir
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dir = Join-Path $repo 'rust\cobertura'
$cf = Get-Content -LiteralPath (Join-Path $dir 'Containerfile') -Raw
$version = ([regex]::Match($cf, 'ARG LLVM_COV=(\S+)')).Groups[1].Value
if (-not $version) { throw 'No se pudo leer ARG LLVM_COV del Containerfile' }
$image = "localhost/solokey-cobertura:$version"
$min = (Get-Content -LiteralPath (Join-Path $repo 'tool\coverage_rust_min.txt') -Raw).Trim()

& podman image exists $image
if ($Reconstruir -or $LASTEXITCODE -ne 0) {
  Write-Host "[cobertura] construyendo $image" -ForegroundColor Cyan
  & podman build -t $image -f (Join-Path $dir 'Containerfile') $dir
  if ($LASTEXITCODE -ne 0) { Write-Host 'FALLO la construccion de la imagen' -ForegroundColor Red; exit 1 }
}

$covArgs = @('llvm-cov', '--locked', '--ignore-filename-regex', 'frb_generated', '--fail-under-lines', $min)
if (-not $Archivos) { $covArgs += '--summary-only' }
Write-Host "[cobertura] cargo $($covArgs -join ' ')" -ForegroundColor Cyan
& podman run --rm -v "$(($repo -replace '\\', '/')):/repo" -w /repo/rust `
  -v solokey-cargo-registry:/usr/local/cargo/registry `
  -v solokey-cargo-target:/repo/rust/target `
  $image cargo @covArgs
$code = $LASTEXITCODE
if ($code -ne 0) { Write-Host "[cobertura] ROJO (salida $code): por debajo de $min % o pruebas en rojo" -ForegroundColor Red; exit $code }
Write-Host "[cobertura] VERDE: al menos $min % de lineas" -ForegroundColor Green
