import 'dart:async';

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/noise_reading.dart';

/// Layar Tab 3: Grafik Tren Kebisingan fl_chart (FR-4)
class NoiseTrendScreen extends ConsumerStatefulWidget {
  const NoiseTrendScreen({super.key});

  @override
  ConsumerState<NoiseTrendScreen> createState() => _NoiseTrendScreenState();
}

class _NoiseTrendScreenState extends ConsumerState<NoiseTrendScreen> {
  static const List<String> _ranges = ['1 Jam', '24 Jam', '7 Hari'];
  String _selectedRange = '1 Jam';
  List<NoiseReading> _chartReadings = [];
  bool _historyLoading = false;
  Object? _historyError;
  String _activeDeviceId = '';
  int _loadGeneration = 0;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_activeDeviceId.isNotEmpty) {
        _loadHistory(_activeDeviceId, showLoading: false);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nodesAsync = ref.watch(nodesStreamProvider);
    final selectedNodeId = ref.watch(selectedNodeIdProvider);
    final readingAsync = ref.watch(latestReadingStreamProvider);
    final events = ref.watch(activeEventsProvider);
    final settings = ref.watch(appSettingsProvider);
    final activeSession = ref.watch(activeSessionProvider);
    final nodes = nodesAsync.value ?? [];
    final deviceId = selectedNodeId.isNotEmpty
        ? selectedNodeId
        : (nodes.isNotEmpty ? nodes.first.deviceId : '');

    final spots = <FlSpot>[];
    for (int i = 0; i < _chartReadings.length; i++) {
      spots.add(FlSpot(i.toDouble(), _chartReadings[i].leqDba));
    }

    final stats = _computeStats(_chartReadings);
    final latestReading = readingAsync.value;
    final latestAgeSec = latestReading == null
        ? null
        : DateTime.now().millisecondsSinceEpoch ~/ 1000 - latestReading.ts;
    final isLive =
        latestAgeSec != null && latestAgeSec >= -30 && latestAgeSec <= 30;

    ref.listen(latestReadingStreamProvider, (previous, next) {
      next.whenData(_mergeLiveReading);
    });

    if (deviceId != _activeDeviceId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || deviceId == _activeDeviceId) return;
        _activeDeviceId = deviceId;
        if (deviceId.isEmpty) {
          setState(() {
            _chartReadings = [];
            _historyLoading = false;
            _historyError = null;
          });
        } else {
          _loadHistory(deviceId);
        }
      });
    }

    return Scaffold(
      backgroundColor: AppTheme.surfaceLight,
      appBar: AppTheme.buildGradientAppBar(
        title: 'Grafik Tren Kebisingan',
        subtitle: 'Analisis Deret Waktu (dBA)',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _buildLiveBadge(isLive),
          ),
        ],
      ),
      body: SingleChildScrollView(
        // Beri ruang bawah agar tidak tertutup FAB "Mulai Sesi" saat sesi belum aktif
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          activeSession == null ? 92 : 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildRangeSelector(deviceId),
            const SizedBox(height: 14),
            _buildSummaryRow(stats),
            const SizedBox(height: 14),
            _buildChartCard(
              readings: _chartReadings,
              spots: spots,
              thresholdYellow: settings.thresholdYellow,
              thresholdRed: settings.thresholdRed,
              anomalyCount: stats.anomalyCount,
              loading: _historyLoading,
              error: _historyError,
              deviceId: deviceId,
            ),
            if (events.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildLatestEventCard(events.last.title),
            ],
          ],
        ),
      ),
    );
  }

  int get _rangeSeconds => switch (_selectedRange) {
    '24 Jam' => 24 * 60 * 60,
    '7 Hari' => 7 * 24 * 60 * 60,
    _ => 60 * 60,
  };

  Future<void> _loadHistory(String deviceId, {bool showLoading = true}) async {
    if (deviceId.isEmpty) return;
    final generation = ++_loadGeneration;
    final endTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final startTs = endTs - _rangeSeconds;

    if (showLoading && mounted) {
      setState(() {
        _chartReadings = [];
        _historyLoading = true;
        _historyError = null;
      });
    }

    try {
      final readings = await ref
          .read(telemetryRepoProvider)
          .fetchReadingsInRange(
            deviceId: deviceId,
            startTs: startTs,
            endTs: endTs,
          );
      if (!mounted ||
          generation != _loadGeneration ||
          deviceId != _activeDeviceId) {
        return;
      }
      setState(() {
        _chartReadings = readings;
        _historyLoading = false;
        _historyError = null;
      });
    } catch (error) {
      if (!mounted ||
          generation != _loadGeneration ||
          deviceId != _activeDeviceId) {
        return;
      }
      setState(() {
        _historyLoading = false;
        _historyError = error;
      });
    }
  }

  void _mergeLiveReading(NoiseReading reading) {
    if (!mounted || reading.deviceId != _activeDeviceId) return;
    final nowTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final minTs = nowTs - _rangeSeconds;
    if (reading.ts < minTs || reading.ts > nowTs + 30) return;

    final updated = [..._chartReadings];
    final existingIndex = updated.indexWhere((item) => item.ts == reading.ts);
    if (existingIndex >= 0) {
      updated[existingIndex] = reading;
    } else {
      updated.add(reading);
    }
    updated.sort((a, b) => a.ts.compareTo(b.ts));
    setState(() {
      _chartReadings = updated;
    });
  }

  Widget _buildLiveBadge(bool hasData) {
    final dotColor = hasData ? const Color(0xFF69F0AE) : Colors.white54;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            hasData ? 'Live' : 'Menunggu',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRangeSelector(String deviceId) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE9EDF3),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: _ranges.map((range) {
          final isSelected = _selectedRange == range;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                if (_selectedRange == range) return;
                setState(() => _selectedRange = range);
                _loadHistory(deviceId);
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  range,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? AppTheme.primaryBlue
                        : AppTheme.textMuted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSummaryRow(_ChartStats stats) {
    final latestColor = stats.latest == null
        ? AppTheme.textMuted
        : _colorForValue(stats.latest!);

    return Row(
      children: [
        Expanded(
          child: _buildStatTile(
            label: 'Terkini',
            value: stats.latest != null
                ? '${Formatters.formatDb(stats.latest)} dBA'
                : '--',
            accentColor: latestColor,
            icon: Icons.graphic_eq_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildStatTile(
            label: 'Rata-rata',
            value: stats.average != null
                ? '${Formatters.formatDb(stats.average)} dBA'
                : '--',
            accentColor: AppTheme.primaryBlue,
            icon: Icons.analytics_outlined,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildStatTile(
            label: 'Puncak',
            value: stats.max != null
                ? '${Formatters.formatDb(stats.max)} dBA'
                : '--',
            accentColor: stats.max != null && stats.max! > 70
                ? AppTheme.redHigh
                : AppTheme.yellowMedium,
            icon: Icons.trending_up_rounded,
          ),
        ),
      ],
    );
  }

  Widget _buildStatTile({
    required String label,
    required String value,
    required Color accentColor,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8ECF2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: accentColor == AppTheme.textMuted
                    ? AppTheme.textDark
                    : accentColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard({
    required List<NoiseReading> readings,
    required List<FlSpot> spots,
    required double thresholdYellow,
    required double thresholdRed,
    required int anomalyCount,
    required bool loading,
    required Object? error,
    required String deviceId,
  }) {
    final bounds = _computeYBounds(spots, thresholdYellow, thresholdRed);
    final bottomInterval = spots.length > 6
        ? (spots.length / 4).ceilToDouble()
        : 1.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8ECF2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tren Tingkat Kebisingan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      deviceId.isEmpty
                          ? 'Menunggu perangkat ESP32...'
                          : 'Rentang $_selectedRange • ${readings.length} sampel • $deviceId',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (anomalyCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.purpleBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        size: 13,
                        color: AppTheme.purpleAnomaly,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '$anomalyCount Anomali',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.purpleAnomaly,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Legenda dalam bentuk chip ringkas
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildLegendChip(
                'Normal <55',
                AppTheme.greenNormal,
                AppTheme.greenBg,
              ),
              _buildLegendChip(
                'Sedang 55-70',
                AppTheme.yellowMedium,
                AppTheme.yellowBg,
              ),
              _buildLegendChip('Tinggi >70', AppTheme.redHigh, AppTheme.redBg),
              _buildLegendChip(
                'Anomali',
                AppTheme.purpleAnomaly,
                AppTheme.purpleBg,
              ),
            ],
          ),
          const SizedBox(height: 18),

          SizedBox(
            height: 310,
            child: spots.isEmpty
                ? _buildEmptyChartState(loading: loading, error: error)
                : LineChart(
                    LineChartData(
                      minY: bounds.minY,
                      maxY: bounds.maxY,
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        show: true,
                        horizontalInterval: 10,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (value) => FlLine(
                          color: Colors.grey.withValues(alpha: 0.16),
                          strokeWidth: 1,
                          dashArray: const [4, 4],
                        ),
                      ),
                      titlesData: FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 34,
                            interval: 10,
                            getTitlesWidget: (val, meta) {
                              if (val == bounds.minY || val == bounds.maxY) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  val.toInt().toString(),
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppTheme.textMuted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 26,
                            interval: bottomInterval,
                            getTitlesWidget: (val, meta) {
                              final idx = val.toInt();
                              if (idx < 0 || idx >= readings.length) {
                                return const SizedBox.shrink();
                              }
                              final ts = readings[idx].ts;
                              final label = ts > 0
                                  ? DateFormat('HH:mm').format(
                                      DateTime.fromMillisecondsSinceEpoch(
                                        ts * 1000,
                                      ),
                                    )
                                  : '#$idx';
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.textMuted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      extraLinesData: ExtraLinesData(
                        horizontalLines: [
                          HorizontalLine(
                            y: thresholdYellow,
                            color: AppTheme.yellowMedium.withValues(
                              alpha: 0.65,
                            ),
                            strokeWidth: 1.5,
                            dashArray: const [6, 4],
                            label: HorizontalLineLabel(
                              show: true,
                              alignment: Alignment.topRight,
                              padding: const EdgeInsets.only(
                                right: 4,
                                bottom: 2,
                              ),
                              labelResolver: (line) =>
                                  'Sedang (${thresholdYellow.toInt()} dBA)',
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppTheme.yellowMedium,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          HorizontalLine(
                            y: thresholdRed,
                            color: AppTheme.redHigh.withValues(alpha: 0.65),
                            strokeWidth: 1.5,
                            dashArray: const [6, 4],
                            label: HorizontalLineLabel(
                              show: true,
                              alignment: Alignment.topRight,
                              padding: const EdgeInsets.only(
                                right: 4,
                                bottom: 2,
                              ),
                              labelResolver: (line) =>
                                  'Tinggi (${thresholdRed.toInt()} dBA)',
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppTheme.redHigh,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          curveSmoothness: 0.28,
                          preventCurveOverShooting: true,
                          color: AppTheme.primaryBlue,
                          barWidth: 2.8,
                          isStrokeCapRound: true,
                          isStrokeJoinRound: true,
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AppTheme.primaryBlue.withValues(alpha: 0.22),
                                AppTheme.primaryBlue.withValues(alpha: 0.02),
                              ],
                            ),
                          ),
                          dotData: FlDotData(
                            show: true,
                            checkToShowDot: (spot, barData) {
                              final index = spot.x.toInt();
                              if (index >= 0 && index < readings.length) {
                                return readings[index].isAnomaly;
                              }
                              return false;
                            },
                            getDotPainter: (spot, percent, barData, index) {
                              return FlDotCirclePainter(
                                radius: 5,
                                color: AppTheme.purpleAnomaly,
                                strokeWidth: 2.5,
                                strokeColor: Colors.white,
                              );
                            },
                          ),
                        ),
                      ],
                      lineTouchData: LineTouchData(
                        handleBuiltInTouches: true,
                        getTouchedSpotIndicator: (barData, spotIndexes) {
                          return spotIndexes.map((index) {
                            return TouchedSpotIndicatorData(
                              FlLine(
                                color: AppTheme.primaryBlue.withValues(
                                  alpha: 0.35,
                                ),
                                strokeWidth: 1.5,
                                dashArray: const [3, 3],
                              ),
                              FlDotData(
                                getDotPainter: (spot, percent, barData, idx) =>
                                    FlDotCirclePainter(
                                      radius: 5.5,
                                      color: AppTheme.primaryBlue,
                                      strokeWidth: 2.5,
                                      strokeColor: Colors.white,
                                    ),
                              ),
                            );
                          }).toList();
                        },
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) =>
                              AppTheme.textDark.withValues(alpha: 0.92),
                          tooltipBorderRadius: BorderRadius.circular(10),
                          tooltipPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          getTooltipItems: (touchedSpots) {
                            return touchedSpots.map((touched) {
                              final index = touched.spotIndex;
                              final r = readings[index];
                              final anomalyNote = r.isAnomaly
                                  ? ' • Anomali'
                                  : '';
                              return LineTooltipItem(
                                '${Formatters.formatDb(r.leqDba)} dBA$anomalyNote\n',
                                const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                                children: [
                                  TextSpan(
                                    text: Formatters.formatTimeOnly(r.ts),
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.78,
                                      ),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              );
                            }).toList();
                          },
                        ),
                      ),
                    ),
                    duration: const Duration(milliseconds: 250),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyChartState({
    required bool loading,
    required Object? error,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.show_chart_rounded,
              size: 36,
              color: error == null ? AppTheme.textMuted : AppTheme.redHigh,
            ),
            const SizedBox(height: 8),
            Text(
              error != null
                  ? 'Gagal memuat data: $error'
                  : loading
                  ? 'Memuat riwayat telemetri...'
                  : 'Belum ada data telemetri pada rentang ini.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendChip(String label, Color dotColor, Color bgColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: dotColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLatestEventCard(String title) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8ECF2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryBlue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.history_rounded,
              size: 18,
              color: AppTheme.primaryBlue,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kejadian Terakhir',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _colorForValue(double dba) {
    if (dba < 55) return AppTheme.greenNormal;
    if (dba <= 70) return AppTheme.yellowMedium;
    return AppTheme.redHigh;
  }

  _ChartStats _computeStats(List<NoiseReading> readings) {
    if (readings.isEmpty) {
      return const _ChartStats(anomalyCount: 0);
    }
    double sum = 0;
    double maxVal = readings.first.leqDba;
    int anomalies = 0;

    for (final r in readings) {
      sum += r.leqDba;
      if (r.leqDba > maxVal) maxVal = r.leqDba;
      if (r.isAnomaly) anomalies++;
    }

    return _ChartStats(
      latest: readings.last.leqDba,
      average: sum / readings.length,
      max: maxVal,
      anomalyCount: anomalies,
    );
  }

  ({double minY, double maxY}) _computeYBounds(
    List<FlSpot> spots,
    double thresholdYellow,
    double thresholdRed,
  ) {
    double minY = 40;
    double maxY = 95;
    for (final s in spots) {
      if (s.y - 5 < minY) minY = ((s.y - 5) / 5).floorToDouble() * 5;
      if (s.y + 5 > maxY) maxY = ((s.y + 5) / 5).ceilToDouble() * 5;
    }
    if (thresholdRed + 5 > maxY) maxY = thresholdRed + 5;
    if (thresholdYellow - 5 < minY) minY = thresholdYellow - 5;
    return (minY: minY, maxY: maxY);
  }
}

class _ChartStats {
  final double? latest;
  final double? average;
  final double? max;
  final int anomalyCount;

  const _ChartStats({
    this.latest,
    this.average,
    this.max,
    required this.anomalyCount,
  });
}
