import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../data/database_helper.dart';

class Account {
  final int expected, received, outstanding, advance;
  final String? lastPayment;
  const Account(this.expected, this.received, this.outstanding, this.advance, this.lastPayment);
}

class StatementService {
  static Future<Account> account(int memberId) async {
    final d = await DatabaseHelper.instance.db;
    final due = await d.rawQuery(
        'SELECT COALESCE(SUM(amount_due),0) AS s FROM monthly_contributions WHERE member_id=?', [memberId]);
    final alloc = await d.rawQuery(
        'SELECT COALESCE(SUM(a.amount),0) AS s FROM payment_allocations a '
        'JOIN monthly_contributions c ON c.id=a.contribution_id WHERE c.member_id=?', [memberId]);
    final rec = await d.rawQuery(
        "SELECT COALESCE(SUM(amount),0) AS s, MAX(paid_date) AS l FROM payments "
        "WHERE member_id=? AND status='confirmed'", [memberId]);
    final e = due.first['s'] as int, a = alloc.first['s'] as int, r = rec.first['s'] as int;
    return Account(e, r, e - a < 0 ? 0 : e - a, r - a < 0 ? 0 : r - a, rec.first['l'] as String?);
  }

  /// English statement for now. Urdu needs a bundled Urdu font (reports step).
  static Future<void> share(int memberId) async {
    final d = await DatabaseHelper.instance.db;
    final m = (await d.query('members', where: 'id=?', whereArgs: [memberId])).first;
    final acc = await account(memberId);
    final cons = await d.rawQuery(
        'SELECT c.month, c.amount_due, c.status, COALESCE((SELECT SUM(amount) FROM '
        'payment_allocations WHERE contribution_id=c.id),0) AS paid '
        'FROM monthly_contributions c WHERE c.member_id=? ORDER BY c.month', [memberId]);
    final pays = await d.query('payments',
        where: 'member_id=?', whereArgs: [memberId], orderBy: 'paid_date, id');
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      build: (_) => [
        pw.Text('JONGRAY YARAN',
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.Text('Member Statement'),
        pw.Divider(),
        pw.Text('Name: ${m['name_en']}'),
        pw.Text('Mobile: ${m['phone'] ?? ''}'),
        pw.Text('Joined: ${m['join_date']}   Monthly: Rs. ${m['monthly_amount']}'),
        pw.SizedBox(height: 8),
        pw.Text('Expected: Rs. ${acc.expected}    Received: Rs. ${acc.received}'),
        pw.Text('Outstanding: Rs. ${acc.outstanding}    Advance: Rs. ${acc.advance}'),
        pw.Text('Last payment: ${acc.lastPayment ?? '-'}'),
        pw.SizedBox(height: 12),
        pw.Text('Monthly history', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.TableHelper.fromTextArray(
          headers: ['Month', 'Due', 'Paid', 'Status'],
          data: cons.map((c) => ['${c['month']}', '${c['amount_due']}', '${c['paid']}', '${c['status']}']).toList(),
        ),
        pw.SizedBox(height: 12),
        pw.Text('Payments', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.TableHelper.fromTextArray(
          headers: ['Date', 'Amount', 'Method', 'Status'],
          data: pays.map((p) => ['${p['paid_date']}', '${p['amount']}', '${p['method'] ?? ''}', '${p['status']}']).toList(),
        ),
      ],
    ));
    await Printing.sharePdf(bytes: await doc.save(), filename: 'statement_${m['name_en']}.pdf');
  }
}
