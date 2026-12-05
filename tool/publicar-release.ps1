<#
.SYNOPSIS
  Publica una version de SoloKey: verifica dist\ y, con -Publicar, hace PR develop -> main, merge,
  etiqueta y release de GitHub con los instaladores.

.DESCRIPTION
  Sin -Publicar solo VERIFICA (no cambia nada en GitHub). Con -Publicar, ademas, publica.
  Solo el dueno publica: correr esto solo cuando lo pida en la sesion (docs\publicacion\PUBLICAR.md).

  Verifica, en este orden, y se detiene en el primer fallo:
   1. Carpeta principal en develop, limpia y igual a origin/develop.
   2. El ultimo CI de develop terminado en verde, y lo posterior a ese commit solo docs (docs\, .md).
   3. La version de pubspec.yaml contra los nombres de dist\.
   4. dist\: setup.exe, APK universal, un APK por ABI y SHA256SUMS.txt; cada suma coincide con su archivo.
   5. Firma de cada APK con apksigner en Podman (imagen solokey-build): v3 con la llave de entrega
      (fe207fbb...) y v2 con la debug (cc9e1130...), igual que PLA-1.
   6. Que no exista ya la etiqueta ni la release.

  Con -Publicar:
   - PR develop -> main (si no hay una abierta) y merge con commit de merge (sin squash).
   - Etiqueta v<version> sobre main (anotada) y push.
   - Release de GitHub con las notas de docs\publicacion\NOTAS_<version>.md (sin el borrador del
     encabezado) y los archivos: setup.exe, APK universal, APK por ABI y SHA256SUMS.txt.
   Despues: vigilar el CI de main (gh run watch).

  Archivo ASCII a proposito (PowerShell 5.1 lee .ps1 sin BOM como ANSI).

.PARAMETER Publicar
  Hace los cambios en GitHub. Sin el, solo verifica.

.PARAMETER OmitirFirmas
  Salta el paso 5 (solo si Podman no esta disponible y ya lo comprobaste a mano).

.EXAMPLE
  .\tool\publicar-release.ps1
  .\tool\publicar-release.ps1 -Publicar
#>
param(
  [switch]$Publicar,
  [switch]$OmitirFirmas
)
$ErrorActionPreference = 'Continue'

$LlaveEntrega = 'fe207fbb1c3505147937b4c1413c7e15d83569dd22218af0aeda8df9169383c3'
$LlaveDebug   = 'cc9e1130927323bc3a4e643b99c3a2b95a20313d55ff5279096f3146ccc92d80'

function Falla([string]$m) { Write-Host "[ERROR] $m" -ForegroundColor Red; exit 1 }
function Ok([string]$m) { Write-Host "  ok  $m" -ForegroundColor Green }

$raiz = (git rev-parse --show-toplevel 2>$null)
if (-not $raiz) { Falla 'no es un repo de git' }
Set-Location ($raiz -replace '/', '\')
$dist = Join-Path (Get-Location) 'dist'

# --- 1. rama ---
Write-Host '1. Rama'
git fetch -q origin 2>$null
if ($LASTEXITCODE -ne 0) { Falla 'git fetch origin fallo' }
$rama = (git rev-parse --abbrev-ref HEAD)
if ($rama -ne 'develop') { Falla "estas en '$rama': la carpeta principal debe estar en develop" }
if (git status --porcelain --untracked-files=no) { Falla 'hay cambios sin commitear en el arbol' }
$head = (git rev-parse HEAD); $remoto = (git rev-parse origin/develop)
if ($head -ne $remoto) { Falla 'develop local no es igual a origin/develop (push o pull --ff-only primero)' }
Ok "develop = origin/develop ($($head.Substring(0,7)))"

# --- 2. CI ---
Write-Host '2. CI de develop'
$ci = gh run list --branch develop --workflow tests --limit 1 --json status,conclusion,headSha 2>$null | ConvertFrom-Json
if (-not $ci) { Falla 'no encuentro corridas de CI en develop (gh auth status)' }
$ci = @($ci)[0]
if ($ci.status -ne 'completed') { Falla "el ultimo CI de develop sigue '$($ci.status)': espera con gh run watch" }
if ($ci.conclusion -ne 'success') { Falla "el ultimo CI de develop termino en '$($ci.conclusion)'" }
git merge-base --is-ancestor $ci.headSha $head 2>$null
if ($LASTEXITCODE -ne 0) { Falla 'el ultimo CI no es de un commit de esta develop' }
$despues = @(git diff --name-only $ci.headSha $head | Where-Object { $_ -and $_ -notmatch '^docs/' -and $_ -notmatch '\.md$' -and $_ -notmatch '^tool/[^/]+\.ps1$' })
if ($despues.Count -gt 0) { Falla "hay cambios de codigo despues del ultimo CI verde ($($ci.headSha.Substring(0,7))): $($despues -join ', ')" }
Ok "CI verde en $($ci.headSha.Substring(0,7)); lo posterior es solo docs y scripts de tool\"

# --- 3. version ---
Write-Host '3. Version'
$m = Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(\+\d+)?\s*$' | Select-Object -First 1
if (-not $m) { Falla 'no leo la version de pubspec.yaml' }
$ver = $m.Matches[0].Groups[1].Value
$tag = "v$ver"
Ok "version $ver (etiqueta $tag)"

# --- 4. dist ---
Write-Host '4. dist'
$setup = Join-Path $dist "SoloKey-$ver-setup.exe"
$uni = Join-Path $dist "SoloKey-$ver-universal.apk"
$abis = @(Get-ChildItem $dist -Recurse -File -Filter "SoloKey-$ver-*.apk" | Where-Object { $_.Name -ne "SoloKey-$ver-universal.apk" })
$sumas = Join-Path $dist 'SHA256SUMS.txt'
foreach ($f in @($setup, $uni, $sumas)) { if (-not (Test-Path $f)) { Falla "falta $f (corre .\build_release.ps1 -Target all -Aab)" } }
if ($abis.Count -lt 1) { Falla "no hay APK por ABI de $ver en dist\" }
Ok "setup, universal, $($abis.Count) APK por ABI y SHA256SUMS.txt"
$n = 0
foreach ($l in (Get-Content $sumas)) {
  if ($l -notmatch '^([0-9a-fA-F]{64})\s+\*?(.+)$') { continue }
  $esperado = $Matches[1]; $rel = $Matches[2].Trim()
  $arch = Join-Path $dist $rel
  if (-not (Test-Path $arch)) { Falla "SHA256SUMS lista $rel y no esta en dist\" }
  if ((Get-FileHash $arch -Algorithm SHA256).Hash -ne $esperado.ToUpper()) { Falla "la suma de $rel NO coincide" }
  $n++
}
if ($n -lt 3) { Falla "SHA256SUMS.txt solo trae $n lineas validas" }
foreach ($f in @($setup, $uni) + $abis.FullName) {
  $rel = $f.Substring($dist.Length).TrimStart('\')
  if (-not (Select-String -Path $sumas -SimpleMatch ($rel -replace '\\', '/') -Quiet) -and -not (Select-String -Path $sumas -SimpleMatch $rel -Quiet)) { Falla "$rel no esta en SHA256SUMS.txt" }
}
Ok "$n sumas coinciden"

# --- 5. firmas ---
Write-Host '5. Firma de los APK'
if ($OmitirFirmas) { Write-Host '  (omitido por -OmitirFirmas)' -ForegroundColor Yellow }
else {
  $img = (podman images --format '{{.Repository}}:{{.Tag}}' 2>$null | Where-Object { $_ -like 'localhost/solokey-build:*' } | Select-Object -First 1)
  if (-not $img) { Falla 'no hay imagen solokey-build en Podman (podman machine start; .\tool\build.ps1)' }
  foreach ($a in @($uni) + $abis.FullName) {
    $nombre = Split-Path $a -Leaf
    $dir = Split-Path $a -Parent
    # apksigner solo muestra UN firmante: el de la v3 (Android 9+) con la verificacion normal, y el de
    # la v2 (Android 7 y 8) si se limita a esas versiones. Hay que mirar las dos (PLA-1, PLA-27).
    $apksigner = "`$(ls -d /opt/android-sdk/build-tools/*/ | sort -V | tail -1)apksigner verify --print-certs -v"
    $s3 = podman run --rm -v "${dir}:/apk:ro" --entrypoint bash $img -c "$apksigner /apk/$nombre" 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { Falla "apksigner rechazo $nombre`n$s3" }
    if ($s3 -notmatch '(?i)v3 scheme[^\r\n]*:\s*true') { Falla "$nombre no esta firmado con el esquema v3" }
    if ($s3.ToLower() -notmatch $LlaveEntrega) { Falla "$nombre no lleva la llave de entrega (fe207fbb...) en la v3" }
    $s2 = podman run --rm -v "${dir}:/apk:ro" --entrypoint bash $img -c "$apksigner --min-sdk-version 24 --max-sdk-version 27 /apk/$nombre" 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { Falla "apksigner rechazo $nombre para Android 7 y 8`n$s2" }
    if ($s2 -notmatch '(?i)v2 scheme[^\r\n]*:\s*true') { Falla "$nombre no esta firmado con el esquema v2" }
    if ($s2.ToLower() -notmatch $LlaveDebug) { Falla "$nombre no lleva la llave debug del linaje (cc9e1130...) en la v2" }
    Ok "$nombre : v3 con la llave de entrega y v2 con la debug"
  }
}

# --- 6. etiqueta y release libres ---
Write-Host '6. Etiqueta y release'
if (git ls-remote --tags origin "refs/tags/$tag") { Falla "la etiqueta $tag ya existe en origin" }
gh release view $tag 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) { Falla "ya hay una release $tag" }
Ok "$tag libre"

$notasArch = "docs\publicacion\NOTAS_$ver.md"
if (-not (Test-Path $notasArch)) { Falla "falta $notasArch" }

if (-not $Publicar) {
  Write-Host "`nVERIFICADO (simulacion): todo listo para publicar $tag. Para hacerlo: .\tool\publicar-release.ps1 -Publicar" -ForegroundColor Green
  exit 0
}

# --- publicar ---
Write-Host "`nPublicando $tag..."
$pr = gh pr list --base main --head develop --state open --json number -q '.[0].number' 2>$null
if (-not $pr) {
  $cuerpo = "Publica la version ${ver}: develop a main. Notas: docs/publicacion/NOTAS_${ver}.md."
  gh pr create --base main --head develop --title "release: SoloKey $ver" --body $cuerpo | Out-Null
  if ($LASTEXITCODE -ne 0) { Falla 'gh pr create fallo' }
  $pr = gh pr list --base main --head develop --state open --json number -q '.[0].number'
}
Ok "PR #$pr develop -> main"
gh pr merge $pr --merge --subject "Merge develop en main: SoloKey $ver"
if ($LASTEXITCODE -ne 0) { Falla "gh pr merge #$pr fallo (revisa checks o proteccion de main)" }
git fetch -q origin
$mainSha = (git rev-parse origin/main)
Ok "merge hecho: main = $($mainSha.Substring(0,7))"

git tag -a $tag $mainSha -m "SoloKey $ver"
git push -q origin $tag
if ($LASTEXITCODE -ne 0) { Falla "no se pudo subir la etiqueta $tag" }
Ok "etiqueta $tag subida"

# Notas: lo que va despues de la primera linea '---' (antes es el borrador interno).
$lineas = Get-Content $notasArch -Encoding UTF8
$i = [array]::IndexOf(@($lineas | ForEach-Object { $_.Trim() }), '---')
$cuerpoNotas = if ($i -ge 0) { ($lineas[($i + 1)..($lineas.Count - 1)] -join "`n").Trim() } else { ($lineas -join "`n") }
$tmp = Join-Path $env:TEMP "notas-$ver.md"
[IO.File]::WriteAllText($tmp, $cuerpoNotas, (New-Object Text.UTF8Encoding $false))
$archivos = @($setup, $uni) + @($abis.FullName) + @($sumas)
gh release create $tag @archivos --target main --title "SoloKey $ver" --notes-file $tmp
$cod = $LASTEXITCODE
Remove-Item $tmp -ErrorAction SilentlyContinue
if ($cod -ne 0) { Falla "gh release create fallo (la etiqueta $tag ya esta subida)" }
Ok "release $tag creada"
Write-Host "`nPUBLICADO: $(gh release view $tag --json url -q .url)" -ForegroundColor Green
Write-Host 'Falta: vigilar el CI de main (gh run watch) y avisar al dueno (DUE-10: actualizar PC y celular y re-emparejar).'
