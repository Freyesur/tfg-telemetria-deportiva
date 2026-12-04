# setup.ps1 - Crea el fichero passwd de Mosquitto a partir de .env y arranca el stack.
# Uso (desde la raíz del repositorio): powershell -ExecutionPolicy Bypass -File .\setup.ps1
# Se puede volver a ejecutar si cambian las contraseñas MQTT (regenera passwd y reinicia).
# Continue: en PowerShell 5.1 los mensajes de progreso de docker (stderr) no deben abortar el script.
# Los errores reales se detectan con $LASTEXITCODE.
$ErrorActionPreference = "Continue"
Set-Location $PSScriptRoot

if (-not (Test-Path ".env" -PathType Leaf)) { throw "Falta el fichero .env en $PSScriptRoot" }

# --- Leer .env ---
$cfg = @{}
Get-Content ".env" | ForEach-Object {
    $l = $_.Trim()
    if ($l -and -not $l.StartsWith("#") -and $l.Contains("=")) {
        $k, $v = $l.Split("=", 2)
        $cfg[$k.Trim()] = $v.Trim()
    }
}
$faltan = @($cfg.GetEnumerator() | Where-Object { $_.Value -eq "" -or $_.Value -like "CAMBIA*" } | ForEach-Object { $_.Key })
if ($faltan.Count -gt 0) { throw "Rellena estos valores en .env: $($faltan -join ', ')" }
if ($cfg["INFLUX_ADMIN_PASSWORD"].Length -lt 8) { throw "INFLUX_ADMIN_PASSWORD debe tener al menos 8 caracteres" }

# --- Comprobar Docker ---
docker info 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Docker no responde. Abre Docker Desktop y espera a que arranque." }

# --- Limpiar carpetas creadas por error por Docker en lugar de ficheros ---
foreach ($p in @("backend\mosquitto\config\passwd", "backend\mosquitto\config\mosquitto.conf", "backend\mosquitto\config\acl", "backend\telegraf\telegraf.conf")) {
    if (Test-Path $p -PathType Container) {
        Write-Host "Eliminando carpeta erronea: $p"
        Remove-Item $p -Recurse -Force
    }
}
foreach ($f in @("backend\mosquitto\config\mosquitto.conf", "backend\mosquitto\config\acl", "backend\telegraf\telegraf.conf")) {
    if (-not (Test-Path $f -PathType Leaf)) { throw "Falta el fichero $f" }
}

# --- Crear passwd de Mosquitto ---
docker compose stop mosquitto 2>&1 | Out-Null
$conf = (Resolve-Path "backend\mosquitto\config").Path
if (Test-Path "backend\mosquitto\config\passwd") { Remove-Item "backend\mosquitto\config\passwd" -Force }

$usuarios = [ordered]@{
    "esp32"     = $cfg["MQTT_ESP32_PASS"]
    "telegraf"  = $cfg["MQTT_TELEGRAF_PASS"]
    "simulador" = $cfg["MQTT_SIM_PASS"]
}
$primero = $true
foreach ($u in $usuarios.Keys) {
    if ($primero) {
        docker run --rm -v "${conf}:/mosquitto/config" eclipse-mosquitto:2.0 mosquitto_passwd -c -b /mosquitto/config/passwd $u $usuarios[$u]
        $primero = $false
    } else {
        docker run --rm -v "${conf}:/mosquitto/config" eclipse-mosquitto:2.0 mosquitto_passwd -b /mosquitto/config/passwd $u $usuarios[$u]
    }
    if ($LASTEXITCODE -ne 0) { throw "Error creando el usuario MQTT $u" }
    Write-Host "Usuario MQTT creado: $u"
}

# --- Arrancar ---
docker compose up -d
if ($LASTEXITCODE -ne 0) { throw "docker compose up ha fallado" }
docker compose restart mosquitto 2>&1 | Out-Null

Write-Host "`nEsperando 20 s a que arranquen los servicios..."
Start-Sleep -Seconds 20
docker compose ps

Write-Host "`nIPs IPv4 de este equipo (usa la del adaptador Wi-Fi como MQTT_SERVER en secrets.h):"
Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
    Format-Table InterfaceAlias, IPAddress -AutoSize

Write-Host "Grafana:  http://localhost:3000  (usuario admin)"
Write-Host "InfluxDB: http://localhost:8086  (usuario $($cfg['INFLUX_ADMIN_USER']))"
Write-Host "Logs:     docker compose logs telegraf --tail 30"
