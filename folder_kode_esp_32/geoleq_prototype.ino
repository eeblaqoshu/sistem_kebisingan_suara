// /*
//   TES SEMUA MODUL v2.4 + HTTP TELEMETRY SERVER - ESP32-32U (LCD 1602 I2C)
//   Modul : MAX4466 (mic), LCD 1602 I2C, GPS NEO-6M, WiFi + antena 2.4GHz

//   Wiring:
//     MAX4466 OUT -> GPIO35  (pin ADC1)
//     LCD1602 SDA -> GPIO16 | SCL -> GPIO17
//     NEO-6M  TX  -> GPIO14 (RX ESP32) | RX -> GPIO13 (TX ESP32)
//     VCC GPS & LCD1602 -> 5V / VIN
//     VCC MAX4466       -> 3V3
//     GND semua modul   -> GND ESP32
// */

// #include <Wire.h>
// #include <LiquidCrystal_I2C.h>
// #include <TinyGPSPlus.h>
// #include <WiFi.h>
// #include <WebServer.h>

// // ---------- WiFi & Device ----------
// const char* WIFI_SSID = "WIFI GRIYA PROSPERA BARU 3";
// const char* WIFI_PASS = "kakakrizal03";
// const char* DEVICE_ID = "NODE_POLINES_01";

// // ---------- HTTP Server (Port 80) ----------
// WebServer server(80);

// // ---------- Pin ----------
// #define MIC_PIN     35      // OUT MAX4466 (pin ADC1)
// #define SDA_PIN     16      // ke SDA LCD 1602
// #define SCL_PIN     17      // ke SCL LCD 1602
// #define GPS_RX_PIN  14      // ke TX modul GPS
// #define GPS_TX_PIN  13      // ke RX modul GPS
// #define GPS_BAUD    9600

// // ---------- LCD 1602 ----------
// byte lcdAddr = 0x27;
// LiquidCrystal_I2C* lcd = nullptr;

// // ---------- GPS ----------
// TinyGPSPlus gps;
// HardwareSerial gpsSerial(2);

// // ---------- Mic ----------
// #define SAMPLE_WINDOW_MS 50
// #define ADC_MAX          4095.0
// #define V_REF            3.3

// // ---------- Status ----------
// bool lcdOk = false;
// bool micPinOk = false;
// bool wifiScanOk = false;
// bool wifiTargetSeen = false;
// bool wifiConnected = false;
// bool httpStarted = false;
// int  wifiNetworks = 0;
// int  wifiTargetRssi = -127;

// float micDb = 30.0;
// unsigned int micP2P = 0;
// unsigned int micAvgRaw = 0;

// unsigned long lastLcd = 0;
// unsigned long lastPageSwitch = 0;
// unsigned long lastSerial = 0;
// unsigned long bootMs = 0;
// int lcdPage = 0;

// void feedGPS() {
//   while (gpsSerial.available()) {
//     gps.encode(gpsSerial.read());
//   }
// }

// byte i2cScan() {
//   Serial.println("\n[I2C] Scan alamat...");
//   byte foundAddr = 0;
//   for (byte addr = 1; addr < 127; addr++) {
//     Wire.beginTransmission(addr);
//     if (Wire.endTransmission() == 0) {
//       Serial.printf("[I2C] Perangkat ditemukan di 0x%02X\n", addr);
//       if (foundAddr == 0) foundAddr = addr;
//     }
//   }
//   if (foundAddr == 0) {
//     Serial.println("[I2C] TIDAK ada perangkat. Cek SDA(16)/SCL(17)/VCC(5V)/GND LCD.");
//   }
//   return foundAddr;
// }

// void lcdMsg(const char* l1, const char* l2 = "") {
//   if (!lcdOk || lcd == nullptr) return;
//   char line1[17], line2[17];
//   snprintf(line1, sizeof(line1), "%-16.16s", l1);
//   snprintf(line2, sizeof(line2), "%-16.16s", l2);
//   lcd->setCursor(0, 0);
//   lcd->print(line1);
//   lcd->setCursor(0, 1);
//   lcd->print(line2);
// }

// bool checkMicPin() {
//   int ch = digitalPinToAnalogChannel(MIC_PIN);
//   if (ch < 0) {
//     Serial.printf("[MIC] GPIO%d TIDAK punya ADC. Pindahkan OUT MAX4466 ke GPIO34/35/32/33/36/39\n", MIC_PIN);
//     return false;
//   }
//   if (ch >= 10) {
//     Serial.printf("[MIC] GPIO%d adalah pin ADC2, tidak bisa dibaca saat WiFi aktif.\n", MIC_PIN);
//     Serial.println("[MIC] Pakai pin ADC1: GPIO34/35/32/33/36/39.");
//     return false;
//   }
//   return true;
// }

// const char* getCategory(float db) {
//   if (db < 55.0) return "green";
//   if (db <= 70.0) return "yellow";
//   return "red";
// }

// void handleRoot() {
//   String msg = "GeoLeq ESP32-32U Node (" + String(DEVICE_ID) + ") OK. Endpoint: /api/telemetry";
//   server.sendHeader("Access-Control-Allow-Origin", "*");
//   server.send(200, "text/plain", msg);
// }

// void handleTelemetry() {
//   bool gpsFix = gps.location.isValid();
//   double lat = gpsFix ? gps.location.lat() : 0.0;
//   double lng = gpsFix ? gps.location.lng() : 0.0;
//   int sats = gps.satellites.isValid() ? (int)gps.satellites.value() : 0;
//   double hdop = gps.hdop.isValid() ? gps.hdop.hdop() : 0.0;
//   unsigned long uptimeSec = millis() / 1000;
//   int rssi = (WiFi.status() == WL_CONNECTED) ? WiFi.RSSI() : -127;
//   bool isAnomaly = (micDb > 75.0);
//   const char* anomalyType = isAnomaly ? "point" : "normal";

//   char json[512];
//   snprintf(
//     json,
//     sizeof(json),
//     "{\"device_id\":\"%s\",\"uptime_sec\":%lu,\"leq_dba\":%.2f,\"p2p\":%u,"
//     "\"avg_raw\":%u,\"category\":\"%s\",\"is_anomaly\":%s,\"anomaly_type\":\"%s\","
//     "\"gps_fix\":%s,\"latitude\":%.6f,\"longitude\":%.6f,\"satellites\":%d,"
//     "\"hdop\":%.2f,\"rssi\":%d,\"ip\":\"%s\"}",
//     DEVICE_ID,
//     uptimeSec,
//     micDb,
//     micP2P,
//     micAvgRaw,
//     getCategory(micDb),
//     isAnomaly ? "true" : "false",
//     anomalyType,
//     gpsFix ? "true" : "false",
//     lat,
//     lng,
//     sats,
//     hdop,
//     rssi,
//     WiFi.localIP().toString().c_str()
//   );

//   server.sendHeader("Access-Control-Allow-Origin", "*");
//   server.sendHeader("Cache-Control", "no-store");
//   server.send(200, "application/json", json);
// }

// void startHttpServer() {
//   if (httpStarted || WiFi.status() != WL_CONNECTED) return;
//   server.on("/", HTTP_GET, handleRoot);
//   server.on("/api/telemetry", HTTP_GET, handleTelemetry);
//   server.begin();
//   httpStarted = true;
//   Serial.print("[HTTP] Server aktif di http://");
//   Serial.print(WiFi.localIP());
//   Serial.println("/api/telemetry");
// }

// void wifiTest() {
//   Serial.println("\n[WiFi] Scan jaringan...");
//   lcdMsg("TES WIFI...", "Scanning...");
//   WiFi.mode(WIFI_STA);
//   WiFi.disconnect();
//   delay(100);

//   wifiNetworks = WiFi.scanNetworks();
//   if (wifiNetworks > 0) {
//     wifiScanOk = true;
//     for (int i = 0; i < wifiNetworks; i++) {
//       Serial.printf("[WiFi] %2d: %-24s %4d dBm\n", i + 1, WiFi.SSID(i).c_str(), WiFi.RSSI(i));
//       if (WiFi.SSID(i) == WIFI_SSID) {
//         wifiTargetSeen = true;
//         wifiTargetRssi = WiFi.RSSI(i);
//       }
//     }
//     if (wifiTargetSeen) {
//       Serial.printf("[WiFi] Jaringan \"%s\" TERDETEKSI, sinyal %d dBm\n", WIFI_SSID, wifiTargetRssi);
//     } else {
//       Serial.printf("[WiFi] Jaringan \"%s\" TIDAK terlihat di scan. Pastikan WiFi menyala dan 2.4GHz.\n", WIFI_SSID);
//     }
//   } else {
//     Serial.println("[WiFi] Tidak ada jaringan terdeteksi. Cek antena U.FL terpasang kencang.");
//   }

//   if (strlen(WIFI_PASS) == 0) {
//     Serial.println("[WiFi] Password kosong, lewati tes koneksi.");
//     return;
//   }

//   Serial.printf("[WiFi] Menyambung ke %s ", WIFI_SSID);
//   lcdMsg("Connecting WiFi", WIFI_SSID);
//   WiFi.begin(WIFI_SSID, WIFI_PASS);
//   unsigned long t = millis();
//   while (WiFi.status() != WL_CONNECTED && millis() - t < 15000) {
//     delay(500);
//     Serial.print(".");
//     feedGPS();
//   }
//   Serial.println();
//   if (WiFi.status() == WL_CONNECTED) {
//     wifiConnected = true;
//     String ipStr = WiFi.localIP().toString();
//     Serial.print("[WiFi] Terhubung. IP: ");
//     Serial.println(ipStr);
//     lcdMsg("WiFi: TERHUBUNG", ipStr.c_str());
//     delay(1500);
//     startHttpServer();
//   } else {
//     Serial.println("[WiFi] Gagal konek. Cek password dan pastikan jaringan 2.4GHz.");
//   }
// }

// void readMic() {
//   unsigned long start = millis();

//   if (!micPinOk) {
//     while (millis() - start < SAMPLE_WINDOW_MS) {
//       feedGPS();
//       delay(1);
//     }
//     return;
//   }

//   unsigned int sMax = 0, sMin = 4095;
//   unsigned long sum = 0, n = 0;

//   while (millis() - start < SAMPLE_WINDOW_MS) {
//     unsigned int s = analogRead(MIC_PIN);
//     if (s > sMax) sMax = s;
//     if (s < sMin) sMin = s;
//     sum += s;
//     n++;
//     feedGPS();
//   }

//   micP2P = sMax - sMin;
//   micAvgRaw = (n > 0) ? (sum / n) : 0;

//   float voltage = (micP2P * V_REF) / ADC_MAX;
//   if (voltage < 0.01) voltage = 0.01;
//   micDb = (41.52 * log10(voltage)) + 64.02;
//   if (micDb < 30.0) micDb = 30.0;
// }

// void updateLCD() {
//   if (!lcdOk || lcd == nullptr) return;
//   char line1[17], line2[17];

//   if (lcdPage == 0) {
//     if (WiFi.status() == WL_CONNECTED) {
//       snprintf(line1, sizeof(line1), "IP:%s", WiFi.localIP().toString().c_str());
//       snprintf(line2, sizeof(line2), "WiFi OK %ddBm", WiFi.RSSI());
//     } else if (wifiTargetSeen) {
//       snprintf(line1, sizeof(line1), "TES MODUL v2.4");
//       snprintf(line2, sizeof(line2), "WiFi:%s %d", WIFI_SSID, wifiTargetRssi);
//     } else {
//       snprintf(line1, sizeof(line1), "TES MODUL v2.4");
//       snprintf(line2, sizeof(line2), "WiFi: Disconnect");
//     }
//   } else {
//     if (micPinOk) {
//       snprintf(line1, sizeof(line1), "Mic:%.1fdB P:%u", micDb, micP2P);
//     } else {
//       snprintf(line1, sizeof(line1), "Mic: Pin Error");
//     }

//     if (gps.location.isValid()) {
//       snprintf(line2, sizeof(line2), "GPS FIX Sat:%d", (int)gps.satellites.value());
//     } else if (gps.charsProcessed() < 10) {
//       snprintf(line2, sizeof(line2), "GPS: No Data!");
//     } else {
//       snprintf(line2, sizeof(line2), "GPS: Cari Sat..");
//     }
//   }

//   lcdMsg(line1, line2);
// }

// void serialReport() {
//   Serial.println("\n==================== STATUS ====================");

//   Serial.printf("LCD   : %s (alamat 0x%02X)\n", lcdOk ? "STATUS: OK!" : "GAGAL", lcdAddr);

//   if (WiFi.status() == WL_CONNECTED) {
//     Serial.printf("WiFi  : TERHUBUNG ke %s, RSSI %d dBm, IP %s\n",
//                   WIFI_SSID, WiFi.RSSI(), WiFi.localIP().toString().c_str());
//   } else if (wifiTargetSeen) {
//     Serial.printf("WiFi  : \"%s\" terdeteksi (%d dBm), belum terhubung\n", WIFI_SSID, wifiTargetRssi);
//   } else if (wifiScanOk) {
//     Serial.printf("WiFi  : scan OK (%d jaringan), \"%s\" tidak terlihat\n", wifiNetworks, WIFI_SSID);
//   } else {
//     Serial.println("WiFi  : GAGAL (cek antena)");
//   }

//   if (!micPinOk) {
//     Serial.printf("Mic   : GPIO%d tidak bisa baca analog. Pindahkan ke pin ADC1.\n", MIC_PIN);
//   } else {
//     Serial.printf("Mic   : raw rata-rata %u (ideal ~2000), p2p %u, ~%.1f dB\n", micAvgRaw, micP2P, micDb);
//     if (micAvgRaw < 100 || micAvgRaw > 4000) {
//       Serial.println("        -> Nilai tidak wajar. Cek OUT, VCC, GND MAX4466.");
//     } else if (micP2P == 0) {
//       Serial.println("        -> Tidak ada variasi sinyal. Coba tepuk tangan dekat mic.");
//     } else {
//       Serial.println("        -> Mic terbaca. Tepuk tangan, p2p/dB harus naik.");
//     }
//   }

//   Serial.printf("GPS   : karakter %lu, checksum OK %lu, gagal %lu\n",
//                 (unsigned long)gps.charsProcessed(),
//                 (unsigned long)gps.passedChecksum(),
//                 (unsigned long)gps.failedChecksum());
//   if (gps.charsProcessed() < 10 && millis() - bootMs > 5000) {
//     Serial.println("        -> Tidak ada data GPS. Cek TX GPS ke GPIO14, VCC, GND.");
//   } else if (gps.location.isValid()) {
//     Serial.printf("        -> FIX! Lat %.6f, Lng %.6f, Sat %d, HDOP %.1f\n",
//                   gps.location.lat(), gps.location.lng(),
//                   gps.satellites.isValid() ? (int)gps.satellites.value() : 0,
//                   gps.hdop.isValid() ? gps.hdop.hdop() : 0.0);
//   } else {
//     Serial.println("        -> Wiring OK, belum dapat fix. Taruh dekat jendela/luar, tunggu beberapa menit.");
//   }
// }

// void setup() {
//   Serial.begin(115200);
//   delay(1000);
//   bootMs = millis();
//   Serial.println("\n=== TES SEMUA MODUL v2.4 + HTTP API ESP32-32U (LCD1602) ===");

//   Wire.begin(SDA_PIN, SCL_PIN);
//   byte detected = i2cScan();
//   if (detected != 0) {
//     lcdAddr = detected;
//     lcd = new LiquidCrystal_I2C(lcdAddr, 16, 2);
//     lcd->init();
//     lcd->backlight();
//     lcdOk = true;
//     Serial.printf("[LCD] STATUS: OK! di 0x%02X\n", lcdAddr);
//     lcdMsg("TES MODUL v2.4", "STATUS: OK!");
//     delay(1200);
//   } else {
//     Serial.println("[LCD] Inisialisasi GAGAL (lanjut tanpa LCD)");
//   }

//   micPinOk = checkMicPin();
//   if (micPinOk) {
//     pinMode(MIC_PIN, INPUT);
//     analogSetPinAttenuation(MIC_PIN, ADC_11db);
//     Serial.printf("[MIC] ADC siap di GPIO%d\n", MIC_PIN);
//   }

//   gpsSerial.begin(GPS_BAUD, SERIAL_8N1, GPS_RX_PIN, GPS_TX_PIN);
//   Serial.printf("[GPS] Serial2 siap (RX=GPIO%d, TX=GPIO%d, %d baud)\n", GPS_RX_PIN, GPS_TX_PIN, GPS_BAUD);

//   wifiTest();

//   Serial.println("\nTes berjalan. Laporan tiap 2 detik.");
// }

// void loop() {
//   if (httpStarted) {
//     server.handleClient();
//   }

//   readMic();
//   feedGPS();

//   if (httpStarted) {
//     server.handleClient();
//   }

//   unsigned long now = millis();

//   if (now - lastPageSwitch >= 2500) {
//     lastPageSwitch = now;
//     lcdPage = (lcdPage + 1) % 2;
//   }

//   if (now - lastLcd >= 400) {
//     lastLcd = now;
//     updateLCD();
//     feedGPS();
//   }

//   if (now - lastSerial >= 2000) {
//     lastSerial = now;
//     serialReport();
//     feedGPS();
//   }
// }
