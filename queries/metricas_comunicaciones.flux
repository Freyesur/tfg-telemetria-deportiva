// Métricas de comunicaciones por arranque (boot) y modo de ahorro Wi-Fi (ps) del ESP32.
// Es la consulta de las tablas de comunicaciones del capítulo 4 de la memoria.
// Grafana / Data Explorer: usa el rango de tiempo seleccionado.
// PowerShell: .\consulta.ps1 queries\metricas_comunicaciones.flux -Inicio <inicio> -Fin <fin>
//
// esperados = seq_max - seq_min + 1 ; perdidos = esperados - paquetes
// frec_hz   = (paquetes - 1) / duracion_s
// latencia  = _time (recepción en Telegraf) - ts_esp (hora NTP del ESP32), en ms
// Agrupar por boot evita pérdidas negativas cuando el ESP32 se reinicia y seq vuelve a 1.

bucket = "telemetria"            // ADAPTAR
medida = "mqtt_consumer"         // ADAPTAR
topico = "tfg/esp32/telemetria"  // ADAPTAR

from(bucket: bucket)
  |> range(start: v.timeRangeStart, stop: v.timeRangeStop)
  |> filter(fn: (r) => r._measurement == medida and r.topic == topico)
  |> filter(fn: (r) => r._field == "seq" or r._field == "boot" or r._field == "ps" or r._field == "ts_esp" or r._field == "rst")
  |> pivot(rowKey: ["_time"], columnKey: ["_field"], valueColumn: "_value")
  |> filter(fn: (r) => exists r.seq and exists r.boot and exists r.ts_esp and exists r.rst)
  |> map(fn: (r) => ({
      _time: r._time,
      boot: string(v: int(v: r.boot)),
      ps: if exists r.ps then string(v: int(v: r.ps)) else "-",
      seq: int(v: r.seq),
      rst: int(v: r.rst),
      lat_ms: float(v: int(v: r._time)) / 1000000.0 - float(v: r.ts_esp)
  }))
  |> group(columns: ["boot", "ps"])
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
      ps: r.ps,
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
  |> sort(columns: ["boot", "ps"])
