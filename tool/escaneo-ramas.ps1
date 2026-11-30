<#
.SYNOPSIS
  Escaneo de ramas y worktrees de SoloKey (PLA-8). Solo lectura salvo -Limpiar.

.DESCRIPTION
  Cuenta lo terminado y lo abandonado:
  1) Worktrees y ramas (locales y de origin) cuya punta ya entro a develop con un merge --no-ff:
     la punta es ancestro de origin/develop pero NO esta en su linea de primeros padres (una rama
     recien creada desde develop apunta a un commit de esa linea y no cuenta).
  2) Carpetas ..\SoloKey-* que ya no son worktree.
  3) Ramas de origin sin merge y sin PR abierta cuyo ultimo commit tiene mas de -Dias dias.
  Nunca toca main, develop ni las ramas con PR abierta (Dependabot incluido).
  -Limpiar borra SOLO lo del punto 1: los worktrees con tool\quitar-worktree.ps1 (nunca
  `git worktree remove` a secas: vacia el cache de Pub), luego la rama local y la de origin.
  Lo de los puntos 2 y 3 se le pregunta al dueno. Antes de -Limpiar, ListAgents: un worktree
  limpio y mergeado puede ser de una sesion que sigue abierta.
  Salida: 0 = limpio, 2 = hay algo que contarle al dueno, 1 = error. Archivo en ASCII (PowerShell 5.1).

.PARAMETER Limpiar
  Borra los worktrees y ramas ya mergeados.

.PARAMETER Dias
  Antiguedad desde la que una rama remota sin merge ni PR se reporta (7).

.EXAMPLE
  .\tool\escaneo-ramas.ps1
  .\tool\escaneo-ramas.ps1 -Limpiar
#>
param(
  [switch]$Limpiar,
  [int]$Dias = 7
)

# 'Continue': en PowerShell 5.1 el stderr de un nativo con 'Stop' es fatal.
$ErrorActionPreference = 'Continue'

$raiz = (git rev-parse --show-toplevel 2>$null)
if (-not $raiz) { Write-Host "[ERROR] no es un repo de git"; exit 1 }
$raiz = $raiz -replace '/', '\'
# --git-common-dir da la carpeta principal aunque se corra desde un worktree.
$comun = (Resolve-Path (git rev-parse --git-common-dir)).Path
$principal = Split-Path $comun -Parent
Set-Location $principal

git fetch -q --prune origin 2>$null
if ($LASTEXITCODE -ne 0) { Write-Host "[ERROR] git fetch origin fallo"; exit 1 }

$protegidas = @('main', 'develop', 'HEAD')
$conPr = @()
$prs = gh pr list --state open --limit 200 --json headRefName -q '.[].headRefName' 2>$null
if ($LASTEXITCODE -ne 0) { Write-Host "[ERROR] gh pr list fallo (gh auth status)"; exit 1 }
if ($prs) { $conPr = @($prs) }

$primeros = @{}
foreach ($c in (git rev-list --first-parent origin/develop)) { $primeros[$c] = $true }

function Test-Mergeada([string]$sha) {
  if ($primeros.ContainsKey($sha)) { return $false }
  git merge-base --is-ancestor $sha origin/develop 2>$null
  return ($LASTEXITCODE -eq 0)
}

function Test-Protegida([string]$rama) {
  return ($protegidas -contains $rama) -or ($conPr -contains $rama)
}

# Worktrees (el primero de la lista es la carpeta principal).
$worktrees = @()
$actual = $null
foreach ($l in (git worktree list --porcelain)) {
  if ($l -like 'worktree *') { $actual = @{ Ruta = ($l.Substring(9) -replace '/', '\'); Rama = $null; Sha = $null }; $worktrees += $actual }
  elseif ($l -like 'HEAD *') { $actual.Sha = $l.Substring(5) }
  elseif ($l -like 'branch refs/heads/*') { $actual.Rama = $l.Substring(18) }
}
$worktrees = @($worktrees | Where-Object { $_.Ruta.TrimEnd('\') -ine $principal.TrimEnd('\') })

$wtMergeados = @()
$wtAbiertos = @()
foreach ($w in $worktrees) {
  if ($w.Rama -and -not (Test-Protegida $w.Rama) -and (Test-Mergeada $w.Sha)) { $wtMergeados += $w } else { $wtAbiertos += $w }
}
$ramasEnWt = @($worktrees | Where-Object { $_.Rama } | ForEach-Object { $_.Rama })

$localMergeadas = @()
foreach ($l in (git for-each-ref refs/heads --format='%(refname:short) %(objectname)')) {
  $rama, $sha = $l -split ' '
  if ((Test-Protegida $rama) -or ($ramasEnWt -contains $rama)) { continue }
  if (Test-Mergeada $sha) { $localMergeadas += $rama }
}

$remotaMergeadas = @()
$remotaViejas = @()
$limite = [DateTimeOffset]::UtcNow.AddDays(-$Dias).ToUnixTimeSeconds()
foreach ($l in (git for-each-ref refs/remotes/origin --format='%(refname:short) %(objectname) %(committerdate:unix)')) {
  $ref, $sha, $fecha = $l -split ' '
  $rama = $ref -replace '^origin/', ''
  if ($ref -eq 'origin' -or (Test-Protegida $rama)) { continue }
  if (Test-Mergeada $sha) { $remotaMergeadas += $rama }
  elseif ([long]$fecha -lt $limite) { $remotaViejas += $rama }
}

$rutasWt = @($worktrees | ForEach-Object { $_.Ruta.TrimEnd('\').ToLower() })
$huerfanas = @(Get-ChildItem -Directory -Path (Split-Path $principal -Parent) -Filter 'SoloKey-*' -ErrorAction SilentlyContinue |
  Where-Object { $rutasWt -notcontains $_.FullName.TrimEnd('\').ToLower() } | ForEach-Object { $_.FullName })

function Show([string]$titulo, $items) {
  $items = @($items | Where-Object { $_ })
  Write-Host ("{0}: {1}" -f $titulo, $items.Count)
  foreach ($i in $items) { Write-Host "  $i" }
}

Show 'Worktrees ya mergeados' ($wtMergeados | ForEach-Object { "$($_.Ruta) ($($_.Rama))" })
Show 'Ramas locales ya mergeadas' $localMergeadas
Show 'Ramas de origin ya mergeadas' $remotaMergeadas
Show "Ramas de origin sin merge ni PR de mas de $Dias dias (preguntar al dueno)" $remotaViejas
Show 'Carpetas SoloKey-* que no son worktree (preguntar al dueno)' $huerfanas
Show 'Worktrees abiertos (no se tocan)' ($wtAbiertos | ForEach-Object { if ($_.Rama) { "$($_.Ruta) ($($_.Rama))" } else { "$($_.Ruta) (sin rama)" } })

$hay = $wtMergeados.Count + $localMergeadas.Count + $remotaMergeadas.Count + $remotaViejas.Count + $huerfanas.Count
if (-not $Limpiar) { if ($hay -gt 0) { exit 2 } else { exit 0 } }

$error1 = $false
foreach ($w in $wtMergeados) {
  & (Join-Path $principal 'tool\quitar-worktree.ps1') $w.Ruta
  if ($LASTEXITCODE -ne 0) { $error1 = $true; continue }
  $localMergeadas += $w.Rama
}
foreach ($r in $localMergeadas) {
  git branch -d $r 2>$null | Out-Null
  if ($LASTEXITCODE -ne 0) { git branch -D $r | Out-Null }
  if ($LASTEXITCODE -eq 0) { Write-Host "Rama local borrada: $r" } else { $error1 = $true }
}
# Un solo push para todas: el pre-push salta los que solo borran, pero asi es una conexion.
if ($remotaMergeadas.Count -gt 0) {
  git push -q origin --delete @remotaMergeadas 2>$null
  if ($LASTEXITCODE -eq 0) { foreach ($r in $remotaMergeadas) { Write-Host "Rama de origin borrada: $r" } }
  else { Write-Host "[ERROR] no se pudo borrar en origin: $($remotaMergeadas -join ', ')"; $error1 = $true }
}
if ($error1) { exit 1 }
if (($remotaViejas.Count + $huerfanas.Count) -gt 0) { exit 2 }
exit 0
