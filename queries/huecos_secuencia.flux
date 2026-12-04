// Huecos de secuencia y de tiempo por arranque (boot).
// Cada fila devuelta es un hueco: tras un corte de red, perdidos = Δseq - 1,
// hueco_ms = tiempo entre el último mensaje antes del corte y el primero después.
// Δseq = 0 indicaría duplicado; Δseq < 0, desorden.
// Nota: se descartan las dos primeras filas de cada boot (efecto de elapsed() y difference()).

bucket = "telemetria"            // ADAPTAR
medida = "mqtt_consumer"         // ADAPTAR
topico = "tfg/esp32/telemetria"  // ADAPTAR

from(bucket: bucket)
  |> range(start: v.timeRangeStart, stop: v.timeRangeStop)
  |> filter(fn: (r) => r._measurement == medida and r.topic == topico)
  |> filter(fn: (r) => r._field == "seq" or r._field == "boot")
  |> pivot(rowKey: ["_time"], columnKey: ["_field"], valueColumn: "_value")
  |> map(fn: (r) => ({r with seq: float(v: r.seq), seq_actual: float(v: r.seq)}))
  |> group(columns: ["boot"])
  |> sort(columns: ["_time"])
  |> elapsed(unit: 1ms)
  |> difference(columns: ["seq"])
  |> filter(fn: (r) => r.seq != 1.0 or r.elapsed > 1500)
  |> map(fn: (r) => ({
      _time: r._time,
      boot: r.boot,
      seq_reanudacion: r.seq_actual,
      delta_seq: r.seq,
      perdidos: r.seq - 1.0,
      hueco_ms: r.elapsed,
      tics_no_generados: float(v: r.elapsed) / 1000.0 - r.seq
  }))
