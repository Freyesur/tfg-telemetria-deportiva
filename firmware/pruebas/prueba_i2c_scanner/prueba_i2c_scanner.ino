// Prueba 0: escáner I2C. Comprueba cableado y direcciones antes de probar cada sensor.
// Esperado: 0x18 (MCP9808) y 0x57 (MAX30102). Pines iguales que el firmware: SDA 23, SCL 22.
#include <Wire.h>

void setup() {
  Serial.begin(115200);
  Wire.begin(23, 22);
  delay(500);
  Serial.println("\nEscaner I2C (SDA=23, SCL=22)");
}

void loop() {
  int n = 0;
  for (uint8_t dir = 1; dir < 127; dir++) {
    Wire.beginTransmission(dir);
    if (Wire.endTransmission() == 0) {
      Serial.printf("Dispositivo en 0x%02X", dir);
      if (dir == 0x18) Serial.print("  (MCP9808)");
      if (dir == 0x57) Serial.print("  (MAX30102)");
      Serial.println();
      n++;
    }
  }
  Serial.printf("%d dispositivo(s) encontrados\n\n", n);
  delay(3000);
}
