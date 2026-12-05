import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_constants.dart';
import '../../providers/app_providers.dart';
import '../../data/models/location_point.dart';
import '../../data/services/nominatim_service.dart';
import '../../data/services/location_service.dart';
import '../../core/widgets/location_confirmation_dialog.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/category_badge.dart';
import '../../core/widgets/osm_attribution.dart';

/// Layar Tab 2: Peta Spasial OpenStreetMap (FR-3)
class SpatialMapScreen extends ConsumerStatefulWidget {
  const SpatialMapScreen({super.key});

  @override
  ConsumerState<SpatialMapScreen> createState() => _SpatialMapScreenState();
}

class _SpatialMapScreenState extends ConsumerState<SpatialMapScreen> {
  final MapController _mapController = MapController();
  final List<LatLng> _polylineTrack = [];
  StreamSubscription? _locationSub;

  double _lastGeocodedLat = 0.0;
  double _lastGeocodedLng = 0.0;
  String? _currentAddress;
  bool _isLoadingAddress = false;

  void _updateAddressIfNeeded(double lat, double lng) async {
    if (lat == 0 && lng == 0) return;
    final double deltaLat = (lat - _lastGeocodedLat).abs();
    final double deltaLng = (lng - _lastGeocodedLng).abs();
    if (_currentAddress != null &&
        !NominatimService.isCoordinateFallback(_currentAddress!) &&
        deltaLat < 0.0001 &&
        deltaLng < 0.0001) {
      return;
    }
    if (_isLoadingAddress) return;
    if (mounted) {
      setState(() => _isLoadingAddress = true);
    }
    final addr = await NominatimService().reverseGeocode(lat, lng);
    if (!NominatimService.isCoordinateFallback(addr)) {
      _lastGeocodedLat = lat;
      _lastGeocodedLng = lng;
    }
    if (mounted) {
      setState(() {
        _currentAddress = addr;
        _isLoadingAddress = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    // Periksa status lokasi GPS dan mulai listening stream realtime
    LocationService().checkAndRequestLocation().then((status) {
      if (status == LocationStatus.ready && mounted) {
        setState(() {});
        final lat = LocationService().currentLatitude;
        final lng = LocationService().currentLongitude;
        _mapController.move(LatLng(lat, lng), 16.5);
      }
    });

    _locationSub = LocationService().positionStream.listen((position) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final readingAsync = ref.watch(latestReadingStreamProvider);
    final locationsAsync = ref.watch(locationsStreamProvider);
    final locations = locationsAsync.value ?? [];

    readingAsync.whenData((reading) {
      if (reading.isFresh && reading.hasValidGpsFix) {
        final point = LatLng(reading.latitude, reading.longitude);
        if (_polylineTrack.isEmpty || _polylineTrack.last != point) {
          _polylineTrack.add(point);
          if (_polylineTrack.length > 200) {
            _polylineTrack.removeAt(0);
          }
        }
      }
    });

    final currentReading = readingAsync.value;
    final currentPos =
        (currentReading != null &&
            currentReading.isFresh &&
            currentReading.hasValidGpsFix)
        ? LatLng(currentReading.latitude, currentReading.longitude)
        : (LocationService().hasValidGps
              ? LatLng(
                  LocationService().currentLatitude,
                  LocationService().currentLongitude,
                )
              : const LatLng(
                  AppConstants.defaultLatitude,
                  AppConstants.defaultLongitude,
                ));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _updateAddressIfNeeded(currentPos.latitude, currentPos.longitude);
      }
    });

    return Scaffold(
      appBar: AppTheme.buildGradientAppBar(
        title: 'Peta Spasial Kebisingan',
        subtitle: 'OpenStreetMap & Sebaran Titik',
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: 'Pusatkan ke Lokasi GPS HP',
            onPressed: () async {
              final status = await LocationService().checkAndRequestLocation();
              if (status != LocationStatus.ready) {
                if (context.mounted) {
                  showLocationConfirmationDialog(
                    context,
                    status: status,
                    onRetry: () {
                      if (mounted) {
                        setState(() {});
                        final lat = LocationService().currentLatitude;
                        final lng = LocationService().currentLongitude;
                        _mapController.move(LatLng(lat, lng), 17.0);
                      }
                    },
                  );
                }
                return;
              }
              final lat = LocationService().currentLatitude;
              final lng = LocationService().currentLongitude;
              _mapController.move(LatLng(lat, lng), 17.0);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: currentPos,
              initialZoom: 16.5,
              onLongPress: (tapPosition, point) {
                _showAddLocationDialog(context, point);
              },
            ),
            children: [
              // OpenStreetMap Tile Layer dengan User-Agent Kepatuhan
              TileLayer(
                urlTemplate: AppConstants.osmTileUrl,
                userAgentPackageName: AppConstants.osmUserAgent,
              ),

              // Polyline Lintasan Mobile Survey
              if (_polylineTrack.length > 1)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _polylineTrack,
                      strokeWidth: 4.0,
                      color: AppTheme.primaryBlue.withValues(alpha: 0.7),
                    ),
                  ],
                ),

              // Marker Lokasi Tersimpan (LocationPoint)
              MarkerLayer(
                markers: [
                  ...locations.map((loc) {
                    return Marker(
                      point: LatLng(loc.latitude, loc.longitude),
                      width: 44,
                      height: 44,
                      child: GestureDetector(
                        onTap: () => _showLocationDetail(context, loc),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.place,
                            color: AppTheme.darkBlue,
                            size: 30,
                          ),
                        ),
                      ),
                    );
                  }),

                  // Marker Indikator Posisi GPS Realtime HP Pengguna
                  if (LocationService().hasValidGps)
                    Marker(
                      point: LatLng(
                        LocationService().currentLatitude,
                        LocationService().currentLongitude,
                      ),
                      width: 36,
                      height: 36,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.blueAccent.withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: Colors.blueAccent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.blue.withValues(alpha: 0.5),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Marker Node Aktif Real-Time
                  if (currentReading != null &&
                      currentReading.isFresh &&
                      currentReading.hasValidGpsFix)
                    Marker(
                      point: currentPos,
                      width: 56,
                      height: 56,
                      child: GestureDetector(
                        onTap: () =>
                            _showNodeReadingDetail(context, currentReading),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.colorForCategory(
                              currentReading.category,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.3),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Center(
                            child: currentReading.isAnomaly
                                ? const Icon(
                                    Icons.bolt,
                                    color: Colors.white,
                                    size: 28,
                                  )
                                : Text(
                                    currentReading.leqDba.toStringAsFixed(0),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Overlay Atas: Legenda, Indikator dBA, & Card Alamat Lengkap
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Baris 1: Legenda Tingkat Kebisingan & Status dBA
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Card(
                      elevation: 3,
                      color: Colors.white.withValues(alpha: 0.94),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 5,
                              backgroundColor: AppTheme.greenNormal,
                            ),
                            SizedBox(width: 4),
                            Text(
                              '<55',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(width: 8),
                            CircleAvatar(
                              radius: 5,
                              backgroundColor: AppTheme.yellowMedium,
                            ),
                            SizedBox(width: 4),
                            Text(
                              '55-70',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(width: 8),
                            CircleAvatar(
                              radius: 5,
                              backgroundColor: AppTheme.redHigh,
                            ),
                            SizedBox(width: 4),
                            Text(
                              '>70',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (currentReading != null)
                      Card(
                        elevation: 3,
                        color: Colors.white.withValues(alpha: 0.94),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 5,
                                backgroundColor: AppTheme.colorForCategory(
                                  currentReading.category,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${currentReading.leqDba.toStringAsFixed(1)} dBA',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.colorForCategory(
                                    currentReading.category,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),

                // Baris 2: Kartu Informasi Alamat Lengkap
                Card(
                  elevation: 4,
                  color: Colors.white.withValues(alpha: 0.96),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryBlue.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: _isLoadingAddress
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.location_on,
                                  color: AppTheme.primaryBlue,
                                  size: 20,
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Alamat Lokasi Terdeteksi',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _currentAddress ??
                                    'Mencari alamat via OpenStreetMap...',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.refresh,
                            size: 18,
                            color: AppTheme.textMuted,
                          ),
                          tooltip: 'Perbarui Alamat',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            _lastGeocodedLat = 0;
                            _lastGeocodedLng = 0;
                            _updateAddressIfNeeded(
                              currentPos.latitude,
                              currentPos.longitude,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),

                // Baris 3: Banner Peringatan jika Lokasi GPS HP Belum Terhubung/Aktif
                if (!LocationService().hasValidGps) ...[
                  const SizedBox(height: 6),
                  Card(
                    elevation: 3,
                    color: Colors.amber.shade50,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(
                        color: Colors.amber.shade700,
                        width: 1.2,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.location_off_rounded,
                            color: Colors.amber.shade900,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Lokasi GPS HP belum terhubung / aktif',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.amber.shade900,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () async {
                              final status = await LocationService()
                                  .checkAndRequestLocation();
                              if (context.mounted) {
                                showLocationConfirmationDialog(
                                  context,
                                  status: status,
                                  onRetry: () {
                                    if (mounted) {
                                      setState(() {});
                                      final lat =
                                          LocationService().currentLatitude;
                                      final lng =
                                          LocationService().currentLongitude;
                                      _mapController.move(
                                        LatLng(lat, lng),
                                        16.5,
                                      );
                                    }
                                  },
                                );
                              }
                            },
                            child: const Text(
                              'Aktifkan',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Atribusi Wajib OpenStreetMap
          const Positioned(bottom: 8, right: 8, child: OsmAttribution()),
        ],
      ),
    );
  }

  void _showNodeReadingDetail(BuildContext context, dynamic reading) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Node: ${reading.deviceId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CategoryBadge(category: reading.category),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Tingkat Kebisingan: ${Formatters.formatDb(reading.leqDba)} dBA',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on,
                      size: 16,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _currentAddress ??
                            'Mencari alamat via OpenStreetMap...',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Waktu: ${Formatters.formatDateTime(reading.ts)}',
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 12,
                  ),
                ),
                Text(
                  'Koordinat: ${reading.latitude.toStringAsFixed(5)}, ${reading.longitude.toStringAsFixed(5)}',
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 12,
                  ),
                ),
                if (reading.isAnomaly) ...[
                  const SizedBox(height: 8),
                  Text(
                    'STATUS: Terdeteksi Anomali (${reading.anomalyType})',
                    style: const TextStyle(
                      color: AppTheme.purpleAnomaly,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showLocationDetail(BuildContext context, LocationPoint loc) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loc.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  loc.address,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Kategori: ${loc.category.toUpperCase()}'),
                if (loc.notes.isNotEmpty) Text('Catatan: ${loc.notes}'),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddLocationDialog(BuildContext context, LatLng point) async {
    final nameCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final addressCtrl = TextEditingController(
      text: 'Mencari alamat via Nominatim...',
    );

    // Ambil alamat dari Nominatim Service
    NominatimService().reverseGeocode(point.latitude, point.longitude).then((
      addr,
    ) {
      addressCtrl.text = addr;
    });

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Tambah Titik Lokasi OSM'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Titik (e.g. Gerbang Polines)',
                  ),
                ),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Pengukuran',
                  ),
                ),
                TextField(
                  controller: addressCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Alamat (Nominatim)',
                  ),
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
                if (nameCtrl.text.trim().isNotEmpty) {
                  final newLoc = LocationPoint(
                    id: 'loc_${DateTime.now().millisecondsSinceEpoch}',
                    name: nameCtrl.text.trim(),
                    latitude: point.latitude,
                    longitude: point.longitude,
                    notes: notesCtrl.text.trim(),
                    address: addressCtrl.text.trim(),
                  );
                  await ref.read(locationRepoProvider).addLocation(newLoc);
                  ref.invalidate(locationsStreamProvider);
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    );
  }
}
