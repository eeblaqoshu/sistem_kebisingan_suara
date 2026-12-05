import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/app_constants.dart';
import '../models/node_device.dart';

/// Repository node dari perangkat ESP32 yang tercatat server.
class NodeRepository {
  static const String _apiUrl = String.fromEnvironment(
    'TELEMETRY_API_URL',
    defaultValue: AppConstants.defaultTelemetryApiUrl,
  );
  static const String _apiKey = String.fromEnvironment('TELEMETRY_API_KEY');
  final List<NodeDevice> _nodes = [];

  NodeRepository();

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (_apiKey.isNotEmpty) 'X-GEOLEQ-KEY': _apiKey,
      };

  Stream<List<NodeDevice>> streamNodes() {
    if (_apiUrl.isEmpty) {
      return Stream<List<NodeDevice>>.error(
        StateError('TELEMETRY_API_URL belum dikonfigurasi.'),
      );
    }

    final controller = StreamController<List<NodeDevice>>.broadcast();
    Timer? timer;

    Future<void> fetchNodes() async {
      try {
        final uri = Uri.parse(
          '${_apiUrl.replaceAll(RegExp(r'/$'), '')}/nodes',
        );
        final response = await http.get(uri, headers: _headers);
        if (response.statusCode != 200) {
          controller.addError(
            Exception('Gagal memuat node: HTTP ${response.statusCode}'),
          );
          return;
        }

        final decoded = jsonDecode(response.body);
        final rows = decoded is Map ? decoded['data'] : null;
        final nodes = <NodeDevice>[];
        if (rows is List) {
          for (final value in rows) {
            if (value is! Map) continue;
            final map = Map<String, dynamic>.from(value);
            final deviceId = (map['device_id'] ?? map['deviceId'] ?? '').toString();
            if (deviceId.isEmpty) continue;
            final onlineValue = map['is_online'];
            final isOnline = onlineValue == true ||
                (onlineValue is num && onlineValue != 0) ||
                onlineValue?.toString() == '1' ||
                onlineValue?.toString().toLowerCase() == 'true';
            nodes.add(
              NodeDevice(
                deviceId: deviceId,
                name: (map['name'] ?? 'Node $deviceId').toString(),
                locationName: (map['location_name'] ?? map['locationName'] ?? '').toString(),
                calibGain: _toDouble(map['calib_gain'], fallback: 1.0),
                calibOffset: _toDouble(map['calib_offset'], fallback: 0.0),
                notes: (map['notes'] ?? '').toString(),
                locationPointId: (map['location_point_id'] ?? '').toString(),
                lastSeenTs: _toNullableInt(map['ts']),
                isOnline: isOnline,
                rssi: _toNullableInt(map['wifi_rssi']),
                uptimeSec: _toNullableInt(map['uptime_sec']),
              ),
            );
          }
        }
        _nodes
          ..clear()
          ..addAll(nodes);
        controller.add(List<NodeDevice>.unmodifiable(_nodes));
      } catch (error) {
        controller.addError(error);
      }
    }

    controller.onListen = () {
      fetchNodes();
      timer = Timer.periodic(const Duration(seconds: 5), (_) => fetchNodes());
    };
    controller.onCancel = () => timer?.cancel();
    return controller.stream;
  }

  Future<void> saveNode(NodeDevice node) async {
    if (_apiUrl.isEmpty) {
      throw StateError('TELEMETRY_API_URL belum dikonfigurasi.');
    }
    final uri = Uri.parse(
      '${_apiUrl.replaceAll(RegExp(r'/$'), '')}/nodes/${node.deviceId}',
    );
    final response = await http.post(
      uri,
      headers: _headers,
      body: jsonEncode({
        'name': node.name,
        'location_name': node.locationName,
        'calib_gain': node.calibGain,
        'calib_offset': node.calibOffset,
        'notes': node.notes,
        'location_point_id': node.locationPointId,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Gagal menyimpan node: HTTP ${response.statusCode}');
    }

    final index = _nodes.indexWhere((n) => n.deviceId == node.deviceId);
    if (index >= 0) {
      _nodes[index] = node;
    } else {
      _nodes.add(node);
    }
  }

  Future<void> deleteNode(String deviceId) async {
    if (_apiUrl.isEmpty) {
      throw StateError('TELEMETRY_API_URL belum dikonfigurasi.');
    }
    final uri = Uri.parse(
      '${_apiUrl.replaceAll(RegExp(r'/$'), '')}/nodes/$deviceId',
    );
    final request = http.Request('DELETE', uri)..headers.addAll(_headers);
    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode != 200) {
      throw Exception('Gagal menghapus node: HTTP ${response.statusCode}');
    }
    _nodes.removeWhere((n) => n.deviceId == deviceId);
  }

  static double _toDouble(dynamic value, {required double fallback}) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  static int? _toNullableInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
