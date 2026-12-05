import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/noise_reading.dart';
import 'repository_providers.dart';
import 'node_providers.dart';

// Real-time Telemetry Stream Provider untuk Node Terpilih
final latestReadingStreamProvider = StreamProvider.autoDispose<NoiseReading>((ref) {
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

  final stream = repo.streamLatestReading(selectedNode);

  // Sambungkan pembacaan ke session repo untuk auto event debouncing
  final sub = stream.listen((reading) {
    sessionRepo.processTelemetryForAutoEvents(reading);
  });

  ref.onDispose(() {
    sub.cancel();
  });

  return stream;
});

// Riwayat pembacaan sesi aktif (in-memory buffer untuk grafik dan kalkulasi laporan)
class SessionReadingsBufferNotifier extends Notifier<List<NoiseReading>> {
  @override
  List<NoiseReading> build() => [];

  void addReading(NoiseReading reading) {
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
