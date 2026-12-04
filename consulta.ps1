# consulta.ps1 - Ejecuta una consulta Flux de queries/ en InfluxDB y muestra el resultado en texto.
# Sustituye v.timeRangeStart / v.timeRangeStop (variables de Grafana) por el intervalo indicado.
#
# Ejemplos:
#   .\consulta.ps1 queries\resumen_por_boot.flux
#   .\consulta.ps1 queries\huecos_secuencia.flux -Inicio 2026-11-28T10:00:00+01:00 -Fin 2026-11-28T10:35:00+01:00
#   .\consulta.ps1 queries\disponibilidad.flux -Inicio -45m
# Para guardar la salida:  .\consulta.ps1 ... | Tee-Object -Append resultados.txt
param(
    [Parameter(Mandatory = $true)][string]$Fichero,
    [string]$Inicio = "-1h",
    [string]$Fin = "now()"
)
$ErrorActionPreference = "Continue"
Set-Location $PSScriptRoot
if (-not (Test-Path $Fichero)) { throw "No existe $Fichero" }

$q = Get-Content $Fichero -Raw
$q = $q -replace 'v\.timeRangeStart', $Inicio -replace 'v\.timeRangeStop', $Fin

$tmp = Join-Path $env:TEMP "consulta_tfg.flux"
[System.IO.File]::WriteAllText($tmp, $q)   # UTF-8 sin BOM
docker cp $tmp tfg_influxdb:/tmp/consulta.flux | Out-Null
Write-Host "== $Fichero  [$Inicio -> $Fin] =="
docker exec tfg_influxdb influx query -f /tmp/consulta.flux
