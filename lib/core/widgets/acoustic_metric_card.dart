import 'package:flutter/material.dart';
import '../../data/models/noise_reading.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'category_badge.dart';

/// Kartu metriks utama tingkat kebisingan Leq real-time berkonsep modern & sleek
class AcousticMetricCard extends StatelessWidget {
  final NoiseReading? reading;
  final bool isOnline;
  final double? previousLeq;

  const AcousticMetricCard({
    super.key,
    required this.reading,
    this.isOnline = true,
    this.previousLeq,
  });

  @override
  Widget build(BuildContext context) {
    final leq = reading?.leqDba;
    final category = reading?.category ?? 'gray';
    final color = AppTheme.colorForCategory(category);

    // Hitung arah tren kebisingan
    Widget trendIcon = const SizedBox.shrink();
    if (previousLeq != null && leq != null) {
      final diff = leq - previousLeq!;
      if (diff > 0.5) {
        trendIcon = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppTheme.redHigh.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.arrow_upward_rounded, color: AppTheme.redHigh, size: 20),
        );
      } else if (diff < -0.5) {
        trendIcon = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppTheme.greenNormal.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.arrow_downward_rounded, color: AppTheme.greenNormal, size: 20),
        );
      } else {
        trendIcon = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppTheme.yellowMedium.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.horizontal_rule_rounded, color: AppTheme.yellowMedium, size: 18),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.softCardGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryBlue.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: color.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status bar atas bergaya modern pills
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Status Perangkat
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: (isOnline ? AppTheme.greenNormal : AppTheme.grayOffline).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isOnline ? AppTheme.greenNormal : AppTheme.grayOffline,
                          shape: BoxShape.circle,
                          boxShadow: isOnline
                              ? [
                                  BoxShadow(
                                    color: AppTheme.greenNormal.withValues(alpha: 0.5),
                                    blurRadius: 4,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isOnline ? 'Sensor Terhubung' : 'Sensor Terputus',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isOnline ? AppTheme.greenNormal : AppTheme.grayOffline,
                        ),
                      ),
                    ],
                  ),
                ),

                // Status GPS
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: (reading?.gpsFix == true ? AppTheme.primaryBlue : AppTheme.grayOffline).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        reading?.gpsFix == true ? Icons.gps_fixed_rounded : Icons.gps_off_rounded,
                        size: 13,
                        color: reading?.gpsFix == true ? AppTheme.primaryBlue : AppTheme.grayOffline,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        reading?.gpsFix == true ? 'GPS Terkoneksi' : 'GPS Belum Fix',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: reading?.gpsFix == true ? AppTheme.primaryBlue : AppTheme.grayOffline,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Angka Leq Utama tipografi besar tabular
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    Formatters.formatDb(leq),
                    style: TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.w900,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'dBA',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  trendIcon,
                  const SizedBox(width: 14),
                  CategoryBadge(category: category, fontSize: 13),
                ],
              ),
            ),

            if (reading?.isAnomaly == true) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppTheme.purpleBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.purpleAnomaly.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.bolt_rounded, color: AppTheme.purpleAnomaly, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'ANOMALI TINYML: ${reading!.anomalyType.toUpperCase()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.purpleAnomaly,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.access_time_rounded, size: 13, color: AppTheme.textMuted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Pembaruan: ${Formatters.formatRelativeTime(reading?.ts ?? 0)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.memory_rounded, size: 14, color: AppTheme.primaryBlue.withValues(alpha: 0.8)),
                    const SizedBox(width: 4),
                    const Text(
                      'TinyML 1 Hz',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.primaryBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
