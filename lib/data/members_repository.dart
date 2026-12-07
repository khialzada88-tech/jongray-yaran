import 'dart:convert';
import 'database_helper.dart';
import 'settings_repository.dart';

class Member {
  final int? id;
  final String nameUr, nameEn, phone, joinDate; // joinDate = yyyy-MM-dd
  final int monthlyAmount;
  final bool isActive;
  const Member({this.id, required this.nameUr, required this.nameEn,
      required this.phone, required this.joinDate,
      required this.monthlyAmount, this.isActive = true});

  factory Member.fromMap(Map<String, Object?> m) => Member(
        id: m['id'] as int,
        nameUr: (m['name_ur'] ?? '') as String,
        nameEn: m['name_en'] as String,
        phone: (m['phone'] ?? '') as String,
        joinDate: m['join_date'] as String,
        monthlyAmount: m['monthly_amount'] as int,
        isActive: (m['is_active'] as int) == 1,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name_ur': nameUr, 'name_en': nameEn, 'phone': phone,
        'join_date': joinDate, 'monthly_amount': monthlyAmount,
        'is_active': isActive ? 1 : 0,
      };

  String displayName(String lang) =>
      (lang == 'ur' && nameUr.trim().isNotEmpty) ? nameUr : nameEn;
}

class MemberRepo {
  static Future<List<Member>> all() async {
    final d = await DatabaseHelper.instance.db;
    final r = await d.query('members', orderBy: 'is_active DESC, name_en');
    return r.map(Member.fromMap).toList();
  }

  static Future<int> add(Member m) async {
    final d = await DatabaseHelper.instance.db;
    return d.transaction((t) async {
      final id = await t.insert(
          'members', {...m.toMap(), 'created_at': DateTime.now().toIso8601String()});
      await AuditRepo.log(t, 'ADD_MEMBER', 'members', id,
          newValue: jsonEncode(m.toMap()));
      return id;
    });
  }

  /// Only the member row changes. Past monthly_contributions keep their frozen amount_due.
  static Future<void> update(Member m) async {
    final d = await DatabaseHelper.instance.db;
    await d.transaction((t) async {
      final old = await t.query('members', where: 'id = ?', whereArgs: [m.id]);
      await t.update('members', m.toMap(), where: 'id = ?', whereArgs: [m.id]);
      await AuditRepo.log(t, 'EDIT_MEMBER', 'members', m.id,
          oldValue: jsonEncode(old.first), newValue: jsonEncode(m.toMap()));
    });
  }

  static Future<void> setActive(int id, bool active) async {
    final d = await DatabaseHelper.instance.db;
    await d.transaction((t) async {
      await t.update('members', {'is_active': active ? 1 : 0},
          where: 'id = ?', whereArgs: [id]);
      await AuditRepo.log(t, active ? 'ACTIVATE_MEMBER' : 'DEACTIVATE_MEMBER',
          'members', id);
    });
  }

  static Future<bool> hasHistory(int id) async {
    final d = await DatabaseHelper.instance.db;
    final a = await d.rawQuery(
        'SELECT (SELECT COUNT(*) FROM payments WHERE member_id=?) + '
        '(SELECT COUNT(*) FROM monthly_contributions WHERE member_id=?) AS c',
        [id, id]);
    return (a.first['c'] as int) > 0;
  }

  /// Delete is allowed only for members with no financial history.
  static Future<bool> deleteIfNoHistory(int id) async {
    if (await hasHistory(id)) return false;
    final d = await DatabaseHelper.instance.db;
    await d.transaction((t) async {
      await t.delete('members', where: 'id = ?', whereArgs: [id]);
      await AuditRepo.log(t, 'DELETE_MEMBER', 'members', id);
    });
    return true;
  }

  /// paid = confirmed payments; pending = amount due minus allocated confirmed payments.
  static Future<({int paid, int pending})> totals(int id) async {
    final d = await DatabaseHelper.instance.db;
    final p = await d.rawQuery(
        "SELECT COALESCE(SUM(amount),0) AS s FROM payments "
        "WHERE member_id=? AND status='confirmed'", [id]);
    final due = await d.rawQuery(
        'SELECT COALESCE(SUM(amount_due),0) AS s FROM monthly_contributions '
        'WHERE member_id=?', [id]);
    final alloc = await d.rawQuery(
        'SELECT COALESCE(SUM(a.amount),0) AS s FROM payment_allocations a '
        'JOIN payments p ON p.id=a.payment_id '
        "JOIN monthly_contributions c ON c.id=a.contribution_id "
        "WHERE c.member_id=? AND p.status='confirmed'", [id]);
    final pending = (due.first['s'] as int) - (alloc.first['s'] as int);
    return (paid: p.first['s'] as int, pending: pending < 0 ? 0 : pending);
  }

  static Future<List<Map<String, Object?>>> payments(int id) async {
    final d = await DatabaseHelper.instance.db;
    return d.query('payments',
        where: 'member_id = ?', whereArgs: [id], orderBy: 'paid_date DESC, id DESC');
  }
}
