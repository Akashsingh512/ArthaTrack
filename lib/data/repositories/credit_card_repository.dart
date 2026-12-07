import '../database/app_database.dart';
import '../database/tables/accounts_table.dart';
import '../database/tables/credit_cards_table.dart';
import '../database/tables/transactions_table.dart';
import '../models/credit_card_model.dart';

class CreditCardRepository {
  final AppDatabase _dbProvider;

  CreditCardRepository({AppDatabase? dbProvider})
      : _dbProvider = dbProvider ?? AppDatabase.instance;

  Future<List<CreditCardModel>> getAll() async {
    final db = await _dbProvider.database;
    final rows = await db.query(CreditCardsTable.tableName, orderBy: '${CreditCardsTable.colId} ASC');
    return rows.map(CreditCardModel.fromMap).toList();
  }

  Future<int> insert(CreditCardModel card) async {
    final db = await _dbProvider.database;
    return db.insert(CreditCardsTable.tableName, card.toMap()..remove('id'));
  }

  Future<void> update(CreditCardModel card) async {
    final db = await _dbProvider.database;
    await db.update(
      CreditCardsTable.tableName,
      card.toMap(),
      where: '${CreditCardsTable.colId} = ?',
      whereArgs: [card.id],
    );
  }

  Future<void> delete(int id) async {
    final db = await _dbProvider.database;
    await db.delete(CreditCardsTable.tableName, where: '${CreditCardsTable.colId} = ?', whereArgs: [id]);
  }

  /// Cards with their computed "used" amount.
  ///
  /// Used = manual override if the user set one; otherwise, for a linked card
  /// account, the outstanding dues (negative balance); otherwise spend since
  /// the last statement date (expenses minus refunds/credits, never below 0).
  Future<List<CreditCardSummary>> getSummaries() async {
    final db = await _dbProvider.database;
    final cards = await getAll();
    final result = <CreditCardSummary>[];

    for (final card in cards) {
      if (card.usedOverride != null) {
        result.add(CreditCardSummary(card: card, used: card.usedOverride!, usedIsManual: true));
        continue;
      }
      double used = 0.0;
      final accId = card.accountId;
      if (accId != null) {
        final acc = await db.query(
          AccountsTable.tableName,
          columns: [AccountsTable.colBalance],
          where: '${AccountsTable.colId} = ?',
          whereArgs: [accId],
          limit: 1,
        );
        final balance = acc.isNotEmpty ? (acc.first[AccountsTable.colBalance] as num).toDouble() : 0.0;
        if (balance < 0) {
          used = balance.abs();
        } else {
          final since = card.lastStatementDate() ?? DateTime(DateTime.now().year, DateTime.now().month, 1);
          final rows = await db.rawQuery('''
            SELECT
              COALESCE(SUM(CASE WHEN ${TransactionsTable.colType} = 'EXPENSE' THEN ${TransactionsTable.colAmount} ELSE 0 END), 0) AS spent,
              COALESCE(SUM(CASE WHEN ${TransactionsTable.colType} = 'INCOME' THEN ${TransactionsTable.colAmount} ELSE 0 END), 0) AS credited
            FROM ${TransactionsTable.tableName}
            WHERE ${TransactionsTable.colAccountId} = ?
              AND ${TransactionsTable.colStatus} = 'SUCCESS'
              AND ${TransactionsTable.colDate} >= ?
          ''', [accId, since.toIso8601String()]);
          final spent = (rows.first['spent'] as num).toDouble();
          final credited = (rows.first['credited'] as num).toDouble();
          used = (spent - credited) < 0 ? 0.0 : (spent - credited);
        }
      }
      result.add(CreditCardSummary(card: card, used: used, usedIsManual: false));
    }
    return result;
  }
}
