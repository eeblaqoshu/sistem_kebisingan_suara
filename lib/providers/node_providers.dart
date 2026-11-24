import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/node_device.dart';
import 'repository_providers.dart';

// Selected Node Notifier
class SelectedNodeNotifier extends Notifier<String> {
  @override
  String build() => 'NODE_POLINES_01';

  void setNode(String id) => state = id;
}

final selectedNodeIdProvider =
    NotifierProvider<SelectedNodeNotifier, String>(SelectedNodeNotifier.new);

// Nodes Stream Provider
final nodesStreamProvider = StreamProvider<List<NodeDevice>>((ref) {
  final repo = ref.watch(nodeRepoProvider);
  return repo.streamNodes();
});
