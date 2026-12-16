import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import '../models/noise_reading.dart';

/// Hasil satu kali inferensi on-device LSTM Autoencoder
class LstmInferenceResult {
  final int ts;
  final double actualDba;
  final double predictedDba;
  final double rmse;
  final double threshold;
  final double latencyMs;
  final bool isAnomaly;
  final String anomalyType; // 'normal', 'point', 'collective'
  final bool isWarmup;
  final int windowFillCount;
  final int windowCapacity;

  const LstmInferenceResult({
    required this.ts,
    required this.actualDba,
    required this.predictedDba,
    required this.rmse,
    required this.threshold,
    required this.latencyMs,
    required this.isAnomaly,
    required this.anomalyType,
    required this.isWarmup,
    required this.windowFillCount,
    required this.windowCapacity,
  });

  String get statusLabel {
    if (isWarmup) return 'Kalibrasi ($windowFillCount/$windowCapacity)';
    if (!isAnomaly) return 'Normal';
    return anomalyType == 'collective'
        ? 'Collective Anomaly'
        : 'Point Anomaly';
  }
}

/// Ringkasan live status LSTM Autoencoder untuk tampilan UI selama sesi aktif
class LstmLiveSummary {
  final bool modelLoaded;
  final String modelName;
  final int evaluatedCount;
  final int anomalyCount;
  final int pointAnomalyCount;
  final int collectiveAnomalyCount;
  final double meanRmse;
  final double maxRmse;
  final double threshold;
  final double avgLatencyMs;
  final LstmInferenceResult? latestResult;
  final List<LstmInferenceResult> recentResults;

  const LstmLiveSummary({
    this.modelLoaded = false,
    this.modelName = 'LSTM Autoencoder (1-Layer, 16 Unit)',
    this.evaluatedCount = 0,
    this.anomalyCount = 0,
    this.pointAnomalyCount = 0,
    this.collectiveAnomalyCount = 0,
    this.meanRmse = 0.0,
    this.maxRmse = 0.0,
    this.threshold = 3.5,
    this.avgLatencyMs = 0.0,
    this.latestResult,
    this.recentResults = const [],
  });
}

class _LstmLayerWeights {
  final int inDim;
  final int hiddenDim;
  final List<List<double>> wx; // [4*H][inDim] (urutan: f, i, c, o)
  final List<List<double>> wh; // [4*H][H]
  final List<double> b; // [4*H]

  const _LstmLayerWeights({
    required this.inDim,
    required this.hiddenDim,
    required this.wx,
    required this.wh,
    required this.b,
  });

  factory _LstmLayerWeights.fromJson(Map<String, dynamic> map) {
    final wx = _parseMatrix(map['Wx']);
    final wh = _parseMatrix(map['Wh']);
    final b = _parseVector(map['b']);
    return _LstmLayerWeights(
      inDim: wx.isNotEmpty ? wx.first.length : 1,
      hiddenDim: wh.isNotEmpty ? wh.first.length : 16,
      wx: wx,
      wh: wh,
      b: b,
    );
  }

  List<List<double>> forward(List<List<double>> sequence) {
    final hPrev = List<double>.filled(hiddenDim, 0.0);
    final cPrev = List<double>.filled(hiddenDim, 0.0);
    final outputs = <List<double>>[];

    for (final x in sequence) {
      final pre = List<double>.filled(4 * hiddenDim, 0.0);
      for (int r = 0; r < 4 * hiddenDim; r++) {
        double sum = b[r];
        final wxRow = wx[r];
        for (int j = 0; j < inDim; j++) {
          sum += wxRow[j] * x[j];
        }
        final whRow = wh[r];
        for (int j = 0; j < hiddenDim; j++) {
          sum += whRow[j] * hPrev[j];
        }
        pre[r] = sum;
      }

      final hNext = List<double>.filled(hiddenDim, 0.0);
      final cNext = List<double>.filled(hiddenDim, 0.0);
      for (int k = 0; k < hiddenDim; k++) {
        final f = _sigmoid(pre[k]);
        final i = _sigmoid(pre[hiddenDim + k]);
        final g = _tanh(pre[2 * hiddenDim + k]);
        final o = _sigmoid(pre[3 * hiddenDim + k]);
        final c = f * cPrev[k] + i * g;
        cNext[k] = c;
        hNext[k] = o * _tanh(c);
      }

      for (int k = 0; k < hiddenDim; k++) {
        hPrev[k] = hNext[k];
        cPrev[k] = cNext[k];
      }
      outputs.add(hNext);
    }

    return outputs;
  }
}

class _DenseWeights {
  final List<List<double>> w;
  final List<double> b;
  final bool useTanh;

  const _DenseWeights({
    required this.w,
    required this.b,
    required this.useTanh,
  });

  factory _DenseWeights.fromJson(
    Map<String, dynamic> map, {
    required bool useTanh,
  }) {
    return _DenseWeights(
      w: _parseMatrix(map['W']),
      b: _parseVector(map['b']),
      useTanh: useTanh,
    );
  }

  List<double> forward(List<double> x) {
    final outDim = b.length;
    final out = List<double>.filled(outDim, 0.0);
    for (int r = 0; r < outDim; r++) {
      double sum = b[r];
      final row = w[r];
      for (int j = 0; j < row.length; j++) {
        sum += row[j] * x[j];
      }
      out[r] = useTanh ? _tanh(sum) : sum;
    }
    return out;
  }
}

List<List<double>> _parseMatrix(dynamic raw) {
  final list = raw as List<dynamic>;
  return list
      .map(
        (row) => (row as List<dynamic>)
            .map((v) => (v as num).toDouble())
            .toList(growable: false),
      )
      .toList(growable: false);
}

List<double> _parseVector(dynamic raw) {
  return (raw as List<dynamic>)
      .map((v) => (v as num).toDouble())
      .toList(growable: false);
}

double _sigmoid(double x) {
  if (x >= 0) {
    final z = math.exp(-x);
    return 1.0 / (1.0 + z);
  }
  final z = math.exp(x);
  return z / (1.0 + z);
}

double _tanh(double x) {
  if (x > 20.0) return 1.0;
  if (x < -20.0) return -1.0;
  final ePos = math.exp(x);
  final eNeg = math.exp(-x);
  return (ePos - eNeg) / (ePos + eNeg);
}

/// Service inferensi on-device Unsupervised LSTM Autoencoder (Mobile Edge)
/// Mengadopsi arsitektur Hammad, Iskandaryan, & Trilles (2023):
/// Encoder LSTM (1 layer, 16 unit) -> Latent Bottleneck (3) -> Decoder LSTM (16 unit) -> RMSE
class LstmAnomalyService {
  static const String assetPath = 'assets/models/lstm_autoencoder_weights.json';
  static const int _warmupRequired = 4;
  static const int _collectiveThresholdCount = 3;

  bool _loaded = false;
  bool _loading = false;
  String _modelName = 'LSTM Autoencoder (1-Layer, 16 Unit)';
  int _seqLen = 8;
  double _scaleDba = 10.0;
  double _rmseThreshold = 3.5;

  _LstmLayerWeights? _encoder;
  _DenseWeights? _bottleneck;
  _LstmLayerWeights? _decoder;
  _DenseWeights? _outputProj;

  // State streaming sesi berjalan
  final List<double> _window = [];
  final List<double> _normalBaseline = [];
  int _consecutiveAnomalies = 0;

  // Deduplikasi polling /latest (jika timestamp sama)
  int? _lastProcessedTs;
  String? _lastProcessedDeviceId;
  NoiseReading? _lastEnrichedReading;
  LstmInferenceResult? _lastResult;

  // Statistik kumulatif sesi
  int _evaluatedCount = 0;
  int _anomalyCount = 0;
  int _pointCount = 0;
  int _collectiveCount = 0;
  double _rmseSum = 0.0;
  double _maxRmse = 0.0;
  double _latencySumMs = 0.0;
  final List<LstmInferenceResult> _recentResults = [];

  bool get isLoaded => _loaded;
  double get rmseThreshold => _rmseThreshold;
  String get modelName => _modelName;

  /// Muat bobot terlatih dari Flutter asset bundle
  Future<void> ensureLoaded() async {
    if (_loaded || _loading) return;
    _loading = true;
    try {
      final raw = await rootBundle.loadString(assetPath);
      loadFromJsonString(raw);
    } catch (_) {
      // Tetap biarkan fallback aman jika aset tidak tersedia pada lingkungan test minimal
      _loaded = false;
    } finally {
      _loading = false;
    }
  }

  /// Muat bobot terlatih dari string JSON (juga digunakan untuk unit test)
  void loadFromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    _modelName =
        decoded['model_name']?.toString() ??
        'LSTM Autoencoder (1-Layer, 16 Unit)';

    final arch = decoded['architecture'] as Map<String, dynamic>? ?? {};
    _seqLen = (arch['seq_len'] as num?)?.toInt() ?? 8;
    _scaleDba = (arch['scale_dba'] as num?)?.toDouble() ?? 10.0;

    final calib = decoded['calibration'] as Map<String, dynamic>? ?? {};
    _rmseThreshold = (calib['rmse_threshold_dba'] as num?)?.toDouble() ?? 3.5;

    _encoder = _LstmLayerWeights.fromJson(
      decoded['encoder'] as Map<String, dynamic>,
    );
    _bottleneck = _DenseWeights.fromJson(
      decoded['bottleneck'] as Map<String, dynamic>,
      useTanh: true,
    );
    _decoder = _LstmLayerWeights.fromJson(
      decoded['decoder'] as Map<String, dynamic>,
    );
    _outputProj = _DenseWeights.fromJson(
      decoded['output_proj'] as Map<String, dynamic>,
      useTanh: false,
    );
    _loaded = true;
  }

  /// Reset buffer & statistik setiap kali sesi pengukuran baru dimulai
  void resetSessionState() {
    _window.clear();
    _normalBaseline.clear();
    _consecutiveAnomalies = 0;
    _lastProcessedTs = null;
    _lastProcessedDeviceId = null;
    _lastEnrichedReading = null;
    _lastResult = null;
    _evaluatedCount = 0;
    _anomalyCount = 0;
    _pointCount = 0;
    _collectiveCount = 0;
    _rmseSum = 0.0;
    _maxRmse = 0.0;
    _latencySumMs = 0.0;
    _recentResults.clear();
  }

  LstmLiveSummary get currentSummary => LstmLiveSummary(
    modelLoaded: _loaded,
    modelName: _modelName,
    evaluatedCount: _evaluatedCount,
    anomalyCount: _anomalyCount,
    pointAnomalyCount: _pointCount,
    collectiveAnomalyCount: _collectiveCount,
    meanRmse: _evaluatedCount > 0 ? _rmseSum / _evaluatedCount : 0.0,
    maxRmse: _maxRmse,
    threshold: _rmseThreshold,
    avgLatencyMs: _evaluatedCount > 0 ? _latencySumMs / _evaluatedCount : 0.0,
    latestResult: _lastResult,
    recentResults: List.unmodifiable(_recentResults),
  );

  /// Evaluasi satu pembacaan telemetri baru dengan LSTM Autoencoder
  ({
    NoiseReading reading,
    LstmInferenceResult result,
    LstmLiveSummary summary,
  })
  evaluate(NoiseReading reading) {
    // Hindari evaluasi ganda untuk timestamp & device yang sama (polling /latest)
    if (_lastProcessedTs == reading.ts &&
        _lastProcessedDeviceId == reading.deviceId &&
        _lastEnrichedReading != null &&
        _lastResult != null) {
      return (
        reading: _lastEnrichedReading!,
        result: _lastResult!,
        summary: currentSummary,
      );
    }

    final sw = Stopwatch()..start();

    _window.add(reading.leqDba);
    if (_window.length > _seqLen) {
      _window.removeAt(0);
    }

    final double baseline = _computeBaseline(reading.leqDba);
    final paddedWindow = _buildPaddedWindow(baseline);

    final double predictedLastDba;
    final double rmseDba;

    if (_loaded &&
        _encoder != null &&
        _bottleneck != null &&
        _decoder != null &&
        _outputProj != null) {
      final normalized = paddedWindow
          .map((v) => (v - baseline) / _scaleDba)
          .toList(growable: false);

      final encInput = normalized.map((u) => [u]).toList(growable: false);
      final encStates = _encoder!.forward(encInput);
      final latent = _bottleneck!.forward(encStates.last);
      final decInput = List<List<double>>.filled(_seqLen, latent);
      final decStates = _decoder!.forward(decInput);

      double sqErrSum = 0.0;
      double lastPred = baseline;
      for (int t = 0; t < _seqLen; t++) {
        final uHat = _outputProj!.forward(decStates[t]).first;
        final xHat = uHat * _scaleDba + baseline;
        final err = paddedWindow[t] - xHat;
        sqErrSum += err * err;
        if (t == _seqLen - 1) {
          lastPred = xHat;
        }
      }
      rmseDba = math.sqrt(sqErrSum / _seqLen);
      predictedLastDba = lastPred;
    } else {
      // Fallback ringan bila bobot belum termuat
      predictedLastDba = baseline;
      double sqErrSum = 0.0;
      for (final v in paddedWindow) {
        final err = v - baseline;
        sqErrSum += err * err;
      }
      rmseDba = math.sqrt(sqErrSum / _seqLen);
    }

    sw.stop();
    final latencyMs = sw.elapsedMicroseconds / 1000.0;

    final bool isSensorDropout =
        reading.leqDba <= 1.0 || reading.leqDba >= 120.0;
    final bool isWarmup = _window.length < _warmupRequired && !isSensorDropout;

    final double pointResidual = (reading.leqDba - predictedLastDba).abs();
    final bool exceedsThreshold =
        !isWarmup &&
        (isSensorDropout ||
            rmseDba > _rmseThreshold ||
            pointResidual > (_rmseThreshold * 2.2));

    bool isAnomaly = false;
    String anomalyType = 'normal';

    if (exceedsThreshold) {
      isAnomaly = true;
      _consecutiveAnomalies++;
      anomalyType = _consecutiveAnomalies >= _collectiveThresholdCount
          ? 'collective'
          : 'point';
    } else {
      _consecutiveAnomalies = 0;
      // Perbarui baseline hanya dengan pembacaan normal agar anomali kolektif tidak menggeser baseline
      if (!isSensorDropout) {
        _normalBaseline.add(reading.leqDba);
        if (_normalBaseline.length > 30) {
          _normalBaseline.removeAt(0);
        }
      }
    }

    // Hormati flag anomali bila sudah dikirim dari hardware ESP32 juga
    if (!isAnomaly && reading.isAnomaly) {
      isAnomaly = true;
      anomalyType = reading.anomalyType == 'normal'
          ? 'point'
          : reading.anomalyType;
    }

    final roundedPred = double.parse(predictedLastDba.toStringAsFixed(2));
    final roundedRmse = double.parse(rmseDba.toStringAsFixed(2));
    final roundedLatency = double.parse(latencyMs.toStringAsFixed(2));

    final result = LstmInferenceResult(
      ts: reading.ts,
      actualDba: reading.leqDba,
      predictedDba: roundedPred,
      rmse: roundedRmse,
      threshold: _rmseThreshold,
      latencyMs: roundedLatency,
      isAnomaly: isAnomaly,
      anomalyType: anomalyType,
      isWarmup: isWarmup,
      windowFillCount: _window.length,
      windowCapacity: _seqLen,
    );

    final enriched = reading.copyWith(
      isAnomaly: isAnomaly,
      anomalyType: anomalyType,
      lstmPredictedDba: roundedPred,
      lstmRmse: roundedRmse,
      lstmThreshold: _rmseThreshold,
      lstmLatencyMs: roundedLatency,
    );

    _evaluatedCount++;
    _rmseSum += roundedRmse;
    if (roundedRmse > _maxRmse) _maxRmse = roundedRmse;
    _latencySumMs += roundedLatency;
    if (isAnomaly) {
      _anomalyCount++;
      if (anomalyType == 'collective') {
        _collectiveCount++;
      } else {
        _pointCount++;
      }
    }

    _recentResults.add(result);
    if (_recentResults.length > 30) {
      _recentResults.removeAt(0);
    }

    _lastProcessedTs = reading.ts;
    _lastProcessedDeviceId = reading.deviceId;
    _lastEnrichedReading = enriched;
    _lastResult = result;

    return (reading: enriched, result: result, summary: currentSummary);
  }

  /// Evaluasi ulang daftar reading secara batch (berguna untuk data historis / unit test)
  List<NoiseReading> evaluateBatch(List<NoiseReading> readings) {
    resetSessionState();
    return readings.map((r) => evaluate(r).reading).toList();
  }

  double _computeBaseline(double fallback) {
    final source = _normalBaseline.isNotEmpty ? _normalBaseline : _window;
    if (source.isEmpty) return fallback;
    final sorted = List<double>.from(source)..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid];
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }

  List<double> _buildPaddedWindow(double baseline) {
    if (_window.length >= _seqLen) {
      return _window.sublist(_window.length - _seqLen);
    }
    final padCount = _seqLen - _window.length;
    final padVal = _window.isNotEmpty ? _window.first : baseline;
    return [...List<double>.filled(padCount, padVal), ..._window];
  }
}
