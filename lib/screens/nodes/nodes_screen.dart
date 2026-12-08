import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_providers.dart';
import '../../data/models/node_device.dart';
import '../../data/services/esp32_http_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';

/// Layar Tab 4: Manajemen Node Perangkat & Pengaturan Sistem (FR-5)
class NodesScreen extends ConsumerWidget {
  const NodesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nodesAsync = ref.watch(nodesStreamProvider);
    final settings = ref.watch(appSettingsProvider);

    return Scaffold(
      appBar: AppTheme.buildGradientAppBar(
        title: 'Node & Pengaturan',
        subtitle: 'Kalibrasi Sensor & Ambang Batas',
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

              const SizedBox(height: 20),
              const Text(
                'Koneksi Hardware ESP32 (Wi-Fi Direct HTTP)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const _Esp32ConnectionCard(),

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

class _Esp32ConnectionCard extends ConsumerStatefulWidget {
  const _Esp32ConnectionCard();

  @override
  ConsumerState<_Esp32ConnectionCard> createState() => _Esp32ConnectionCardState();
}

class _Esp32ConnectionCardState extends ConsumerState<_Esp32ConnectionCard> {
  late final TextEditingController _ipCtrl;
  bool _testing = false;
  Esp32StatusSnapshot? _lastTest;

  @override
  void initState() {
    super.initState();
    final ip = ref.read(appSettingsProvider).esp32Ip;
    _ipCtrl = TextEditingController(text: ip);
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectEsp32() async {
    final ip = Esp32HttpService.normalizeIp(_ipCtrl.text);
    setState(() => _testing = true);
    final snap = await Esp32HttpService().testConnection(ip);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _lastTest = snap;
    });

    final settings = ref.read(appSettingsProvider);
    if (snap.connected) {
      ref.read(appSettingsProvider.notifier).updateSettings(
            settings.copyWith(esp32Ip: snap.ip, useEsp32Direct: true),
          );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terhubung ke ESP32 (${snap.ip}) — ${snap.leqDba.toStringAsFixed(1)} dBA'),
          backgroundColor: AppTheme.greenNormal,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(snap.error ?? 'Gagal terhubung ke ESP32'),
          backgroundColor: AppTheme.redHigh,
        ),
      );
    }
  }

  void _disconnectToDummy() {
    final settings = ref.read(appSettingsProvider);
    ref.read(appSettingsProvider.notifier).updateSettings(
          settings.copyWith(useEsp32Direct: false),
        );
    setState(() => _lastTest = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Beralih ke Mode Simulasi (Dummy Telemetry)')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final isDirect = settings.useEsp32Direct && settings.esp32Ip.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isDirect ? Icons.wifi : Icons.sensors_outlined,
                  color: isDirect ? AppTheme.greenNormal : AppTheme.primaryBlue,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isDirect
                        ? 'Mode Aktif: ESP32 Live (${settings.esp32Ip})'
                        : 'Mode Aktif: Simulasi / Fallback',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Masukkan IP ESP32 yang tampil di LCD 1602 / Serial Monitor (pastikan HP & ESP32 di Wi-Fi yang sama: WIFI GRIYA PROSPERA BARU 3).',
              style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ipCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Alamat IP ESP32',
                hintText: 'Contoh: 192.168.1.45',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (_lastTest != null) ...[
              const SizedBox(height: 8),
              Text(
                _lastTest!.connected
                    ? 'OK: ${_lastTest!.leqDba.toStringAsFixed(1)} dBA | GPS: ${_lastTest!.gpsFix ? "FIX (${_lastTest!.satellites} sat)" : "Cari Sat"} | RSSI: ${_lastTest!.rssi} dBm'
                    : 'Error: ${_lastTest!.error}',
                style: TextStyle(
                  fontSize: 11,
                  color: _lastTest!.connected ? AppTheme.greenNormal : AppTheme.redHigh,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (isDirect)
                  TextButton(
                    onPressed: _testing ? null : _disconnectToDummy,
                    child: const Text('Pakai Simulasi'),
                  ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _testing ? null : _connectEsp32,
                  icon: _testing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.link, size: 16),
                  label: Text(_testing ? 'Menghubungkan...' : 'Hubungkan ESP32'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
