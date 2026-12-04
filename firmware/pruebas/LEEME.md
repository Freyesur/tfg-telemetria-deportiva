# Pruebas individuales de sensores

Programas mínimos para comprobar cada módulo por separado con los mismos pines y la misma
configuración que el firmware `telemetria_esp32` (ESP32, I2C en SDA 23 / SCL 22, GPS en Serial2 16/17).
Monitor serie a 115200 baudios. Cada carpeta se abre como un sketch independiente en el IDE de Arduino.

| Sketch | Librería | Qué comprueba |
|---|---|---|
| `prueba_i2c_scanner` | Wire | Que el bus I2C ve el MCP9808 (0x18) y el MAX30102 (0x57) |
| `prueba_max30102` | SparkFun MAX3010x | Valor IR con y sin contacto (umbral 50000) y FC media de 4 latidos; salida CSV |
| `prueba_mcp9808` | Adafruit MCP9808 | Temperatura cada segundo (resolución 0,0625 °C); salida CSV |
| `prueba_gps` | TinyGPSPlus | Recepción NMEA, checksums, satélites, HDOP, posición y antigüedad del fix |

Orden recomendado: escáner I2C → MCP9808 → MAX30102 → GPS → firmware completo.
La salida CSV puede copiarse del monitor serie o verse en el Serial Plotter.
