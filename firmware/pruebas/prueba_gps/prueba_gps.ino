// Prueba 3: GPS GY-NEO6MV2 (librería TinyGPSPlus) por Serial2 a 9600 baudios.
// Pines iguales que el firmware: RX2 = 16 (al TX del GPS), TX2 = 17 (al RX del GPS).
// Cada segundo: caracteres recibidos, frases con checksum correcto/erróneo, satélites, HDOP,
// posición y antigüedad del fix. Con MOSTRAR_NMEA = true se ven las frases en bruto.
#include <TinyGPSPlus.h>

#define RXD2 16
#define TXD2 17
const bool MOSTRAR_NMEA = false;

TinyGPSPlus gps;
unsigned long ultima = 0;

void setup() {
  Serial.begin(115200);
  Serial2.setRxBufferSize(1024);
  Serial2.begin(9600, SERIAL_8N1, RXD2, TXD2);
  Serial.println("Prueba GPS. El primer fix en frio puede tardar varios minutos al aire libre.");
}

void loop() {
  while (Serial2.available() > 0) {
    char c = Serial2.read();
    if (MOSTRAR_NMEA) Serial.write(c);
    gps.encode(c);
  }

  if (millis() - ultima >= 1000) {
    ultima = millis();
    Serial.printf("chars=%lu ok=%lu err=%lu sats=%d hdop=%.1f ",
                  gps.charsProcessed(), gps.passedChecksum(), gps.failedChecksum(),
                  gps.satellites.isValid() ? (int)gps.satellites.value() : -1,
                  gps.hdop.isValid() ? gps.hdop.hdop() : -1.0);
    if (gps.location.isValid()) {
      Serial.printf("lat=%.6f lon=%.6f edad=%lu ms\n",
                    gps.location.lat(), gps.location.lng(), gps.location.age());
    } else {
      Serial.println("sin fix");
    }
    if (millis() > 5000 && gps.charsProcessed() < 10) {
      Serial.println("  -> No llegan datos: revisa TX del GPS -> pin 16 y alimentación.");
    }
  }
}
