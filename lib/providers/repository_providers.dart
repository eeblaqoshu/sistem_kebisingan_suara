import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/telemetry_repository.dart';
import '../data/repositories/node_repository.dart';
import '../data/repositories/location_repository.dart';
import '../data/repositories/session_repository.dart';
import '../data/services/lstm_anomaly_service.dart';
import '../data/services/mysql_database_service.dart';

final mysqlServiceProvider = Provider<MysqlDatabaseService>((ref) => MysqlDatabaseService());
final lstmAnomalyServiceProvider = Provider<LstmAnomalyService>((ref) => LstmAnomalyService());
final telemetryRepoProvider = Provider<TelemetryRepository>((ref) => TelemetryRepository());
final nodeRepoProvider = Provider<NodeRepository>((ref) => NodeRepository());
final locationRepoProvider = Provider<LocationRepository>((ref) => LocationRepository());
final sessionRepoProvider = Provider<SessionRepository>(
  (ref) => SessionRepository(mysqlService: ref.watch(mysqlServiceProvider)),
);
