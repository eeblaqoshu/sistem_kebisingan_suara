import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_constants.dart';
import '../../providers/app_providers.dart';
import '../../data/models/noise_reading.dart';
import '../../data/services/lstm_anomaly_service.dart';
import '../../data/services/nominatim_service.dart';
import '../../core/widgets/acoustic_metric_card.dart';
import '../../core/widgets/sparkline_widget.dart';
import '../../core/theme/app_theme.dart';

/// Layar Tab 1: Dashboard Monitoring Real-Time (FR-2)
/// Mengusung konsep desain modern & sleek dengan kartu lokasi dinamis real-time
class MonitorDashboardScreen extends ConsumerStatefulWidget {
  const MonitorDashboardScreen({super.key});

  @override
  ConsumerState<MonitorDashboardScreen> createState() =>
      _MonitorDashboardScreenState();
}

class _MonitorDashboardScreenState
    extends ConsumerState<MonitorDashboardScreen> {
  final List<NoiseReading> _recentReadings = [];
  double? _previousLeq;

  // State untuk kartu lokasi dinamis realtime
  String _currentLocationName = 'Menunggu GPS IoT...';
  String _currentLocationDetail = 'Menunggu koordinat GPS dari ESP32';
  double _currentLat = AppConstants.defaultLatitude;
  double _currentLng = AppConstants.defaultLongitude;
  double? _lastGeocodedLat;
  double? _lastGeocodedLng;
  bool _isGeocoding = false;
  final MapController _miniMapController = MapController();

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _updateDynamicLocation(
    double lat,
    double lng, {
    bool force = false,
  }) async {
    if (lat == 0 && lng == 0) return;

    if (mounted && (_currentLat != lat || _currentLng != lng)) {
      setState(() {
        _currentLat = lat;
        _currentLng = lng;
      });
      try {
        _miniMapController.move(LatLng(lat, lng), 16.0);
      } catch (_) {}
    }

    if (!force && _lastGeocodedLat != null && _lastGeocodedLng != null) {
      final distLat = (lat - _lastGeocodedLat!).abs();
      final distLng = (lng - _lastGeocodedLng!).abs();
      // Lewati geocoding jika perpindahan kurang dari ~25 meter untuk menghemat kuota request
      if (distLat < 0.00025 &&
          distLng < 0.00025 &&
          _currentLocationName != 'Menunggu GPS IoT...' &&
          !NominatimService.isCoordinateFallback(_currentLocationName)) {
        return;
      }
    }

    if (_isGeocoding) return;
    _isGeocoding = true;

    try {
      final address = await NominatimService().reverseGeocode(lat, lng);
      if (!NominatimService.isCoordinateFallback(address)) {
        _lastGeocodedLat = lat;
        _lastGeocodedLng = lng;
      }
      if (mounted) {
        setState(() {
          final parts = address.split(',');
          if (!NominatimService.isCoordinateFallback(address) &&
              parts.length >= 2) {
            _currentLocationName = parts.take(2).join(', ').trim();
            _currentLocationDetail = parts.skip(2).take(3).join(', ').trim();
            if (_currentLocationDetail.isEmpty) {
              _currentLocationDetail =
                  'Lat: ${lat.toStringAsFixed(5)}, Lng: ${lng.toStringAsFixed(5)}';
            }
          } else {
            _currentLocationName = address;
            _currentLocationDetail =
                'Lat: ${lat.toStringAsFixed(5)}, Lng: ${lng.toStringAsFixed(5)}';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _currentLocationName = 'Area Pengukuran';
          _currentLocationDetail =
              'Lat: ${lat.toStringAsFixed(5)}, Lng: ${lng.toStringAsFixed(5)}';
        });
      }
    } finally {
      _isGeocoding = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final nodesAsync = ref.watch(nodesStreamProvider);
    final readingAsync = ref.watch(latestReadingStreamProvider);
    final lstmSummary = ref.watch(lstmLiveSummaryProvider);
    final activeSession = ref.watch(activeSessionProvider);

    final nodes = nodesAsync.value ?? [];
    final currentNode = nodes.isNotEmpty ? nodes.first : null;

    readingAsync.whenData((reading) {
      if (!reading.isFresh) return;

      final isNewTimestamp =
          _recentReadings.isEmpty || _recentReadings.last.ts != reading.ts;
      if (isNewTimestamp) {
        if (_recentReadings.isNotEmpty) {
          _previousLeq = _recentReadings.last.leqDba;
        }
        _recentReadings.add(reading);
        if (_recentReadings.length > 50) {
          _recentReadings.removeAt(0);
        }
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (isNewTimestamp && activeSession != null) {
          ref.read(sessionReadingsBufferProvider.notifier).addReading(reading);
        }
        // Sinkronkan koordinat GPS ESP32 ke kartu lokasi & mini-map
        if (reading.hasValidGpsFix &&
            (_currentLat != reading.latitude ||
                _currentLng != reading.longitude)) {
          _updateDynamicLocation(reading.latitude, reading.longitude);
        }
      });
    });

    final currentReading = readingAsync.value;
    final isOnline = currentNode?.isOnline ?? false;
    final connectionError = nodesAsync.error ?? readingAsync.error;

    // Perhitungan Lmax & Anomali (prioritaskan ringkasan LSTM aktif)
    final double lmaxToday = _recentReadings.isNotEmpty
        ? _recentReadings.map((r) => r.leqDba).reduce((a, b) => a > b ? a : b)
        : 0.0;
    final int anomalyCount = lstmSummary.evaluatedCount > 0
        ? lstmSummary.anomalyCount
        : _recentReadings.where((r) => r.isAnomaly).length;

    return Scaffold(
      appBar: AppTheme.buildGradientAppBar(
        title: 'Monitoring Real-Time',
        subtitle: 'IoT Akustik & Pemetaan Spasial',
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isOnline ? const Color(0xFF69F0AE) : Colors.white54,
                    shape: BoxShape.circle,
                    boxShadow: isOnline
                        ? [
                            BoxShadow(
                              color: const Color(0xFF69F0AE)
                                  .withValues(alpha: 0.7),
                              blurRadius: 6,
                            ),
                          ]
                        : null,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  isOnline ? 'Online' : 'Offline',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(latestReadingStreamProvider);
          _updateDynamicLocation(_currentLat, _currentLng, force: true);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (connectionError != null) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.redBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.redHigh.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.wifi_off_rounded,
                        color: AppTheme.redHigh,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Koneksi API bermasalah: $connectionError',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.redHigh,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // 1. Kartu Leq Utama Berdesain Modern
              AcousticMetricCard(
                reading: currentReading,
                isOnline: isOnline,
                previousLeq: _previousLeq,
              ),
              const SizedBox(height: 14),

              // 2. Kartu Ringkasan Metrik Cepat Bergaya Modern
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.grey.withValues(alpha: 0.16),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: AppTheme.redHigh.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.graphic_eq_rounded,
                                  color: AppTheme.redHigh,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Lmax Periode',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              lmaxToday > 0
                                  ? '${lmaxToday.toStringAsFixed(1)} dBA'
                                  : '--',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.redHigh,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Puncak Kebisingan',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        ref.read(navigationIndexProvider.notifier).setIndex(2);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.grey.withValues(alpha: 0.16),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color:
                                        (anomalyCount > 0
                                                ? AppTheme.purpleAnomaly
                                                : AppTheme.greenNormal)
                                            .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    anomalyCount > 0
                                        ? Icons.warning_amber_rounded
                                        : Icons.psychology_rounded,
                                    color: anomalyCount > 0
                                        ? AppTheme.purpleAnomaly
                                        : AppTheme.greenNormal,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Anomali TinyML',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '$anomalyCount Terdeteksi',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: anomalyCount > 0
                                      ? AppTheme.purpleAnomaly
                                      : AppTheme.greenNormal,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${lstmSummary.pointAnomalyCount} Point • ${lstmSummary.collectiveAnomalyCount} Collective',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2b. Kartu Ringkas Output Real-Time LSTM Autoencoder (tautan ke detail di Grafik)
              _buildLstmLiveCard(
                summary: lstmSummary,
                isSessionActive: activeSession != null,
              ),
              const SizedBox(height: 14),

              // 3. Sparkline Tren Deret Waktu Modern
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.grey.withValues(alpha: 0.16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryBlue.withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.show_chart_rounded,
                                color: AppTheme.primaryBlue,
                                size: 16,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Tren Cepat Akustik',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.darkBlue.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_recentReadings.length} Titik Data',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SparklineWidget(readings: _recentReadings, height: 80),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 4. Komponen Lokasi Dinamis Realtime + Peta Mini & Lihat Selengkapnya
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.borderBlue),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primaryBlue.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppTheme.greenNormal.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: AppTheme.greenNormal,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _currentLocationName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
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
                                      color: AppTheme.softBlueBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'GPS IoT',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.primaryBlue,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _currentLocationDetail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 150,
                        child: Stack(
                          children: [
                            if (_currentLat != 0 && _currentLng != 0) ...[
                              FlutterMap(
                                mapController: _miniMapController,
                                options: MapOptions(
                                  initialCenter: LatLng(
                                    _currentLat,
                                    _currentLng,
                                  ),
                                  initialZoom: 16.0,
                                  interactionOptions: const InteractionOptions(
                                    flags: InteractiveFlag.none,
                                  ),
                                ),
                                children: [
                                  TileLayer(
                                    urlTemplate: AppConstants.osmTileUrl,
                                    userAgentPackageName:
                                        AppConstants.osmUserAgent,
                                  ),
                                  MarkerLayer(
                                    markers: [
                                      Marker(
                                        point: LatLng(_currentLat, _currentLng),
                                        width: 36,
                                        height: 36,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: AppTheme.primaryBlue,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2.5,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(
                                                  alpha: 0.25,
                                                ),
                                                blurRadius: 6,
                                              ),
                                            ],
                                          ),
                                          child: const Icon(
                                            Icons.my_location_rounded,
                                            color: Colors.white,
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Positioned.fill(
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () {
                                      ref
                                          .read(
                                            navigationIndexProvider.notifier,
                                          )
                                          .setIndex(1);
                                    },
                                  ),
                                ),
                              ),
                            ] else
                              const Center(
                                child: Text(
                                  'Peta menunggu GPS fix dari ESP32',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        ref.read(navigationIndexProvider.notifier).setIndex(1);
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Lihat Selengkapnya',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryBlue,
                              ),
                            ),
                            SizedBox(width: 6),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: AppTheme.primaryBlue,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 84),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLstmLiveCard({
    required LstmLiveSummary summary,
    required bool isSessionActive,
  }) {
    final latest = summary.latestResult;
    final bool isAnomaly = latest?.isAnomaly ?? false;
    final bool isWarmup = latest?.isWarmup ?? true;

    final Color badgeColor = isAnomaly
        ? AppTheme.purpleAnomaly
        : (isWarmup ? AppTheme.primaryBlue : AppTheme.greenNormal);
    final Color badgeBg = isAnomaly
        ? AppTheme.purpleBg
        : (isWarmup ? AppTheme.softBlueBg : AppTheme.greenBg);

    final String statusLabel = latest == null
        ? 'MENUNGGU'
        : isWarmup
            ? 'KALIBRASI ${latest.windowFillCount}/${latest.windowCapacity}'
            : isAnomaly
                ? (latest.anomalyType == 'collective' ? 'COLLECTIVE' : 'POINT')
                : 'NORMAL';

    final double rmseRatio = latest != null && latest.threshold > 0
        ? (latest.rmse / (latest.threshold * 1.5)).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAnomaly
              ? AppTheme.purpleAnomaly.withValues(alpha: 0.5)
              : isSessionActive
                  ? AppTheme.primaryBlue.withValues(alpha: 0.35)
                  : AppTheme.borderBlue,
          width: isAnomaly ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: (isAnomaly ? AppTheme.purpleAnomaly : AppTheme.primaryBlue)
                .withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isAnomaly
                      ? Icons.warning_amber_rounded
                      : Icons.psychology_rounded,
                  color: badgeColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Output LSTM Autoencoder',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.darkBlue,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '1-Layer, 16 Unit (Tanh) • Mobile Edge',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: badgeColor,
                            ),
                          ),
                        ),
                        if (isSessionActive)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.darkBlue,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'SESI AKTIF',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildLstmMiniMetric(
                  label: 'Aktual vs Prediksi',
                  value: latest != null
                      ? '${latest.actualDba.toStringAsFixed(1)} → ${latest.predictedDba.toStringAsFixed(1)} dBA'
                      : '--',
                  valueColor: AppTheme.darkBlue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildLstmMiniMetric(
                  label: 'RMSE / Ambang Batas',
                  value: latest != null
                      ? '${latest.rmse.toStringAsFixed(2)} / ${latest.threshold.toStringAsFixed(2)} dBA'
                      : '-- / ${summary.threshold.toStringAsFixed(2)} dBA',
                  valueColor: isAnomaly
                      ? AppTheme.purpleAnomaly
                      : AppTheme.greenNormal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildLstmMiniMetric(
                  label: 'Rata-rata / Maks RMSE',
                  value: summary.evaluatedCount > 0
                      ? '${summary.meanRmse.toStringAsFixed(2)} / ${summary.maxRmse.toStringAsFixed(2)} dBA'
                      : '--',
                  valueColor: AppTheme.textDark,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildLstmMiniMetric(
                  label: 'Latensi & Sampel',
                  value: latest != null
                      ? '${latest.latencyMs.toStringAsFixed(2)} ms • ${summary.evaluatedCount} data'
                      : '0 data',
                  valueColor: AppTheme.primaryBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                const Text(
                  'Error Rekonstruksi (RMSE)',
                  style: TextStyle(fontSize: 10, color: AppTheme.textMuted),
                ),
                Text(
                  latest != null
                      ? (isAnomaly
                          ? 'Melewati ambang (${latest.threshold.toStringAsFixed(2)} dBA)'
                          : 'Dalam batas normal')
                      : 'Menunggu telemetri',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: badgeColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: rmseRatio,
              minHeight: 7,
              backgroundColor: AppTheme.softBlueBg,
              valueColor: AlwaysStoppedAnimation<Color>(badgeColor),
            ),
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              ref.read(navigationIndexProvider.notifier).setIndex(2);
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Lihat Detail LSTM & Anomali di Grafik',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryBlue,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 15,
                    color: AppTheme.primaryBlue,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLstmMiniMetric({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderBlue.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
