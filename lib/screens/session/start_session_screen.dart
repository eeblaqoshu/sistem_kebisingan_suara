import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/app_providers.dart';
import '../../core/theme/app_theme.dart';

/// Dialog/Layar Mulai Sesi Baru (FR-6)
class StartSessionDialog extends ConsumerStatefulWidget {
  const StartSessionDialog({super.key});

  @override
  ConsumerState<StartSessionDialog> createState() => _StartSessionDialogState();
}

class _StartSessionDialogState extends ConsumerState<StartSessionDialog> {
  final _nameCtrl = TextEditingController(text: 'Sesi Pengukuran Kebisingan');
  final _purposeCtrl = TextEditingController(
    text: 'Evaluasi Leq lingkungan dan deteksi anomali akustik',
  );

  @override
  void dispose() {
    _nameCtrl.dispose();
    _purposeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nodes = ref.watch(nodesStreamProvider).value ?? [];
    final settings = ref.watch(appSettingsProvider);
    final reading = ref.watch(latestReadingStreamProvider).value;
    final gpsReading =
        reading != null && reading.isFresh && reading.hasValidGpsFix
        ? reading
        : null;
    final hasGps = gpsReading != null;
    final lat = gpsReading?.latitude ?? 0.0;
    final lng = gpsReading?.longitude ?? 0.0;

    return AlertDialog(
      title: const Text(
        'Mulai Sesi Pengukuran Baru',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Sesi Pengukuran',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _purposeCtrl,
              decoration: const InputDecoration(labelText: 'Tujuan Pengujian'),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.softBlueBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderBlue),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.my_location_rounded,
                    size: 18,
                    color: AppTheme.primaryBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hasGps
                          ? 'Lokasi dari GPS IoT/ESP32 (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)})'
                          : 'Menunggu GPS fix dari perangkat IoT/ESP32.',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.purpleBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.purpleAnomaly.withValues(alpha: 0.3),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.psychology_rounded,
                    size: 18,
                    color: AppTheme.purpleAnomaly,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Model LSTM Autoencoder (1-Layer, 16 Unit) akan aktif mengevaluasi anomali & RMSE secara real-time selama sesi.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.textDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.yellowBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Perhatian: Parameter kalibrasi dan ambang batas saat ini akan disimpan sebagai snapshot imutabel untuk laporan sesi.',
                style: TextStyle(fontSize: 11, color: AppTheme.yellowMedium),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () async {
            if (_nameCtrl.text.trim().isEmpty) return;

            final activeNode = nodes.isNotEmpty ? nodes.first : null;
            final nodeIds = activeNode != null
                ? [activeNode.deviceId]
                : <String>[];
            final calibSnapshot = activeNode != null
                ? {
                    activeNode.deviceId: {
                      'gain': activeNode.calibGain,
                      'offset': activeNode.calibOffset,
                    },
                  }
                : <String, dynamic>{};

            final thresholdSnapshot = {
              'yellow': settings.thresholdYellow,
              'red': settings.thresholdRed,
            };

            final gpsLocationIds = hasGps
                ? ['gps_${lat.toStringAsFixed(5)}_${lng.toStringAsFixed(5)}']
                : <String>[];

            await ref
                .read(activeSessionProvider.notifier)
                .startSession(
                  name: _nameCtrl.text.trim(),
                  purpose: _purposeCtrl.text.trim(),
                  nodeIds: nodeIds,
                  locationPointIds: gpsLocationIds,
                  calibSnapshot: calibSnapshot,
                  thresholdSnapshot: thresholdSnapshot,
                );

            final lstmService = ref.read(lstmAnomalyServiceProvider);
            await lstmService.ensureLoaded();
            lstmService.resetSessionState();
            ref.read(lstmLiveSummaryProvider.notifier).reset(
                  lstmService.currentSummary,
                );
            ref.read(sessionReadingsBufferProvider.notifier).clear();
            if (context.mounted) {
              Navigator.pop(context);
            }
          },
          child: const Text('Mulai Sesi'),
        ),
      ],
    );
  }
}
