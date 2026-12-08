/*
  TES KHUSUS MIC MAX4466 - ESP32-32U
  Wiring:
    MAX4466 VCC -> 3V3 ESP32
    MAX4466 GND -> GND ESP32
    MAX4466 OUT -> GPIO 35 (bisa diganti ke 34 / 32 / 33 jika perlu)
*/

#define MIC_PIN          35
#define SAMPLE_WINDOW_MS 50
#define ADC_MAX          4095.0
#define V_REF            3.3

void setup() {
  Serial.begin(115200);
  delay(1000);

  pinMode(MIC_PIN, INPUT);
  analogSetPinAttenuation(MIC_PIN, ADC_11db);

  Serial.println("\n=== TES KHUSUS MIC MAX4466 (VCC -> 3V3) ===");
  Serial.printf("Pin ADC1: GPIO%d\n", MIC_PIN);
  Serial.println("Normal hening: avg ~1800-2200 | tepuk tangan: p2p & dB naik.\n");
}

void loop() {
  unsigned long start = millis();
  unsigned int sMax = 0;
  unsigned int sMin = 4095;
  unsigned long sum = 0;
  unsigned long count = 0;

  while (millis() - start < SAMPLE_WINDOW_MS) {
    unsigned int val = analogRead(MIC_PIN);
    if (val > sMax) sMax = val;
    if (val < sMin) sMin = val;
    sum += val;
    count++;
  }

  unsigned int p2p = sMax - sMin;
  unsigned int avg = (count > 0) ? (sum / count) : 0;
  float vP2P = (p2p * V_REF) / ADC_MAX;
  float vSafe = (vP2P < 0.01) ? 0.01 : vP2P;
  float db = (41.52 * log10(vSafe)) + 64.02;
  if (db < 30.0) db = 30.0;

  Serial.printf("min:%4u | max:%4u | avg:%4u | p2p:%4u | Vp2p:%.3fV | ~%.1f dB\n",
                sMin, sMax, avg, p2p, vP2P, db);

  delay(250);
}
