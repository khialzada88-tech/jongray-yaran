import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'database_helper.dart';
import 'settings_repository.dart';

class Expense {
  final int? id;
  final String title, date, description, paidBy, notes, status;
  final int categoryId, amount;
  final String? receiptPath;
  final String catEn, catUr;
  const Expense({this.id, required this.title, required this.categoryId,
      required this.amount, required this.date, this.description = '',
      this.paidBy = '', this.notes = '', this.status = 'pending',
      this.receiptPath, this.catEn = '', this.catUr = ''});

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int, title: m['title'] as String,
        categoryId: m['category_id'] as int, amount: m['amount'] as int,
        date: m['date'] as String,
        description: (m['description'] ?? '') as String,
        paidBy: (m['paid_by'] ?? '') as String,
        notes: (m['notes'] ?? '') as String,
        status: m['approval_status'] as String,
        receiptPath: m['receipt_path'] as String?,
        catEn: (m['cat_en'] ?? '') as String, catUr: (m['cat_ur'] ?? '') as String,
      );

  Map<String, Object?> toMap() => {
        'title': title, 'category_id': categoryId, 'amount': amount,
        'date': date, 'description': description, 'paid_by': paidBy,
        'receipt_path': receiptPath, 'notes': notes,
      };

  String cat(String lang) => lang == 'ur' && catUr.isNotEmpty ? catUr : catEn;
}

/// Only APPROVED expenses create a ledger entry, so only they reduce the balance.
/// Nothing is deleted: edits/voids reverse the old ledger entry and are audit-logged.
class ExpenseRepo {
  static Future<List<Map<String, Object?>>> categories() async {
    final d = await DatabaseHelper.instance.db;
    return d.query('categories', orderBy: 'id');
  }

  static Future<List<Expense>> all() async {
    final d = await DatabaseHelper.instance.db;
    final r = await d.rawQuery(
        'SELECT e.*, c.name_en AS cat_en, c.name_ur AS cat_ur FROM expenses e '
        'JOIN categories c ON c.id=e.category_id ORDER BY e.date DESC, e.id DESC');
    return r.map(Expense.fromMap).toList();
  }

  static Future<int> add(Expense e, {bool approve = false}) async {
    final d = await DatabaseHelper.instance.db;
    return d.transaction((t) async {
      final id = await t.insert('expenses', {
        ...e.toMap(),
        'approval_status': approve ? 'approved' : 'pending',
        'created_at': DateTime.now().toIso8601String(),
      });
      if (approve) await _post(t, id);
      await AuditRepo.log(t, 'ADD_EXPENSE', 'expenses', id,
          newValue: jsonEncode(e.toMap()));
      return id;
    });
  }

  static Future<void> update(Expense e) async {
    final d = await DatabaseHelper.instance.db;
    await d.transaction((t) async {
      final old = (await t.query('expenses', where: 'id=?', whereArgs: [e.id])).first;
      final approved = old['approval_status'] == 'approved';
      if (approved) await _void(t, e.id!);
      await t.update('expenses', e.toMap(), where: 'id=?', whereArgs: [e.id]);
      if (approved) await _post(t, e.id!);
      await AuditRepo.log(t, 'EDIT_EXPENSE', 'expenses', e.id,
          oldValue: jsonEncode(old), newValue: jsonEncode(e.toMap()));
    });
  }

  /// status: approved | rejected | cancelled (cancelled = voided, stays in history)
  static Future<void> setStatus(int id, String status) async {
    final d = await DatabaseHelper.instance.db;
    await d.transaction((t) async {
      final old = (await t.query('expenses', where: 'id=?', whereArgs: [id])).first;
      final was = old['approval_status'] as String;
      if (was == status || was == 'cancelled') return;
      if (was == 'approved') await _void(t, id);
      await t.update('expenses', {'approval_status': status},
          where: 'id=?', whereArgs: [id]);
      if (status == 'approved') await _post(t, id);
      await AuditRepo.log(t, 'EXPENSE_${status.toUpperCase()}', 'expenses', id,
          oldValue: was, newValue: status);
    });
  }

  static Future<void> _post(DatabaseExecutor t, int id) async {
    final e = (await t.query('expenses', where: 'id=?', whereArgs: [id])).first;
    final admin = await SettingsRepo.get('admin_name') ?? '';
    final now = DateTime.now();
    await t.insert('transactions', {
      'txn_code': 'TXN-E$id-${now.microsecondsSinceEpoch}',
      'datetime': now.toIso8601String(), 'type': 'expense',
      'expense_id': id, 'description': 'Expense - ${e['title']}',
      'amount': e['amount'], 'recorded_by': admin.isEmpty ? 'Admin' : admin,
      'status': 'confirmed',
    });
  }

  static Future<void> _void(DatabaseExecutor t, int id) async {
    final orig = await t.query('transactions',
        where: "expense_id=? AND reverses_id IS NULL AND status='confirmed'",
        whereArgs: [id]);
    for (final o in orig) {
      await t.update('transactions', {'status': 'reversed'},
          where: 'id=?', whereArgs: [o['id']]);
      final now = DateTime.now();
      await t.insert('transactions', {
        'txn_code': 'REV-E$id-${now.microsecondsSinceEpoch}',
        'datetime': now.toIso8601String(), 'type': 'income',
        'expense_id': id, 'description': 'Reversal of ${o['txn_code']}',
        'amount': o['amount'], 'recorded_by': o['recorded_by'],
        'status': 'reversal', 'reverses_id': o['id'],
      });
    }
  }
}
