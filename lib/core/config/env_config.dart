import 'package:flutter/services.dart' show rootBundle;
import 'app_constants.dart';

/// Loader konfigurasi dari file `.env` di root proyek (dengan fallback ke --dart-define & AppConstants).
class EnvConfig {
  static final Map<String, String> _values = {};
  static bool _loaded = false;

  static const String _defineApiUrl = String.fromEnvironment('TELEMETRY_API_URL');
  static const String _defineApiKey = String.fromEnvironment('TELEMETRY_API_KEY');

  /// Memuat isi `.env` dari bundle asset. Aman dipanggil berulang atau di environment test.
  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await rootBundle.loadString('.env');
      parse(raw);
    } catch (_) {
      // Fallback ke --dart-define atau AppConstants jika .env belum tersedia (mis. saat unit test).
    }
  }

  /// Mem-parsing string `.env` (format KEY=VALUE, mengabaikan komentar `#`).
  static void parse(String raw) {
    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final idx = line.indexOf('=');
      if (idx <= 0) continue;
      final key = line.substring(0, idx).trim();
      var value = line.substring(idx + 1).trim();
      if ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'"))) {
        if (value.length >= 2) {
          value = value.substring(1, value.length - 1);
        }
      }
      _values[key] = value;
    }
  }

  /// URL endpoint API telemetri PHP/MySQL.
  /// Prioritas: --dart-define > TELEMETRY_API_URL di .env > TELEMETRY_API_HOST+PATH di .env > AppConstants.
  static String get telemetryApiUrl {
    if (_defineApiUrl.isNotEmpty) return _defineApiUrl;

    final directUrl = (_values['TELEMETRY_API_URL'] ?? '').trim();
    if (directUrl.isNotEmpty) return directUrl;

    final host = (_values['TELEMETRY_API_HOST'] ?? '').trim();
    if (host.isNotEmpty) {
      var path = (_values['TELEMETRY_API_PATH'] ?? '/internet_of_things/geoleq/telemetry.php').trim();
      if (path.isNotEmpty && !path.startsWith('/')) {
        path = '/$path';
      }
      final cleanHost = host.replaceFirst(RegExp(r'^https?://'), '').replaceAll(RegExp(r'/$'), '');
      return 'http://$cleanHost$path';
    }

    return AppConstants.defaultTelemetryApiUrl;
  }

  /// API key opsional (`X-GEOLEQ-KEY`) jika diatur di server PHP.
  static String get telemetryApiKey {
    if (_defineApiKey.isNotEmpty) return _defineApiKey;
    return (_values['TELEMETRY_API_KEY'] ?? '').trim();
  }
}
