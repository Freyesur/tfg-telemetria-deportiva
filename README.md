# TFG – Telemetría ESP32 (v1.0-pec3)

Sistema de monitorización: ESP32 (MAX3010x + MCP9808 + GPS) → MQTT (Mosquitto, auth + ACL) → Telegraf → InfluxDB 2.7 → Grafana 11.

```
tfg-servidor/
├── docker-compose.yml          # stack completo (proyecto "tfg")
├── .env.example                # plantilla de credenciales (copiar a .env)
├── setup.ps1                   # crea passwd de Mosquitto y arranca el stack
├── backend/
│   ├── mosquitto/config/       # mosquitto.conf, acl (passwd lo genera setup.ps1)
│   ├── telegraf/telegraf.conf  # mqtt_consumer -> influxdb_v2, flush 1 s
│   └── grafana/
│       ├── provisioning/       # datasource InfluxDB (uid influxdb-tfg) y carpeta de dashboards
│       └── dashboards/         # telemetria.json
├── firmware/telemetria_esp32/  # .ino + secrets.h.example
├── queries/                    # consultas Flux de métricas y alertas
├── tools/sim_karvonen.py       # simulador de perfiles de FC (topic tfg/sim/telemetria)
└── docs/                       # topología
```

## Puesta en marcha (Windows + Docker Desktop)

1. Copiar `.env.example` a `.env` y rellenar las contraseñas (InfluxDB: mínimo 8 caracteres; token: cadena larga sin espacios).
2. Ejecutar en la carpeta del proyecto:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\setup.ps1
   ```
3. Copiar `firmware/telemetria_esp32/secrets.h.example` a `secrets.h`, poner SSID/clave del hotspot, la IP del portátil y `MQTT_PASS` = `MQTT_ESP32_PASS`. Flashear.
4. Grafana: http://localhost:3000 (admin / `GRAFANA_ADMIN_PASSWORD`). Dashboard "TFG - Telemetría ESP32".

Usuarios MQTT (ver `acl`): `esp32` publica en `tfg/+/telemetria`, `telegraf` solo lee, `simulador` publica solo en `tfg/sim/telemetria`.

Puerto 1883 abierto en el firewall de Windows (perfil Privado), en PowerShell como administrador:
```powershell
New-NetFirewallRule -DisplayName "Mosquitto 1883" -Direction Inbound -Protocol TCP -LocalPort 1883 -Action Allow -Profile Private
```

## Ficheros que no se suben
`.env`, `secrets.h`, `backend/mosquitto/config/passwd` (ver `.gitignore`).
