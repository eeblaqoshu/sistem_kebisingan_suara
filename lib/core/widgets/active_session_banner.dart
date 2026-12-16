import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/measurement_session.dart';
import '../../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Banner sesi pengukuran aktif persisten di layar beserta output live LSTM Autoencoder
class ActiveSessionBanner extends ConsumerStatefulWidget {
  final MeasurementSession session;
  final VoidCallback onEndSessionPressed;
  final VoidCallback onAddEventPressed;

  const ActiveSessionBanner({
    super.key,
    required this.session,
    required this.onEndSessionPressed,
    required this.onAddEventPressed,
  });

  @override
  ConsumerState<ActiveSessionBanner> createState() =>
      _ActiveSessionBannerState();
}

class _ActiveSessionBannerState extends ConsumerState<ActiveSessionBanner> {
  Timer? _timer;
  int _elapsedSec = 0;

  @override
  void initState() {
    super.initState();
    _updateElapsed();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateElapsed(),
    );
  }

  void _updateElapsed() {
    final nowTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    setState(() {
      _elapsedSec = (nowTs - widget.session.startTs).clamp(0, 999999);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lstmSummary = ref.watch(lstmLiveSummaryProvider);
    final latest = lstmSummary.latestResult;
    final bool isAnomaly = latest?.isAnomaly ?? false;
    final bool isWarmup = latest?.isWarmup ?? true;

    final Color statusColor = isAnomaly
        ? const Color(0xFFE040FB)
        : (isWarmup ? const Color(0xFF82B1FF) : const Color(0xFF69F0AE));

    final String statusText = latest == null
        ? 'LSTM Menunggu Sampel...'
        : isWarmup
            ? 'LSTM Kalibrasi (${latest.windowFillCount}/${latest.windowCapacity})'
            : isAnomaly
                ? 'LSTM ${latest.anomalyType.toUpperCase()} ANOMALI'
                : 'LSTM Normal';

    return Container(
      width: double.infinity,
      color: AppTheme.darkBlue,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Colors.redAccent,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.fiber_manual_record,
                    color: Colors.white,
                    size: 12,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.session.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'Durasi: ${Formatters.formatDurationSec(_elapsedSec)} • ${lstmSummary.evaluatedCount} sampel',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton.icon(
                        onPressed: widget.onAddEventPressed,
                        icon: const Icon(Icons.note_add, size: 14),
                        label: const Text(
                          'Catat',
                          style: TextStyle(fontSize: 12),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppTheme.darkBlue,
                          minimumSize: const Size(36, 32),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        onPressed: widget.onEndSessionPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.redHigh,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(36, 32),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Akhiri',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Strip Output Live LSTM Autoencoder (tampil konsisten di semua tab saat sesi aktif)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.45),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isAnomaly
                        ? Icons.warning_amber_rounded
                        : Icons.psychology_rounded,
                    color: statusColor,
                    size: 15,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      latest == null
                          ? statusText
                          : '$statusText • Pred ${latest.predictedDba.toStringAsFixed(1)} • RMSE ${latest.rmse.toStringAsFixed(2)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: lstmSummary.anomalyCount > 0
                          ? AppTheme.purpleAnomaly.withValues(alpha: 0.85)
                          : Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${lstmSummary.anomalyCount} Anomali',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
