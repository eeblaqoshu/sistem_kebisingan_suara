import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/location_point.dart';
import 'repository_providers.dart';

// Locations Stream Provider
final locationsStreamProvider = StreamProvider<List<LocationPoint>>((ref) {
  final repo = ref.watch(locationRepoProvider);
  return repo.streamLocations();
});
