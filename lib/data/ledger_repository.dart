import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'database_helper.dart';
import 'settings_repository.dart';

class LedgerEntry {
  final String code, datetime, type, description, recordedBy, status;
  final String? memberName;
  final int amount;
  const LedgerEntry(this.code, this.datetime, this.type, this.description,
      this.recordedBy, this.status, this.memberName, this.amount);
}

class LedgerRepo {
  static Future<List<LedgerEntry>> query({
    DateTimeRange? range, int? memberId, String? type, bool asc = false,
  }) async {
    final d = await DatabaseHelper.instance.db;
    final w = <String>[], a = <Object>[];
    if (range != null) {
      final f = DateFormat('yyyy-MM-dd');
      w.add('substr(t.datetime,1,10) BETWEEN ? AND ?');
      a.addAll([f.format(range.start), f.format(range.end)]);
    }
    if (memberId != null) { w.add('t.member_id = ?'); a.add(memberId); }
    if (type != null) { w.add('t.type = ?'); a.add(type); }
    final r = await d.rawQuery(
        'SELECT t.*, m.name_en AS mname FROM transactions t '
        'LEFT JOIN members m ON m.id=t.member_id '
        '${w.isEmpty ? '' : 'WHERE ${w.join(' AND ')}'} '
        'ORDER BY t.datetime ${asc ? 'ASC' : 'DESC'}, t.id ${asc ? 'ASC' : 'DESC'}', a);
    return r.map((e) => LedgerEntry(
        e['txn_code'] as String, e['datetime'] as String, e['type'] as String,
        (e['description'] ?? '') as String, (e['recorded_by'] ?? '') as String,
        e['status'] as String, e['mname'] as String?, e['amount'] as int)).toList();
  }

  /// Balance = opening + confirmed income - confirmed (approved) expenses.
  /// 'reversed' and 'reversal' rows are excluded, so nothing counts twice.
  static Future<({int opening, int income, int expense, int balance})> totals() async {
    final d = await DatabaseHelper.instance.db;
    final r = await d.rawQuery(
        "SELECT COALESCE(SUM(CASE WHEN type='income' THEN amount END),0) AS i, "
        "COALESCE(SUM(CASE WHEN type='expense' THEN amount END),0) AS e "
        "FROM transactions WHERE status='confirmed'");
    final opening = int.tryParse(await SettingsRepo.get('opening_balance') ?? '0') ?? 0;
    final i = r.first['i'] as int, e = r.first['e'] as int;
    return (opening: opening, income: i, expense: e, balance: opening + i - e);
  }
}
