import 'package:sqflite/sqflite.dart';
import 'database_helper.dart';

class SettingsRepo {
  static Future<String?> get(String key) async {
    final d = await DatabaseHelper.instance.db;
    final r = await d.query('settings', where: 'key = ?', whereArgs: [key]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  static Future<void> set(String key, String value) async {
    final d = await DatabaseHelper.instance.db;
    await d.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

class AuditRepo {
  /// Pass the open transaction (or db) so the log commits with the change.
  static Future<void> log(DatabaseExecutor d, String action, String table,
      int? recordId, {String? oldValue, String? newValue}) {
    return d.insert('audit_logs', {
      'datetime': DateTime.now().toIso8601String(),
      'action': action,
      'table_name': table,
      'record_id': recordId,
      'old_value': oldValue,
      'new_value': newValue,
    });
  }
}
