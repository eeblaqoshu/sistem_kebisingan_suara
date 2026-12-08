import 'package:flutter_test/flutter_test.dart';
import 'package:geoleq_application/data/models/noise_reading.dart';

void main() {
  test('parses numeric-string GPS fix from MySQL JSON', () {
    final reading = NoiseReading.fromMap({'gps_fix': '1'});

    expect(reading.gpsFix, isTrue);
  });

  test('keeps GPS fix false for zero from MySQL JSON', () {
    final reading = NoiseReading.fromMap({'gps_fix': '0'});

    expect(reading.gpsFix, isFalse);
  });

  test('accepts valid ESP32 GPS coordinates', () {
    final reading = NoiseReading.fromMap({
      'gps_fix': '1',
      'latitude': '-7.058451',
      'longitude': '110.440040',
    });

    expect(reading.hasValidGpsFix, isTrue);
  });

  test('parses full ESP32 telemetry.php JSON payload with GPS coordinates', () {
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final reading = NoiseReading.fromMap({
      'device_id': 'NODE_POLINES_01',
      'ts': nowSec,
      'timestamp_iso': DateTime.now().toUtc().toIso8601String(),
      'leq_dba': 77.5,
      'mic_db': 77.5,
      'mic_p2p': 2616,
      'mic_avg_raw': 1979,
      'category': 'red',
      'is_anomaly': 0,
      'anomaly_type': 'normal',
      'gps_fix': 1,
      'latitude': -7.05254,
      'longitude': 110.435661,
      'satellites': 7,
      'wifi_rssi': -56,
    });

    expect(reading.isFresh, isTrue);
    expect(reading.hasValidGpsFix, isTrue);
    expect(reading.latitude, closeTo(-7.05254, 0.000001));
    expect(reading.longitude, closeTo(110.435661, 0.000001));
    expect(reading.satellites, 7);
    expect(reading.leqDba, 77.5);
  });
}
