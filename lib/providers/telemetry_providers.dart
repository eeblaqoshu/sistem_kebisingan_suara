import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/noise_reading.dart';
import '../data/services/lstm_anomaly_service.dart';
import 'repository_providers.dart';
import 'node_providers.dart';
import 'session_providers.dart';

/// State Notifier ringkasan live hasil inferensi LSTM Autoencoder
class LstmLiveSummaryNotifier extends Notifier<LstmLiveSummary> {
  @override
  LstmLiveSummary build() {
    final service = ref.watch(lstmAnomalyServiceProvider);
    return service.currentSummary;
  }

  void update(LstmLiveSummary summary) {
    state = summary;
  }

  void reset(LstmLiveSummary summary) {
    state = summary;
  }
}

final lstmLiveSummaryProvider =
    NotifierProvider<LstmLiveSummaryNotifier, LstmLiveSummary>(
      LstmLiveSummaryNotifier.new,
    );

// Real-time Telemetry Stream Provider untuk Node Terpilih (diperkaya inferensi on-device LSTM Autoencoder)
final latestReadingStreamProvider = StreamProvider.autoDispose<NoiseReading>((
  ref,
) {
  var selectedNode = ref.watch(selectedNodeIdProvider);
  if (selectedNode.isEmpty) {
    selectedNode = ref.watch(
      nodesStreamProvider.select((async) {
        final nodes = async.value;
        return (nodes != null && nodes.isNotEmpty) ? nodes.first.deviceId : '';
      }),
    );
  }
  final repo = ref.watch(telemetryRepoProvider);
  final sessionRepo = ref.watch(sessionRepoProvider);
  final lstmService = ref.watch(lstmAnomalyServiceProvider);

  final rawStream = repo.streamLatestReading(selectedNode);

  return rawStream.asyncMap((rawReading) async {
    if (!lstmService.isLoaded) {
      await lstmService.ensureLoaded();
    }

    final eval = lstmService.evaluate(rawReading);
    final enriched = eval.reading;

    ref.read(lstmLiveSummaryProvider.notifier).update(eval.summary);

    if (enriched.isFresh) {
      sessionRepo.processTelemetryForAutoEvents(enriched);
      final activeSess = ref.read(activeSessionProvider);
      if (activeSess != null) {
        ref.read(sessionReadingsBufferProvider.notifier).addReading(enriched);
      }
    }

    return enriched;
  });
});

// Riwayat pembacaan sesi aktif (in-memory buffer untuk grafik dan kalkulasi laporan)
class SessionReadingsBufferNotifier extends Notifier<List<NoiseReading>> {
  @override
  List<NoiseReading> build() => [];

  void addReading(NoiseReading reading) {
    final existingIdx = state.indexWhere(
      (r) => r.ts == reading.ts && r.deviceId == reading.deviceId,
    );
    if (existingIdx != -1) {
      final updated = [...state];
      updated[existingIdx] = reading;
      state = updated;
      return;
    }
    state = [...state, reading];
  }

  void clear() {
    state = [];
  }
}

final sessionReadingsBufferProvider =
    NotifierProvider<SessionReadingsBufferNotifier, List<NoiseReading>>(
      SessionReadingsBufferNotifier.new,
    );
