// Latencia de entrega al servidor en ms: _time (recepción en Telegraf) - ts_esp (NTP del ESP32).
// Ajusta el rango temporal en el selector para separar línea base y ventanas post-corte.
// Un mínimo negativo delata desfase entre relojes.

bucket = "telemetria"            // ADAPTAR
medida = "mqtt_consumer"         // ADAPTAR
topico = "tfg/esp32/telemetria"  // ADAPTAR

lat = from(bucket: bucket)
  |> range(start: v.timeRangeStart, stop: v.timeRangeStop)
  |> filter(fn: (r) => r._measurement == medida and r.topic == topico)
  |> filter(fn: (r) => r._field == "ts_esp")
  |> map(fn: (r) => ({r with _value: float(v: int(v: r._time)) / 1000000.0 - float(v: r._value)}))
  |> group()

lat |> count()                                               |> yield(name: "n")
lat |> mean()                                                |> yield(name: "media_ms")
lat |> quantile(q: 0.5,  method: "exact_selector")           |> yield(name: "p50_ms")
lat |> quantile(q: 0.95, method: "exact_selector")           |> yield(name: "p95_ms")
lat |> min()                                                 |> yield(name: "min_ms")
lat |> max()                                                 |> yield(name: "max_ms")
