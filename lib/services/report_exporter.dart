import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../data/report_repository.dart';
import '../data/settings_repository.dart';

class ReportExporter {
  static String _fmt(Object v) => v is int ? 'Rs. $v' : '$v';

  static Future<Uint8List> _pdfBytes(ReportData r, String lang) async {
    pw.Font? font;
    try {
      font = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf'));
    } catch (_) {} // without the font file, Urdu letters will not render
    final group = await SettingsRepo.get('group_name') ?? 'JONGRAY YARAN';
    final rtl = lang == 'ur';
    final doc = pw.Document(
        theme: font == null ? null : pw.ThemeData.withFont(base: font, bold: font));
    doc.addPage(pw.MultiPage(
      textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      build: (_) => [
        pw.Text(group, style: const pw.TextStyle(fontSize: 22)),
        pw.Text(r.title, style: const pw.TextStyle(fontSize: 16)),
        pw.Text(r.subtitle),
        pw.Divider(),
        for (final s in r.summary)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [pw.Text(s.$1), pw.Text(_fmt(s.$2))]),
          ),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: r.headers,
          data: [for (final row in r.rows) row.map((c) => '$c').toList()],
          headerDecoration: const pw.BoxDecoration(color: PdfColors.green100),
          cellAlignment: rtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerStyle: const pw.TextStyle(fontSize: 10),
        ),
      ],
    ));
    return doc.save();
  }

  static Future<void> sharePdf(ReportData r, String lang) async => Printing.sharePdf(
      bytes: await _pdfBytes(r, lang), filename: 'report_${DateTime.now().millisecondsSinceEpoch}.pdf');

  static Future<void> printPdf(ReportData r, String lang) async => Printing.layoutPdf(
      onLayout: (_) => _pdfBytes(r, lang));

  static Future<void> shareExcel(ReportData r, String lang) async {
    final group = await SettingsRepo.get('group_name') ?? 'JONGRAY YARAN';
    final ex = Excel.createExcel();
    final sh = ex[ex.getDefaultSheet()!];
    if (lang == 'ur') sh.isRTL = true;
    CellValue cv(Object v) => v is int ? IntCellValue(v) : TextCellValue('$v');
    sh.appendRow(<CellValue>[TextCellValue(group)]);
    sh.appendRow(<CellValue>[TextCellValue(r.title), TextCellValue(r.subtitle)]);
    sh.appendRow(<CellValue>[]);
    for (final s in r.summary) {
      sh.appendRow(<CellValue>[TextCellValue(s.$1), cv(s.$2)]);
    }
    sh.appendRow(<CellValue>[]);
    sh.appendRow(<CellValue>[for (final h in r.headers) TextCellValue(h)]);
    for (final row in r.rows) {
      sh.appendRow(<CellValue>[for (final c in row) cv(c)]);
    }
    final bytes = ex.save();
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/report_${DateTime.now().millisecondsSinceEpoch}.xlsx');
    await f.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(f.path)]);
  }
}
