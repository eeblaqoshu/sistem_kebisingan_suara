import '../models/measurement_session.dart';
import '../models/session_event.dart';
import '../models/session_report.dart';
import '../models/noise_reading.dart';
import '../services/mysql_database_service.dart';
import '../../core/utils/acoustic_math.dart';
import '../../core/utils/auto_conclusion.dart';

/// Repository manajemen sesi pengukuran, event timeline, dan kalkulasi laporan 9 bagian
class SessionRepository {
  final MysqlDatabaseService? mysqlService;

  MeasurementSession? _activeSession;
  final List<SessionEvent> _activeEvents = [];
  final List<MeasurementSession> _sessionHistory = [];
  final Map<String, SessionReport> _reportsMap = {};
  final List<SavedReportBundle> _localReportBundles = [];
  String? _lastDbError;

  // Debounce state untuk auto category change
  String? _lastCategory;
  int _lastCategoryChangeTs = 0;
  double _lastRecordedLeq = 0.0;

  SessionRepository({this.mysqlService});

  MeasurementSession? get activeSession => _activeSession;
  List<SessionEvent> get activeEvents => List.unmodifiable(_activeEvents);
  String? get lastDbError => _lastDbError;

  /// Memulai sesi baru (Dibatasi maksimal 1 sesi aktif per node)
  Future<MeasurementSession> startSession({
    required String name,
    required String purpose,
    required List<String> nodeIds,
    required List<String> locationPointIds,
    required Map<String, dynamic> calibSnapshot,
    required Map<String, dynamic> thresholdSnapshot,
    String? createdBy,
  }) async {
    if (_activeSession != null && _activeSession!.status == 'active') {
      throw Exception('Masih terdapat sesi aktif yang belum diakhiri.');
    }

    final sessionId = 'sess_${DateTime.now().millisecondsSinceEpoch}';
    final nowTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    final session = MeasurementSession(
      id: sessionId,
      name: name,
      purpose: purpose,
      nodeIds: nodeIds,
      locationPointIds: locationPointIds,
      status: 'active',
      startTs: nowTs,
      calibSnapshot: calibSnapshot,
      thresholdSnapshot: thresholdSnapshot,
      createdBy: createdBy ?? 'researcher',
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );

    _activeSession = session;
    _activeEvents.clear();
    _lastCategory = null;
    _lastCategoryChangeTs = 0;
    _lastRecordedLeq = 0.0;

    // Catat event awal sesi
    final startEvent = SessionEvent(
      id: 'evt_${DateTime.now().millisecondsSinceEpoch}',
      sessionId: sessionId,
      ts: nowTs,
      type: 'auto',
      kind: 'note',
      title: 'Sesi Pengukuran Dimulai',
      notes: 'Tujuan: $purpose',
    );
    _activeEvents.add(startEvent);

    return session;
  }

  /// Menambahkan catatan kejadian manual dari peneliti
  Future<void> addManualEvent({
    required String title,
    String notes = '',
    String? deviceId,
  }) async {
    if (_activeSession == null) return;

    final nowTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final event = SessionEvent(
      id: 'evt_${DateTime.now().millisecondsSinceEpoch}',
      sessionId: _activeSession!.id,
      ts: nowTs,
      type: 'manual',
      kind: 'note',
      title: title,
      notes: notes,
      deviceId: deviceId,
    );

    _activeEvents.add(event);
  }

  /// Memproses pembacaan telemetri untuk auto-event (dengan debouncing dan histeresis 1.5 dBA)
  void processTelemetryForAutoEvents(NoiseReading reading) {
    if (_activeSession == null || _activeSession!.status != 'active') return;
    if (_activeSession!.nodeIds.isNotEmpty &&
        !_activeSession!.nodeIds.contains(reading.deviceId)) {
      return;
    }

    final nowTs = reading.ts;

    // 1. Cek Anomali LSTM Autoencoder
    if (reading.isAnomaly) {
      final eventId = 'evt_anom_${nowTs}_${reading.deviceId}';
      if (_activeEvents.any((e) => e.id == eventId)) return;

      final rmseInfo = reading.lstmRmse != null
          ? ' | RMSE: ${reading.lstmRmse!.toStringAsFixed(2)} dBA'
              '${reading.lstmThreshold != null ? " (Ambang ${reading.lstmThreshold!.toStringAsFixed(2)})" : ""}'
          : '';
      final predInfo = reading.lstmPredictedDba != null
          ? ' | Prediksi: ${reading.lstmPredictedDba!.toStringAsFixed(1)} dBA'
          : '';

      final anomalyEvent = SessionEvent(
        id: eventId,
        sessionId: _activeSession!.id,
        ts: nowTs,
        type: 'auto',
        kind: 'anomaly',
        title:
            'Anomali ${reading.anomalyType.toUpperCase()} Terdeteksi (${reading.leqDba.toStringAsFixed(1)} dBA)',
        notes: 'LSTM Autoencoder$predInfo$rmseInfo',
        deviceId: reading.deviceId,
        data: {
          'leq': reading.leqDba,
          'anomaly_type': reading.anomalyType,
          'category': reading.category,
          if (reading.lstmPredictedDba != null)
            'lstm_pred_dba': reading.lstmPredictedDba,
          if (reading.lstmRmse != null) 'lstm_rmse': reading.lstmRmse,
          if (reading.lstmThreshold != null)
            'lstm_threshold': reading.lstmThreshold,
        },
      );
      _activeEvents.add(anomalyEvent);
      return;
    }

    // 2. Cek Kategori Change dengan Histeresis 1.5 dBA & Debounce 10 detik
    if (_lastCategory == null) {
      _lastCategory = reading.category;
      _lastCategoryChangeTs = nowTs;
      _lastRecordedLeq = reading.leqDba;
    } else if (_lastCategory != reading.category) {
      final double deltaFromLast = (reading.leqDba - _lastRecordedLeq).abs();
      final int timeDiff = nowTs - _lastCategoryChangeTs;

      if (deltaFromLast >= 1.5 && timeDiff >= 10) {
        final catEvent = SessionEvent(
          id: 'evt_cat_${nowTs}_${reading.deviceId}',
          sessionId: _activeSession!.id,
          ts: nowTs,
          type: 'auto',
          kind: 'category_change',
          title:
              'Kategori Berubah ke ${reading.category.toUpperCase()} (${reading.leqDba} dBA)',
          notes:
              'Perubahan tingkat kebisingan lingkungan melampaui ambang batas',
          deviceId: reading.deviceId,
          data: {'category': reading.category, 'leq': reading.leqDba},
        );
        _activeEvents.add(catEvent);
        _lastCategory = reading.category;
        _lastCategoryChangeTs = nowTs;
        _lastRecordedLeq = reading.leqDba;
      }
    }
  }

  /// Mengakhiri sesi secara instan di memori & menghitung seluruh 9 bagian laporan logaritmik + LSTM
  SavedReportBundle finalizeActiveSessionLocally({
    required List<NoiseReading> sessionReadings,
    String userConclusion = '',
    String locationName = 'Area Pengukuran',
  }) {
    if (_activeSession == null) {
      throw Exception('Tidak ada sesi yang sedang aktif.');
    }

    final endTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final currentSession = _activeSession!.copyWith(
      status: 'ended',
      endTs: endTs,
    );

    // Filter bacaan yang sesuai rentang sesi (dengan toleransi kecil clock skew ESP32/server)
    final readings = sessionReadings
        .where((r) => r.ts >= currentSession.startTs - 5 && r.ts <= endTs + 30)
        .toList();

    final int sampleCount = readings.length;
    final int noGpsCount = readings.where((r) => !r.gpsFix).length;

    final List<double> allDbValues = readings.map((r) => r.leqDba).toList();

    // 1. Hitung Leq Periode Secara Logaritmik (ISO 1996)
    final double leqPeriod = AcousticMath.computeLeq(allDbValues);

    // 2. Hitung Lmax, Lmin, dan Lmax Timestamp
    final double lmax = AcousticMath.computeLmax(allDbValues);
    final double lmin = AcousticMath.computeLmin(allDbValues);
    int? lmaxTs;
    if (readings.isNotEmpty) {
      final maxReading = readings.reduce(
        (curr, next) => curr.leqDba > next.leqDba ? curr : next,
      );
      lmaxTs = maxReading.ts;
    }

    // 3. Hitung Persentil Akustik (L10, L50, L90)
    final percentiles = AcousticMath.computePercentiles(allDbValues);
    final double l10 = percentiles['l10'] ?? 0.0;
    final double l50 = percentiles['l50'] ?? 0.0;
    final double l90 = percentiles['l90'] ?? 0.0;

    // 4. Hitung Distribusi Kategori
    final categories = AcousticMath.computeCategoryPercentages(allDbValues);
    final double pctGreen = categories['green'] ?? 0.0;
    final double pctYellow = categories['yellow'] ?? 0.0;
    final double pctRed = categories['red'] ?? 0.0;

    // 5. Hitung Baseline (N menit pertama, default 5 menit)
    final int baselineDurationSec = 5 * 60;
    final baselineReadings = readings
        .where((r) => r.ts <= (currentSession.startTs + baselineDurationSec))
        .map((r) => r.leqDba)
        .toList();
    final double baselineLeq = AcousticMath.computeLeq(baselineReadings);

    // 6. Hitung Final Condition (N menit terakhir, default 5 menit)
    final int finalStartBoundary = endTs - (5 * 60);
    final finalReadings = readings
        .where((r) => r.ts >= finalStartBoundary)
        .map((r) => r.leqDba)
        .toList();
    final double finalLeq = AcousticMath.computeLeq(
      finalReadings.isNotEmpty ? finalReadings : baselineReadings,
    );

    // 7. Hitung Delta Leq
    final double deltaLeq = AcousticMath.computeDeltaLeq(baselineLeq, finalLeq);

    // 8. Rincian Anomali & Ringkasan Inferensi LSTM Autoencoder
    final anomalyReadings = readings.where((r) => r.isAnomaly).toList();
    final int pointCount = anomalyReadings
        .where((r) => r.anomalyType == 'point')
        .length;
    final int collectiveCount = anomalyReadings
        .where((r) => r.anomalyType == 'collective')
        .length;

    final lstmEvaluated = readings.where((r) => r.lstmRmse != null).toList();
    double? lstmMeanRmse;
    double? lstmMaxRmse;
    double? lstmThreshold;
    double? lstmAvgLatencyMs;

    if (lstmEvaluated.isNotEmpty) {
      double rmseSum = 0.0;
      double maxRmse = 0.0;
      double latSum = 0.0;
      for (final r in lstmEvaluated) {
        final rmse = r.lstmRmse ?? 0.0;
        rmseSum += rmse;
        if (rmse > maxRmse) maxRmse = rmse;
        latSum += r.lstmLatencyMs ?? 0.0;
      }
      lstmMeanRmse = double.parse(
        (rmseSum / lstmEvaluated.length).toStringAsFixed(2),
      );
      lstmMaxRmse = double.parse(maxRmse.toStringAsFixed(2));
      lstmThreshold = lstmEvaluated.last.lstmThreshold ?? 3.5;
      lstmAvgLatencyMs = double.parse(
        (latSum / lstmEvaluated.length).toStringAsFixed(2),
      );
    }

    final reportThresholdSnapshot = Map<String, dynamic>.from(
      currentSession.thresholdSnapshot,
    );
    if (lstmEvaluated.isNotEmpty) {
      reportThresholdSnapshot['lstm'] = {
        'modelName': 'LSTM Autoencoder (1-Layer, 16 Unit, Tanh)',
        'evaluatedCount': lstmEvaluated.length,
        'meanRmse': lstmMeanRmse,
        'maxRmse': lstmMaxRmse,
        'threshold': lstmThreshold,
        'avgLatencyMs': lstmAvgLatencyMs,
        'anomalyRatePct': double.parse(
          ((anomalyReadings.length / lstmEvaluated.length) * 100)
              .toStringAsFixed(1),
        ),
      };
    }

    // 9. Generate Kesimpulan Otomatis Deterministik (FR-9)
    final int durationMinutes = ((endTs - currentSession.startTs) / 60)
        .ceil()
        .clamp(1, 9999);
    final String autoConclusion = AutoConclusionGenerator.generate(
      durationMinutes: durationMinutes,
      locationName: locationName,
      leqPeriod: leqPeriod,
      baselineLeq: baselineLeq,
      finalLeq: finalLeq,
      deltaLeq: deltaLeq,
      lmax: lmax,
      lmaxTs: lmaxTs,
      anomalyCount: anomalyReadings.length,
      pointAnomalyCount: pointCount,
      collectiveAnomalyCount: collectiveCount,
      pctRed: pctRed,
      lstmMeanRmse: lstmMeanRmse,
      lstmMaxRmse: lstmMaxRmse,
      lstmThreshold: lstmThreshold,
    );

    final report = SessionReport(
      sessionId: currentSession.id,
      nodeIds: currentSession.nodeIds,
      periodStartTs: currentSession.startTs,
      periodEndTs: endTs,
      sampleCount: sampleCount,
      noGpsCount: noGpsCount,
      baselineMinutes: 5,
      finalMinutes: 5,
      baselineLeq: baselineLeq,
      finalLeq: finalLeq,
      deltaLeq: deltaLeq,
      leqPeriod: leqPeriod,
      lmax: lmax,
      lmaxTs: lmaxTs,
      lmin: lmin,
      l10: l10,
      l50: l50,
      l90: l90,
      pctGreen: pctGreen,
      pctYellow: pctYellow,
      pctRed: pctRed,
      anomalyCount: anomalyReadings.length,
      anomalyBreakdown: {'point': pointCount, 'collective': collectiveCount},
      autoConclusion: autoConclusion,
      userConclusion: userConclusion,
      thresholdSnapshot: reportThresholdSnapshot,
      calibSnapshot: currentSession.calibSnapshot,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );

    final bundle = SavedReportBundle(
      session: currentSession,
      report: report,
      events: List<SessionEvent>.from(_activeEvents),
      readings: List<NoiseReading>.from(readings),
    );

    _sessionHistory.insert(0, currentSession);
    _reportsMap[currentSession.id] = report;
    _localReportBundles.insert(0, bundle);
    _activeSession = null;
    _activeEvents.clear();

    return bundle;
  }

  /// Menyimpan bundel laporan ke MySQL secara asinkron tanpa menahan penutupan sesi di UI
  Future<void> persistBundleToMysql(SavedReportBundle bundle) async {
    if (mysqlService == null) return;
    try {
      await mysqlService!.saveSessionReportBundle(bundle);
      _lastDbError = null;
    } catch (e) {
      _lastDbError = e.toString();
    }
  }

  /// Mengakhiri sesi pengukuran & menghitung otomatis seluruh 9 bagian laporan logaritmik
  Future<SessionReport> endSession({
    required List<NoiseReading> sessionReadings,
    String userConclusion = '',
    String locationName = 'Area Pengukuran',
  }) async {
    final bundle = finalizeActiveSessionLocally(
      sessionReadings: sessionReadings,
      userConclusion: userConclusion,
      locationName: locationName,
    );
    await persistBundleToMysql(bundle);
    return bundle.report;
  }

  /// Mengambil daftar laporan analisis dari MySQL (fallback ke cache lokal jika MySQL belum terhubung)
  Future<List<SavedReportBundle>> loadReportHistory() async {
    if (mysqlService == null) {
      return List.unmodifiable(_localReportBundles);
    }
    try {
      final remoteBundles = await mysqlService!.fetchAllReports();
      _lastDbError = null;
      return remoteBundles;
    } catch (e) {
      _lastDbError = e.toString();
      return List.unmodifiable(_localReportBundles);
    }
  }

  /// Mengambil detail event & readings untuk satu laporan
  Future<SavedReportBundle> loadReportDetails(SavedReportBundle summary) async {
    if (summary.events.isNotEmpty ||
        summary.readings.isNotEmpty ||
        mysqlService == null) {
      return summary;
    }
    try {
      final detailed = await mysqlService!.fetchSessionDetails(summary);
      _lastDbError = null;
      return detailed;
    } catch (e) {
      _lastDbError = e.toString();
      return summary;
    }
  }

  /// Memperbarui kesimpulan peneliti pada MySQL dan cache lokal
  Future<void> updateUserConclusion(
    String sessionId,
    String userConclusion,
  ) async {
    final existing = _reportsMap[sessionId];
    if (existing != null) {
      _reportsMap[sessionId] = existing.copyWith(
        userConclusion: userConclusion,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
    }
    final idx = _localReportBundles.indexWhere(
      (b) => b.session.id == sessionId,
    );
    if (idx != -1) {
      final b = _localReportBundles[idx];
      _localReportBundles[idx] = SavedReportBundle(
        session: b.session,
        report: b.report.copyWith(
          userConclusion: userConclusion,
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        ),
        events: b.events,
        readings: b.readings,
      );
    }
    if (mysqlService != null) {
      await mysqlService!.updateUserConclusion(sessionId, userConclusion);
    }
  }

  /// Menghapus laporan dari MySQL dan cache lokal
  Future<void> deleteReport(String sessionId) async {
    _reportsMap.remove(sessionId);
    _sessionHistory.removeWhere((s) => s.id == sessionId);
    _localReportBundles.removeWhere((b) => b.session.id == sessionId);
    if (mysqlService != null) {
      await mysqlService!.deleteSessionReport(sessionId);
    }
  }

  SessionReport? getReport(String sessionId) => _reportsMap[sessionId];
  List<MeasurementSession> getSessionHistory() =>
      List.unmodifiable(_sessionHistory);
}
