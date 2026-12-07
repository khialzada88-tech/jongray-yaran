import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import '../data/database_helper.dart';
import '../data/settings_repository.dart';

class BackupInfo {
  final String created;
  final int members, payments, expenses;
  const BackupInfo(this.created, this.members, this.payments, this.expenses);
}

class ValidBackup {
  final BackupInfo info;
  final List<int> db;
  final Archive arc;
  const ValidBackup(this.info, this.db, this.arc);
}

/// Backup = one .zip with the database, receipt photos and meta.json (SHA-256 of the db).
class BackupService {
  static const _dbName = 'jongray_yaran.db';
  static const _tables = {
    'members', 'monthly_contributions', 'payments', 'payment_allocations',
    'categories', 'expenses', 'transactions', 'settings', 'audit_logs'
  };

  static Future<Directory> _receiptsDir() async {
    final d = await getApplicationDocumentsDirectory();
    return Directory(p.join(d.path, 'receipts'));
  }

  static Future<Directory> _backupsDir() async {
    final d = await getApplicationDocumentsDirectory();
    final b = Directory(p.join(d.path, 'backups'));
    await b.create(recursive: true);
    return b;
  }

  static Future<String?> lastBackup() => SettingsRepo.get('last_backup');

  static String _stamp() => DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

  static Future<List<int>> _zip() async {
    final h = DatabaseHelper.instance;
    final path = await h.dbPath;
    await h.close(); // closing flushes everything to the file, so the copy is consistent
    final dbBytes = await File(path).readAsBytes();
    final arc = Archive();
    arc.addFile(ArchiveFile(_dbName, dbBytes.length, dbBytes));
    final rd = await _receiptsDir();
    if (await rd.exists()) {
      for (final f in rd.listSync().whereType<File>()) {
        final b = await f.readAsBytes();
        arc.addFile(ArchiveFile('receipts/${p.basename(f.path)}', b.length, b));
      }
    }
    final meta = utf8.encode(jsonEncode({
      'app': 'jongray_yaran',
      'created': DateTime.now().toIso8601String(),
      'schema': DatabaseHelper.schemaVersion,
      'db_sha256': sha256.convert(dbBytes).toString(),
    }));
    arc.addFile(ArchiveFile('meta.json', meta.length, meta));
    return ZipEncoder().encode(arc)!;
  }

  static Future<File> createLocal() async {
    final bytes = await _zip();
    final f = File(p.join((await _backupsDir()).path, 'jongray_backup_${_stamp()}.zip'));
    await f.writeAsBytes(bytes, flush: true);
    await SettingsRepo.set('last_backup', DateTime.now().toIso8601String());
    return f;
  }

  /// Saves a copy in the app and lets the admin choose a place in phone storage.
  static Future<bool> saveToPhone() async {
    final f = await createLocal();
    final r = await FilePicker.platform.saveFile(
        dialogTitle: 'Save backup', fileName: p.basename(f.path),
        bytes: Uint8List.fromList(await f.readAsBytes()));
    return r != null;
  }

  static Future<void> share() async {
    final f = await createLocal();
    await Share.shareXFiles([XFile(f.path)]);
  }

  static Future<void> exportDatabase() async {
    final h = DatabaseHelper.instance;
    final path = await h.dbPath;
    await h.close();
    final tmp = await getTemporaryDirectory();
    final out = await File(path).copy(p.join(tmp.path, 'jongray_yaran_${_stamp()}.db'));
    await Share.shareXFiles([XFile(out.path)]);
  }

  /// Throws FormatException(code) if the backup is not usable.
  static Future<ValidBackup> validate(List<int> zipBytes) async {
    Archive arc;
    try {
      arc = ZipDecoder().decodeBytes(zipBytes);
    } catch (_) {
      throw const FormatException('not_zip');
    }
    final metaF = arc.findFile('meta.json'), dbF = arc.findFile(_dbName);
    if (metaF == null || dbF == null) throw const FormatException('missing');
    final meta = jsonDecode(utf8.decode(metaF.content as List<int>));
    if (meta['app'] != 'jongray_yaran') throw const FormatException('wrong_app');
    final dbBytes = dbF.content as List<int>;
    if (sha256.convert(dbBytes).toString() != meta['db_sha256']) {
      throw const FormatException('checksum');
    }
    final tmp = File(p.join((await getTemporaryDirectory()).path, 'verify.db'));
    await tmp.writeAsBytes(dbBytes, flush: true);
    final db = await openDatabase(tmp.path, readOnly: true);
    try {
      final ic = await db.rawQuery('PRAGMA integrity_check');
      if (ic.first.values.first != 'ok') throw const FormatException('corrupt');
      if (await db.getVersion() > DatabaseHelper.schemaVersion) {
        throw const FormatException('newer');
      }
      final names = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'"))
          .map((e) => e['name'] as String).toSet();
      if (!names.containsAll(_tables)) throw const FormatException('missing_tables');
      Future<int> n(String t) async =>
          (await db.rawQuery('SELECT COUNT(*) AS c FROM $t')).first['c'] as int;
      return ValidBackup(
          BackupInfo('${meta['created']}', await n('members'), await n('payments'), await n('expenses')),
          dbBytes, arc);
    } finally {
      await db.close();
      if (await tmp.exists()) await tmp.delete();
    }
  }

  static Future<ValidBackup?> pickAndValidate() async {
    final r = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['zip'], withData: true);
    final bytes = r?.files.single.bytes;
    if (bytes == null) return null;
    return validate(bytes);
  }

  static Future<void> restore(ValidBackup b) async {
    await createLocal(); // safety copy of the current data first
    final h = DatabaseHelper.instance;
    final path = await h.dbPath;
    await h.close();
    for (final s in ['-wal', '-shm', '-journal']) {
      final f = File('$path$s');
      if (await f.exists()) await f.delete();
    }
    await File(path).writeAsBytes(b.db, flush: true);
    final rd = await _receiptsDir();
    await rd.create(recursive: true);
    for (final f in b.arc.files) {
      if (f.isFile && f.name.startsWith('receipts/')) {
        await File(p.join(rd.path, p.basename(f.name)))
            .writeAsBytes(f.content as List<int>, flush: true);
      }
    }
    final db = await h.db; // reopens (and migrates if needed)
    final ex = await db.query('expenses',
        columns: ['id', 'receipt_path'], where: 'receipt_path IS NOT NULL');
    for (final e in ex) {
      await db.update('expenses',
          {'receipt_path': p.join(rd.path, p.basename(e['receipt_path'] as String))},
          where: 'id=?', whereArgs: [e['id']]);
    }
  }
}
