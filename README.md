# Telemetría deportiva con ESP32 (TFG, UOC)

Prototipo de bajo coste para monitorizar frecuencia cardíaca, temperatura superficial y posición GPS
durante la actividad física. Trabajo de Fin de Grado de Ingeniería Informática (UOC), versión
`v1.0-pec3`.

```
ESP32 (MAX30102 + MCP9808 + GPS NEO-6M)
   │  MQTT, JSON a 1 Hz
   ▼
Mosquitto (usuario/contraseña + ACL) → Telegraf → InfluxDB 2.7 → Grafana 11 (panel y alertas)
```

El ESP32 y el portátil que ejecuta el backend se conectan al hotspot del teléfono móvil; la
telemetría no sale de esa red local. Los datos móviles solo se usan para la sincronización NTP
(`docs/topologia.png`).

> Prototipo académico sin finalidad clínica. Las alertas de esfuerzo usan un perfil sintético
> (edad 30, FC de reposo 60 lpm) y no deben usarse para tomar decisiones de salud.

## Estructura

```
├── docker-compose.yml            # stack completo (Mosquitto, InfluxDB, Telegraf, Grafana)
├── .env.example                  # plantilla de credenciales (copiar a .env)
├── setup.ps1                     # genera el passwd de Mosquitto y arranca el stack
├── consulta.ps1                  # ejecuta una consulta de queries/ contra InfluxDB
├── backend/
│   ├── mosquitto/config/         # mosquitto.conf y acl (passwd lo genera setup.ps1)
│   ├── telegraf/telegraf.conf    # mqtt_consumer -> influxdb_v2, flush 1 s
│   └── grafana/
│       ├── provisioning/         # datasource InfluxDB y carga del dashboard
│       ├── dashboards/           # telemetria.json
│       └── alertas/alertas.yaml  # reglas de alerta exportadas de Grafana
├── firmware/
│   ├── telemetria_esp32/         # firmware v1.0.1 + secrets.h.example
│   └── pruebas/                  # sketches de prueba individual de cada sensor
├── queries/                      # consultas Flux de métricas y reglas de alerta
├── tools/sim_karvonen.py         # simulador de FC sintética (topic tfg/sim/telemetria)
└── docs/                         # topología y protocolo de pruebas
```

## Hardware

| Componente | Conexión |
|---|---|
| ESP32 DevKit | — |
| MAX30102 (FC, I2C 0x57) | SDA 23, SCL 22 |
| MCP9808 (temperatura, I2C 0x18) | SDA 23, SCL 22 |
| GY-NEO6MV2 (GPS, UART) | RX2 16 ← TX GPS, TX2 17 → RX GPS |
| LiPo 3,7 V 1800 mAh | conector JST de la placa |

## Puesta en marcha (Windows + Docker Desktop)

1. Copiar `.env.example` a `.env` y rellenar las contraseñas (InfluxDB: mínimo 8 caracteres; token: cadena larga sin espacios).
2. En la carpeta del proyecto:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\setup.ps1
   ```
3. Abrir el puerto 1883 en el firewall (perfil Privado), en PowerShell como administrador:
   ```powershell
   New-NetFirewallRule -DisplayName "Mosquitto 1883" -Direction Inbound -Protocol TCP -LocalPort 1883 -Action Allow -Profile Private
   ```
4. Firmware: copiar `firmware/telemetria_esp32/secrets.h.example` a `secrets.h`, poner SSID y clave del hotspot, la IP del portátil y `MQTT_PASS` = `MQTT_ESP32_PASS` del `.env`. Compilar y flashear con el IDE de Arduino (librerías: SparkFun MAX3010x, Adafruit MCP9808, TinyGPSPlus, PubSubClient).
5. Grafana: http://localhost:3000 (usuario `admin`, contraseña `GRAFANA_ADMIN_PASSWORD`). Dashboard "TFG - Telemetría ESP32".
6. Alertas: en una instalación nueva, copiar `backend/grafana/alertas/alertas.yaml` a `backend/grafana/provisioning/alerting/` antes del primer arranque (ver el `LEEME.txt` de esa carpeta).

Usuarios MQTT (`backend/mosquitto/config/acl`): `esp32` publica en `tfg/+/telemetria`, `telegraf` solo lee y `simulador` solo publica en `tfg/sim/telemetria`.

## Mensaje MQTT

```json
{"seq":1234,"boot":40369,"contact":1,"rst":0,"ps":0,"ts_esp":1796337253054,"bpm":92,"temp":33.06,"lat":0.000000,"lon":0.000000,"fix_age":120}
```

`seq` contador por arranque, `boot` identificador de arranque, `contact` contacto del sensor, `rst` reinicios del MAX30102, `ps` ahorro de energía del Wi-Fi, `ts_esp` hora NTP del ESP32 (ms). Los campos opcionales solo se envían si hay dato: `ts_esp` con NTP sincronizado, `bpm` con contacto y media disponible, `temp` con lectura válida y `lat`/`lon`/`fix_age` con fix de menos de 3 s.

## Pruebas y simulador

- Sensores por separado: `firmware/pruebas/` (ver su `LEEME.md`).
- Alertas de esfuerzo con datos sintéticos:
  ```powershell
  py -m pip install paho-mqtt
  py tools/sim_karvonen.py --host 127.0.0.1 --user simulador --password <MQTT_SIM_PASS> --escenario elevado
  ```
  Escenarios: `elevado`, `breve`, `maximo`, `oscilante`. Las horas de cada fase se guardan en `sim_fases.csv` (no se sube).
- Métricas de comunicaciones: `.\consulta.ps1 queries\resumen_por_boot.flux -Inicio -1h`.

## Ficheros que no se suben

`.env`, `firmware/telemetria_esp32/secrets.h`, `backend/mosquitto/config/passwd` y cualquier CSV exportado (pueden contener credenciales o coordenadas). Ver `.gitignore`.

## Licencia

MIT (ver `LICENSE`).
