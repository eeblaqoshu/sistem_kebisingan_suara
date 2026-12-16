import '../../core/utils/acoustic_math.dart';

/// Model pembacaan telemetri tingkat kebisingan dari API (/latest dan /readings)
class NoiseReading {
  final String deviceId;
  final int ts; // Epoch detik
  final String timestampIso;
  final double leqDba;
  final double? micDb;
  final int? micP2P;
  final int? micAvgRaw;
  final int? satellites;
  final int? wifiRssi;
  final String category; // 'green', 'yellow', 'red'
  final bool isAnomaly;
  final String anomalyType; // 'normal', 'point', 'collective'
  final double? lstmPredictedDba;
  final double? lstmRmse;
  final double? lstmThreshold;
  final double? lstmLatencyMs;
  final bool gpsFix;
  final double latitude;
  final double longitude;

  bool get isFresh {
    final ageSec = DateTime.now().millisecondsSinceEpoch ~/ 1000 - ts;
    return ts > 0 && ageSec >= -30 && ageSec <= 120;
  }

  bool get hasValidGpsFix => gpsFix && latitude != 0 && longitude != 0;

  NoiseReading({
    required this.deviceId,
    required this.ts,
    required this.timestampIso,
    required this.leqDba,
    this.micDb,
    this.micP2P,
    this.micAvgRaw,
    this.satellites,
    this.wifiRssi,
    required this.category,
    required this.isAnomaly,
    required this.anomalyType,
    this.lstmPredictedDba,
    this.lstmRmse,
    this.lstmThreshold,
    this.lstmLatencyMs,
    required this.gpsFix,
    required this.latitude,
    required this.longitude,
  });

  NoiseReading copyWith({
    String? category,
    bool? isAnomaly,
    String? anomalyType,
    double? lstmPredictedDba,
    double? lstmRmse,
    double? lstmThreshold,
    double? lstmLatencyMs,
  }) {
    return NoiseReading(
      deviceId: deviceId,
      ts: ts,
      timestampIso: timestampIso,
      leqDba: leqDba,
      micDb: micDb,
      micP2P: micP2P,
      micAvgRaw: micAvgRaw,
      satellites: satellites,
      wifiRssi: wifiRssi,
      category: category ?? this.category,
      isAnomaly: isAnomaly ?? this.isAnomaly,
      anomalyType: anomalyType ?? this.anomalyType,
      lstmPredictedDba: lstmPredictedDba ?? this.lstmPredictedDba,
      lstmRmse: lstmRmse ?? this.lstmRmse,
      lstmThreshold: lstmThreshold ?? this.lstmThreshold,
      lstmLatencyMs: lstmLatencyMs ?? this.lstmLatencyMs,
      gpsFix: gpsFix,
      latitude: latitude,
      longitude: longitude,
    );
  }

  factory NoiseReading.fromMap(Map<dynamic, dynamic> map, {String? deviceId}) {
    double readDouble(List<String> keys) {
      for (final key in keys) {
        final value = map[key];
        if (value is num) return value.toDouble();
        if (value is String) {
          final parsed = double.tryParse(value);
          if (parsed != null) return parsed;
        }
      }
      return 0.0;
    }

    int readInt(List<String> keys) {
      for (final key in keys) {
        final value = map[key];
        if (value is num) return value.toInt();
        if (value is String) {
          final parsed = int.tryParse(value);
          if (parsed != null) return parsed;
        }
      }
      return 0;
    }

    bool readBool(List<String> keys) {
      for (final key in keys) {
        final value = map[key];
        if (value is bool) return value;
        if (value is num) return value != 0;
        if (value is String) {
          return const {
            '1',
            'true',
            'yes',
          }.contains(value.trim().toLowerCase());
        }
      }
      return false;
    }

    int readTimestamp() {
      final value = map['ts'] ?? map['timestamp'] ?? map['unix'] ?? map['time'];
      if (value is num) {
        final number = value.toInt();
        return number > 1000000000000 ? number ~/ 1000 : number;
      }
      if (value is String) {
        final parsed = int.tryParse(value);
        if (parsed != null) {
          return parsed > 1000000000000 ? parsed ~/ 1000 : parsed;
        }
        final iso = DateTime.tryParse(value);
        if (iso != null) return iso.millisecondsSinceEpoch ~/ 1000;
      }
      return 0;
    }

    final ts = readTimestamp();
    final rawTimestamp =
        map['timestampIso'] ?? map['timestamp_iso'] ?? map['timestamp'];
    final timestampIso =
        rawTimestamp is String &&
            (rawTimestamp.contains('T') || rawTimestamp.contains('-'))
        ? rawTimestamp
        : (ts > 0
              ? DateTime.fromMillisecondsSinceEpoch(
                  ts * 1000,
                  isUtc: true,
                ).toIso8601String()
              : '');
    final leqDba = readDouble([
      'leq_dba',
      'leqDba',
      'dba',
      'db',
      'mic_db',
      'micDb',
    ]);

    return NoiseReading(
      deviceId: deviceId ?? map['device_id']?.toString() ?? '',
      ts: ts,
      timestampIso: timestampIso,
      leqDba: leqDba,
      micDb: map.containsKey('mic_db') || map.containsKey('micDb')
          ? readDouble(['mic_db', 'micDb'])
          : null,
      micP2P: map.containsKey('mic_p2p') || map.containsKey('micP2P')
          ? readInt(['mic_p2p', 'micP2P'])
          : null,
      micAvgRaw: map.containsKey('mic_avg_raw') || map.containsKey('micAvgRaw')
          ? readInt(['mic_avg_raw', 'micAvgRaw'])
          : null,
      satellites: map.containsKey('satellites')
          ? readInt(['satellites'])
          : null,
      wifiRssi: map.containsKey('wifi_rssi') || map.containsKey('wifiRssi')
          ? readInt(['wifi_rssi', 'wifiRssi'])
          : null,
      category:
          map['category']?.toString() ?? AcousticMath.categorizeDb(leqDba),
      isAnomaly: readBool(['is_anomaly', 'isAnomaly']),
      anomalyType:
          map['anomaly_type']?.toString() ??
          map['anomalyType']?.toString() ??
          'normal',
      gpsFix: readBool(['gps_fix', 'gpsFix', 'gps_fix_valid']),
      latitude: readDouble(['latitude', 'lat']),
      longitude: readDouble(['longitude', 'lng', 'lon']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'ts': ts,
      'timestamp': timestampIso,
      'leq_dba': leqDba,
      if (micDb != null) 'mic_db': micDb,
      if (micP2P != null) 'mic_p2p': micP2P,
      if (micAvgRaw != null) 'mic_avg_raw': micAvgRaw,
      if (satellites != null) 'satellites': satellites,
      if (wifiRssi != null) 'wifi_rssi': wifiRssi,
      'category': category,
      'is_anomaly': isAnomaly,
      'anomaly_type': anomalyType,
      if (lstmPredictedDba != null) 'lstm_pred_dba': lstmPredictedDba,
      if (lstmRmse != null) 'lstm_rmse': lstmRmse,
      if (lstmThreshold != null) 'lstm_threshold': lstmThreshold,
      if (lstmLatencyMs != null) 'lstm_latency_ms': lstmLatencyMs,
      'gps_fix': gpsFix,
      'latitude': latitude,
      'longitude': longitude,
    };
  }
}
