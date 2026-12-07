import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../data/database_helper.dart';

/// English receipt for now. Urdu needs a bundled Urdu font (added in the reports step).
class ReceiptService {
  static Future<void> share(int paymentId) async {
    final d = await DatabaseHelper.instance.db;
    final p = (await d.query('payments', where: 'id=?', whereArgs: [paymentId])).first;
    final m = (await d.query('members', where: 'id=?', whereArgs: [p['member_id']])).first;
    final doc = pw.Document();
    pw.Widget row(String a, String b) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 4),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [pw.Text(a), pw.Text(b)]),
        );
    doc.addPage(pw.Page(
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('JONGRAY YARAN',
            style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
        pw.Text('Payment Receipt'),
        pw.Divider(),
        row('Receipt No', 'R-$paymentId'),
        row('Member', '${m['name_en']}'),
        row('Date', '${p['paid_date']}'),
        row('Method', '${p['method'] ?? ''}'),
        row('Amount', 'Rs. ${p['amount']}'),
        if ((p['notes'] ?? '').toString().isNotEmpty) row('Notes', '${p['notes']}'),
        pw.Divider(),
        pw.Text('Thank you.'),
      ]),
    ));
    await Printing.sharePdf(
        bytes: await doc.save(), filename: 'receipt_$paymentId.pdf');
  }
}
