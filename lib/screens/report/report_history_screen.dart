import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/services/mysql_database_service.dart';
import '../../providers/app_providers.dart';
import 'report_detail_screen.dart';

/// Halaman Daftar Laporan Analisis Sesi Sebelumnya (tersimpan di MySQL)
class ReportHistoryScreen extends ConsumerStatefulWidget {
  const ReportHistoryScreen({super.key});

  @override
  ConsumerState<ReportHistoryScreen> createState() => _ReportHistoryScreenState();
}

class _ReportHistoryScreenState extends ConsumerState<ReportHistoryScreen> {
  String _searchQuery = '';
  bool _isOpeningDetail = false;

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(reportHistoryProvider);
    final dbError = ref.watch(sessionRepoProvider).lastDbError;

    return Scaffold(
      appBar: AppTheme.buildGradientAppBar(
        title: 'Riwayat Laporan',
        subtitle: 'Arsip Analisis Sesi (MySQL)',
        actions: [
          IconButton(
            icon: const Icon(Icons.storage_outlined),
            tooltip: 'Pengaturan Database MySQL',
            onPressed: () => _showMysqlConfigDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat Ulang dari MySQL',
            onPressed: () => ref.invalidate(reportHistoryProvider),
          ),
        ],
      ),
      body: Column(
        children: [
          if (dbError != null) _buildDbWarningBanner(context, dbError),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Cari nama sesi atau tujuan pengujian...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: historyAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, size: 48, color: AppTheme.redHigh),
                      const SizedBox(height: 12),
                      Text(
                        'Gagal memuat laporan:\n$err',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.textMuted),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () => ref.invalidate(reportHistoryProvider),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (bundles) {
                final filtered = _searchQuery.isEmpty
                    ? bundles
                    : bundles.where((b) {
                        return b.session.name.toLowerCase().contains(_searchQuery) ||
                            b.session.purpose.toLowerCase().contains(_searchQuery);
                      }).toList();

                if (filtered.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () async => ref.invalidate(reportHistoryProvider),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.assignment_outlined,
                                    size: 64,
                                    color: AppTheme.textMuted.withValues(alpha: 0.5),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Belum Ada Laporan Analisis',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Akhiri sebuah sesi pengukuran untuk menyimpan laporan 9 bagian ke database MySQL.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(reportHistoryProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      return _buildReportCard(context, filtered[index]);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDbWarningBanner(BuildContext context, String error) {
    return Container(
      width: double.infinity,
      color: AppTheme.yellowBg,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppTheme.yellowMedium, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Koneksi MySQL belum terhubung (menampilkan cache lokal)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: AppTheme.yellowMedium,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Pastikan server MySQL aktif dan database geoleq_db sudah dibuat dari database/schema.sql. ($error)',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppTheme.textDark),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _showMysqlConfigDialog(context),
            child: const Text('Atur'),
          ),
        ],
      ),
    );
  }

  Widget _buildReportCard(BuildContext context, SavedReportBundle bundle) {
    final s = bundle.session;
    final r = bundle.report;
    final yellow = (r.thresholdSnapshot['yellow'] as num?)?.toDouble() ?? 55.0;
    final red = (r.thresholdSnapshot['red'] as num?)?.toDouble() ?? 70.0;

    final String category;
    if (r.leqPeriod >= red) {
      category = 'red';
    } else if (r.leqPeriod >= yellow) {
      category = 'yellow';
    } else {
      category = 'green';
    }
    final statusColor = AppTheme.colorForCategory(category);
    final statusBg = AppTheme.bgColorForCategory(category);

    final durationSec = (r.periodEndTs - r.periodStartTs).clamp(0, 864000);
    final durationMin = (durationSec / 60).ceil();

    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.softCardGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderBlue, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryBlue.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _isOpeningDetail ? null : () => _openReportDetail(bundle),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.purpose.isEmpty ? 'Pengukuran Kebisingan' : s.purpose,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${r.leqPeriod.toStringAsFixed(1)} dBA',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: statusColor,
                          ),
                        ),
                        Text(
                          'Leq Periode',
                          style: TextStyle(fontSize: 10, color: statusColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildMetricChip(Icons.schedule, Formatters.formatDateTime(r.periodStartTs)),
                  _buildMetricChip(Icons.timer_outlined, '$durationMin mnt'),
                  _buildMetricChip(Icons.trending_up, 'Lmax ${r.lmax.toStringAsFixed(1)}'),
                  _buildMetricChip(Icons.warning_amber_rounded, '${r.anomalyCount} Anomali'),
                  if (r.hasLstmSummary)
                    _buildMetricChip(
                      Icons.psychology_rounded,
                      'RMSE ${r.lstmMeanRmse.toStringAsFixed(2)}',
                    ),
                  _buildMetricChip(Icons.dataset_outlined, '${r.sampleCount} Sampel'),
                ],
              ),
              const Divider(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Node: ${s.nodeIds.isEmpty ? '-' : s.nodeIds.join(', ')}',
                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20, color: AppTheme.redHigh),
                        tooltip: 'Hapus Laporan',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _confirmDelete(context, bundle),
                      ),
                      const Icon(Icons.chevron_right, color: AppTheme.textMuted),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildMetricChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppTheme.textMuted),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textDark)),
        ],
      ),
    );
  }

  Future<void> _openReportDetail(SavedReportBundle summary) async {
    setState(() => _isOpeningDetail = true);
    try {
      final detailed = await ref.read(sessionRepoProvider).loadReportDetails(summary);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReportDetailScreen(
            session: detailed.session,
            report: detailed.report,
            events: detailed.events,
            readings: detailed.readings,
          ),
        ),
      );
      if (mounted) {
        ref.invalidate(reportHistoryProvider);
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningDetail = false);
      }
    }
  }

  void _confirmDelete(BuildContext context, SavedReportBundle bundle) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Hapus Laporan Analisis?'),
        content: Text('Laporan sesi "${bundle.session.name}" akan dihapus permanen dari database MySQL.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.redHigh,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              try {
                await ref.read(sessionRepoProvider).deleteReport(bundle.session.id);
                ref.invalidate(reportHistoryProvider);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Laporan berhasil dihapus')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Gagal menghapus laporan: $e')),
                  );
                }
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  void _showMysqlConfigDialog(BuildContext context) {
    final mysqlService = ref.read(mysqlServiceProvider);
    final current = mysqlService.config;

    final hostCtrl = TextEditingController(text: current.host);
    final portCtrl = TextEditingController(text: current.port.toString());
    final userCtrl = TextEditingController(text: current.user);
    final passCtrl = TextEditingController(text: current.password);
    final dbCtrl = TextEditingController(text: current.databaseName);

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Konfigurasi MySQL'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              TextField(
                controller: hostCtrl,
                decoration: const InputDecoration(
                  labelText: 'Host (10.0.2.2 u/ Emulator Android)',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: portCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Port (default 3306)'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: userCtrl,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: dbCtrl,
                decoration: const InputDecoration(labelText: 'Nama Database'),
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
              final newConfig = MysqlConfig(
                host: hostCtrl.text.trim(),
                port: int.tryParse(portCtrl.text.trim()) ?? 3306,
                user: userCtrl.text.trim(),
                password: passCtrl.text,
                databaseName: dbCtrl.text.trim(),
              );
              mysqlService.updateConfig(newConfig);

              try {
                await mysqlService.testConnection();
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                ref.invalidate(reportHistoryProvider);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Koneksi MySQL berhasil!')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Koneksi MySQL gagal: $e')),
                  );
                }
              }
            },
            child: const Text('Simpan & Uji'),
          ),
        ],
      ),
    );
  }
}
