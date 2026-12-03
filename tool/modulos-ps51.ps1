# NUC-14: se carga con punto al empezar cada script que use Get-FileHash u otros cmdlets de modulos.
# Lanzado desde Git Bash (o desde pwsh 7), PowerShell 5.1 hereda las rutas de modulos de la 7 y carga su
# Microsoft.PowerShell.Utility, que aqui no sirve ("Get-FileHash not recognized"). En 5.1 se dejan solo las rutas
# de Windows PowerShell. En pwsh 7 no hace nada.
if ($PSVersionTable.PSEdition -eq 'Desktop') {
  $env:PSModulePath = (($env:PSModulePath -split ';') | Where-Object { $_ -match 'WindowsPowerShell' }) -join ';'
}
