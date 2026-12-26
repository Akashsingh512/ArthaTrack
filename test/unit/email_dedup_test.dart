import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../../lib/data/database/app_database.dart';
import '../../lib/data/models/transaction_model.dart';
import '../../lib/data/repositories/account_repository.dart';
import '../../lib/data/repositories/transaction_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final repo = TransactionRepository();
  final at = DateTime(2027, 1, 2, 10);
  late int account;
  late Directory dir;

  TransactionModel tx(String source, String raw, {String? ref, int minute = 0, double amount = 20}) => TransactionModel(
        accountId: account, amount: amount, type: 'EXPENSE', category: 'Food', merchant: 'Raju Tea',
        rawText: raw, date: at.add(Duration(minutes: minute)).toIso8601String(),
        source: source, engine: 'REGEX', referenceNumber: ref,
      );

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    dir = await Directory.systemTemp.createTemp('arthatrack_test');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  tearDownAll(() async {
    await (await AppDatabase.instance.database).close();
    await dir.delete(recursive: true);
  });
  setUp(() async {
    final db = await AppDatabase.instance.database;
    await db.delete('transactions');
    await db.delete('deleted_transactions');
    account = (await AccountRepository().getOrCreateAccountByName('HDFC Bank')).id!;
  });

  test('two small payments by email are both kept', () async {
    await repo.insertTransaction(tx('EMAIL', 'a [mail:1]', ref: '700000000001'));
    expect(await repo.isDuplicate(tx('EMAIL', 'b [mail:2]', ref: '700000000002', minute: 5)), isFalse);
    expect(await repo.isDuplicate(tx('EMAIL', 'c [mail:3]', minute: 6)), isFalse);
  });

  test('same payment by SMS and email is added once, in either order', () async {
    await repo.insertTransaction(tx('SMS', 'sms one', ref: '700000000001'));
    expect(await repo.isDuplicate(tx('EMAIL', 'a [mail:1]', ref: '700000000001', minute: 1)), isTrue);
    expect(await repo.isDuplicate(tx('EMAIL', 'a [mail:1]', minute: 1)), isTrue);
    expect(await repo.isDuplicate(tx('EMAIL', 'b [mail:2]', ref: '700000000002', minute: 1)), isFalse);
    await repo.insertTransaction(tx('EMAIL', 'd [mail:4]', ref: '700000000004', amount: 70));
    expect(await repo.isDuplicate(tx('SMS', 'sms two', ref: '700000000004', amount: 70)), isTrue);
  });

  test('late email does not change a balance the bank already reported', () async {
    Future<double> balance() async => (await AccountRepository().getAccountById(account))!.balance;
    await repo.insertTransaction(tx('SMS',
        'Rs 600.00 debited from HDFC Bank A/c XX1234 on 02-01-27 to VPA shop@ybl. Avl Bal: Rs 5,000.00', minute: 60, amount: 600));
    await AccountRepository().updateBalance(account, 5000);
    final earlier = tx('EMAIL', 'a [mail:1]');
    final later = tx('EMAIL', 'b [mail:2]', minute: 90);
    expect(await repo.isCoveredByNewerBankBalance(earlier), isTrue);
    expect(await repo.isCoveredByNewerBankBalance(later), isFalse);
    await repo.insertTransaction(earlier, adjustBalance: false);
    expect(await balance(), 5000);
    await repo.insertTransaction(later);
    expect(await balance(), 4980);
  });
}
