import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/app_constants.dart';
import '../models/noise_reading.dart';

/// Repository telemetri dari API ESP32/HTTP/MySQL.
class TelemetryRepository {
  static const String _apiUrl = String.fromEnvironment(
    'TELEMETRY_API_URL',
    defaultValue: AppConstants.defaultTelemetryApiUrl,
  );
  static const String _apiKey = String.fromEnvironment('TELEMETRY_API_KEY');

  TelemetryRepository();

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        if (_apiKey.isNotEmpty) 'X-GEOLEQ-KEY': _apiKey,
      };

  /// Stream pembacaan terkini dari endpoint HTTP/MySQL.
  Stream<NoiseReading> streamLatestReading(String deviceId) {
    if (_apiUrl.isEmpty) {
      return Stream<NoiseReading>.error(
        StateError(
          'TELEMETRY_API_URL belum dikonfigurasi. Jalankan aplikasi dengan --dart-define.',
        ),
      );
    }
    if (deviceId.isEmpty) {
      return const Stream<NoiseReading>.empty();
    }

    final controller = StreamController<NoiseReading>.broadcast();
    Timer? timer;

    Future<void> fetchLatest() async {
      try {
        final uri = Uri.parse(
          '${_apiUrl.replaceAll(RegExp(r'/$'), '')}/latest/$deviceId',
        );
        final response = await http.get(uri, headers: _headers);
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          if (decoded is Map) {
            final data = decoded['data'] is Map ? decoded['data'] : decoded;
            final reading = NoiseReading.fromMap(data, deviceId: deviceId);
            if (reading.ts > 0) controller.add(reading);
          }
        } else if (response.statusCode == 404) {
          // Perangkat belum mengirim data: jangan tampilkan data simulasi.
        } else {
          controller.addError(
            Exception(
              'Gagal mengambil telemetri: HTTP ${response.statusCode}',
            ),
          );
        }
      } catch (error) {
        controller.addError(error);
      }
    }

    controller.onListen = () {
      fetchLatest();
      timer = Timer.periodic(const Duration(seconds: 2), (_) {
        fetchLatest();
      });
    };
    controller.onCancel = () {
      timer?.cancel();
    };
    return controller.stream;
  }

  /// Mengambil data historis readings dalam rentang epoch startTs..endTs
  Future<List<NoiseReading>> fetchReadingsInRange({
    required String deviceId,
    required int startTs,
    required int endTs,
  }) async {
    if (_apiUrl.isEmpty) {
      throw StateError(
        'TELEMETRY_API_URL belum dikonfigurasi. Jalankan aplikasi dengan --dart-define.',
      );
    }
    if (deviceId.isEmpty) return [];

    final uri = Uri.parse(
      '${_apiUrl.replaceAll(RegExp(r'/$'), '')}/readings/$deviceId',
    ).replace(queryParameters: {'start': '$startTs', 'end': '$endTs'});
    final response = await http.get(uri, headers: _headers);
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        final rows = decoded['data'];
        final readings = <NoiseReading>[];
        if (rows is List) {
          for (final value in rows) {
            if (value is! Map) continue;
            final reading = NoiseReading.fromMap(
              Map<String, dynamic>.from(value),
              deviceId: deviceId,
            );
            if (reading.ts >= startTs && reading.ts <= endTs) {
              readings.add(reading);
            }
          }
        }
        readings.sort((a, b) => a.ts.compareTo(b.ts));
        return readings;
      }
    }
    throw Exception(
      'Gagal mengambil riwayat telemetri: HTTP ${response.statusCode}',
    );
  }
}
