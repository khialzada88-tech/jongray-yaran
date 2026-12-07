import 'package:intl/intl.dart';
import '../core/strings.dart';
import '../services/statement_service.dart';
import 'contributions_repository.dart';
import 'database_helper.dart';
import 'ledger_repository.dart';
import 'members_repository.dart';

/// One generic shape, exported to both PDF and Excel.
class ReportData {
  final String title, subtitle;
  final List<(String, Object)> summary; // int values are money
  final List<String> headers;
  final List<List<Object>> rows;
  const ReportData(this.title, this.subtitle, this.summary, this.headers, this.rows);
}

class ReportRepo {
  static String _nm(Object? en, Object? ur, String lang) =>
      (lang == 'ur' && (ur ?? '').toString().trim().isNotEmpty) ? '$ur' : '$en';

  static Future<int> _sum(String sql, List<Object> a) async {
    final d = await DatabaseHelper.instance.db;
    final r = await d.rawQuery(sql, a);
    return (r.first.values.first as int?) ?? 0;
  }

  static Future<ReportData> daily(DateTime day, String lang) async {
    String t(String k) => tr(lang, k);
    final d = await DatabaseHelper.instance.db;
    final ds = DateFormat('yyyy-MM-dd').format(day);
    final pays = await d.rawQuery(
        "SELECT p.amount, m.name_en, m.name_ur FROM payments p JOIN members m ON m.id=p.member_id "
        "WHERE p.status='confirmed' AND p.paid_date=? ORDER BY p.id", [ds]);
    final exps = await d.rawQuery(
        "SELECT title, amount FROM expenses WHERE approval_status='approved' AND date=? ORDER BY id", [ds]);
    final inc = pays.fold<int>(0, (s, e) => s + (e['amount'] as int));
    final exp = exps.fold<int>(0, (s, e) => s + (e['amount'] as int));
    return ReportData(t('report_daily'), ds, [
      (t('today_income'), inc), (t('today_expense'), exp), (t('today_balance'), inc - exp),
    ], [t('type'), t('description'), t('amount')], [
      for (final p in pays) [t('income'), _nm(p['name_en'], p['name_ur'], lang), p['amount'] as int],
      for (final e in exps) [t('expense'), '${e['title']}', e['amount'] as int],
    ]);
  }

  static Future<ReportData> monthly(String month, String lang) async {
    String t(String k) => tr(lang, k);
    final rows = await ContributionRepo.rows(month);
    final expected = rows.fold<int>(0, (s, r) => s + r.due);
    final allocated = rows.fold<int>(0, (s, r) => s + r.paid);
    final actual = await _sum(
        "SELECT COALESCE(SUM(amount),0) FROM payments WHERE status='confirmed' AND substr(paid_date,1,7)=?", [month]);
    final exp = await _sum(
        "SELECT COALESCE(SUM(amount),0) FROM expenses WHERE approval_status='approved' AND substr(date,1,7)=?", [month]);
    return ReportData(t('report_monthly'), month, [
      (t('expected'), expected), (t('actual_collection'), actual),
      (t('pending'), expected - allocated < 0 ? 0 : expected - allocated),
      (t('total_expenses'), exp), (t('net_balance'), actual - exp),
    ], [t('name'), t('due'), t('paid'), t('status_col')], [
      for (final r in rows) [r.name(lang), r.due, r.paid, t(r.status)],
    ]);
  }

  static Future<ReportData> yearly(int year, String lang) async {
    String t(String k) => tr(lang, k);
    final d = await DatabaseHelper.instance.db;
    final inc = await d.rawQuery(
        "SELECT substr(paid_date,1,7) AS m, SUM(amount) AS s FROM payments "
        "WHERE status='confirmed' AND substr(paid_date,1,4)=? GROUP BY m", ['$year']);
    final spd = await d.rawQuery(
        "SELECT substr(date,1,7) AS m, SUM(amount) AS s FROM expenses "
        "WHERE approval_status='approved' AND substr(date,1,4)=? GROUP BY m", ['$year']);
    final im = {for (final r in inc) r['m'] as String: r['s'] as int};
    final sm = {for (final r in spd) r['m'] as String: r['s'] as int};
    var ti = 0, te = 0;
    final rows = <List<Object>>[];
    for (var m = 1; m <= 12; m++) {
      final k = '$year-${m.toString().padLeft(2, '0')}';
      final i = im[k] ?? 0, e = sm[k] ?? 0;
      ti += i; te += e;
      rows.add([k, i, e, i - e]);
    }
    return ReportData(t('report_yearly'), '$year', [
      (t('annual_contrib'), ti), (t('annual_expenses'), te), (t('annual_net'), ti - te),
    ], [t('month'), t('income'), t('expense'), t('net')], rows);
  }

  static Future<ReportData> members(String lang) async {
    String t(String k) => tr(lang, k);
    final ms = await MemberRepo.all();
    final rows = <List<Object>>[];
    var e = 0, r = 0, o = 0, a = 0;
    for (final m in ms) {
      final acc = await StatementService.account(m.id!);
      e += acc.expected; r += acc.received; o += acc.outstanding; a += acc.advance;
      rows.add([m.displayName(lang), acc.expected, acc.received, acc.outstanding, acc.advance]);
    }
    return ReportData(t('report_members'), DateFormat('yyyy-MM-dd').format(DateTime.now()), [
      (t('expected'), e), (t('received'), r), (t('outstanding'), o), (t('advance'), a),
    ], [t('name'), t('expected'), t('received'), t('outstanding'), t('advance')], rows);
  }

  static Future<ReportData> outstanding(String lang) async {
    String t(String k) => tr(lang, k);
    final d = await DatabaseHelper.instance.db;
    final o = await d.rawQuery(
        'SELECT m.name_en AS en, m.name_ur AS ur, m.phone AS ph, '
        'COALESCE(SUM(c.amount_due),0) - COALESCE((SELECT SUM(a.amount) FROM payment_allocations a '
        'JOIN monthly_contributions c2 ON c2.id=a.contribution_id WHERE c2.member_id=m.id),0) AS pend '
        'FROM members m LEFT JOIN monthly_contributions c ON c.member_id=m.id '
        'GROUP BY m.id HAVING pend > 0 ORDER BY pend DESC');
    final total = o.fold<int>(0, (s, r) => s + (r['pend'] as int));
    return ReportData(t('report_outstanding'), DateFormat('yyyy-MM-dd').format(DateTime.now()),
        [(t('outstanding'), total)], [t('name'), t('phone'), t('pending')], [
      for (final r in o) [_nm(r['en'], r['ur'], lang), '${r['ph'] ?? ''}', r['pend'] as int],
    ]);
  }

  static Future<ReportData> expenseCategories(int year, String lang) async {
    String t(String k) => tr(lang, k);
    final d = await DatabaseHelper.instance.db;
    final r = await d.rawQuery(
        "SELECT c.name_en AS en, c.name_ur AS ur, COUNT(e.id) AS n, COALESCE(SUM(e.amount),0) AS s "
        "FROM categories c LEFT JOIN expenses e ON e.category_id=c.id "
        "AND e.approval_status='approved' AND substr(e.date,1,4)=? GROUP BY c.id ORDER BY c.id", ['$year']);
    final total = r.fold<int>(0, (s, e) => s + (e['s'] as int));
    return ReportData(t('report_expense_cat'), '$year', [(t('total_expenses'), total)],
        [t('category'), t('count'), t('total')], [
      for (final e in r) [_nm(e['en'], e['ur'], lang), e['n'] as int, e['s'] as int],
    ]);
  }

  static Future<ReportData> ledger(String lang) async {
    String t(String k) => tr(lang, k);
    final rows = await LedgerRepo.query(asc: true);
    final tot = await LedgerRepo.totals();
    return ReportData(t('report_ledger'), DateFormat('yyyy-MM-dd').format(DateTime.now()), [
      (t('income'), tot.income), (t('expense'), tot.expense), (t('balance'), tot.balance),
    ], [t('txn_id'), t('date'), t('description'), t('member'), t('type'), t('amount'), t('status_col')], [
      for (final e in rows) [
        e.code, e.datetime.substring(0, 16).replaceFirst('T', ' '), e.description,
        e.memberName ?? '', t(e.type), e.amount, t(e.status),
      ],
    ]);
  }
}
