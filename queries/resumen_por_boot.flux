// Resumen de comunicaciones por arranque (boot) del ESP32.
// Uso desde PowerShell (salida en texto, se puede copiar y pegar):
//   docker cp queries\resumen_por_boot.flux tfg_influxdb:/tmp/q.flux
//   docker exec tfg_influxdb influx query -f /tmp/q.flux
// frec_hz = (paquetes - 1) / duracion_s ; latencia = _time (Telegraf) - ts_esp (NTP del ESP32)

inicio = -7d

from(bucket: "telemetria")
  |> range(start: inicio)
  |> filter(fn: (r) => r._measurement == "mqtt_consumer" and r.topic == "tfg/esp32/telemetria")
  |> filter(fn: (r) => r._field == "seq" or r._field == "boot" or r._field == "ts_esp" or r._field == "rst")
  |> pivot(rowKey: ["_time"], columnKey: ["_field"], valueColumn: "_value")
  |> filter(fn: (r) => exists r.seq and exists r.boot and exists r.ts_esp and exists r.rst)
  |> map(fn: (r) => ({
      _time: r._time,
      boot: string(v: int(v: r.boot)),
      seq: int(v: r.seq),
      rst: int(v: r.rst),
      lat_ms: float(v: int(v: r._time)) / 1000000.0 - r.ts_esp
  }))
  |> group(columns: ["boot"])
  |> sort(columns: ["_time"])
  |> reduce(
      identity: {paquetes: 0, seq_min: 2147483647, seq_max: -1, t_ini: 0, t_fin: 0, lat_sum: 0.0, lat_min: 1000000000.0, lat_max: -1000000000.0, rst_max: 0},
      fn: (r, accumulator) => ({
          paquetes: accumulator.paquetes + 1,
          seq_min: if r.seq < accumulator.seq_min then r.seq else accumulator.seq_min,
          seq_max: if r.seq > accumulator.seq_max then r.seq else accumulator.seq_max,
          t_ini: if accumulator.t_ini == 0 then int(v: r._time) else accumulator.t_ini,
          t_fin: int(v: r._time),
          lat_sum: accumulator.lat_sum + r.lat_ms,
          lat_min: if r.lat_ms < accumulator.lat_min then r.lat_ms else accumulator.lat_min,
          lat_max: if r.lat_ms > accumulator.lat_max then r.lat_ms else accumulator.lat_max,
          rst_max: if r.rst > accumulator.rst_max then r.rst else accumulator.rst_max
      })
  )
  |> map(fn: (r) => ({r with
      esperados: r.seq_max - r.seq_min + 1,
      duracion_s: float(v: r.t_fin - r.t_ini) / 1000000000.0,
      lat_media_ms: r.lat_sum / float(v: r.paquetes)
  }))
  |> map(fn: (r) => ({
      boot: r.boot,
      paquetes: r.paquetes,
      esperados: r.esperados,
      perdidos: r.esperados - r.paquetes,
      perdida_pct: float(v: r.esperados - r.paquetes) * 100.0 / float(v: r.esperados),
      duracion_s: r.duracion_s,
      frec_hz: if r.duracion_s > 0.0 then float(v: r.paquetes - 1) / r.duracion_s else 0.0,
      lat_media_ms: r.lat_media_ms,
      lat_min_ms: r.lat_min,
      lat_max_ms: r.lat_max,
      rst_max: r.rst_max
  }))
  |> group()
