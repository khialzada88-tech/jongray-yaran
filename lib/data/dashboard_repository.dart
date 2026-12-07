import 'package:intl/intl.dart';
import 'database_helper.dart';
import 'ledger_repository.dart';
import 'settings_repository.dart';

class OutstandingRow {
  final String nameEn, nameUr;
  final int pending;
  const OutstandingRow(this.nameEn, this.nameUr, this.pending);
  String name(String lang) => lang == 'ur' && nameUr.trim().isNotEmpty ? nameUr : nameEn;
}

class DashboardData {
  int totalMembers = 0, activeMembers = 0, expected = 0, collected = 0,
      pending = 0, expenses = 0, balance = 0, prevBalance = 0;
  List<String> months = [];
  List<int> income = [], spend = [];
  List<LedgerEntry> recent = [];
  List<OutstandingRow> outstanding = [];
}

/// Every figure is computed from database rows. Nothing is stored as a total.
class DashboardRepo {
  static Future<int> _n(Object? v) async => (v as int?) ?? 0;

  static Future<DashboardData> load() async {
    final d = await DatabaseHelper.instance.db;
    final out = DashboardData();
    final now = DateTime.now();
    final month = DateFormat('yyyy-MM').format(now);

    final mc = await d.rawQuery(
        'SELECT COUNT(*) AS a, COALESCE(SUM(is_active),0) AS b, '
        'COALESCE(SUM(CASE WHEN is_active=1 THEN monthly_amount END),0) AS e FROM members');
    out.totalMembers = mc.first['a'] as int;
    out.activeMembers = mc.first['b'] as int;

    // Expected: contributions generated for this month (active members);
    // if the month is not generated yet, fall back to active members' amounts.
    final ex = await d.rawQuery(
        'SELECT COALESCE(SUM(c.amount_due),0) AS s FROM monthly_contributions c '
        'JOIN members m ON m.id=c.member_id WHERE c.month=? AND m.is_active=1', [month]);
    out.expected = (ex.first['s'] as int) > 0 ? ex.first['s'] as int : mc.first['e'] as int;

    final col = await d.rawQuery(
        "SELECT COALESCE(SUM(amount),0) AS s FROM payments WHERE status='confirmed'");
    out.collected = col.first['s'] as int;

    final due = await d.rawQuery('SELECT COALESCE(SUM(amount_due),0) AS s FROM monthly_contributions');
    final al = await d.rawQuery('SELECT COALESCE(SUM(amount),0) AS s FROM payment_allocations');
    final pend = (due.first['s'] as int) - (al.first['s'] as int);
    out.pending = pend < 0 ? 0 : pend;

    final tot = await LedgerRepo.totals();
    out.expenses = tot.expense;
    out.balance = tot.balance;

    final first = DateTime(now.year, now.month, 1).toIso8601String();
    final prev = await d.rawQuery(
        "SELECT COALESCE(SUM(CASE WHEN type='income' THEN amount END),0) AS i, "
        "COALESCE(SUM(CASE WHEN type='expense' THEN amount END),0) AS e "
        "FROM transactions WHERE status='confirmed' AND datetime < ?", [first]);
    out.prevBalance = tot.opening + (prev.first['i'] as int) - (prev.first['e'] as int);

    out.months = [
      for (var i = 5; i >= 0; i--)
        DateFormat('yyyy-MM').format(DateTime(now.year, now.month - i))
    ];
    final inc = await d.rawQuery(
        "SELECT substr(paid_date,1,7) AS m, SUM(amount) AS s FROM payments "
        "WHERE status='confirmed' GROUP BY m");
    final spd = await d.rawQuery(
        "SELECT substr(date,1,7) AS m, SUM(amount) AS s FROM expenses "
        "WHERE approval_status='approved' GROUP BY m");
    final im = {for (final r in inc) r['m'] as String: r['s'] as int};
    final sm = {for (final r in spd) r['m'] as String: r['s'] as int};
    out.income = out.months.map((m) => im[m] ?? 0).toList();
    out.spend = out.months.map((m) => sm[m] ?? 0).toList();

    final all = await LedgerRepo.query();
    out.recent = all.where((e) => e.status == 'confirmed').take(5).toList();

    final o = await d.rawQuery(
        'SELECT m.name_en AS en, m.name_ur AS ur, '
        'COALESCE(SUM(c.amount_due),0) - COALESCE((SELECT SUM(a.amount) FROM payment_allocations a '
        'JOIN monthly_contributions c2 ON c2.id=a.contribution_id WHERE c2.member_id=m.id),0) AS pend '
        'FROM members m LEFT JOIN monthly_contributions c ON c.member_id=m.id '
        'GROUP BY m.id HAVING pend > 0 ORDER BY pend DESC');
    out.outstanding = o.map((r) => OutstandingRow(
        r['en'] as String, (r['ur'] ?? '') as String, r['pend'] as int)).toList();
    return out;
  }
}
