<#
.SYNOPSIS
  Respaldo CIFRADO de la llave de firma de Android (DUE-3) a una USB o carpeta.

.DESCRIPTION
  Copia %USERPROFILE%\SoloKey-firma (solokey-release.jks, key.properties, debug.keystore,
  solokey.lineage) a UN archivo .7z con 7-Zip AES-256 y -mhe=on (cifra tambien los nombres).
  Sin esa carpeta ningun celular puede actualizar SoloKey sin desinstalar (y desinstalar borra
  la boveda); key.properties lleva la contrasena de la llave en claro, por eso va cifrado.

  Pasos: pide la contrasena DOS veces (oculta), crea el .7z, lo abre con esa contrasena, comprueba
  que con una equivocada NO abre, lo restaura en una carpeta TEMPORAL y compara cada archivo contra
  el original por SHA-256 (la temporal se borra siempre) y deja un LEEME con el SHA-256 y como
  recuperarlo. No borra nada ni guarda la contrasena: va a tu gestor de contrasenas, NO a la USB.

  Correr en TU PowerShell (pide la contrasena en pantalla), no desde un agente.
  Archivo ASCII a proposito (PowerShell 5.1 lee .ps1 sin BOM como ANSI). Sin instalar nada: usa
  el 7-Zip de scoop (o el de Program Files).

.EXAMPLE
  .\tool\respaldar-firma.ps1 -Destino F:\
#>
param(
  [Parameter(Mandatory = $true)][string]$Destino,
  [string]$Origen = (Join-Path $env:USERPROFILE 'SoloKey-firma')
)
$ErrorActionPreference = 'Stop'

function Get-Real7z {
  $cands = @()
  $cmd = Get-Command 7z -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*WindowsApps*' }
  foreach ($c in @($cmd)) {
    $shim = [IO.Path]::ChangeExtension($c.Source, '.shim')
    if (Test-Path $shim) {
      $m = Select-String -Path $shim -Pattern '^\s*path\s*=\s*"?([^"]+)"?\s*$'
      if ($m) { $cands += $m.Matches[0].Groups[1].Value.Trim() }
    }
    $cands += $c.Source
  }
  $cands += (Join-Path $env:USERPROFILE 'scoop\apps\7zip\current\7z.exe')
  $cands += 'C:\Program Files\7-Zip\7z.exe'
  foreach ($e in $cands) { if ($e -and (Test-Path $e)) { return $e } }
  throw '7-Zip no esta instalado (scoop install 7zip o https://www.7-zip.org)'
}

function Read-Plano($sec) {
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

$esperados = @('solokey-release.jks', 'key.properties', 'debug.keystore', 'solokey.lineage')
if (-not (Test-Path $Origen)) { throw "No existe $Origen" }
foreach ($f in $esperados) {
  if (-not (Test-Path (Join-Path $Origen $f))) { throw "Falta $f en $Origen : no respaldo una carpeta incompleta" }
}
if (-not (Test-Path $Destino)) { throw "No existe $Destino (conecta la USB)" }

$7z = Get-Real7z
$archivo = Join-Path $Destino ('solokey-firma-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.7z')
if (Test-Path $archivo) { throw "Ya existe $archivo : vuelve a intentarlo (no lo piso)" }
$n = @(Get-ChildItem $Origen -Recurse -File).Count

Write-Host "==> $n archivos de $Origen -> $archivo"
Write-Host '    Usa una contrasena larga (una frase) y guardala en tu gestor de contrasenas, NO en la USB.'
$pw = Read-Plano (Read-Host -AsSecureString 'Contrasena del respaldo (pegar: clic derecho)')
if ($pw.Length -lt 12) { throw 'Muy corta (minimo 12 caracteres; mejor una frase). No se creo nada' }
# 7-Zip quita en silencio las comillas dobles de la contrasena por linea de comandos.
if ($pw.Contains('"')) { throw 'La contrasena tiene comillas dobles ("): 7-Zip las quitaria y el respaldo no abriria con la real' }
$pw2 = Read-Plano (Read-Host -AsSecureString 'Repitela')
if ($pw -cne $pw2) { throw 'Las dos contrasenas no coinciden: no se creo nada' }
$pw2 = $null

$tmp = Join-Path $env:TEMP ('solokey-firma-restore-' + [guid]::NewGuid().ToString('N'))
try {
  & $7z a -t7z -mhe=on -mx=9 "-p$pw" $archivo (Join-Path $Origen '*') | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "7-Zip fallo al crear el archivo (exit $LASTEXITCODE)" }

  Write-Host '==> Comprobando que abre con esa contrasena...'
  & $7z t "-p$pw" $archivo | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'La prueba del archivo FALLO: no confies en este respaldo' }

  # Con una contrasena equivocada NO debe abrir. 'Continue': en PS 5.1 el stderr de un nativo con 'Stop' es fatal.
  $ErrorActionPreference = 'Continue'
  & $7z t '-pNO-es-la-contrasena' $archivo 2>$null | Out-Null
  $codeMala = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  if ($codeMala -eq 0) { throw 'El archivo abre con CUALQUIER contrasena: no quedo cifrado' }

  Write-Host '==> Restauracion de prueba (carpeta temporal, se borra sola)...'
  New-Item -ItemType Directory -Path $tmp | Out-Null
  & $7z x "-p$pw" "-o$tmp" $archivo | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "No se pudo restaurar (exit $LASTEXITCODE)" }
  foreach ($f in $esperados) {
    $a = Join-Path $Origen $f
    $b = Join-Path $tmp $f
    if (-not (Test-Path $b)) { throw "Al restaurar falta $f" }
    if ((Get-FileHash $a -Algorithm SHA256).Hash -ne (Get-FileHash $b -Algorithm SHA256).Hash) { throw "Al restaurar $f salio DISTINTO" }
  }
}
finally {
  $pw = $null
  if (Test-Path $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
}

$sha = (Get-FileHash $archivo -Algorithm SHA256).Hash
$nombre = Split-Path $archivo -Leaf
$leeme = Join-Path $Destino 'LEEME-solokey-firma.txt'
$cuando = Get-Date -Format 'yyyy-MM-dd HH:mm'
if (-not (Test-Path $leeme)) {
  @"
Respaldos cifrados de la llave de firma de Android de SoloKey (carpeta %USERPROFILE%\SoloKey-firma).
Dentro (los nombres tambien van cifrados): solokey-release.jks, key.properties, debug.keystore y solokey.lineage.
Sin esta llave ningun celular puede actualizar SoloKey sin desinstalar (y desinstalar borra la boveda).

Como recuperar uno:
  1. Instala 7-Zip (https://www.7-zip.org o 'scoop install 7zip').
  2. 7z x <archivo>.7z -o%USERPROFILE%\SoloKey-firma   (pide la contrasena: esta en el gestor
     de contrasenas del dueno). Si pierdes la contrasena, no se puede abrir.
  3. Comprueba el SHA-256 de abajo: Get-FileHash <archivo>.7z

"@ | Set-Content -Path $leeme -Encoding UTF8
}
@"
Archivo: $nombre
  SHA-256: $sha
  $n archivos. Creado, abierto y restaurado en prueba con respaldar-firma.ps1. ($cuando)

"@ | Add-Content -Path $leeme -Encoding UTF8

Write-Host "`n==> Listo: $archivo" -ForegroundColor Green
Write-Host "    SHA-256 $sha"
Write-Host '    Guarda la contrasena en tu gestor. Y una SEGUNDA copia fuera de casa (otra USB, o este .7z en tu nube: va cifrado).'
