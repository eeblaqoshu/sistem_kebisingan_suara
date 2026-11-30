import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/measurement_session.dart';
import '../data/models/session_event.dart';
import '../data/services/mysql_database_service.dart';
import 'repository_providers.dart';

// Active Session Notifier
class ActiveSessionNotifier extends Notifier<MeasurementSession?> {
  @override
  MeasurementSession? build() {
    final sessionRepo = ref.watch(sessionRepoProvider);
    return sessionRepo.activeSession;
  }

  void refresh() {
    final sessionRepo = ref.read(sessionRepoProvider);
    state = sessionRepo.activeSession;
  }

  Future<MeasurementSession> startSession({
    required String name,
    required String purpose,
    required List<String> nodeIds,
    required List<String> locationPointIds,
    required Map<String, dynamic> calibSnapshot,
    required Map<String, dynamic> thresholdSnapshot,
  }) async {
    final sessionRepo = ref.read(sessionRepoProvider);
    final sess = await sessionRepo.startSession(
      name: name,
      purpose: purpose,
      nodeIds: nodeIds,
      locationPointIds: locationPointIds,
      calibSnapshot: calibSnapshot,
      thresholdSnapshot: thresholdSnapshot,
    );
    state = sess;
    return sess;
  }

  Future<void> endSession() async {
    state = null;
  }
}

final activeSessionProvider =
    NotifierProvider<ActiveSessionNotifier, MeasurementSession?>(ActiveSessionNotifier.new);

// Active Events Provider
final activeEventsProvider = Provider<List<SessionEvent>>((ref) {
  final repo = ref.watch(sessionRepoProvider);
  return repo.activeEvents;
});

// Riwayat Laporan Analisis dari MySQL (dan fallback cache lokal)
final reportHistoryProvider = FutureProvider<List<SavedReportBundle>>((ref) async {
  final repo = ref.watch(sessionRepoProvider);
  return repo.loadReportHistory();
});
