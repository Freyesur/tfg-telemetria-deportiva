// Alerta técnica (OE4/RF4): número de mensajes del ESP32 en los últimos 30 s.
// Siempre devuelve una fila (0 si no hay datos), así la regla salta por condición normal.
// En Grafana: B = Reduce(A, Last); C = Threshold(B < 1). Evaluación cada 10 s, pending 0 s.

import "array"

bucket = "telemetria"            // ADAPTAR
medida = "mqtt_consumer"         // ADAPTAR
topico = "tfg/esp32/telemetria"  // ADAPTAR

datos = from(bucket: bucket)
  |> range(start: -30s)
  |> filter(fn: (r) => r._measurement == medida and r.topic == topico and r._field == "seq")
  |> group()
  |> count()
  |> keep(columns: ["_value"])

cero = array.from(rows: [{_value: 0}])

union(tables: [datos, cero])
  |> group()
  |> sum()
