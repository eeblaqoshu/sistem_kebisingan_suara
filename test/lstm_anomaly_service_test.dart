import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoleq_application/data/models/noise_reading.dart';
import 'package:geoleq_application/data/repositories/session_repository.dart';
import 'package:geoleq_application/data/services/lstm_anomaly_service.dart';

NoiseReading _makeReading(int ts, double dba) {
  return NoiseReading(
    deviceId: 'NODE_POLINES_01',
    ts: ts,
    timestampIso: DateTime.fromMillisecondsSinceEpoch(
      ts * 1000,
      isUtc: true,
    ).toIso8601String(),
    leqDba: dba,
    category: dba < 55 ? 'green' : (dba <= 70 ? 'yellow' : 'red'),
    isAnomaly: false,
    anomalyType: 'normal',
    gpsFix: true,
    latitude: -7.052549,
    longitude: 110.435579,
  );
}

void main() {
  late String weightsJson;

  setUpAll(() {
    weightsJson = File(
      'assets/models/lstm_autoencoder_weights.json',
    ).readAsStringSync();
  });

  group('LstmAnomalyService (On-Device LSTM Autoencoder)', () {
    test('loads trained weights and classifies normal ambient stream as normal', () {
      final service = LstmAnomalyService()..loadFromJsonString(weightsJson);
      expect(service.isLoaded, isTrue);

      final normalValues = [82.0, 82.4, 81.8, 82.6, 82.1, 82.5, 81.9, 82.3, 82.2, 82.6];
      final baseTs = 1797000000;
      for (int i = 0; i < normalValues.length; i++) {
        final eval = service.evaluate(_makeReading(baseTs + i * 2, normalValues[i]));
        expect(eval.reading.isAnomaly, isFalse);
        expect(eval.reading.anomalyType, 'normal');
        expect(eval.reading.lstmRmse, isNotNull);
        expect(eval.reading.lstmPredictedDba, isNotNull);
        expect(eval.reading.lstmLatencyMs, isNotNull);
      }

      expect(service.currentSummary.evaluatedCount, normalValues.length);
      expect(service.currentSummary.anomalyCount, 0);
      expect(service.currentSummary.meanRmse, lessThan(service.rmseThreshold));
    });

    test('detects isolated sudden spike as point anomaly', () {
      final service = LstmAnomalyService()..loadFromJsonString(weightsJson);
      final baseTs = 1797000100;
      final stream = [80.0, 80.5, 79.8, 80.2, 80.1, 80.4, 79.9, 98.5];

      NoiseReading? last;
      for (int i = 0; i < stream.length; i++) {
        last = service.evaluate(_makeReading(baseTs + i * 2, stream[i])).reading;
      }

      expect(last!.isAnomaly, isTrue);
      expect(last.anomalyType, 'point');
      expect(last.lstmRmse!, greaterThan(service.rmseThreshold));
      expect(service.currentSummary.pointAnomalyCount, greaterThanOrEqualTo(1));
    });

    test('detects sustained abnormal shift as collective anomaly', () {
      final service = LstmAnomalyService()..loadFromJsonString(weightsJson);
      final baseTs = 1797000200;
      // 8 sampel normal untuk baseline, diikuti 5 sampel lonjakan berkelanjutan (+15 dBA)
      final stream = [
        60.0, 60.4, 59.8, 60.2, 60.1, 60.3, 59.9, 60.2,
        75.5, 76.2, 75.8, 76.4, 76.0,
      ];

      final outputs = <NoiseReading>[];
      for (int i = 0; i < stream.length; i++) {
        outputs.add(
          service.evaluate(_makeReading(baseTs + i * 2, stream[i])).reading,
        );
      }

      expect(outputs.last.isAnomaly, isTrue);
      expect(outputs.last.anomalyType, 'collective');
      expect(service.currentSummary.collectiveAnomalyCount, greaterThanOrEqualTo(1));
    });

    test('deduplicates repeated polls with identical timestamp', () {
      final service = LstmAnomalyService()..loadFromJsonString(weightsJson);
      final r = _makeReading(1797000500, 72.5);
      service.evaluate(r);
      service.evaluate(r);
      expect(service.currentSummary.evaluatedCount, 1);
    });

    test('SessionRepository.endSession embeds full LSTM summary in SessionReport', () async {
      final service = LstmAnomalyService()..loadFromJsonString(weightsJson);
      final repo = SessionRepository();

      final session = await repo.startSession(
        name: 'Uji Sesi LSTM',
        purpose: 'Verifikasi output LSTM akhir sesi',
        nodeIds: ['NODE_POLINES_01'],
        locationPointIds: ['gps_test'],
        calibSnapshot: {},
        thresholdSnapshot: {'yellow': 55.0, 'red': 70.0},
      );

      final startTs = session.startTs;
      final rawValues = [
        62.0, 62.2, 61.9, 62.4, 62.1, 62.3, 61.8, 62.0,
        80.5, // point anomaly
        62.1, 62.0,
      ];

      final enrichedReadings = <NoiseReading>[];
      for (int i = 0; i < rawValues.length; i++) {
        final eval = service.evaluate(_makeReading(startTs + i, rawValues[i]));
        repo.processTelemetryForAutoEvents(eval.reading);
        enrichedReadings.add(eval.reading);
      }

      final report = await repo.endSession(
        sessionReadings: enrichedReadings,
        locationName: 'Polines',
      );

      expect(report.hasLstmSummary, isTrue);
      expect(report.lstmEvaluatedCount, enrichedReadings.length);
      expect(report.anomalyCount, greaterThanOrEqualTo(1));
      expect(report.lstmMaxRmse, greaterThan(report.lstmThreshold));
      expect(report.lstmMeanRmse, greaterThan(0.0));
      expect(report.autoConclusion, contains('LSTM Autoencoder'));
    });
  });
}
