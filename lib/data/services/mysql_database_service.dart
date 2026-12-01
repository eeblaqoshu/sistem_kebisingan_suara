import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:mysql_client/mysql_client.dart';
import '../models/measurement_session.dart';
import '../models/noise_reading.dart';
import '../models/session_event.dart';
import '../models/session_report.dart';

/// Konfigurasi koneksi database MySQL
class MysqlConfig {
  final String host;
  final int port;
  final String user;
  final String password;
  final String databaseName;
  final bool secure;

  const MysqlConfig({
    required this.host,
    this.port = 3306,
    this.user = 'geoleq',
    this.password = 'geoleq123',
    this.databaseName = 'geoleq_db',
    this.secure = false,
  });

  factory MysqlConfig.defaultConfig() {
    const configuredHost = String.fromEnvironment('MYSQL_HOST');
    const configuredPort = int.fromEnvironment('MYSQL_PORT', defaultValue: 3306);
    const configuredUser = String.fromEnvironment(
      'MYSQL_USER',
      defaultValue: 'geoleq',
    );
    const configuredPassword = String.fromEnvironment(
      'MYSQL_PASSWORD',
      defaultValue: 'geoleq123',
    );
    const configuredDatabase = String.fromEnvironment(
      'MYSQL_DATABASE',
      defaultValue: 'geoleq_db',
    );

    final fallbackHost =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? '10.0.2.2'
            : '127.0.0.1';
    return MysqlConfig(
      host: configuredHost.isNotEmpty ? configuredHost : fallbackHost,
      port: configuredPort,
      user: configuredUser,
      password: configuredPassword,
      databaseName: configuredDatabase,
    );
  }

  MysqlConfig copyWith({
    String? host,
    int? port,
    String? user,
    String? password,
    String? databaseName,
    bool? secure,
  }) {
    return MysqlConfig(
      host: host ?? this.host,
      port: port ?? this.port,
      user: user ?? this.user,
      password: password ?? this.password,
      databaseName: databaseName ?? this.databaseName,
      secure: secure ?? this.secure,
    );
  }
}

/// Bundel data laporan lengkap untuk satu sesi pengukuran
class SavedReportBundle {
  final MeasurementSession session;
  final SessionReport report;
  final List<SessionEvent> events;
  final List<NoiseReading> readings;

  const SavedReportBundle({
    required this.session,
    required this.report,
    this.events = const [],
    this.readings = const [],
  });
}

/// Layanan CRUD database MySQL untuk riwayat sesi dan laporan analisis GeoLeq
class MysqlDatabaseService {
  MysqlConfig _config;

  MysqlDatabaseService({MysqlConfig? config})
      : _config = config ?? MysqlConfig.defaultConfig();

  MysqlConfig get config => _config;

  void updateConfig(MysqlConfig newConfig) {
    _config = newConfig;
  }

  Future<MySQLConnection> _openConnection() async {
    final conn = await MySQLConnection.createConnection(
      host: _config.host,
      port: _config.port,
      userName: _config.user,
      password: _config.password,
      databaseName: _config.databaseName,
      secure: _config.secure,
    );
    await conn.connect(timeoutMs: 8000);
    return conn;
  }

  /// Menguji koneksi ke server MySQL & database geoleq_db
  Future<void> testConnection() async {
    final conn = await _openConnection();
    try {
      await conn.execute('SELECT 1');
    } finally {
      await conn.close();
    }
  }

  /// Menyimpan sesi, laporan 9 bagian, event kronologi, dan readings ke MySQL
  Future<void> saveSessionReportBundle(SavedReportBundle bundle) async {
    final conn = await _openConnection();
    try {
      await conn.transactional((txn) async {
        final s = bundle.session;
        await txn.execute(
          '''
          INSERT INTO measurement_sessions (
            id, name, purpose, node_ids_json, location_point_ids_json,
            status, start_ts, end_ts, notes, calib_snapshot_json,
            threshold_snapshot_json, created_by, created_at
          ) VALUES (
            :id, :name, :purpose, :nodeIdsJson, :locationPointIdsJson,
            :status, :startTs, :endTs, :notes, :calibSnapshotJson,
            :thresholdSnapshotJson, :createdBy, :createdAt
          )
          ON DUPLICATE KEY UPDATE
            name = VALUES(name),
            purpose = VALUES(purpose),
            status = VALUES(status),
            end_ts = VALUES(end_ts),
            notes = VALUES(notes)
          ''',
          {
            'id': s.id,
            'name': s.name,
            'purpose': s.purpose,
            'nodeIdsJson': jsonEncode(s.nodeIds),
            'locationPointIdsJson': jsonEncode(s.locationPointIds),
            'status': s.status,
            'startTs': s.startTs,
            'endTs': s.endTs,
            'notes': s.notes,
            'calibSnapshotJson': jsonEncode(s.calibSnapshot),
            'thresholdSnapshotJson': jsonEncode(s.thresholdSnapshot),
            'createdBy': s.createdBy,
            'createdAt': s.createdAt,
          },
        );

        final r = bundle.report;
        await txn.execute(
          '''
          INSERT INTO session_reports (
            session_id, node_ids_json, period_start_ts, period_end_ts,
            sample_count, no_gps_count, baseline_minutes, final_minutes,
            baseline_leq, final_leq, delta_leq, leq_period, lmax, lmax_ts,
            lmin, l10, l50, l90, pct_green, pct_yellow, pct_red,
            anomaly_count, anomaly_breakdown_json, auto_conclusion,
            user_conclusion, threshold_snapshot_json, calib_snapshot_json,
            created_at, updated_at, created_by
          ) VALUES (
            :sessionId, :nodeIdsJson, :periodStartTs, :periodEndTs,
            :sampleCount, :noGpsCount, :baselineMinutes, :finalMinutes,
            :baselineLeq, :finalLeq, :deltaLeq, :leqPeriod, :lmax, :lmaxTs,
            :lmin, :l10, :l50, :l90, :pctGreen, :pctYellow, :pctRed,
            :anomalyCount, :anomalyBreakdownJson, :autoConclusion,
            :userConclusion, :thresholdSnapshotJson, :calibSnapshotJson,
            :createdAt, :updatedAt, :createdBy
          )
          ON DUPLICATE KEY UPDATE
            user_conclusion = VALUES(user_conclusion),
            updated_at = VALUES(updated_at)
          ''',
          {
            'sessionId': r.sessionId,
            'nodeIdsJson': jsonEncode(r.nodeIds),
            'periodStartTs': r.periodStartTs,
            'periodEndTs': r.periodEndTs,
            'sampleCount': r.sampleCount,
            'noGpsCount': r.noGpsCount,
            'baselineMinutes': r.baselineMinutes,
            'finalMinutes': r.finalMinutes,
            'baselineLeq': r.baselineLeq,
            'finalLeq': r.finalLeq,
            'deltaLeq': r.deltaLeq,
            'leqPeriod': r.leqPeriod,
            'lmax': r.lmax,
            'lmaxTs': r.lmaxTs,
            'lmin': r.lmin,
            'l10': r.l10,
            'l50': r.l50,
            'l90': r.l90,
            'pctGreen': r.pctGreen,
            'pctYellow': r.pctYellow,
            'pctRed': r.pctRed,
            'anomalyCount': r.anomalyCount,
            'anomalyBreakdownJson': jsonEncode(r.anomalyBreakdown),
            'autoConclusion': r.autoConclusion,
            'userConclusion': r.userConclusion,
            'thresholdSnapshotJson': jsonEncode(r.thresholdSnapshot),
            'calibSnapshotJson': jsonEncode(r.calibSnapshot),
            'createdAt': r.createdAt,
            'updatedAt': r.updatedAt,
            'createdBy': r.createdBy,
          },
        );

        for (final evt in bundle.events) {
          await txn.execute(
            '''
            INSERT IGNORE INTO session_events (
              id, session_id, ts, type, kind, title, notes, device_id, data_json
            ) VALUES (
              :id, :sessionId, :ts, :type, :kind, :title, :notes, :deviceId, :dataJson
            )
            ''',
            {
              'id': evt.id,
              'sessionId': evt.sessionId,
              'ts': evt.ts,
              'type': evt.type,
              'kind': evt.kind,
              'title': evt.title,
              'notes': evt.notes,
              'deviceId': evt.deviceId,
              'dataJson': evt.data != null ? jsonEncode(evt.data) : null,
            },
          );
        }

        for (final rd in bundle.readings) {
          await txn.execute(
            '''
            INSERT INTO session_readings (
              session_id, device_id, ts, timestamp_iso, leq_dba, category,
              is_anomaly, anomaly_type, gps_fix, latitude, longitude
            ) VALUES (
              :sessionId, :deviceId, :ts, :timestampIso, :leqDba, :category,
              :isAnomaly, :anomalyType, :gpsFix, :latitude, :longitude
            )
            ''',
            {
              'sessionId': s.id,
              'deviceId': rd.deviceId,
              'ts': rd.ts,
              'timestampIso': rd.timestampIso,
              'leqDba': rd.leqDba,
              'category': rd.category,
              'isAnomaly': rd.isAnomaly ? 1 : 0,
              'anomalyType': rd.anomalyType,
              'gpsFix': rd.gpsFix ? 1 : 0,
              'latitude': rd.latitude,
              'longitude': rd.longitude,
            },
          );
        }
      });
    } finally {
      await conn.close();
    }
  }

  /// Mengambil daftar ringkasan sesi & laporan dari MySQL (diurutkan terbaru)
  Future<List<SavedReportBundle>> fetchAllReports() async {
    final conn = await _openConnection();
    try {
      final res = await conn.execute('''
        SELECT
          s.id AS s_id, s.name AS s_name, s.purpose AS s_purpose,
          s.node_ids_json AS s_node_ids_json,
          s.location_point_ids_json AS s_location_point_ids_json,
          s.status AS s_status, s.start_ts AS s_start_ts, s.end_ts AS s_end_ts,
          s.notes AS s_notes, s.calib_snapshot_json AS s_calib_snapshot_json,
          s.threshold_snapshot_json AS s_threshold_snapshot_json,
          s.created_by AS s_created_by, s.created_at AS s_created_at,
          r.session_id AS r_session_id, r.node_ids_json AS r_node_ids_json,
          r.period_start_ts AS r_period_start_ts, r.period_end_ts AS r_period_end_ts,
          r.sample_count AS r_sample_count, r.no_gps_count AS r_no_gps_count,
          r.baseline_minutes AS r_baseline_minutes, r.final_minutes AS r_final_minutes,
          r.baseline_leq AS r_baseline_leq, r.final_leq AS r_final_leq,
          r.delta_leq AS r_delta_leq, r.leq_period AS r_leq_period,
          r.lmax AS r_lmax, r.lmax_ts AS r_lmax_ts, r.lmin AS r_lmin,
          r.l10 AS r_l10, r.l50 AS r_l50, r.l90 AS r_l90,
          r.pct_green AS r_pct_green, r.pct_yellow AS r_pct_yellow, r.pct_red AS r_pct_red,
          r.anomaly_count AS r_anomaly_count, r.anomaly_breakdown_json AS r_anomaly_breakdown_json,
          r.auto_conclusion AS r_auto_conclusion, r.user_conclusion AS r_user_conclusion,
          r.threshold_snapshot_json AS r_threshold_snapshot_json,
          r.calib_snapshot_json AS r_calib_snapshot_json,
          r.created_at AS r_created_at, r.updated_at AS r_updated_at, r.created_by AS r_created_by
        FROM session_reports r
        INNER JOIN measurement_sessions s ON s.id = r.session_id
        ORDER BY r.period_start_ts DESC
      ''');

      final bundles = <SavedReportBundle>[];
      for (final row in res.rows) {
        final m = row.assoc();
        final session = MeasurementSession(
          id: m['s_id'] ?? '',
          name: m['s_name'] ?? '',
          purpose: m['s_purpose'] ?? '',
          nodeIds: _decodeStringList(m['s_node_ids_json']),
          locationPointIds: _decodeStringList(m['s_location_point_ids_json']),
          status: m['s_status'] ?? 'ended',
          startTs: _toInt(m['s_start_ts']),
          endTs: _toNullableInt(m['s_end_ts']),
          notes: m['s_notes'] ?? '',
          calibSnapshot: _decodeMap(m['s_calib_snapshot_json']),
          thresholdSnapshot: _decodeMap(m['s_threshold_snapshot_json']),
          createdBy: m['s_created_by'],
          createdAt: m['s_created_at'],
        );

        final report = SessionReport(
          sessionId: m['r_session_id'] ?? session.id,
          nodeIds: _decodeStringList(m['r_node_ids_json']),
          periodStartTs: _toInt(m['r_period_start_ts']),
          periodEndTs: _toInt(m['r_period_end_ts']),
          sampleCount: _toInt(m['r_sample_count']),
          noGpsCount: _toInt(m['r_no_gps_count']),
          baselineMinutes: _toInt(m['r_baseline_minutes'], fallback: 5),
          finalMinutes: _toInt(m['r_final_minutes'], fallback: 5),
          baselineLeq: _toDouble(m['r_baseline_leq']),
          finalLeq: _toDouble(m['r_final_leq']),
          deltaLeq: _toDouble(m['r_delta_leq']),
          leqPeriod: _toDouble(m['r_leq_period']),
          lmax: _toDouble(m['r_lmax']),
          lmaxTs: _toNullableInt(m['r_lmax_ts']),
          lmin: _toDouble(m['r_lmin']),
          l10: _toDouble(m['r_l10']),
          l50: _toDouble(m['r_l50']),
          l90: _toDouble(m['r_l90']),
          pctGreen: _toDouble(m['r_pct_green']),
          pctYellow: _toDouble(m['r_pct_yellow']),
          pctRed: _toDouble(m['r_pct_red']),
          anomalyCount: _toInt(m['r_anomaly_count']),
          anomalyBreakdown: _decodeIntMap(m['r_anomaly_breakdown_json']),
          autoConclusion: m['r_auto_conclusion'] ?? '',
          userConclusion: m['r_user_conclusion'] ?? '',
          thresholdSnapshot: _decodeMap(m['r_threshold_snapshot_json']),
          calibSnapshot: _decodeMap(m['r_calib_snapshot_json']),
          createdAt: m['r_created_at'],
          updatedAt: m['r_updated_at'],
          createdBy: m['r_created_by'],
        );

        bundles.add(SavedReportBundle(session: session, report: report));
      }
      return bundles;
    } finally {
      await conn.close();
    }
  }

  /// Mengambil detail events & readings untuk satu sesi dari MySQL
  Future<SavedReportBundle> fetchSessionDetails(SavedReportBundle summary) async {
    final conn = await _openConnection();
    try {
      final evtRes = await conn.execute(
        'SELECT * FROM session_events WHERE session_id = :sessionId ORDER BY ts ASC',
        {'sessionId': summary.session.id},
      );
      final events = evtRes.rows.map((row) {
        final m = row.assoc();
        return SessionEvent(
          id: m['id'] ?? '',
          sessionId: m['session_id'] ?? summary.session.id,
          ts: _toInt(m['ts']),
          type: m['type'] ?? 'auto',
          kind: m['kind'] ?? 'note',
          title: m['title'] ?? '',
          notes: m['notes'] ?? '',
          deviceId: m['device_id'],
          data: m['data_json'] != null ? _decodeMap(m['data_json']) : null,
        );
      }).toList();

      final rdRes = await conn.execute(
        'SELECT * FROM session_readings WHERE session_id = :sessionId ORDER BY ts ASC',
        {'sessionId': summary.session.id},
      );
      final readings = rdRes.rows.map((row) {
        final m = row.assoc();
        return NoiseReading(
          deviceId: m['device_id'] ?? '',
          ts: _toInt(m['ts']),
          timestampIso: m['timestamp_iso'] ?? '',
          leqDba: _toDouble(m['leq_dba']),
          category: m['category'] ?? 'green',
          isAnomaly: _toInt(m['is_anomaly']) == 1,
          anomalyType: m['anomaly_type'] ?? 'normal',
          gpsFix: _toInt(m['gps_fix']) == 1,
          latitude: _toDouble(m['latitude']),
          longitude: _toDouble(m['longitude']),
        );
      }).toList();

      return SavedReportBundle(
        session: summary.session,
        report: summary.report,
        events: events,
        readings: readings,
      );
    } finally {
      await conn.close();
    }
  }

  /// Memperbarui catatan kesimpulan peneliti pada laporan
  Future<void> updateUserConclusion(String sessionId, String userConclusion) async {
    final conn = await _openConnection();
    try {
      await conn.execute(
        '''
        UPDATE session_reports
        SET user_conclusion = :userConclusion, updated_at = :updatedAt
        WHERE session_id = :sessionId
        ''',
        {
          'sessionId': sessionId,
          'userConclusion': userConclusion,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } finally {
      await conn.close();
    }
  }

  /// Menghapus sesi beserta laporan, event, dan readings-nya dari MySQL
  Future<void> deleteSessionReport(String sessionId) async {
    final conn = await _openConnection();
    try {
      await conn.execute(
        'DELETE FROM measurement_sessions WHERE id = :sessionId',
        {'sessionId': sessionId},
      );
    } finally {
      await conn.close();
    }
  }

  static List<String> _decodeStringList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      return List<String>.from(jsonDecode(raw) as List);
    } catch (_) {
      return const [];
    }
  }

  static Map<String, dynamic> _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return const {};
    }
  }

  static Map<String, int> _decodeIntMap(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw) as Map;
      return decoded.map((k, v) => MapEntry(k.toString(), _toInt(v?.toString())));
    } catch (_) {
      return const {};
    }
  }

  static int _toInt(dynamic val, {int fallback = 0}) {
    if (val == null) return fallback;
    return int.tryParse(val.toString()) ?? double.tryParse(val.toString())?.toInt() ?? fallback;
  }

  static int? _toNullableInt(dynamic val) {
    if (val == null) return null;
    return int.tryParse(val.toString()) ?? double.tryParse(val.toString())?.toInt();
  }

  static double _toDouble(dynamic val, {double fallback = 0.0}) {
    if (val == null) return fallback;
    return double.tryParse(val.toString()) ?? fallback;
  }
}
