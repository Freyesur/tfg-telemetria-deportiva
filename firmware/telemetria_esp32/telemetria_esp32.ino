#include <WiFi.h>
#include <PubSubClient.h>
#include <Wire.h>
#include <sys/time.h>
#include <stdarg.h>
#include <string.h>
#include <math.h>
#include "MAX30105.h"
#include "heartRate.h"
#include "Adafruit_MCP9808.h"
#include <TinyGPSPlus.h>
#include "secrets.h"

// ==========================================
// 1. CONFIGURACIÓN Y OBJETOS
// ==========================================
WiFiClient espClient;
PubSubClient client(espClient);

MAX30105 particleSensor;
Adafruit_MCP9808 tempsensor = Adafruit_MCP9808();
TinyGPSPlus gps;

#define RXD2 16
#define TXD2 17

// Cambiar a false SOLO para la segunda tanda del test A/B de latencia
const bool WIFI_POWER_SAVE = true;

// Parámetros de sensores y temporización
const byte RATE_SIZE = 4;
const long UMBRAL_CONTACTO = 50000;
const unsigned long INTERVAL_MS = 1000;
const unsigned long MAX_EDAD_FIX_MS = 3000;

// Variables de pulso
unsigned long lastBeat = 0;
float beatsPerMinute = 0.0f;
int beatAvg = 0;
byte rates[RATE_SIZE] = {0};
byte rateSpot = 0;
byte rateCount = 0;

// Temporización y trazabilidad
unsigned long temporizador = 0;
unsigned long seq = 0;
unsigned long resetCount = 0;
uint16_t bootId = 0;
unsigned long lastReconnectAttempt = 0;
unsigned long lastWifiAttempt = 0;
unsigned long lastSensorReset = 0;

// ==========================================
// 2. UTILIDADES (JSON SEGURO Y RECONEXIÓN)
// ==========================================
bool appendFmt(char* buf, size_t size, int& pos, const char* fmt, ...) {
  if (pos < 0 || (size_t)pos >= size) return false;
  va_list args;
  va_start(args, fmt);
  int n = vsnprintf(buf + pos, size - pos, fmt, args);
  va_end(args);
  if (n < 0 || (size_t)(pos + n) >= size) return false;
  pos += n;
  return true;
}

// --- Localización del broker cuando cambia la red del hotspot ---
// Android asigna una subred aleatoria al punto de acceso cada vez que se activa,
// por lo que la IP del servidor de secrets.h deja de ser válida. Si la conexión
// TCP al broker falla varias veces seguidas, se busca el puerto MQTT en la subred
// actual: primero con el mismo último octeto que la IP configurada (Android suele
// conservarlo) y, si no responde, en el resto de la subred (/24).
uint8_t fallosMQTT = 0;

bool puertoMQTTAbierto(const IPAddress& ip) {
  WiFiClient prueba;
  bool ok = prueba.connect(ip, MQTT_PORT, 150);   // tiempo límite en ms
  prueba.stop();
  return ok;
}

bool buscarBroker(IPAddress& encontrado) {
  IPAddress yo = WiFi.localIP();
  IPAddress gw = WiFi.gatewayIP();
  IPAddress configurada;
  configurada.fromString(MQTT_SERVER);

  Serial.println("Buscando broker MQTT en la subred actual...");
  IPAddress candidata(yo[0], yo[1], yo[2], configurada[3]);
  if (!(candidata == yo) && puertoMQTTAbierto(candidata)) {
    encontrado = candidata;
    return true;
  }
  for (int h = 1; h < 255; h++) {
    IPAddress ip(yo[0], yo[1], yo[2], h);
    if (ip == yo || ip == gw || ip == candidata) continue;
    while (Serial2.available() > 0) gps.encode(Serial2.read());  // no perder NMEA
    if (puertoMQTTAbierto(ip)) {
      encontrado = ip;
      return true;
    }
  }
  return false;
}

bool tryReconnectMQTT() {
  if (WiFi.status() != WL_CONNECTED) return false;

  char clientId[32];
  snprintf(clientId, sizeof(clientId), "ESP32-TFG-%04X", (unsigned int)(esp_random() & 0xFFFF));

  if (client.connect(clientId, MQTT_USER, MQTT_PASS)) {
    Serial.println("Conectado al broker MQTT.");
    fallosMQTT = 0;
    return true;
  }

  Serial.print("Fallo MQTT, rc=");
  Serial.println(client.state());

  // Solo se busca si no hay conexión TCP (rc=-2); un rc=5 es un error de credenciales.
  if (client.state() == MQTT_CONNECT_FAILED && ++fallosMQTT >= 3) {
    fallosMQTT = 0;
    IPAddress nueva;
    if (buscarBroker(nueva)) {
      static char nuevaStr[16];
      snprintf(nuevaStr, sizeof(nuevaStr), "%u.%u.%u.%u", nueva[0], nueva[1], nueva[2], nueva[3]);
      client.setServer(nuevaStr, MQTT_PORT);
      Serial.print("Broker encontrado en ");
      Serial.println(nuevaStr);
    } else {
      Serial.println("Broker no encontrado en la subred.");
    }
  }
  return false;
}

// ==========================================
// 3. SETUP
// ==========================================
void setup() {
  Serial.begin(115200);
  Serial2.setRxBufferSize(1024);
  Serial2.begin(9600, SERIAL_8N1, RXD2, TXD2);
  Wire.begin(23, 22);

  Serial.println("Iniciando sistema...");

  WiFi.persistent(false);
  WiFi.setAutoReconnect(true);
  WiFi.begin(WIFI_SSID, WIFI_PASS);

  Serial.print("Conectando a WiFi");
  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
  }
  Serial.print("\nWiFi conectado. IP: ");
  Serial.println(WiFi.localIP());

  WiFi.setSleep(WIFI_POWER_SAVE);

  // Entropía hardware disponible tras activar Wi-Fi
  bootId = (uint16_t)(esp_random() & 0xFFFF);

  // Sincronización NTP en UTC
  configTime(0, 0, "pool.ntp.org", "time.nist.gov");
  Serial.print("Sincronizando reloj NTP");
  unsigned long ntpStart = millis();
  while (time(nullptr) < 1700000000 && (millis() - ntpStart < 10000)) {
    delay(250);
    Serial.print(".");
  }
  Serial.println(time(nullptr) >= 1700000000 ? "\nReloj NTP OK." : "\nAviso: NTP no sincronizado.");

  client.setServer(MQTT_SERVER, MQTT_PORT);
  client.setBufferSize(512);
  client.setSocketTimeout(3);

  if (particleSensor.begin(Wire, I2C_SPEED_FAST)) {
    particleSensor.setup();
    particleSensor.setPulseAmplitudeRed(0x0A);
    particleSensor.setPulseAmplitudeGreen(0);
  } else {
    Serial.println("Error al iniciar MAX3010x");
  }

  if (tempsensor.begin(0x18)) {
    tempsensor.setResolution(3);
  } else {
    Serial.println("Error al iniciar MCP9808");
  }

  temporizador = millis();
  Serial.print("Sistema listo. bootId=");
  Serial.println(bootId);
}

// ==========================================
// 4. LOOP PRINCIPAL
// ==========================================
void loop() {
  // 0. Vigilar Wi-Fi: si la reconexión automática no recupera la asociación
  //    (p. ej. el punto de acceso tarda en volver), reintentar cada 10 s.
  if (WiFi.status() != WL_CONNECTED) {
    unsigned long now = millis();
    if (now - lastWifiAttempt >= 10000) {
      lastWifiAttempt = now;
      Serial.println("Wi-Fi caido, reintentando asociacion...");
      WiFi.disconnect();
      WiFi.begin(WIFI_SSID, WIFI_PASS);
    }
  }

  // 1. Mantener conexión MQTT sin bloquear
  if (!client.connected()) {
    unsigned long now = millis();
    if (now - lastReconnectAttempt >= 5000) {
      lastReconnectAttempt = now;
      tryReconnectMQTT();
    }
  } else {
    client.loop();
  }

  // 2. Alimentar parser GPS continuamente
  while (Serial2.available() > 0) {
    gps.encode(Serial2.read());
  }

  // 3. Lectura y auto-recuperación del MAX3010x
  long irValue = particleSensor.getIR();

  if (irValue == 0 && (millis() - lastSensorReset > 2000)) {
    lastSensorReset = millis();
    resetCount++;
    particleSensor.setup();
    particleSensor.setPulseAmplitudeRed(0x0A);
    particleSensor.setPulseAmplitudeGreen(0);
  }

  bool hasContact = (irValue >= UMBRAL_CONTACTO);

  if (hasContact) {
    if (checkForBeat(irValue)) {
      unsigned long nowMs = millis();
      if (lastBeat > 0 && nowMs > lastBeat) {
        unsigned long delta = nowMs - lastBeat;
        beatsPerMinute = 60.0f / (delta / 1000.0f);

        if (beatsPerMinute > 30.0f && beatsPerMinute < 230.0f) {
          rates[rateSpot++] = (byte)beatsPerMinute;
          rateSpot %= RATE_SIZE;
          if (rateCount < RATE_SIZE) {
            rateCount++;
          }

          int sum = 0;
          for (byte x = 0; x < rateCount; x++) {
            sum += rates[x];
          }
          beatAvg = sum / rateCount;
        }
      }
      lastBeat = nowMs;
    }
  } else {
    beatAvg = 0;
    rateCount = 0;
    rateSpot = 0;
    lastBeat = 0;
    memset(rates, 0, sizeof(rates));
  }

  // 4. Publicación exacta a 1 Hz sin deriva acumulada
  if (millis() - temporizador >= INTERVAL_MS) {
    temporizador += INTERVAL_MS;
    if (millis() - temporizador >= INTERVAL_MS) {
      temporizador = millis();
    }

    float tempC = tempsensor.readTempC();

    struct timeval tv;
    gettimeofday(&tv, NULL);
    bool ntpValid = (tv.tv_sec >= 1700000000);
    uint64_t ts_ms = (uint64_t)tv.tv_sec * 1000ULL + (uint64_t)(tv.tv_usec / 1000ULL);

    seq++;

    char payload[256];
    int pos = 0;
    bool ok = true;

    ok &= appendFmt(payload, sizeof(payload), pos,
                    "{\"seq\":%lu,\"boot\":%u,\"contact\":%d,\"rst\":%lu,\"ps\":%d",
                    seq, (unsigned int)bootId, hasContact ? 1 : 0, resetCount, WIFI_POWER_SAVE ? 1 : 0);

    if (ntpValid) {
      ok &= appendFmt(payload, sizeof(payload), pos, ",\"ts_esp\":%llu", ts_ms);
    }
    if (hasContact && beatAvg > 0) {
      ok &= appendFmt(payload, sizeof(payload), pos, ",\"bpm\":%d", beatAvg);
    }
    if (!isnan(tempC)) {
      ok &= appendFmt(payload, sizeof(payload), pos, ",\"temp\":%.2f", tempC);
    }
    if (gps.location.isValid() && gps.location.age() < MAX_EDAD_FIX_MS) {
      ok &= appendFmt(payload, sizeof(payload), pos,
                      ",\"lat\":%.6f,\"lon\":%.6f,\"fix_age\":%lu",
                      gps.location.lat(), gps.location.lng(), gps.location.age());
    }
    ok &= appendFmt(payload, sizeof(payload), pos, "}");

    if (ok) {
      if (client.connected()) {
        bool sent = client.publish(MQTT_TOPIC, payload);
        Serial.print("MQTT: ");
        Serial.print(payload);
        Serial.println(sent ? " -> OK" : " -> ERROR");
      } else {
        Serial.print("SIN RED (perdido seq=");
        Serial.print(seq);
        Serial.println(")");
      }
    } else {
      Serial.println("Error: payload JSON truncado.");
    }
  }
}
