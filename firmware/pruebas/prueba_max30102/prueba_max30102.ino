// Prueba 1: MAX30102 (librería SparkFun MAX3010x).
// Muestra el valor IR, si hay contacto (umbral 50000, igual que el firmware) y la FC
// media de 4 latidos. Sirve para medir el IR con y sin contacto (Sección 4.5).
// Misma configuración de LED que el firmware: setup() por defecto, rojo a 0x0A, verde apagado.
#include <Wire.h>
#include "MAX30105.h"
#include "heartRate.h"

MAX30105 sensor;
const long UMBRAL_CONTACTO = 50000;
const byte N_MEDIA = 4;
byte latidos[N_MEDIA];
byte pos = 0, cuenta = 0;
unsigned long ultimoLatido = 0, ultimaImpresion = 0;
float bpm = 0;
int bpmMedia = 0;

void setup() {
  Serial.begin(115200);
  Wire.begin(23, 22);
  if (!sensor.begin(Wire, I2C_SPEED_FAST)) {
    Serial.println("MAX30102 no encontrado. Revisa cableado (direccion 0x57).");
    while (true) delay(1000);
  }
  sensor.setup();
  sensor.setPulseAmplitudeRed(0x0A);
  sensor.setPulseAmplitudeGreen(0);
  Serial.println("ms,IR,contacto,bpm_inst,bpm_media");
}

void loop() {
  long ir = sensor.getIR();
  bool contacto = ir > UMBRAL_CONTACTO;

  if (contacto && checkForBeat(ir)) {
    unsigned long ahora = millis();
    if (ultimoLatido > 0) {
      bpm = 60.0f / ((ahora - ultimoLatido) / 1000.0f);
      if (bpm > 30 && bpm < 230) {
        latidos[pos++] = (byte)bpm;
        pos %= N_MEDIA;
        if (cuenta < N_MEDIA) cuenta++;
        int suma = 0;
        for (byte i = 0; i < cuenta; i++) suma += latidos[i];
        bpmMedia = suma / cuenta;
      }
    }
    ultimoLatido = ahora;
  }
  if (!contacto) { cuenta = 0; pos = 0; ultimoLatido = 0; bpmMedia = 0; bpm = 0; }

  // Una línea cada 200 ms (formato CSV, se puede ver también en el Serial Plotter)
  if (millis() - ultimaImpresion >= 200) {
    ultimaImpresion = millis();
    Serial.printf("%lu,%ld,%d,%.1f,%d\n", millis(), ir, contacto ? 1 : 0, bpm, bpmMedia);
  }
}
