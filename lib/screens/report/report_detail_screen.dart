import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/measurement_session.dart';
import '../../data/models/session_report.dart';
import '../../data/models/session_event.dart';
import '../../data/models/noise_reading.dart';
import '../../data/services/export_service.dart';
import '../../providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';

/// Layar Tampilan Lengkap Laporan Akhir Sesi 9 Bagian Wajib (FR-8)
class ReportDetailScreen extends ConsumerStatefulWidget {
  final MeasurementSession session;
  final SessionReport report;
  final List<SessionEvent> events;
  final List<NoiseReading> readings;

  const ReportDetailScreen({
    super.key,
    required this.session,
    required this.report,
    required this.events,
    required this.readings,
  });

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  late TextEditingController _userConclusionCtrl;

  @override
  void initState() {
    super.initState();
    _userConclusionCtrl = TextEditingController(text: widget.report.userConclusion);
  }

  @override
  Widget build(BuildContext context) {
    final rep = widget.report;

    return Scaffold(
      appBar: AppTheme.buildGradientAppBar(
        title: 'Laporan Akhir Sesi',
        subtitle: widget.session.name,
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Ekspor PDF 9 Bagian',
            onPressed: () {
              ExportService.exportReportPdf(
                session: widget.session,
                report: rep.copyWith(userConclusion: _userConclusionCtrl.text.trim()),
                events: widget.events,
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.table_chart),
            tooltip: 'Ekspor Data CSV',
            onPressed: () {
              ExportService.exportReadingsCsv(
                session: widget.session,
                readings: widget.readings,
                events: widget.events,
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Identitas Sesi
            _buildSectionCard(
              title: '1. Identitas Sesi',
              child: Column(
                children: [
                  _buildRow('Nama Sesi', widget.session.name),
                  _buildRow('Tujuan Pengujian', widget.session.purpose),
                  _buildRow('Waktu Mulai', Formatters.formatDateTime(widget.session.startTs)),
                  _buildRow('Waktu Selesai', Formatters.formatDateTime(widget.session.endTs ?? widget.session.startTs)),
                  _buildRow('Node Terkait', widget.session.nodeIds.join(', ')),
                  _buildRow('Snapshot Ambang', 'Kuning: ${rep.thresholdSnapshot['yellow']} dBA, Merah: ${rep.thresholdSnapshot['red']} dBA'),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 2. Kondisi Awal Baseline
            _buildSectionCard(
              title: '2. Kondisi Awal (Baseline)',
              child: Column(
                children: [
                  _buildRow('Durasi Baseline', '${rep.baselineMinutes} Menit pertama'),
                  _buildRow('Leq Baseline (Logaritmik)', '${rep.baselineLeq} dBA', isBold: true),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 3. Kronologi Kejadian
            _buildSectionCard(
              title: '3. Kronologi Kejadian (${widget.events.length} Peristiwa)',
              child: widget.events.isEmpty
                  ? const Text('Tidak ada kejadian yang tercatat.', style: TextStyle(fontSize: 12, color: AppTheme.textMuted))
                  : Column(
                      children: widget.events.map((e) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(Formatters.formatTimeOnly(e.ts), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text('${e.title} ${e.notes.isNotEmpty ? "(${e.notes})" : ""}', style: const TextStyle(fontSize: 11)),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
            ),
            const SizedBox(height: 12),

            // 4. Statistik Keseluruhan
            _buildSectionCard(
              title: '4. Statistik Keseluruhan',
              child: Column(
                children: [
                  _buildRow('Leq Periode (Logaritmik ISO)', '${rep.leqPeriod} dBA', isBold: true, highlightColor: AppTheme.primaryBlue),
                  _buildRow('Lmax (Maksimum)', '${rep.lmax} dBA', highlightColor: AppTheme.redHigh),
                  _buildRow('Lmin (Minimum)', '${rep.lmin} dBA'),
                  _buildRow('Persentil Puncak (L10)', '${rep.l10} dBA'),
                  _buildRow('Median Suara (L50)', '${rep.l50} dBA'),
                  _buildRow('Background Noise (L90)', '${rep.l90} dBA'),
                  _buildRow('Distribusi Kategori', 'Hijau: ${rep.pctGreen}% | Kuning: ${rep.pctYellow}% | Merah: ${rep.pctRed}%'),
                  _buildRow('Total Sampel Data', '${rep.sampleCount} titik (No GPS Fix: ${rep.noGpsCount})'),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 5. Analisis Anomali & Output LSTM Autoencoder
            _buildSectionCard(
              title: '5. Output Analisis LSTM Autoencoder',
              child: _buildLstmReportSection(rep, widget.readings),
            ),
            const SizedBox(height: 12),

            // 6. Kondisi Akhir & Perbandingan
            _buildSectionCard(
              title: '6. Kondisi Akhir & Perbandingan (Delta Leq)',
              child: Column(
                children: [
                  _buildRow('Leq Kondisi Akhir', '${rep.finalLeq} dBA', isBold: true),
                  _buildRow('Delta Leq (Akhir - Awal)', '${rep.deltaLeq >= 0 ? "+" : ""}${rep.deltaLeq} dBA',
                      isBold: true, highlightColor: rep.deltaLeq > 0 ? AppTheme.redHigh : AppTheme.greenNormal),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 7. Peta & 8. Grafik Tren
            _buildSectionCard(
              title: '7 & 8. Spasial OSM & Grafik Tren',
              child: const Text(
                'Data spasial, jejak koordinat GPS, serta hasil inferensi anomali LSTM tersinkronisasi pada basis data MySQL (geoleq_db) dan arsip sesi.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 12),

            // 9. Kesimpulan & Rekomendasi
            _buildSectionCard(
              title: '9. Kesimpulan & Rekomendasi',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Kesimpulan Otomatis Berbasis Aturan (FR-9):',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.darkBlue)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Text(rep.autoConclusion, style: const TextStyle(fontSize: 12, height: 1.4)),
                  ),
                  const SizedBox(height: 12),
                  const Text('Catatan/Kesimpulan Tambahan Peneliti (Dapat Diedit):',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _userConclusionCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Tuliskan catatan analisis tambahan di sini...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Simpan Catatan'),
                      onPressed: () async {
                        try {
                          await ref.read(sessionRepoProvider).updateUserConclusion(
                                widget.session.id,
                                _userConclusionCtrl.text.trim(),
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Catatan peneliti disimpan')),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Gagal menyimpan ke MySQL: $e')),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Tombol Ekspor Bawah
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    ),
                    onPressed: () {
                      ExportService.exportReportPdf(
                        session: widget.session,
                        report: rep.copyWith(userConclusion: _userConclusionCtrl.text.trim()),
                        events: widget.events,
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Unduh PDF 9 Bagian'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    ),
                    onPressed: () {
                      ExportService.exportReadingsCsv(
                        session: widget.session,
                        readings: widget.readings,
                        events: widget.events,
                      );
                    },
                    icon: const Icon(Icons.table_chart, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Unduh CSV'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildLstmReportSection(
    SessionReport rep,
    List<NoiseReading> readings,
  ) {
    final pointCount = rep.anomalyBreakdown['point'] ?? 0;
    final collectiveCount = rep.anomalyBreakdown['collective'] ?? 0;
    final evaluatedCount = rep.lstmEvaluatedCount;
    final anomalyRatePct = evaluatedCount > 0
        ? (rep.anomalyCount / evaluatedCount * 100).toStringAsFixed(1)
        : '0.0';
    final hasAnomaly = rep.anomalyCount > 0;
    final anomalyReadings = readings.where((r) => r.isAnomaly).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Banner Status Hasil Analisis LSTM
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: hasAnomaly ? AppTheme.purpleBg : AppTheme.greenBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: (hasAnomaly
                      ? AppTheme.purpleAnomaly
                      : AppTheme.greenNormal)
                  .withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                hasAnomaly
                    ? Icons.warning_amber_rounded
                    : Icons.verified_rounded,
                size: 20,
                color: hasAnomaly
                    ? AppTheme.purpleAnomaly
                    : AppTheme.greenNormal,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasAnomaly
                          ? 'Terdeteksi ${rep.anomalyCount} Anomali Akustik ($anomalyRatePct%)'
                          : 'Pola Kebisingan Normal (0 Anomali)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: hasAnomaly
                            ? AppTheme.purpleAnomaly
                            : AppTheme.greenNormal,
                      ),
                    ),
                    Text(
                      rep.lstmModelName,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _buildRow('Sampel Dievaluasi LSTM', '$evaluatedCount titik'),
        _buildRow(
          'Total Anomali Terdeteksi',
          '${rep.anomalyCount} kejadian ($anomalyRatePct%)',
          isBold: true,
          highlightColor:
              hasAnomaly ? AppTheme.purpleAnomaly : AppTheme.greenNormal,
        ),
        _buildRow(
          'Point Anomaly (Lonjakan/Drop Sesaat)',
          '$pointCount kejadian',
        ),
        _buildRow(
          'Collective Anomaly (Penyimpangan Beruntun)',
          '$collectiveCount kejadian',
        ),
        if (rep.hasLstmSummary) ...[
          const Divider(height: 14, color: AppTheme.borderBlue),
          _buildRow(
            'Rata-rata RMSE Rekonstruksi',
            '${rep.lstmMeanRmse.toStringAsFixed(2)} dBA',
            isBold: true,
            highlightColor: AppTheme.primaryBlue,
          ),
          _buildRow(
            'RMSE Maksimum (Puncak Error)',
            '${rep.lstmMaxRmse.toStringAsFixed(2)} dBA (Ambang ${rep.lstmThreshold.toStringAsFixed(2)} dBA)',
            highlightColor: rep.lstmMaxRmse > rep.lstmThreshold
                ? AppTheme.purpleAnomaly
                : AppTheme.textDark,
          ),
          _buildRow(
            'Rata-rata Latensi Inferensi',
            '${rep.lstmAvgLatencyMs.toStringAsFixed(2)} ms / jendela',
          ),
        ],
        if (anomalyReadings.isNotEmpty) ...[
          const Divider(height: 16, color: AppTheme.borderBlue),
          const Text(
            'Log Titik Anomali LSTM (Maks. 10 Teratas):',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.darkBlue,
            ),
          ),
          const SizedBox(height: 6),
          ...anomalyReadings.take(10).map((r) {
            final isCollective = r.anomalyType == 'collective';
            final tagColor =
                isCollective ? AppTheme.redHigh : AppTheme.purpleAnomaly;
            final predTxt = r.lstmPredictedDba != null
                ? 'Pred ${r.lstmPredictedDba!.toStringAsFixed(1)}'
                : '';
            final rmseTxt = r.lstmRmse != null
                ? 'RMSE ${r.lstmRmse!.toStringAsFixed(2)}'
                : '';
            final detailParts = [
              if (predTxt.isNotEmpty) predTxt,
              if (rmseTxt.isNotEmpty) rmseTxt,
            ].join(' • ');

            return Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tagColor.withValues(alpha: 0.28)),
              ),
              child: Row(
                children: [
                  Text(
                    Formatters.formatTimeOnly(r.ts),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.darkBlue,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${r.leqDba.toStringAsFixed(1)} dBA${detailParts.isNotEmpty ? " ($detailParts)" : ""}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tagColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isCollective ? 'COLLECTIVE' : 'POINT',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: tagColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildSectionCard({required String title, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.softCardGradient,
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
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 16,
                  decoration: BoxDecoration(
                    gradient: AppTheme.primaryGradient,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.darkBlue,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 16, color: AppTheme.borderBlue),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value, {bool isBold = false, Color? highlightColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                color: highlightColor ?? AppTheme.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
