// Prueba 2: MCP9808 (librería Adafruit MCP9808).
// Lee la temperatura cada segundo con la misma resolución que el firmware (modo 3: 0,0625 °C, ~250 ms).
// Útil para ver la constante de tiempo: anotar ambiente, colocar sobre la piel y medir cuánto tarda en estabilizarse.
#include <Wire.h>
#include "Adafruit_MCP9808.h"

Adafruit_MCP9808 sensor;

void setup() {
  Serial.begin(115200);
  Wire.begin(23, 22);
  if (!sensor.begin(0x18)) {
    Serial.println("MCP9808 no encontrado en 0x18. Revisa cableado.");
    while (true) delay(1000);
  }
  sensor.setResolution(3);
  sensor.wake();
  Serial.println("s,temp_C");
}

void loop() {
  static unsigned long t0 = millis();
  float t = sensor.readTempC();
  Serial.printf("%.0f,%.4f\n", (millis() - t0) / 1000.0, t);
  delay(1000);
}
