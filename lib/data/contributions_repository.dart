import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import 'database_helper.dart';
import 'settings_repository.dart';

class ContributionRow {
  final int id, memberId, due, paid;
  final String nameEn, nameUr, status;
  const ContributionRow(this.id, this.memberId, this.due, this.paid,
      this.nameEn, this.nameUr, this.status);
  int get remaining => (due - paid) < 0 ? 0 : due - paid;
  String name(String lang) =>
      (lang == 'ur' && nameUr.trim().isNotEmpty) ? nameUr : nameEn;
}

/// Rules enforced here:
///  - generating a month creates DUE rows only, never income
///  - UNIQUE(member_id, month) + existence check blocks duplicates
///  - a payment is split across months by payment_allocations, so an advance
///    is counted once and applied automatically when a future month is generated
///  - payments are never deleted; they are reversed with a reversal ledger entry
class ContributionRepo {
  static Future<int> generateMonth(String month) async {
    final d = await DatabaseHelper.instance.db;
    return d.transaction((t) async {
      final y = int.parse(month.substring(0, 4));
      final mo = int.parse(month.substring(5, 7));
      final end = DateFormat('yyyy-MM-dd').format(DateTime(y, mo + 1, 0));
      final members = await t.query('members',
          where: 'is_active = 1 AND join_date <= ?', whereArgs: [end]);
      var created = 0;
      for (final m in members) {
        final mid = m['id'] as int;
        final ex = await t.query('monthly_contributions',
            where: 'member_id = ? AND month = ?', whereArgs: [mid, month]);
        if (ex.isEmpty) {
          await t.insert('monthly_contributions', {
            'member_id': mid, 'month': month,
            'amount_due': m['monthly_amount'], // frozen for history
            'due_date': '$month-01', 'status': 'unpaid',
            'created_at': DateTime.now().toIso8601String(),
          });
          created++;
        }
        await _allocateCredit(t, mid); // apply any advance credit
      }
      await AuditRepo.log(t, 'GENERATE_MONTH', 'monthly_contributions', null,
          newValue: '$month created=$created');
      return created;
    });
  }

  static Future<bool> findDuplicate(int memberId, int amount, String date) async {
    final d = await DatabaseHelper.instance.db;
    final r = await d.query('payments',
        where: "member_id=? AND amount=? AND paid_date=? AND status='confirmed'",
        whereArgs: [memberId, amount, date]);
    return r.isNotEmpty;
  }

  /// Returns payment id and the part kept as advance credit.
  static Future<({int id, int advance})> recordPayment({
    required int memberId, required int amount, required String paidDate,
    required String method, String notes = '',
  }) async {
    final d = await DatabaseHelper.instance.db;
    final admin = (await SettingsRepo.get('admin_name')) ?? '';
    return d.transaction((t) async {
      final now = DateTime.now();
      final pid = await t.insert('payments', {
        'member_id': memberId, 'amount': amount, 'paid_date': paidDate,
        'method': method, 'notes': notes, 'status': 'confirmed',
        'created_at': now.toIso8601String(),
      });
      final m = await t.query('members', where: 'id=?', whereArgs: [memberId]);
      await t.insert('transactions', {
        'txn_code': 'TXN-${DateFormat('yyyyMMddHHmmss').format(now)}-$pid',
        'datetime': now.toIso8601String(), 'type': 'income',
        'member_id': memberId, 'payment_id': pid,
        'description': 'Monthly contribution - ${m.first['name_en']}',
        'amount': amount, 'recorded_by': admin.isEmpty ? 'Admin' : admin,
        'status': 'confirmed',
      });
      await _allocateCredit(t, memberId);
      final used = await t.rawQuery(
          'SELECT COALESCE(SUM(amount),0) AS s FROM payment_allocations WHERE payment_id=?',
          [pid]);
      await AuditRepo.log(t, 'ADD_PAYMENT', 'payments', pid, newValue: '$amount');
      return (id: pid, advance: amount - (used.first['s'] as int));
    });
  }

  static Future<void> reversePayment(int paymentId) async {
    final d = await DatabaseHelper.instance.db;
    await d.transaction((t) async {
      final p = await t.query('payments', where: 'id=?', whereArgs: [paymentId]);
      if (p.isEmpty || p.first['status'] != 'confirmed') return;
      final memberId = p.first['member_id'] as int;
      final touched = await t.rawQuery(
          'SELECT DISTINCT contribution_id AS c FROM payment_allocations '
          'WHERE payment_id=? AND contribution_id IS NOT NULL', [paymentId]);
      await t.update('payments', {'status': 'reversed'},
          where: 'id=?', whereArgs: [paymentId]);
      await t.delete('payment_allocations',
          where: 'payment_id=?', whereArgs: [paymentId]);
      final orig = await t.query('transactions',
          where: 'payment_id=? AND reverses_id IS NULL', whereArgs: [paymentId]);
      if (orig.isNotEmpty) {
        final oid = orig.first['id'] as int;
        await t.update('transactions', {'status': 'reversed'},
            where: 'id=?', whereArgs: [oid]);
        final now = DateTime.now();
        // status 'reversal': shown in the ledger, excluded from balance
        // (the original is already excluded, so nothing is deducted twice)
        await t.insert('transactions', {
          'txn_code': 'REV-${DateFormat('yyyyMMddHHmmss').format(now)}-$paymentId',
          'datetime': now.toIso8601String(), 'type': 'expense',
          'member_id': memberId, 'payment_id': paymentId,
          'description': 'Reversal of ${orig.first['txn_code']}',
          'amount': orig.first['amount'], 'recorded_by': orig.first['recorded_by'],
          'status': 'reversal', 'reverses_id': oid,
        });
      }
      for (final r in touched) {
        await _refresh(t, r['c'] as int);
      }
      await _allocateCredit(t, memberId); // other credit may now cover them
      await AuditRepo.log(t, 'REVERSE_PAYMENT', 'payments', paymentId);
    });
  }

  /// FIFO: oldest confirmed payment credit -> oldest unpaid month.
  static Future<void> _allocateCredit(DatabaseExecutor t, int memberId) async {
    final pays = (await t.rawQuery(
      "SELECT p.id AS id, p.amount - COALESCE((SELECT SUM(amount) FROM payment_allocations "
      "WHERE payment_id=p.id),0) AS rem FROM payments p "
      "WHERE p.member_id=? AND p.status='confirmed' ORDER BY p.paid_date, p.id",
      [memberId])).map((e) => [e['id'] as int, e['rem'] as int]).toList();
    final cons = (await t.rawQuery(
      "SELECT c.id AS id, c.amount_due - COALESCE((SELECT SUM(amount) FROM payment_allocations "
      "WHERE contribution_id=c.id),0) AS rem FROM monthly_contributions c "
      "WHERE c.member_id=? ORDER BY c.month", [memberId]))
        .map((e) => [e['id'] as int, e['rem'] as int]).toList();
    final touched = <int>{};
    for (final p in pays) {
      for (final c in cons) {
        if (p[1] <= 0) break;
        if (c[1] <= 0) continue;
        final x = p[1] < c[1] ? p[1] : c[1];
        await t.insert('payment_allocations',
            {'payment_id': p[0], 'contribution_id': c[0], 'amount': x});
        p[1] -= x;
        c[1] -= x;
        touched.add(c[0]);
      }
    }
    for (final id in touched) {
      await _refresh(t, id);
    }
  }

  static Future<void> _refresh(DatabaseExecutor t, int cid) async {
    final r = await t.rawQuery(
        'SELECT c.amount_due AS due, COALESCE((SELECT SUM(amount) FROM '
        'payment_allocations WHERE contribution_id=c.id),0) AS paid '
        'FROM monthly_contributions c WHERE c.id=?', [cid]);
    final due = r.first['due'] as int, paid = r.first['paid'] as int;
    await t.update('monthly_contributions',
        {'status': paid >= due ? 'paid' : (paid > 0 ? 'partial' : 'unpaid')},
        where: 'id=?', whereArgs: [cid]);
  }

  static Future<List<ContributionRow>> rows(String month) async {
    final d = await DatabaseHelper.instance.db;
    final r = await d.rawQuery(
        'SELECT c.id, c.member_id, c.amount_due, c.status, m.name_en, m.name_ur, '
        'COALESCE((SELECT SUM(amount) FROM payment_allocations WHERE contribution_id=c.id),0) AS paid '
        'FROM monthly_contributions c JOIN members m ON m.id=c.member_id '
        'WHERE c.month=? ORDER BY m.name_en', [month]);
    return r.map((e) => ContributionRow(e['id'] as int, e['member_id'] as int,
        e['amount_due'] as int, e['paid'] as int, e['name_en'] as String,
        (e['name_ur'] ?? '') as String, e['status'] as String)).toList();
  }
}
