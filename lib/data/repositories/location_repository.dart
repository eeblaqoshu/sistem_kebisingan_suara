import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/app_constants.dart';
import '../models/location_point.dart';

/// Repository titik lokasi dari server dan perangkat nyata.
class LocationRepository {
  static const String _apiUrl = String.fromEnvironment(
    'TELEMETRY_API_URL',
    defaultValue: AppConstants.defaultTelemetryApiUrl,
  );
  static const String _apiKey = String.fromEnvironment('TELEMETRY_API_KEY');
  final List<LocationPoint> _points = [];

  LocationRepository();

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (_apiKey.isNotEmpty) 'X-GEOLEQ-KEY': _apiKey,
      };

  Stream<List<LocationPoint>> streamLocations() {
    if (_apiUrl.isEmpty) {
      return Stream<List<LocationPoint>>.error(
        StateError('TELEMETRY_API_URL belum dikonfigurasi.'),
      );
    }

    final controller = StreamController<List<LocationPoint>>.broadcast();
    Timer? timer;

    Future<void> fetchLocations() async {
      try {
        final uri = Uri.parse(
          '${_apiUrl.replaceAll(RegExp(r'/$'), '')}/locations',
        );
        final response = await http.get(uri, headers: _headers);
        if (response.statusCode != 200) {
          controller.addError(
            Exception('Gagal memuat lokasi: HTTP ${response.statusCode}'),
          );
          return;
        }

        final decoded = jsonDecode(response.body);
        final rows = decoded is Map ? decoded['data'] : null;
        final points = <LocationPoint>[];
        if (rows is List) {
          for (final value in rows) {
            if (value is! Map) continue;
            final map = Map<String, dynamic>.from(value);
            final lat = _toDouble(map['latitude']);
            final lng = _toDouble(map['longitude']);
            if (lat == 0 && lng == 0) continue;
            points.add(
              LocationPoint(
                id: (map['id'] ?? map['location_id'] ?? '').toString(),
                name: (map['name'] ?? 'Lokasi Perangkat').toString(),
                latitude: lat,
                longitude: lng,
                category: (map['category'] ?? 'umum').toString(),
                notes: (map['notes'] ?? '').toString(),
                address: (map['address'] ?? '').toString(),
              ),
            );
          }
        }
        _points
          ..clear()
          ..addAll(points);
        controller.add(List<LocationPoint>.unmodifiable(_points));
      } catch (error) {
        controller.addError(error);
      }
    }

    controller.onListen = () {
      fetchLocations();
      timer = Timer.periodic(const Duration(seconds: 5), (_) => fetchLocations());
    };
    controller.onCancel = () => timer?.cancel();
    return controller.stream;
  }

  Future<void> addLocation(LocationPoint point) async {
    if (_apiUrl.isEmpty) {
      throw StateError('TELEMETRY_API_URL belum dikonfigurasi.');
    }
    final uri = Uri.parse(
      '${_apiUrl.replaceAll(RegExp(r'/$'), '')}/locations',
    );
    final response = await http.post(
      uri,
      headers: _headers,
      body: jsonEncode({
        'id': point.id,
        'name': point.name,
        'latitude': point.latitude,
        'longitude': point.longitude,
        'category': point.category,
        'notes': point.notes,
        'address': point.address,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Gagal menyimpan lokasi: HTTP ${response.statusCode}');
    }
    _points.add(point);
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }
}
