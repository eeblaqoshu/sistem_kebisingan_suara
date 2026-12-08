import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/noise_reading.dart';
import '../../core/utils/acoustic_math.dart';

/// Snapshot status koneksi & telemetri terbaru dari ESP32 HTTP API
class Esp32StatusSnapshot {
  final bool connected;
  final String ip;
  final String deviceId;
  final double leqDba;
  final bool gpsFix;
  final int satellites;
  final int rssi;
  final int uptimeSec;
  final String? error;

  const Esp32StatusSnapshot({
    required this.connected,
    required this.ip,
    this.deviceId = '',
    this.leqDba = 0.0,
    this.gpsFix = false,
    this.satellites = 0,
    this.rssi = -127,
    this.uptimeSec = 0,
    this.error,
  });
}

/// Service polling HTTP langsung ke ESP32 (/api/telemetry) melalui jaringan Wi-Fi lokal
class Esp32HttpService {
  static final Esp32HttpService _instance = Esp32HttpService._internal();
  factory Esp32HttpService() => _instance;
  Esp32HttpService._internal();

  Timer? _timer;
  final _controller = StreamController<NoiseReading>.broadcast();
  Stream<NoiseReading> get stream => _controller.stream;

  String _ip = '';
  double _calibGain = 1.0;
  double _calibOffset = 0.0;
  double _thresholdYellow = 55.0;
  double _thresholdRed = 70.0;
  bool _isPolling = false;

  Esp32StatusSnapshot? _lastStatus;
  Esp32StatusSnapshot? get lastStatus => _lastStatus;

  /// Normalisasi alamat IP/host yang dimasukkan pengguna
  static String normalizeIp(String raw) {
    var s = raw.trim();
    s = s.replaceFirst(RegExp(r'^https?://'), '');
    s = s.split('/').first.trim();
    return s;
  }

  /// Uji koneksi sekali ke `http://<ip>/api/telemetry`
  Future<Esp32StatusSnapshot> testConnection(String rawIp) async {
    final ip = normalizeIp(rawIp);
    if (ip.isEmpty) {
      return const Esp32StatusSnapshot(
        connected: false,
        ip: '',
        error: 'Alamat IP ESP32 belum diisi.',
      );
    }

    try {
      final uri = Uri.parse('http://$ip/api/telemetry');
      final response = await http.get(uri).timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) {
        return Esp32StatusSnapshot(
          connected: false,
          ip: ip,
          error: 'HTTP ${response.statusCode} dari ESP32',
        );
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final snap = Esp32StatusSnapshot(
        connected: true,
        ip: ip,
        deviceId: data['device_id']?.toString() ?? 'NODE_POLINES_01',
        leqDba: (data['leq_dba'] is num) ? (data['leq_dba'] as num).toDouble() : 0.0,
        gpsFix: data['gps_fix'] == true,
        satellites: (data['satellites'] is num) ? (data['satellites'] as num).toInt() : 0,
        rssi: (data['rssi'] is num) ? (data['rssi'] as num).toInt() : -127,
        uptimeSec: (data['uptime_sec'] is num) ? (data['uptime_sec'] as num).toInt() : 0,
      );
      _lastStatus = snap;
      return snap;
    } catch (e) {
      final snap = Esp32StatusSnapshot(
        connected: false,
        ip: ip,
        error: 'Gagal terhubung ke $ip ($e)',
      );
      _lastStatus = snap;
      return snap;
    }
  }

  /// Mulai polling berkala dari ESP32
  void start({
    required String ip,
    String deviceId = 'NODE_POLINES_01',
    int intervalMs = 1500,
    double calibGain = 1.0,
    double calibOffset = 0.0,
    double thresholdYellow = 55.0,
    double thresholdRed = 70.0,
  }) {
    final normalized = normalizeIp(ip);
    if (normalized.isEmpty) return;

    _calibGain = calibGain;
    _calibOffset = calibOffset;
    _thresholdYellow = thresholdYellow;
    _thresholdRed = thresholdRed;

    if (_timer != null && _ip == normalized) return;
    stop();
    _ip = normalized;

    // Ambil sampel pertama langsung
    _fetchOnce(deviceId);
    _timer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      _fetchOnce(deviceId);
    });
  }

  void updateCalibration({
    required double calibGain,
    required double calibOffset,
    required double thresholdYellow,
    required double thresholdRed,
  }) {
    _calibGain = calibGain;
    _calibOffset = calibOffset;
    _thresholdYellow = thresholdYellow;
    _thresholdRed = thresholdRed;
  }

  Future<void> _fetchOnce(String fallbackDeviceId) async {
    if (_isPolling || _ip.isEmpty) return;
    _isPolling = true;
    try {
      final uri = Uri.parse('http://$_ip/api/telemetry');
      final response = await http.get(uri).timeout(const Duration(seconds: 2));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final now = DateTime.now();
        final int ts = (data['ts'] is num && (data['ts'] as num).toInt() > 0)
            ? (data['ts'] as num).toInt()
            : (now.millisecondsSinceEpoch ~/ 1000);

        final double rawDb =
            (data['leq_dba'] is num) ? (data['leq_dba'] as num).toDouble() : 30.0;
        final double calibratedDb =
            double.parse(((rawDb * _calibGain) + _calibOffset).clamp(30.0, 130.0).toStringAsFixed(1));

        final String category = AcousticMath.categorizeDb(
          calibratedDb,
          thresholdYellow: _thresholdYellow,
          thresholdRed: _thresholdRed,
        );

        final bool isAnomaly = (data['is_anomaly'] == true) || calibratedDb > _thresholdRed + 5.0;
        final String anomalyType = isAnomaly
            ? (data['anomaly_type']?.toString() == 'collective' ? 'collective' : 'point')
            : 'normal';

        final reading = NoiseReading(
          deviceId: data['device_id']?.toString() ?? fallbackDeviceId,
          ts: ts,
          timestampIso: data['timestamp']?.toString().isNotEmpty == true
              ? data['timestamp'].toString()
              : now.toIso8601String(),
          leqDba: calibratedDb,
          category: category,
          isAnomaly: isAnomaly,
          anomalyType: anomalyType,
          gpsFix: data['gps_fix'] == true,
          latitude: (data['latitude'] is num) ? (data['latitude'] as num).toDouble() : 0.0,
          longitude: (data['longitude'] is num) ? (data['longitude'] as num).toDouble() : 0.0,
        );

        _lastStatus = Esp32StatusSnapshot(
          connected: true,
          ip: _ip,
          deviceId: reading.deviceId,
          leqDba: reading.leqDba,
          gpsFix: reading.gpsFix,
          satellites: (data['satellites'] is num) ? (data['satellites'] as num).toInt() : 0,
          rssi: (data['rssi'] is num) ? (data['rssi'] as num).toInt() : -127,
          uptimeSec: (data['uptime_sec'] is num) ? (data['uptime_sec'] as num).toInt() : 0,
        );

        if (!_controller.isClosed) {
          _controller.add(reading);
        }
      }
    } catch (e) {
      _lastStatus = Esp32StatusSnapshot(
        connected: false,
        ip: _ip,
        error: e.toString(),
      );
    } finally {
      _isPolling = false;
    }
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _ip = '';
  }
}
