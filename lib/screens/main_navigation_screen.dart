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
import '../data/services/location_service.dart';
import '../core/widgets/location_confirmation_dialog.dart';
import '../core/theme/app_theme.dart';

/// Layar Navigasi Utama dengan Persistent ActiveSessionBanner
class MainNavigationScreen extends ConsumerStatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  ConsumerState<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends ConsumerState<MainNavigationScreen> {
  @override
  void initState() {
    super.initState();
    // Periksa status GPS & minta izin lokasi saat aplikasi pertama kali dimuat
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final status = await LocationService().checkAndRequestLocation();
      if (status != LocationStatus.ready && mounted) {
        showLocationConfirmationDialog(context, status: status);
      }
    });
  }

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
          Expanded(child: _screens[currentIndex]),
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
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: const Text('Akhiri Sesi Pengukuran?'),
          content: const Text(
            'Sesi akan diakhiri dan seluruh 9 bagian laporan logaritmik beserta kesimpulan otomatis akan segera dihitung.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Lanjutkan Sesi'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.redHigh, foregroundColor: Colors.white),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                final readings = ref.read(sessionReadingsBufferProvider);
                final events = ref.read(sessionRepoProvider).activeEvents;

                final report = await ref.read(sessionRepoProvider).endSession(
                      sessionReadings: readings,
                      locationName: 'Kampus Polines Tembalang',
                    );

                await ref.read(activeSessionProvider.notifier).endSession();
                ref.invalidate(reportHistoryProvider);

                if (!context.mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ReportDetailScreen(
                      session: session,
                      report: report,
                      events: events,
                      readings: readings,
                    ),
                  ),
                );
              },
              child: const Text('Akhiri & Bentuk Laporan'),
            ),
          ],
        );
      },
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
