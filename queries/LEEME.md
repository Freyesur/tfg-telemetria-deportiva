# Consultas Flux

Todas las consultas empiezan con tres variables marcadas `ADAPTAR`:
`bucket`, `medida` (measurement que crea Telegraf; con `mqtt_consumer` por defecto) y `topico` (topic del ESP32).
Se asume que Telegraf guarda `seq`, `boot`, `ts_esp`, `bpm`, etc. como campos numéricos (float) y añade la etiqueta `topic`
(comportamiento por defecto de `mqtt_consumer`). Si `boot`/`ps` son etiquetas (`tag_keys`), las consultas siguen funcionando.

| Fichero | Uso |
|---|---|
| `metricas_comunicaciones.flux` | Coloca aquí TU consulta actual (generados, recibidos, pérdidas, Hz, latencia media, resets_max por boot/ps) |
| `huecos_secuencia.flux` | Lista cada hueco de secuencia o de tiempo (> 1,5 s): pérdidas y duración por corte |
| `latencia_percentiles.flux` | Media, p50, p95, mín. y máx. de latencia (ms) |
| `disponibilidad.flux` | Número de mensajes con `seq`, `bpm`, `lat`, y suma de `contact` |
| `alerta_no_data.flux` | Regla técnica: mensajes del ESP32 en los últimos 30 s (siempre devuelve una fila) |
| `alerta_esfuerzo_elevado.flux` | Regla Karvonen 90 % (perfil sintético), ventana 30 s |
| `alerta_esfuerzo_maximo.flux` | Regla FCmáx Tanaka (perfil sintético), ventana 10 s |

Definición de latencia: `_time` (hora del servidor al recibir el mensaje en Telegraf) − `ts_esp` (hora NTP del ESP32 al generarlo).
Requiere que no haya `json_time_key` en `telegraf.conf` y que ambos relojes estén sincronizados por NTP.
