import 'dart:async';
import 'package:geolocator/geolocator.dart';
import '../../core/config/app_constants.dart';

/// Status ketersediaan lokasi GPS perangkat
enum LocationStatus {
  ready,
  serviceDisabled, // GPS perangkat dimatikan oleh pengguna
  permissionDenied, // Izin lokasi ditolak
  permissionPermanentlyDenied, // Izin lokasi ditolak permanen di setelan sistem
  unknownError,
}

/// Layanan penanganan lokasi realtime dari GPS handphone pengguna
class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  Position? _currentPosition;
  Position? get currentPosition => _currentPosition;

  StreamSubscription<Position>? _positionSubscription;
  final _positionController = StreamController<Position>.broadcast();
  Stream<Position> get positionStream => _positionController.stream;

  bool _isServiceEnabled = false;
  LocationPermission _permission = LocationPermission.denied;

  bool get isServiceEnabled => _isServiceEnabled;

  bool get hasPermission =>
      _permission == LocationPermission.always || _permission == LocationPermission.whileInUse;

  /// Memeriksa status GPS dan meminta izin lokasi jika belum diberikan
  Future<LocationStatus> checkAndRequestLocation() async {
    try {
      _isServiceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!_isServiceEnabled) {
        return LocationStatus.serviceDisabled;
      }

      _permission = await Geolocator.checkPermission();
      if (_permission == LocationPermission.denied) {
        _permission = await Geolocator.requestPermission();
        if (_permission == LocationPermission.denied) {
          return LocationStatus.permissionDenied;
        }
      }

      if (_permission == LocationPermission.deniedForever) {
        return LocationStatus.permissionPermanentlyDenied;
      }

      // Izin aktif dan GPS aktif
      _startPositionListening();
      return LocationStatus.ready;
    } catch (_) {
      return LocationStatus.unknownError;
    }
  }

  /// Backward-compatible requestLocationPermission method
  Future<bool> requestLocationPermission() async {
    final status = await checkAndRequestLocation();
    return status == LocationStatus.ready;
  }

  /// Membuka pengaturan sistem untuk menyalakan GPS perangkat
  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  /// Membuka pengaturan aplikasi di Android untuk mengaktifkan izin yang ditolak permanen
  Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  /// Memulai pendengaran perubahan posisi GPS realtime
  void _startPositionListening() async {
    try {
      // Dapatkan posisi awal segera
      final initialPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      _currentPosition = initialPosition;
      _positionController.add(initialPosition);
    } catch (_) {
      // Fallback ke posisi terakhir yang diketahui
      try {
        _currentPosition = await Geolocator.getLastKnownPosition();
        if (_currentPosition != null) {
          _positionController.add(_currentPosition!);
        }
      } catch (_) {}
    }

    _positionSubscription?.cancel();
    try {
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 2, // Update setiap perpindahan 2 meter
        ),
      ).listen(
        (position) {
          _currentPosition = position;
          _positionController.add(position);
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  /// Mendapatkan koordinat latitude saat ini (fallback ke default Polines jika belum ada izin)
  double get currentLatitude => _currentPosition?.latitude ?? AppConstants.defaultLatitude;

  /// Mendapatkan koordinat longitude saat ini (fallback ke default Polines jika belum ada izin)
  double get currentLongitude => _currentPosition?.longitude ?? AppConstants.defaultLongitude;

  bool get hasValidGps => _currentPosition != null;

  void dispose() {
    _positionSubscription?.cancel();
  }
}
