import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/noise_reading.dart';
import 'repository_providers.dart';
import 'node_providers.dart';
import 'settings_provider.dart';

// Real-time Telemetry Stream Provider untuk Node Terpilih
final latestReadingStreamProvider = StreamProvider.autoDispose<NoiseReading>((ref) {
  final selectedNode = ref.watch(selectedNodeIdProvider);
  final settings = ref.watch(appSettingsProvider);
  final nodesAsync = ref.watch(nodesStreamProvider);
  final repo = ref.watch(telemetryRepoProvider);
  final sessionRepo = ref.watch(sessionRepoProvider);

  double calibGain = 1.0;
  double calibOffset = 0.0;
  final nodes = nodesAsync.asData?.value;
  if (nodes != null) {
    for (final n in nodes) {
      if (n.deviceId == selectedNode) {
        calibGain = n.calibGain;
        calibOffset = n.calibOffset;
        break;
      }
    }
  }

  final stream = repo.streamLatestReading(
    selectedNode,
    esp32Ip: settings.esp32Ip,
    useEsp32Direct: settings.useEsp32Direct,
    calibGain: calibGain,
    calibOffset: calibOffset,
    thresholdYellow: settings.thresholdYellow,
    thresholdRed: settings.thresholdRed,
  );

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
