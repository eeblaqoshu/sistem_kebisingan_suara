import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_providers.dart';
import '../../data/models/node_device.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';

/// Layar Tab 4: Manajemen Node Perangkat & Pengaturan Sistem (FR-5)
class NodesScreen extends ConsumerWidget {
  const NodesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nodesAsync = ref.watch(nodesStreamProvider);
    final settings = ref.watch(appSettingsProvider);
    final selectedNode = ref.watch(selectedNodeIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Node & Pengaturan', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: nodesAsync.when(
        data: (nodes) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Perangkat ESP32',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),

              if (nodes.isNotEmpty)
                Builder(
                  builder: (context) {
                    final node = nodes.first;
                    return Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(
                          color: AppTheme.primaryBlue,
                          width: 1.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 6,
                                  backgroundColor: node.isOnline ? AppTheme.greenNormal : AppTheme.grayOffline,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    node.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: node.isOnline ? AppTheme.greenNormal.withValues(alpha: 0.15) : Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: node.isOnline ? AppTheme.greenNormal : AppTheme.grayOffline,
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    node.isOnline ? 'Terhubung' : 'Offline',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: node.isOnline ? AppTheme.greenNormal : AppTheme.grayOffline,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('ID Perangkat: ${node.deviceId}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                            Text('Lokasi: ${node.locationName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                            Text('Kalibrasi: Gain ${node.calibGain}x, Offset ${node.calibOffset > 0 ? "+" : ""}${node.calibOffset} dBA',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            if (node.rssi != null)
                              Text('Sinyal Wi-Fi: ${node.rssi} dBm | Uptime: ${Formatters.formatDurationSec(node.uptimeSec ?? 0)}',
                                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                            const Divider(height: 16),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(Icons.tune, size: 16),
                                onPressed: () => _showEditCalibrationDialog(context, ref, node),
                                label: const Text('Kalibrasi Sensor', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

              const SizedBox(height: 24),
              const Text(
                'Pengaturan Ambang Batas Kebisingan',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Ambang Kuning (Sedang)', style: TextStyle(fontWeight: FontWeight.w600)),
                          Text('${settings.thresholdYellow.toStringAsFixed(1)} dBA',
                              style: const TextStyle(color: AppTheme.yellowMedium, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Slider(
                        value: settings.thresholdYellow,
                        min: 40.0,
                        max: 65.0,
                        divisions: 25,
                        activeColor: AppTheme.yellowMedium,
                        onChanged: (val) {
                          ref.read(appSettingsProvider.notifier).updateSettings(settings.copyWith(thresholdYellow: val));
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Ambang Merah (Tinggi)', style: TextStyle(fontWeight: FontWeight.w600)),
                          Text('${settings.thresholdRed.toStringAsFixed(1)} dBA',
                              style: const TextStyle(color: AppTheme.redHigh, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Slider(
                        value: settings.thresholdRed,
                        min: 65.0,
                        max: 90.0,
                        divisions: 25,
                        activeColor: AppTheme.redHigh,
                        onChanged: (val) {
                          ref.read(appSettingsProvider.notifier).updateSettings(settings.copyWith(thresholdRed: val));
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Gagal memuat node: $err')),
      ),
    );
  }

  void _showEditCalibrationDialog(BuildContext context, WidgetRef ref, NodeDevice node) {
    final gainCtrl = TextEditingController(text: node.calibGain.toString());
    final offsetCtrl = TextEditingController(text: node.calibOffset.toString());

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: Text('Kalibrasi ${node.deviceId}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: gainCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Calib Gain (Faktor Pengali)'),
                ),
                TextField(
                  controller: offsetCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Calib Offset (dBA)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final double? gain = double.tryParse(gainCtrl.text);
                final double? offset = double.tryParse(offsetCtrl.text);
                if (gain != null && offset != null) {
                  final updated = node.copyWith(calibGain: gain, calibOffset: offset);
                  await ref.read(nodeRepoProvider).saveNode(updated);
                  ref.invalidate(nodesStreamProvider);
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }
                }
              },
              child: const Text('Simpan Kalibrasi'),
            ),
          ],
        );
      },
    );
  }
}
