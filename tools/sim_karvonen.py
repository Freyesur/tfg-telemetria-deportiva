#!/usr/bin/env python3
"""
Inyector de telemetría SINTÉTICA para validar las alertas de esfuerzo (OE4 / RF4).

Perfil ficticio (no corresponde a ninguna persona):
  edad = 30 años, FC de reposo = 60 lpm
  FCmáx (Tanaka)      = 208 - 0,7 * 30           = 187 lpm
  Umbral Karvonen 90 % = 60 + 0,9 * (187 - 60)   = 174,3 lpm

Publica a 1 Hz en un topic distinto al del ESP32 (por defecto tfg/sim/telemetria) con boot = 0,
con el mismo esquema JSON que el firmware. Imprime la hora UTC de cada cambio de fase para
calcular el tiempo de detección de cada alerta (hora Firing en Grafana - inicio de la fase).

Uso:
  pip install paho-mqtt
  python sim_karvonen.py --host 127.0.0.1 --user simulador --password XXXX --escenario elevado
  (también puede leer MQTT_USER / MQTT_PASS del entorno)
"""
import argparse
import csv
import json
import os
import sys
import time
from datetime import datetime, timezone

import paho.mqtt.client as mqtt

EDAD, FC_REPOSO = 30, 60
FC_MAX = 208 - 0.7 * EDAD
UMBRAL_90 = FC_REPOSO + 0.9 * (FC_MAX - FC_REPOSO)

# (duración en s, FC en lpm | "osc")
ESCENARIOS = {
    "elevado":   [(20, 120), (45, 180), (20, 110)],  # esperado: esfuerzo elevado SÍ, máximo NO
    "breve":     [(20, 120), (20, 180), (20, 110)],  # esperado: ninguna (< 30 s sobre umbral)
    "maximo":    [(20, 120), (20, 195), (20, 110)],  # esperado: máximo SÍ, elevado NO
    "oscilante": [(60, "osc")],                       # esperado: ninguna (172/177 alterno)
}


def utc_now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def crear_cliente(client_id):
    try:  # paho-mqtt >= 2.0
        return mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=client_id)
    except AttributeError:  # paho-mqtt 1.x
        return mqtt.Client(client_id=client_id)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=1883)
    ap.add_argument("--user", default=os.environ.get("MQTT_USER", "simulador"))
    ap.add_argument("--password", default=os.environ.get("MQTT_PASS"))
    ap.add_argument("--topic", default="tfg/sim/telemetria")
    ap.add_argument("--escenario", choices=ESCENARIOS.keys(), required=True)
    ap.add_argument("--log", default="sim_fases.csv", help="CSV donde se anotan los cambios de fase")
    a = ap.parse_args()

    print(f"Perfil sintético: FCmáx = {FC_MAX:.1f} lpm, umbral 90 % = {UMBRAL_90:.1f} lpm")

    c = crear_cliente(f"sim-karvonen-{int(time.time()) % 10000}")
    if a.user:
        c.username_pw_set(a.user, a.password)
    c.connect(a.host, a.port, keepalive=30)
    c.loop_start()
    time.sleep(1)

    nuevo = not os.path.exists(a.log)
    with open(a.log, "a", newline="") as f:
        w = csv.writer(f)
        if nuevo:
            w.writerow(["escenario", "fase", "bpm", "duracion_s", "inicio_utc"])

        seq = 0
        siguiente = time.monotonic()
        for i, (dur, bpm) in enumerate(ESCENARIOS[a.escenario], start=1):
            inicio = utc_now()
            w.writerow([a.escenario, i, bpm, dur, inicio]); f.flush()
            print(f"[{inicio}] Fase {i}: {bpm} lpm durante {dur} s")
            for k in range(dur):
                seq += 1
                valor = (172 if k % 2 == 0 else 177) if bpm == "osc" else bpm
                carga = {
                    "seq": seq, "boot": 0, "contact": 1, "rst": 0, "ps": 0,
                    "ts_esp": int(time.time() * 1000), "bpm": valor, "temp": 33.0,
                }
                c.publish(a.topic, json.dumps(carga, separators=(",", ":")), qos=0)
                siguiente += 1.0  # cadencia sin deriva, igual que el firmware
                time.sleep(max(0.0, siguiente - time.monotonic()))

        fin = utc_now()
        w.writerow([a.escenario, "fin", "", "", fin])
        print(f"[{fin}] Fin del escenario '{a.escenario}' ({seq} mensajes)")

    c.loop_stop()
    c.disconnect()


if __name__ == "__main__":
    sys.exit(main())
