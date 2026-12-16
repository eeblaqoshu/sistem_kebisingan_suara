import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_providers.dart';
import '../data/models/measurement_session.dart';
import '../core/widgets/active_session_banner.dart';
import 'monitor/monitor_dashboard_screen.dart';
import 'map/spatial_map_screen.dart';
import 'chart/noise_trend_screen.dart';
import 'nodes/nodes_screen.dart';
import 'session/start_session_screen.dart';
import 'report/report_detail_screen.dart';
import 'report/report_history_screen.dart';
import '../core/theme/app_theme.dart';

/// Layar Navigasi Utama dengan Persistent ActiveSessionBanner
class MainNavigationScreen extends ConsumerStatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  ConsumerState<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends ConsumerState<MainNavigationScreen> {
  bool _isEndingSession = false;

  final List<Widget> _screens = const [
    MonitorDashboardScreen(),
    SpatialMapScreen(),
    NoiseTrendScreen(),
    NodesScreen(),
    ReportHistoryScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final activeSession = ref.watch(activeSessionProvider);
    final currentIndex = ref.watch(navigationIndexProvider);

    return Scaffold(
      body: Column(
        children: [
          // Banner sesi aktif persisten di paling atas
          if (activeSession != null)
            ActiveSessionBanner(
              session: activeSession,
              onEndSessionPressed: () => _confirmEndSession(context, activeSession),
              onAddEventPressed: () => _showAddEventDialog(context),
            ),
          Expanded(
            child: activeSession != null
                ? MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: _screens[currentIndex],
                  )
                : _screens[currentIndex],
          ),
        ],
      ),
      floatingActionButton: activeSession == null
          ? _ExpandableStartSessionFab(
              onPressed: () => _showStartSessionDialog(context),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (idx) =>
            ref.read(navigationIndexProvider.notifier).setIndex(idx),
       destinations: const [
          NavigationDestination(
            icon: Icon(Icons.speed_outlined),
            selectedIcon: Icon(Icons.speed),
            label: 'Monitor',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Peta OSM',
          ),
          NavigationDestination(
            icon: Icon(Icons.show_chart_outlined),
            selectedIcon: Icon(Icons.show_chart),
            label: 'Grafik',
          ),
          NavigationDestination(
            icon: Icon(Icons.devices_outlined),
            selectedIcon: Icon(Icons.devices),
            label: 'Perangkat',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Laporan',
          ),
        ],
      ),
    );
  }

  void _showStartSessionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const StartSessionDialog(),
    );
  }

  void _showAddEventDialog(BuildContext context) {
    final titleCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Tambah Catatan Kejadian'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 6),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Kejadian (e.g. Bus Trans Semarang melintas)',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan Tambahan',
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
                if (titleCtrl.text.trim().isNotEmpty) {
                  await ref.read(sessionRepoProvider).addManualEvent(
                        title: titleCtrl.text.trim(),
                        notes: noteCtrl.text.trim(),
                      );
                  ref.invalidate(activeEventsProvider);
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Catatan kejadian berhasil direkam')),
                    );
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

  void _confirmEndSession(BuildContext context, MeasurementSession session) {
    final lstmSummary = ref.read(lstmLiveSummaryProvider);
    final readingsPreview = ref.read(sessionReadingsBufferProvider);
    final hasAnomaly = lstmSummary.anomalyCount > 0;
    final accentColor = hasAnomaly
        ? AppTheme.purpleAnomaly
        : AppTheme.primaryBlue;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
          title: const Text(
            'Akhiri Sesi Pengukuran?',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTheme.darkBlue,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Sesi akan diakhiri dan laporan 9 bagian beserta hasil analisis LSTM Autoencoder akan langsung ditampilkan.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppTheme.textMuted,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: hasAnomaly ? AppTheme.purpleBg : AppTheme.softBlueBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.psychology_rounded,
                            size: 16,
                            color: accentColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Pratinjau Output LSTM Sesi',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.darkBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16, color: Colors.black12),
                    _buildDialogMetricRow(
                      'Sampel Terekam',
                      '${readingsPreview.length} titik',
                    ),
                    _buildDialogMetricRow(
                      'Total Anomali',
                      '${lstmSummary.anomalyCount} kejadian',
                      valueColor: hasAnomaly
                          ? AppTheme.purpleAnomaly
                          : AppTheme.greenNormal,
                    ),
                    _buildDialogMetricRow(
                      'Rincian Anomali',
                      '${lstmSummary.pointAnomalyCount} Point • ${lstmSummary.collectiveAnomalyCount} Collective',
                    ),
                    _buildDialogMetricRow(
                      'RMSE Rata-rata / Maks',
                      '${lstmSummary.meanRmse.toStringAsFixed(2)} / ${lstmSummary.maxRmse.toStringAsFixed(2)} dBA',
                    ),
                    _buildDialogMetricRow(
                      'Ambang Batas RMSE',
                      '${lstmSummary.threshold.toStringAsFixed(2)} dBA',
                      isLast: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(dialogCtx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Lanjutkan',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.redHigh,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      if (_isEndingSession) return;
                      _isEndingSession = true;
                      Navigator.pop(dialogCtx);

                      try {
                        final readings = List.of(
                          ref.read(sessionReadingsBufferProvider),
                        );
                        final sessionRepo = ref.read(sessionRepoProvider);

                        // 1. Finalisasi sesi & hitung laporan 9 bagian secara instan (0 ms)
                        final bundle = sessionRepo.finalizeActiveSessionLocally(
                          sessionReadings: readings,
                          locationName: 'Area Pengukuran',
                        );

                        // 2. Hentikan state sesi aktif di UI & bersihkan buffer seketika
                        await ref
                            .read(activeSessionProvider.notifier)
                            .endSession();
                        ref.read(sessionReadingsBufferProvider.notifier).clear();
                        ref.invalidate(activeEventsProvider);
                        ref.invalidate(reportHistoryProvider);

                        // 3. Simpan ke MySQL di latar belakang agar tidak menahan penutupan sesi
                        sessionRepo.persistBundleToMysql(bundle).then((_) {
                          if (mounted) {
                            ref.invalidate(reportHistoryProvider);
                          }
                        });

                        if (!context.mounted) return;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ReportDetailScreen(
                              session: bundle.session,
                              report: bundle.report,
                              events: bundle.events,
                              readings: bundle.readings,
                            ),
                          ),
                        );
                      } catch (e) {
                        // Pastikan UI tetap sinkron dengan repository bila terjadi error tak terduga
                        ref.read(activeSessionProvider.notifier).refresh();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Gagal mengakhiri sesi: $e'),
                            ),
                          );
                        }
                      } finally {
                        _isEndingSession = false;
                      }
                    },
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Akhiri & Laporan',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildDialogMetricRow(
    String label,
    String value, {
    Color? valueColor,
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppTheme.darkBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tombol Mulai Sesi ringkas (hanya ikon play) yang melebar saat disentuh atau di-hover
class _ExpandableStartSessionFab extends StatefulWidget {
  final VoidCallback onPressed;

  const _ExpandableStartSessionFab({required this.onPressed});

  @override
  State<_ExpandableStartSessionFab> createState() =>
      _ExpandableStartSessionFabState();
}

class _ExpandableStartSessionFabState
    extends State<_ExpandableStartSessionFab> {
  bool _isHovered = false;
  bool _isPressed = false;

  bool get _isExpanded => _isHovered || _isPressed;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Listener(
        onPointerDown: (_) => setState(() => _isPressed = true),
        onPointerUp: (_) => setState(() => _isPressed = false),
        onPointerCancel: (_) => setState(() => _isPressed = false),
        child: Tooltip(
          message: 'Mulai Sesi',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onPressed,
              borderRadius: BorderRadius.circular(28),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                height: 54,
                padding: EdgeInsets.symmetric(
                  horizontal: _isExpanded ? 18 : 15,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primaryBlue,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.darkBlue.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: _isExpanded
                          ? const Padding(
                              padding: EdgeInsets.only(left: 8),
                              child: Text(
                                'Mulai Sesi',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
