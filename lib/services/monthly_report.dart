import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../data/app_database.dart';
import '../data/models.dart';

class MonthlyReport {
  static const developer = 'Ahmed Essam Mohamed Tawfik Hassan';

  static Future<File> write({
    required DateTime month,
    required String place,
    required String language,
  }) async {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    final readings = await AppDatabase.instance.getReadings(
      since: start,
      until: end,
      newestFirst: false,
    );
    final alerts = await AppDatabase.instance.getAlerts(limit: 800);
    final monthAlerts = alerts
        .where((alert) =>
            !alert.timestamp.isBefore(start) && alert.timestamp.isBefore(end))
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    final document = pw.Document();
    final monthLabel = DateFormat('MMMM yyyy').format(start);
    final generated = DateFormat('d MMM yyyy, HH:mm').format(DateTime.now());

    final scores = readings
        .map((reading) => reading.riskScore ?? 0)
        .where((value) => value > 0)
        .toList();
    final average = scores.isEmpty
        ? 0.0
        : scores.reduce((a, b) => a + b) / scores.length;
    final peak = scores.isEmpty ? 0.0 : scores.reduce((a, b) => a > b ? a : b);
    final temperatures = readings
        .map((reading) => reading.temperature)
        .whereType<double>()
        .toList();
    final peakTemperature =
        temperatures.isEmpty ? null : temperatures.reduce((a, b) => a > b ? a : b);
    int countLevel(String level) =>
        readings.where((reading) => reading.riskLevel == level).length;

    final days = <String, List<SensorReading>>{};
    for (final reading in readings) {
      final key = DateFormat('d MMM').format(reading.timestamp);
      days.putIfAbsent(key, () => []).add(reading);
    }

    pw.Widget row(String label, String value) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
              pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
        );

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(34),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('SMART GUARDIAN AI',
                style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 2,
                    color: PdfColor.fromInt(0xFF1B5FA8))),
            pw.SizedBox(height: 2),
            pw.Text('Monthly fire risk report',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
            pw.Divider(color: PdfColors.grey400, thickness: 0.6),
          ],
        ),
        footer: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Divider(color: PdfColors.grey400, thickness: 0.5),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Developed by $developer',
                    style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                pw.Text('${context.pageNumber} / ${context.pagesCount}',
                    style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
              ],
            ),
          ],
        ),
        build: (context) => [
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF3F7FC),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('$monthLabel — $place',
                    style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 2),
                pw.Text('Generated $generated',
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text('Summary',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Column(
              children: [
                row('Readings stored', '${readings.length}'),
                row('Average risk score', average.toStringAsFixed(1)),
                row('Peak risk score', peak.toStringAsFixed(0)),
                row('Peak temperature',
                    peakTemperature == null ? '—' : '${peakTemperature.toStringAsFixed(1)} C'),
                row('Medium level readings', '${countLevel('MEDIUM')}'),
                row('High level readings', '${countLevel('HIGH')}'),
                row('Critical level readings', '${countLevel('CRITICAL')}'),
                row('Flame detections',
                    '${readings.where((reading) => reading.flameDetected).length}'),
                row('Recorded incidents', '${monthAlerts.length}'),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text('Daily breakdown',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (days.isEmpty)
            pw.Text('No readings were recorded in this month.',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Day', 'Readings', 'Avg score', 'Peak score', 'Peak temp'],
              headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 9),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFE8F0FA)),
              cellAlignment: pw.Alignment.centerLeft,
              data: days.entries.map((entry) {
                final dayScores = entry.value
                    .map((reading) => reading.riskScore ?? 0)
                    .where((value) => value > 0)
                    .toList();
                final dayTemps = entry.value
                    .map((reading) => reading.temperature)
                    .whereType<double>()
                    .toList();
                return [
                  entry.key,
                  '${entry.value.length}',
                  dayScores.isEmpty
                      ? '—'
                      : (dayScores.reduce((a, b) => a + b) / dayScores.length)
                          .toStringAsFixed(1),
                  dayScores.isEmpty
                      ? '—'
                      : dayScores.reduce((a, b) => a > b ? a : b).toStringAsFixed(0),
                  dayTemps.isEmpty
                      ? '—'
                      : '${dayTemps.reduce((a, b) => a > b ? a : b).toStringAsFixed(1)} C',
                ];
              }).toList(),
            ),
          pw.SizedBox(height: 16),
          pw.Text('Incidents',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (monthAlerts.isEmpty)
            pw.Text('No incidents were recorded in this month.',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Time', 'Type', 'Severity', 'Message'],
              headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFE8F0FA)),
              columnWidths: {
                0: const pw.FlexColumnWidth(2.2),
                1: const pw.FlexColumnWidth(1.6),
                2: const pw.FlexColumnWidth(1.6),
                3: const pw.FlexColumnWidth(5),
              },
              data: monthAlerts.take(40).map((alert) {
                return [
                  DateFormat('d MMM HH:mm').format(alert.timestamp),
                  alert.type,
                  alert.severity,
                  alert.message,
                ];
              }).toList(),
            ),
          pw.SizedBox(height: 14),
          pw.Text(
            'This report is generated from readings stored on this phone. The risk score is produced by a '
            'rule-based engine with configurable thresholds, not by a trained machine-learning model. '
            'The app is a supplementary monitoring tool and does not replace certified smoke alarms or '
            'professional emergency services.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );

    final directory = await getTemporaryDirectory();
    final stamp = DateFormat('yyyy-MM').format(start);
    final file = File('${directory.path}/smart-guardian-report-$stamp.pdf');
    await file.writeAsBytes(await document.save(), flush: true);
    return file;
  }

  static Future<void> share({
    required DateTime month,
    required String place,
    required String language,
  }) async {
    final file = await write(month: month, place: place, language: language);
    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Smart Guardian AI monthly report',
    );
  }
}
