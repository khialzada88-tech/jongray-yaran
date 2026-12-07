import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Single SQLite database with versioned migrations.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();
  static const int _version = 1;
  static int get schemaVersion => _version;
  static const String fileName = 'jongray_yaran.db';
  Database? _db;

  Future<Database> get db async => _db ??= await _open();

  Future<String> get dbPath async =>
      p.join(await getDatabasesPath(), fileName);

  Future<Database> _open() async {
    return openDatabase(
      await dbPath,
      version: _version,
      onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, v) async => _migrate(d, 0, v),
      onUpgrade: (d, o, n) async => _migrate(d, o, n),
    );
  }

  /// Add a new `if (from < N)` block for every future schema change.
  Future<void> _migrate(Database d, int from, int to) async {
    if (from < 1) {
      await d.execute('''CREATE TABLE members(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name_ur TEXT, name_en TEXT NOT NULL, phone TEXT,
        join_date TEXT NOT NULL,
        monthly_amount INTEGER NOT NULL DEFAULT 1000,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE monthly_contributions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        member_id INTEGER NOT NULL REFERENCES members(id),
        month TEXT NOT NULL,
        amount_due INTEGER NOT NULL,
        due_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'unpaid',
        created_at TEXT NOT NULL,
        UNIQUE(member_id, month))''');
      await d.execute('''CREATE TABLE payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        member_id INTEGER NOT NULL REFERENCES members(id),
        amount INTEGER NOT NULL CHECK(amount > 0),
        paid_date TEXT NOT NULL,
        method TEXT, notes TEXT,
        status TEXT NOT NULL DEFAULT 'confirmed',
        created_at TEXT NOT NULL)''');
      // Splits each payment across months so advances are never double counted.
      await d.execute('''CREATE TABLE payment_allocations(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        payment_id INTEGER NOT NULL REFERENCES payments(id),
        contribution_id INTEGER REFERENCES monthly_contributions(id),
        month TEXT, amount INTEGER NOT NULL)''');
      await d.execute('''CREATE TABLE categories(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name_en TEXT NOT NULL UNIQUE, name_ur TEXT NOT NULL)''');
      await d.execute('''CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        category_id INTEGER NOT NULL REFERENCES categories(id),
        amount INTEGER NOT NULL CHECK(amount > 0),
        date TEXT NOT NULL, description TEXT, paid_by TEXT,
        receipt_path TEXT, notes TEXT,
        approval_status TEXT NOT NULL DEFAULT 'pending',
        created_at TEXT NOT NULL)''');
      // Append-only ledger: corrections use reversal rows (reverses_id).
      await d.execute('''CREATE TABLE transactions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        txn_code TEXT NOT NULL UNIQUE,
        datetime TEXT NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('income','expense')),
        member_id INTEGER REFERENCES members(id),
        payment_id INTEGER REFERENCES payments(id),
        expense_id INTEGER REFERENCES expenses(id),
        description TEXT, amount INTEGER NOT NULL,
        recorded_by TEXT,
        status TEXT NOT NULL DEFAULT 'confirmed',
        reverses_id INTEGER REFERENCES transactions(id))''');
      await d.execute('''CREATE TABLE settings(
        key TEXT PRIMARY KEY, value TEXT)''');
      await d.execute('''CREATE TABLE audit_logs(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        datetime TEXT NOT NULL, action TEXT NOT NULL,
        table_name TEXT, record_id INTEGER,
        old_value TEXT, new_value TEXT)''');

      await d.execute('CREATE INDEX idx_contrib_month ON monthly_contributions(month)');
      await d.execute('CREATE INDEX idx_pay_member ON payments(member_id)');
      await d.execute('CREATE INDEX idx_txn_date ON transactions(datetime)');
      await d.execute('CREATE INDEX idx_exp_date ON expenses(date)');

      const cats = {
        'Food': 'کھانا', 'Tea': 'چائے', 'Refreshments': 'ریفریشمنٹ',
        'Social Events': 'سماجی تقریبات', 'Travel': 'سفر',
        'Medical': 'طبی', 'Emergency': 'ہنگامی', 'Other': 'دیگر',
      };
      for (final e in cats.entries) {
        await d.insert('categories', {'name_en': e.key, 'name_ur': e.value});
      }
      final defaults = {
        'language': 'ur', 'default_contribution': '1000',
        'group_name': 'جونګړې یاران', 'admin_name': '',
        'currency': 'PKR', 'date_format': 'dd/MM/yyyy',
        'opening_balance': '0',
      };
      for (final e in defaults.entries) {
        await d.insert('settings', {'key': e.key, 'value': e.value});
      }
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
