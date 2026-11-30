import 'package:flutter/material.dart';
import '../../data/services/location_service.dart';
import '../theme/app_theme.dart';

/// Menampilkan dialog konfirmasi jika GPS perangkat mati atau izin lokasi belum diberikan
Future<void> showLocationConfirmationDialog(
  BuildContext context, {
  required LocationStatus status,
  VoidCallback? onRetry,
}) async {
  if (status == LocationStatus.ready) return;

  final isServiceDisabled = status == LocationStatus.serviceDisabled;
  final isPermanentlyDenied = status == LocationStatus.permissionPermanentlyDenied;

  final title = isServiceDisabled
      ? 'Layanan GPS Belum Aktif'
      : isPermanentlyDenied
          ? 'Izin Lokasi Dinonaktifkan'
          : 'Izin Akses Lokasi Diperlukan';

  final message = isServiceDisabled
      ? 'GPS / Layanan lokasi di handphone Anda belum aktif. Aktifkan GPS agar aplikasi dapat melacak sebaran kebisingan dan menampilkan peta spasial secara akurat.'
      : isPermanentlyDenied
          ? 'Izin akses lokasi ditolak secara permanen pada pengaturan sistem. Buka pengaturan aplikasi untuk mengizinkan akses lokasi.'
          : 'Aplikasi GeoLeq memerlukan izin akses lokasi handphone untuk memetakan koordinat kebisingan secara realtime.';

  final actionText = isServiceDisabled
      ? 'Buka Pengaturan GPS'
      : isPermanentlyDenied
          ? 'Buka Pengaturan Aplikasi'
          : 'Izinkan Lokasi';

  await showDialog(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      icon: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: (isServiceDisabled ? Colors.amber : AppTheme.redHigh).withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(
          isServiceDisabled ? Icons.location_off_rounded : Icons.location_searching_rounded,
          size: 40,
          color: isServiceDisabled ? Colors.amber.shade900 : AppTheme.redHigh,
        ),
      ),
      title: Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
      ),
      content: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 14, height: 1.4),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Batal / Nanti', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: () async {
            Navigator.of(dialogContext).pop();
            if (isServiceDisabled) {
              await LocationService().openLocationSettings();
            } else if (isPermanentlyDenied) {
              await LocationService().openAppSettings();
            } else {
              final newStatus = await LocationService().checkAndRequestLocation();
              if (newStatus == LocationStatus.ready) {
                onRetry?.call();
              }
            }
          },
          child: Text(actionText, style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
}
