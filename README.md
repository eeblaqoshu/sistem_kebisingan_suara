# geoleq_application

Aplikasi Flutter untuk pemantauan kebisingan ESP32 menggunakan MAX4466, GPS NEO-6M,
LCD 1602 I2C, dan WiFi.

## Integrasi ESP32

Firmware membaca:

- Tingkat kebisingan perkiraan dBA dari MAX4466 pada GPIO35
- Peak-to-peak ADC dan rata-rata ADC mentah
- Lokasi GPS dari NEO-6M pada GPIO14/13
- Jumlah satelit, RSSI WiFi, dan status fix GPS

Konfigurasi ESP32:

1. Isi `WIFI_SSID`, `WIFI_PASS`, dan `DEVICE_ID`.
2. Isi `TELEMETRY_API_URL` dengan endpoint HTTP server yang menyimpan data ke MySQL.
3. Jika server memakai API key sederhana, isi `TELEMETRY_API_KEY`.
4. Unggah sketsa menggunakan Arduino IDE atau PlatformIO.

ESP32 mengirim `POST` JSON ke endpoint HTTP, misalnya:

`http://192.168.1.241/geoleq/api/telemetry.php`

Koordinat lokasi pada dashboard dan awal sesi pengukuran diambil dari field
`gps_fix`, `latitude`, dan `longitude` yang dikirim GPS NEO-6M melalui ESP32.
Peta juga mengutamakan koordinat GPS ESP32 yang masih baru; posisi GPS ponsel
ditampilkan terpisah sebagai penanda lokasi ponsel.

Grafik tren mengambil data historis dari endpoint `/readings/<DEVICE_ID>` untuk
rentang 1 jam, 24 jam, atau 7 hari, lalu memperbaruinya berkala dari telemetri
terkini. Tabel `telemetry_readings` harus berisi data ESP32 untuk menampilkan
grafik historis.

Endpoint kemudian menyimpan pembacaan ke MySQL pada tabel:

- `telemetry_latest`
- `telemetry_readings`

Contoh bridge PHP tersedia di `server/api/telemetry.php`. Jalankan melalui web server
lokal (Apache/Nginx) dan atur variabel lingkungan `MYSQL_HOST`, `MYSQL_PORT`,
`MYSQL_DATABASE`, `MYSQL_USER`, `MYSQL_PASSWORD`, dan opsional `GEOLEQ_API_KEY`.

Aplikasi mengambil data lewat endpoint GET:

- `/latest/<DEVICE_ID>`
- `/readings/<DEVICE_ID>?start=<epoch>&end=<epoch>`

## Konfigurasi koneksi database untuk laporan

Direkomendasikan menjalankan MySQL/MariaDB melalui PHP API. Untuk konfigurasi
koneksi MySQL langsung dari aplikasi desktop/emulator, gunakan:

```powershell
flutter run `
  --dart-define=TELEMETRY_API_URL=http://192.168.1.241/geoleq/api/telemetry.php `
  --dart-define=MYSQL_HOST=192.168.1.241 `
  --dart-define=MYSQL_PORT=3306 `
  --dart-define=MYSQL_USER=geoleq `
  --dart-define=MYSQL_PASSWORD=geoleq123 `
  --dart-define=MYSQL_DATABASE=geoleq_db
```

Jika MariaDB menolak koneksi dengan pesan `Host ... is not allowed`, buat akun
yang mengizinkan IP atau subnet perangkat aplikasi. Jalankan sebagai pengguna
MySQL yang berhak:

```sql
CREATE USER IF NOT EXISTS 'geoleq'@'192.168.1.%'
  IDENTIFIED BY 'geoleq123';
GRANT ALL PRIVILEGES ON geoleq_db.* TO 'geoleq'@'192.168.1.%';
FLUSH PRIVILEGES;
```

Pastikan `192.168.1.%` diganti dengan subnet Wi-Fi nyata, bukan IP sementara
aplikasi. Pastikan juga MariaDB mendengarkan koneksi LAN:

```ini
# /etc/mysql/mariadb.conf.d/50-server.cnf
bind-address = 0.0.0.0
```

Gunakan pola data berikut pada setiap pembacaan:

```json
{
  "ts": 1770000000,
  "timestamp": "1770000000",
  "device_id": "NODE_ESP32_01",
  "leq_dba": 68.4,
  "mic_db": 68.4,
  "mic_p2p": 120,
  "mic_avg_raw": 2048,
  "category": "yellow",
  "is_anomaly": false,
  "anomaly_type": "normal",
  "gps_fix": true,
  "latitude": -7.123456,
  "longitude": 110.123456,
  "satellites": 8,
  "wifi_rssi": -62
}
```

## Menjalankan aplikasi dengan perangkat nyata

Konfigurasikan base URL API HTTP saat menjalankan atau membangun aplikasi:

```powershell
flutter run --dart-define=TELEMETRY_API_URL=http://192.168.1.241/geoleq/api/telemetry.php
```

Jangan tambahkan URL `.json` atau `/latest` pada nilai `TELEMETRY_API_URL`.
Jika variabel tidak diisi, aplikasi tidak akan menampilkan telemetri: aplikasi akan meminta konfigurasi API dan menunggu data perangkat nyata.

IP di contoh harus diganti dengan IPv4 Wi-Fi komputer yang menjalankan XAMPP
(`ipconfig` untuk melihatnya). URL yang sama harus dipakai pada firmware ESP32,
misalnya:

```cpp
const char* TELEMETRY_API_URL =
    "http://192.168.1.241/geoleq/api/telemetry.php";
```

Setelah mengubah URL di firmware, unggah ulang ke ESP32. Dari Serial Monitor,
pastikan pengiriman menampilkan HTTP 200 dan respons JSON
`{"success":true,...}`. Kemudian periksa `/nodes`; nilai `ts` harus berubah
setiap kali ada kiriman baru. Pastikan komputer dan ESP32 berada pada jaringan
yang sama dan Apache diizinkan oleh Windows Firewall.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
