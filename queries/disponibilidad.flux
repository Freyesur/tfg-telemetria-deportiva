// Disponibilidad de datos: número de mensajes con cada campo.
// % FC  = count(bpm) / count(seq);  % GPS = count(lat) / count(seq);  % contacto = sum(contact) / count(seq)

bucket = "telemetria"            // ADAPTAR
medida = "mqtt_consumer"         // ADAPTAR
topico = "tfg/esp32/telemetria"  // ADAPTAR

base = from(bucket: bucket)
  |> range(start: v.timeRangeStart, stop: v.timeRangeStop)
  |> filter(fn: (r) => r._measurement == medida and r.topic == topico)

base
  |> filter(fn: (r) => r._field == "seq" or r._field == "bpm" or r._field == "lat")
  |> group(columns: ["_field"])
  |> count()
  |> yield(name: "conteos")

base
  |> filter(fn: (r) => r._field == "contact")
  |> group()
  |> sum()
  |> yield(name: "mensajes_con_contacto")
