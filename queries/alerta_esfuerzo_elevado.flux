// Alerta de esfuerzo elevado (Karvonen 90 %), perfil SINTÉTICO: edad 30, FCreposo 60.
// FCmax (Tanaka) = 208 - 0,7*30 = 187 ; umbral = 60 + 0,9*(187-60) = 174,3 lpm.
// "30 s consecutivos" = mínimo de la ventana de 30 s > umbral y al menos 25 muestras.
// Devuelve 1 si se cumple, 0 si no. Grafana: B = Reduce(A, Last); C = Threshold(B > 0.5).
// No data -> Normal (la ausencia de datos la cubre la alerta técnica).
// No filtra por topic para que también la disparen los datos sintéticos (tfg/sim/telemetria).

bucket = "telemetria"      // ADAPTAR
medida = "mqtt_consumer"   // ADAPTAR
umbral = 174.3
ventana = -30s
min_muestras = 25

from(bucket: bucket)
  |> range(start: ventana)
  |> filter(fn: (r) => r._measurement == medida and r._field == "bpm")
  |> map(fn: (r) => ({r with _value: float(v: r._value)}))
  |> group(columns: ["topic"])
  |> reduce(
      identity: {n: 0, minimo: 1000.0},
      fn: (r, accumulator) => ({
          n: accumulator.n + 1,
          minimo: if r._value < accumulator.minimo then r._value else accumulator.minimo
      })
  )
  |> map(fn: (r) => ({r with _value: if r.n >= min_muestras and r.minimo > umbral then 1 else 0}))
  |> keep(columns: ["topic", "_value"])   // una sola columna numérica: Grafana la trata como número por topic
