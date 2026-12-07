// Run with: flutter test
// Tests the money rules on a temporary database (needs the sqlite3 library on your PC).
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:jongray_yaran/data/contributions_repository.dart';
import 'package:jongray_yaran/data/database_helper.dart';
import 'package:jongray_yaran/data/expenses_repository.dart';
import 'package:jongray_yaran/data/ledger_repository.dart';
import 'package:jongray_yaran/data/members_repository.dart';

Future<int> addMember(String n) => MemberRepo.add(Member(
    nameEn: n, nameUr: '', phone: '', joinDate: '2026-01-01', monthlyAmount: 1000));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() async {
    await DatabaseHelper.instance.close();
    final dir = Directory.systemTemp.createTempSync('jy_test');
    await databaseFactory.setDatabasesPath(dir.path);
  });

  test('generating a month twice does not duplicate and adds no income', () async {
    await addMember('A');
    await addMember('B');
    expect(await ContributionRepo.generateMonth('2026-12'), 2);
    expect(await ContributionRepo.generateMonth('2026-12'), 0);
    expect((await ContributionRepo.rows('2026-12')).length, 2);
    expect((await LedgerRepo.totals()).balance, 0);
  });

  test('partial, full and advance payments are allocated once', () async {
    final a = await addMember('A');
    await ContributionRepo.generateMonth('2026-12');
    await ContributionRepo.recordPayment(
        memberId: a, amount: 400, paidDate: '2026-12-02', method: 'Cash');
    var r = (await ContributionRepo.rows('2026-12')).first;
    expect((r.status, r.paid), ('partial', 400));

    final p = await ContributionRepo.recordPayment(
        memberId: a, amount: 1600, paidDate: '2026-12-03', method: 'Cash');
    expect(p.advance, 1000);
    r = (await ContributionRepo.rows('2026-12')).first;
    expect(r.status, 'paid');
    expect((await LedgerRepo.totals()).balance, 2000);

    await ContributionRepo.generateMonth('2027-01'); // advance is applied now
    r = (await ContributionRepo.rows('2027-01')).first;
    expect(r.status, 'paid');
    expect((await LedgerRepo.totals()).balance, 2000); // not counted twice
  });

  test('reversing a payment restores balance and status', () async {
    final a = await addMember('A');
    await ContributionRepo.generateMonth('2026-12');
    final p = await ContributionRepo.recordPayment(
        memberId: a, amount: 1000, paidDate: '2026-12-02', method: 'Cash');
    await ContributionRepo.reversePayment(p.id);
    expect((await ContributionRepo.rows('2026-12')).first.status, 'unpaid');
    expect((await LedgerRepo.totals()).balance, 0);
    expect((await LedgerRepo.query()).length, 2); // original + reversal stay in history
  });

  test('only approved expenses reduce the balance; edits keep one live entry', () async {
    final a = await addMember('A');
    await ContributionRepo.generateMonth('2026-12');
    await ContributionRepo.recordPayment(
        memberId: a, amount: 1000, paidDate: '2026-12-02', method: 'Cash');
    const e = Expense(title: 'Tea', categoryId: 2, amount: 300, date: '2026-12-05');
    final id = await ExpenseRepo.add(e); // pending
    expect((await LedgerRepo.totals()).balance, 1000);
    await ExpenseRepo.setStatus(id, 'approved');
    expect((await LedgerRepo.totals()).balance, 700);
    await ExpenseRepo.update(Expense(
        id: id, title: 'Tea', categoryId: 2, amount: 500, date: '2026-12-05'));
    expect((await LedgerRepo.totals()).balance, 500);
    await ExpenseRepo.setStatus(id, 'cancelled');
    expect((await LedgerRepo.totals()).balance, 1000);
  });

  test('member with history cannot be deleted', () async {
    final a = await addMember('A');
    await ContributionRepo.generateMonth('2026-12');
    expect(await MemberRepo.deleteIfNoHistory(a), false);
    final b = await addMember('B-new');
    expect(await MemberRepo.deleteIfNoHistory(b), true);
  });
}
