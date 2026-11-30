import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/config/app_constants.dart';

/// Layanan reverse geocoding dengan rate limiter, cache, dan fallback otomatis
class NominatimService {
  static final NominatimService _instance = NominatimService._internal();
  factory NominatimService() => _instance;
  NominatimService._internal();

  DateTime _lastRequestTime = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<String, String> _cache = {};

  /// Mengecek apakah hasil hanya berupa koordinat fallback (bukan nama tempat)
  static bool isCoordinateFallback(String address) => address.startsWith('Lat: ');

  Future<String> reverseGeocode(double latitude, double longitude) async {
    final cacheKey = '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';
    final cached = _cache[cacheKey];
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    // Patuhi batasan nominatim: max 1 req / detik
    final now = DateTime.now();
    final elapsed = now.difference(_lastRequestTime);
    if (elapsed.inMilliseconds < 1000) {
      await Future.delayed(Duration(milliseconds: 1000 - elapsed.inMilliseconds));
    }
    _lastRequestTime = DateTime.now();

    // 1. Coba Nominatim OpenStreetMap
    final nominatimResult = await _tryNominatim(latitude, longitude);
    if (nominatimResult != null && nominatimResult.isNotEmpty) {
      _cache[cacheKey] = nominatimResult;
      return nominatimResult;
    }

    // 2. Fallback ke Photon (Komoot OSM)
    final photonResult = await _tryPhoton(latitude, longitude);
    if (photonResult != null && photonResult.isNotEmpty) {
      _cache[cacheKey] = photonResult;
      return photonResult;
    }

    // 3. Fallback ke BigDataCloud (gratis tanpa API key)
    final bdcResult = await _tryBigDataCloud(latitude, longitude);
    if (bdcResult != null && bdcResult.isNotEmpty) {
      _cache[cacheKey] = bdcResult;
      return bdcResult;
    }

    return 'Lat: ${latitude.toStringAsFixed(5)}, Lng: ${longitude.toStringAsFixed(5)}';
  }

  Future<String?> _tryNominatim(double latitude, double longitude) async {
    try {
      final uri = Uri.parse(
        '${AppConstants.nominatimEndpoint}?format=jsonv2&lat=$latitude&lon=$longitude&accept-language=id',
      );
      final response = await http.get(
        uri,
        headers: {
          'User-Agent': 'GeoLeqApp/1.0 (Polines IoT Research)',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final displayName = data['display_name']?.toString();
        if (displayName != null && displayName.isNotEmpty) {
          return displayName;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _tryPhoton(double latitude, double longitude) async {
    try {
      final uri = Uri.parse(
        'https://photon.komoot.io/reverse?lat=$latitude&lon=$longitude',
      );
      final response = await http.get(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final features = data['features'] as List?;
        if (features != null && features.isNotEmpty) {
          final props = features.first['properties'] as Map?;
          if (props != null) {
            final parts = <String>[
              if (props['name'] != null) props['name'].toString(),
              if (props['street'] != null) props['street'].toString(),
              if (props['district'] != null) props['district'].toString(),
              if (props['city'] != null) props['city'].toString(),
              if (props['state'] != null) props['state'].toString(),
            ].where((e) => e.trim().isNotEmpty).toSet().toList();
            if (parts.isNotEmpty) {
              return parts.join(', ');
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _tryBigDataCloud(double latitude, double longitude) async {
    try {
      final uri = Uri.parse(
        'https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=$latitude&longitude=$longitude&localityLanguage=id',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final parts = <String>[
          if (data['locality'] != null) data['locality'].toString(),
          if (data['city'] != null) data['city'].toString(),
          if (data['principalSubdivision'] != null) data['principalSubdivision'].toString(),
        ].where((e) => e.trim().isNotEmpty).toSet().toList();
        if (parts.isNotEmpty) {
          return parts.join(', ');
        }
      }
    } catch (_) {}
    return null;
  }
}
