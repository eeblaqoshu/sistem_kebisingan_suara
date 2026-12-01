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
}
