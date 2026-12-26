import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../database/tables/accounts_table.dart';
import '../database/tables/transactions_table.dart';
import '../database/tables/deleted_transactions_table.dart';
import '../../core/constants/indian_banking_constants.dart';
import '../../services/parsing/engine_b_regex_parser.dart';
import '../models/transaction_model.dart';

class TransactionRepository {
  final AppDatabase _dbProvider;

  TransactionRepository({AppDatabase? dbProvider})
    : _dbProvider = dbProvider ?? AppDatabase.instance;

  /// Date of the newest transaction on an account, or null if it has none.
  Future<DateTime?> getLatestTransactionDate(int accountId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery(
      'SELECT MAX(${TransactionsTable.colDate}) AS latest FROM ${TransactionsTable.tableName} '
      'WHERE ${TransactionsTable.colAccountId} = ?',
      [accountId],
    );
    final v = rows.isEmpty ? null : rows.first['latest'] as String?;
    return v == null ? null : DateTime.tryParse(v);
  }

  Future<List<TransactionModel>> getAllTransactions() async {
    final db = await _dbProvider.database;
    final maps = await db.query(
      TransactionsTable.tableName,
      orderBy: '${TransactionsTable.colDate} DESC',
    );
    return maps.map((e) => TransactionModel.fromMap(e)).toList();
  }

  Future<List<TransactionModel>> getRecentTransactions({int limit = 20}) async {
    final db = await _dbProvider.database;
    final maps = await db.query(
      TransactionsTable.tableName,
      orderBy: '${TransactionsTable.colDate} DESC',
      limit: limit,
    );
    return maps.map((e) => TransactionModel.fromMap(e)).toList();
  }

  Future<bool> hasDuplicateRawText(String rawText) async {
    if (rawText.trim().isEmpty) return false;
    final db = await _dbProvider.database;
    final maps = await db.query(
      TransactionsTable.tableName,
      where: '${TransactionsTable.colRawText} = ?',
      whereArgs: [rawText.trim()],
      limit: 1,
    );
    return maps.isNotEmpty;
  }

  /// Returns all existing raw texts as an in-memory Set for ultra-fast fast-forwarding during bulk sync
  Future<Set<String>> getAllRawTextsSet() async {
    final db = await _dbProvider.database;
    final maps = await db.query(
      TransactionsTable.tableName,
      columns: [TransactionsTable.colRawText],
    );
    return maps
        .map((e) => (e[TransactionsTable.colRawText] as String? ?? '').trim())
        .where((s) => s.isNotEmpty)
        .toSet();
  }

  /// Returns all deleted raw texts as an in-memory Set so bulk sync never re-imports deleted transactions
  Future<Set<String>> getDeletedRawTextsSet() async {
    try {
      final db = await _dbProvider.database;
      final maps = await db.query(
        DeletedTransactionsTable.tableName,
        columns: [DeletedTransactionsTable.colRawText],
      );
      return maps
          .map((e) => (e[DeletedTransactionsTable.colRawText] as String? ?? '').trim())
          .where((s) => s.isNotEmpty)
          .toSet();
    } catch (_) {
      return {};
    }
  }

  /// Checks if a transaction has previously been deleted by the user
  Future<bool> isDeleted(TransactionModel tx) async {
    try {
      final db = await _dbProvider.database;

      // 1. Exact raw text match
      if (tx.rawText.trim().isNotEmpty) {
        final rawMatch = await db.query(
          DeletedTransactionsTable.tableName,
          where: '${DeletedTransactionsTable.colRawText} = ?',
          whereArgs: [tx.rawText.trim()],
          limit: 1,
        );
        if (rawMatch.isNotEmpty) return true;
      }

      // 1.5 Same message saved in another form before it was deleted
      final at = DateTime.tryParse(tx.date);
      if (at != null) {
        final near = await db.query(
          DeletedTransactionsTable.tableName,
          columns: [DeletedTransactionsTable.colRawText],
          where: '${DeletedTransactionsTable.colAmount} = ? '
              'AND ${DeletedTransactionsTable.colDate} >= ? AND ${DeletedTransactionsTable.colDate} <= ?',
          whereArgs: [
            tx.amount,
            at.subtract(_sameMessageWindow).toIso8601String(),
            at.add(_sameMessageWindow).toIso8601String(),
          ],
        );
        if (near.any((r) => isSameMessage((r[DeletedTransactionsTable.colRawText] as String?) ?? '', tx.rawText))) {
          return true;
        }
      }

      // 2. Reference Number Match (UPI Ref, RRN, Txn ID, UMRN)
      final ref = tx.referenceNumber?.trim();
      if (ref != null && ref.isNotEmpty) {
        final refMatch = await db.query(
          DeletedTransactionsTable.tableName,
          where: '${DeletedTransactionsTable.colReferenceNumber} = ?',
          whereArgs: [ref],
          limit: 1,
        );
        if (refMatch.isNotEmpty) return true;
      }

      // 3. Same-Day Merchant & Amount Deduplication against deleted items
      final datePrefix = tx.date.length >= 10 ? tx.date.substring(0, 10) : '';
      if (datePrefix.isNotEmpty &&
          tx.amount > 0.0 &&
          tx.merchant != 'Unknown' &&
          tx.merchant != 'Unknown Merchant') {
        final matches = await db.query(
          DeletedTransactionsTable.tableName,
          where: '''
            ${DeletedTransactionsTable.colAmount} = ?
            AND LOWER(${DeletedTransactionsTable.colMerchant}) = ?
            AND ${DeletedTransactionsTable.colDate} LIKE ?
          ''',
          whereArgs: [tx.amount, tx.merchant.trim().toLowerCase(), '$datePrefix%'],
        );
        // Two real payments of the same amount to the same merchant on one day are different
        // payments when each carries its own reference number.
        final newRef = tx.referenceNumber?.trim() ?? '';
        final blocked = matches.any((m) {
          final oldRef = (m[DeletedTransactionsTable.colReferenceNumber] as String?)?.trim() ?? '';
          return !(newRef.isNotEmpty && oldRef.isNotEmpty && newRef != oldRef);
        });
        if (blocked) return true;
      }

      return false;
    } catch (_) {
      return false;
    }
  }

  /// Phone clock vs network time, or a phone that was switched off, can shift the date of one SMS.
  static const Duration _sameMessageWindow = Duration(days: 2);

  static final RegExp _upiNumber = RegExp(r'(?<![A-Za-z0-9])(?!91[6-9]\d{9})\d[0-3]\d{10}(?![A-Za-z0-9@])');

  /// True when two raw texts are the same bank message, or two messages about one UPI payment.
  static bool isSameMessage(String a, String b) {
    String squash(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
    final x = squash(a);
    final y = squash(b);
    if (x.isEmpty || y.isEmpty) return false;
    if (x == y) return true;
    final shorter = x.length < y.length ? x : y;
    final longer = x.length < y.length ? y : x;
    if (shorter.length >= 30 && longer.contains(shorter)) return true;
    // Different reference numbers: two payments, whatever else the texts share
    String? refOf(String s) => IndianBankingConstants.referenceNumberRegex.firstMatch(s)?.group(1);
    final refA = refOf(a);
    final refB = refOf(b);
    if (refA != null && refB != null && refA != refB) return false;
    // 12-digit UPI numbers (helpline mobile numbers starting 91 are excluded)
    Set<String> numbers(String s) => _upiNumber.allMatches(s).map((m) => m[0]!).toSet();
    return numbers(a).intersection(numbers(b)).isNotEmpty;
  }

  /// One queue for every importer. Live SMS, inbox sync and Gmail can run at the same moment;
  /// without it two of them can both check first and then both save the same payment.
  static Future<void> _importQueue = Future.value();

  Future<T> _queued<T>(Future<T> Function() action) {
    final run = _importQueue.then((_) => action());
    _importQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Saves an imported transaction unless it is already there. Returns null for a duplicate.
  Future<int?> insertIfNew(TransactionModel tx) => _queued(() async {
    if (await isDuplicate(tx)) return null;
    final covered = tx.source.toUpperCase() == 'EMAIL' && await isCoveredByNewerBankBalance(tx);
    return insertTransaction(tx, adjustBalance: !covered);
  });

  /// Comprehensive deduplication across multiple SMS and push notifications:
  /// 1. Exact raw text match
  /// 2. Reference number match (UPI Ref / RRN / Txn ID)
  /// 3. Fuzzy time-window match (+/- 15 mins with same amount and type)
  Future<bool> isDuplicate(TransactionModel tx) async {
    // 0. Blacklist Check: If previously deleted by user, treat as duplicate (never re-import)
    if (await isDeleted(tx)) return true;

    final db = await _dbProvider.database;

    // 1. Exact raw text match
    if (tx.rawText.trim().isNotEmpty) {
      final rawMatch = await db.query(
        TransactionsTable.tableName,
        where: '${TransactionsTable.colRawText} = ?',
        whereArgs: [tx.rawText.trim()],
        limit: 1,
      );
      if (rawMatch.isNotEmpty) return true;
    }

    // 1.5 Same message in another form: extra spaces, the sender/body/body text saved by
    // builds up to 21, or two bank messages that quote the same 12-digit UPI number.
    final at = DateTime.tryParse(tx.date);
    if (at != null && tx.rawText.trim().isNotEmpty) {
      final near = await db.query(
        TransactionsTable.tableName,
        columns: [TransactionsTable.colRawText],
        where:
            '''
          ${TransactionsTable.colAmount} = ? AND ${TransactionsTable.colType} = ?
          AND ${TransactionsTable.colDate} >= ? AND ${TransactionsTable.colDate} <= ?
        ''',
        whereArgs: [
          tx.amount,
          tx.type,
          at.subtract(_sameMessageWindow).toIso8601String(),
          at.add(_sameMessageWindow).toIso8601String(),
        ],
      );
      if (near.any((r) => isSameMessage((r[TransactionsTable.colRawText] as String?) ?? '', tx.rawText))) {
        return true;
      }
    }

    // 2. Reference Number Match (UPI Ref, RRN, Txn ID, UMRN)
    final ref = tx.referenceNumber?.trim();
    if (ref != null && ref.isNotEmpty) {
      final refMatch = await db.query(
        TransactionsTable.tableName,
        where:
            '${TransactionsTable.colReferenceNumber} = ? AND ${TransactionsTable.colType} = ?',
        whereArgs: [ref, tx.type],
        limit: 1,
      );
      if (refMatch.isNotEmpty) return true;
    }

    // 3. NACH & ACH Duplicate Deduplication:
    // Banks (like Axis Bank) send TWO separate SMS for the same SIP/Mandate:
    // 1) "Debit INR 1000.00 ... ACH-DR-GROWW ..."
    // 2) "NACH debit towards GROWW ... with UMRN ... has been successfully processed in A/c no. XX6535 today"
    final rawLower = tx.rawText.toLowerCase();
    final isMandateTxn =
        rawLower.contains('nach') ||
        rawLower.contains('ach-dr') ||
        rawLower.contains('umrn') ||
        rawLower.contains('mandate');

    final txDateTime = DateTime.tryParse(tx.date);
    final datePrefix = tx.date.length >= 10 ? tx.date.substring(0, 10) : '';

    if (isMandateTxn && tx.amount > 0.0 && datePrefix.isNotEmpty) {
      final rows = await db.query(
        TransactionsTable.tableName,
        columns: [TransactionsTable.colRawText],
        where:
            '''
          ${TransactionsTable.colAccountId} = ?
          AND ${TransactionsTable.colAmount} = ?
          AND ${TransactionsTable.colDate} LIKE ?
          AND (
            LOWER(${TransactionsTable.colRawText}) LIKE '%nach%'
            OR LOWER(${TransactionsTable.colRawText}) LIKE '%ach-dr%'
            OR LOWER(${TransactionsTable.colRawText}) LIKE '%umrn%'
            OR LOWER(${TransactionsTable.colRawText}) LIKE '%mandate%'
          )
        ''',
        whereArgs: [tx.accountId, tx.amount, '$datePrefix%'],
      );
      // One SIP produces an ACH-DR SMS AND a NACH SMS. Only treat the new message as a duplicate
      // when an unmatched message of the OTHER kind exists; two separate SIPs of the same amount
      // on one day must both be kept.
      bool isAchStyle(String t) {
        final l = t.toLowerCase();
        return l.contains('ach-dr') && !l.contains('nach') && !l.contains('umrn');
      }

      final incomingAch = isAchStyle(tx.rawText);
      var same = 0;
      var other = 0;
      for (final row in rows) {
        final ach = isAchStyle((row[TransactionsTable.colRawText] as String?) ?? '');
        if (ach == incomingAch) {
          same++;
        } else {
          other++;
        }
      }
      if (other > same) return true;
    }

    // Rules 4 and 5 are only for the same event reported through two different channels
    // (manual or email entry vs bank SMS). Two SMS with the same amount are two payments.
    // Likewise two bank emails are two payments. Emails imported by old builds carry no
    // [mail:id] tag, so those can still be the same email and are kept in the comparison.
    final source = tx.source.toUpperCase();
    final channelClause = source == 'MANUAL'
        ? ''
        : source == 'EMAIL'
        ? "AND (UPPER(${TransactionsTable.colSource}) != 'EMAIL' OR ${TransactionsTable.colRawText} NOT LIKE '%[mail:%')"
        : "AND UPPER(${TransactionsTable.colSource}) IN ('MANUAL', 'EMAIL')";

    // Two different bank reference numbers always mean two different payments.
    final hasRef = ref != null && ref.isNotEmpty;
    final refClause = hasRef
        ? "AND (${TransactionsTable.colReferenceNumber} IS NULL OR TRIM(${TransactionsTable.colReferenceNumber}) = '' "
              "OR ${TransactionsTable.colReferenceNumber} = ?)"
        : '';

    // 4. Same-Day Merchant & Amount Deduplication:
    // If a transaction with the same amount, type, and merchant already exists on the same calendar day
    // (prevents duplicate entries from SMS vs Notification or parallel sync runs)
    if (txDateTime != null && tx.amount > 0.0) {
      if (datePrefix.isNotEmpty &&
          tx.merchant != 'Unknown' &&
          tx.merchant != 'Unknown Merchant') {
        final sameDayMatch = await db.query(
          TransactionsTable.tableName,
          where:
              '''
            ${TransactionsTable.colAmount} = ? 
            AND ${TransactionsTable.colType} = ? 
            AND LOWER(${TransactionsTable.colMerchant}) = ?
            AND ${TransactionsTable.colDate} LIKE ?
            $channelClause
            $refClause
          ''',
          whereArgs: [
            tx.amount,
            tx.type,
            tx.merchant.trim().toLowerCase(),
            '$datePrefix%',
            if (hasRef) ref,
          ],
          limit: 1,
        );
        if (sameDayMatch.isNotEmpty) return true;
      }

      // 5. Time Window Fuzzy Match (Same Amount, Same Type, within +/- 30 minutes)
      final startWindow = txDateTime
          .subtract(const Duration(minutes: 30))
          .toIso8601String();
      final endWindow = txDateTime
          .add(const Duration(minutes: 30))
          .toIso8601String();

      final fuzzyMatch = await db.query(
        TransactionsTable.tableName,
        where:
            '''
          ${TransactionsTable.colAmount} = ? 
          AND ${TransactionsTable.colType} = ? 
          AND ${TransactionsTable.colDate} >= ? 
          AND ${TransactionsTable.colDate} <= ?
          $channelClause
          $refClause
        ''',
        whereArgs: [tx.amount, tx.type, startWindow, endWindow, if (hasRef) ref],
        limit: 1,
      );
      if (fuzzyMatch.isNotEmpty) return true;
    }

    return false;
  }

  /// True when a bank SMS newer than [tx] already told us the account balance.
  /// That balance includes [tx], so importing it late must not change the balance again.
  /// [orSame] also counts a balance quoted at the very same time (the message itself).
  Future<bool> isCoveredByNewerBankBalance(TransactionModel tx, {bool orSame = false}) async {
    final db = await _dbProvider.database;
    final rows = await db.query(
      TransactionsTable.tableName,
      columns: [TransactionsTable.colRawText],
      where:
          '''
        ${TransactionsTable.colAccountId} = ?
        AND ${TransactionsTable.colDate} ${orSame ? '>=' : '>'} ?
        AND UPPER(${TransactionsTable.colSource}) IN ('SMS', 'NOTIFICATION')
      ''',
      whereArgs: [tx.accountId, tx.date],
      orderBy: '${TransactionsTable.colDate} DESC',
      limit: 50,
    );
    return rows.any((r) {
      final raw = (r[TransactionsTable.colRawText] as String?) ?? '';
      return (EngineBRegexParser.parse(raw)?.updatedBalance ?? 0) > 0;
    });
  }

  /// Inserts transaction and atomically updates the linked account balance.
  /// Pass [adjustBalance] false when the account balance already includes it.
  Future<int> insertTransaction(
    TransactionModel transaction, {
    bool adjustBalance = true,
  }) async {
    final db = await _dbProvider.database;

    return await db.transaction((txn) async {
      final id = await txn.insert(
        TransactionsTable.tableName,
        transaction.toMap()..remove('id'),
      );

      // Adjust account balance ONLY if this is a settled SUCCESS transaction
      // Failed payments or temporary pending holds DO NOT alter account balance!
      if (adjustBalance && !transaction.isFailed && !transaction.isPendingHold) {
        // If EXPENSE -> decrease balance
        // If INCOME or REFUND -> increase balance
        final delta = transaction.isExpense
            ? -transaction.amount
            : transaction.amount;

        await txn.rawUpdate(
          '''
          UPDATE ${AccountsTable.tableName}
          SET ${AccountsTable.colBalance} = ${AccountsTable.colBalance} + ?,
              ${AccountsTable.colUpdatedAt} = ?
          WHERE ${AccountsTable.colId} = ?
        ''',
          [delta, DateTime.now().toIso8601String(), transaction.accountId],
        );
      }

      return id;
    }).then((id) async {
      try {
        await markSelfTransfers(sinceDays: 2);
      } catch (_) {}
      return id;
    });
  }

  /// Deletes transaction and reverts the balance change
  Future<int> deleteTransaction(int id) async {
    final db = await _dbProvider.database;

    return await db.transaction((txn) async {
      final maps = await txn.query(
        TransactionsTable.tableName,
        where: '${TransactionsTable.colId} = ?',
        whereArgs: [id],
      );

      if (maps.isEmpty) return 0;
      final tx = TransactionModel.fromMap(maps.first);

      // 1. Record in deleted_transactions blacklist so it is NEVER re-imported from SMS or notification
      try {
        await txn.insert(
          DeletedTransactionsTable.tableName,
          {
            DeletedTransactionsTable.colRawText: tx.rawText.trim(),
            DeletedTransactionsTable.colRawTextHash: tx.rawText.trim().hashCode.toString(),
            DeletedTransactionsTable.colReferenceNumber: tx.referenceNumber?.trim(),
            DeletedTransactionsTable.colMerchant: tx.merchant.trim().toLowerCase(),
            DeletedTransactionsTable.colAmount: tx.amount,
            DeletedTransactionsTable.colDate: tx.date,
            DeletedTransactionsTable.colDeletedAt: DateTime.now().toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      } catch (_) {}

      // 2. Reverse adjustment only if it was a settled SUCCESS transaction
      if (!tx.isFailed && !tx.isPendingHold) {
        final revertDelta = tx.isExpense ? tx.amount : -tx.amount;
        await txn.rawUpdate(
          '''
          UPDATE ${AccountsTable.tableName}
          SET ${AccountsTable.colBalance} = ${AccountsTable.colBalance} + ?,
              ${AccountsTable.colUpdatedAt} = ?
          WHERE ${AccountsTable.colId} = ?
        ''',
          [revertDelta, DateTime.now().toIso8601String(), tx.accountId],
        );
      }

      // 3. Delete from Transactions table
      return await txn.delete(
        TransactionsTable.tableName,
        where: '${TransactionsTable.colId} = ?',
        whereArgs: [id],
      );
    });
  }

  /// Updates transaction details (merchant, category, account, type, paymentSource)
  /// and adjusts account balances if the account or type was changed
  Future<int> updateTransaction(
    TransactionModel updatedTx, {
    int? previousAccountId,
    String? previousType,
  }) async {
    final db = await _dbProvider.database;

    return await db.transaction((txn) async {
      final existingRows = await txn.query(
        TransactionsTable.tableName,
        where: '${TransactionsTable.colId} = ?',
        whereArgs: [updatedTx.id],
      );

      if (existingRows.isNotEmpty) {
        final existing = TransactionModel.fromMap(existingRows.first);
        final oldAccId = previousAccountId ?? existing.accountId;
        final oldType = previousType ?? existing.type;
        final oldIsExpense = oldType.toUpperCase() == 'EXPENSE';
        final newIsExpense = updatedTx.isExpense;

        final amountChanged =
            (existing.amount - updatedTx.amount).abs() > 0.001;
        if (oldAccId != updatedTx.accountId ||
            oldIsExpense != newIsExpense ||
            amountChanged) {
          // Revert old transaction effect on old account
          final revertDelta = oldIsExpense ? existing.amount : -existing.amount;
          await txn.rawUpdate(
            '''
            UPDATE ${AccountsTable.tableName}
            SET ${AccountsTable.colBalance} = ${AccountsTable.colBalance} + ?,
                ${AccountsTable.colUpdatedAt} = ?
            WHERE ${AccountsTable.colId} = ?
          ''',
            [revertDelta, DateTime.now().toIso8601String(), oldAccId],
          );

          // Apply new transaction effect on new account
          final newDelta = newIsExpense ? -updatedTx.amount : updatedTx.amount;
          await txn.rawUpdate(
            '''
            UPDATE ${AccountsTable.tableName}
            SET ${AccountsTable.colBalance} = ${AccountsTable.colBalance} + ?,
                ${AccountsTable.colUpdatedAt} = ?
            WHERE ${AccountsTable.colId} = ?
          ''',
            [newDelta, DateTime.now().toIso8601String(), updatedTx.accountId],
          );
        }
      }

      return await txn.update(
        TransactionsTable.tableName,
        updatedTx.toMap(),
        where: '${TransactionsTable.colId} = ?',
        whereArgs: [updatedTx.id],
      );
    });
  }

  /// Returns total expenses for the given month
  Future<double> getTotalMonthlyExpenses({DateTime? forMonth}) async {
    final targetMonth = forMonth ?? DateTime.now();
    final start = DateTime(
      targetMonth.year,
      targetMonth.month,
      1,
    ).toIso8601String();
    final end = DateTime(
      targetMonth.year,
      targetMonth.month + 1,
      1,
    ).toIso8601String();

    final db = await _dbProvider.database;
    final result = await db.rawQuery(
      '''
      SELECT SUM(${TransactionsTable.colAmount}) as total
      FROM ${TransactionsTable.tableName}
      WHERE UPPER(${TransactionsTable.colType}) = 'EXPENSE'
        AND (${TransactionsTable.colStatus} IS NULL OR UPPER(${TransactionsTable.colStatus}) != 'FAILED')
        AND LOWER(${TransactionsTable.colCategory}) != 'self transfer'
        AND ${TransactionsTable.colDate} >= ?
        AND ${TransactionsTable.colDate} < ?
    ''',
      [start, end],
    );

    final total = result.first['total'] as num?;
    return total?.toDouble() ?? 0.0;
  }

  /// Returns total income for the given month (includes refunds and excludes failed)
  Future<double> getTotalMonthlyIncome({DateTime? forMonth}) async {
    final targetMonth = forMonth ?? DateTime.now();
    final start = DateTime(
      targetMonth.year,
      targetMonth.month,
      1,
    ).toIso8601String();
    final end = DateTime(
      targetMonth.year,
      targetMonth.month + 1,
      1,
    ).toIso8601String();

    final db = await _dbProvider.database;
    final result = await db.rawQuery(
      '''
      SELECT SUM(${TransactionsTable.colAmount}) as total
      FROM ${TransactionsTable.tableName}
      WHERE UPPER(${TransactionsTable.colType}) IN ('INCOME', 'REFUND')
        AND (${TransactionsTable.colStatus} IS NULL OR UPPER(${TransactionsTable.colStatus}) != 'FAILED')
        AND LOWER(${TransactionsTable.colCategory}) != 'self transfer'
        AND ${TransactionsTable.colDate} >= ?
        AND ${TransactionsTable.colDate} < ?
    ''',
      [start, end],
    );

    final total = result.first['total'] as num?;
    return total?.toDouble() ?? 0.0;
  }

  /// Returns category breakdown map { 'Food': 4500.0, 'Travel': 1200.0 } for a given month
  Future<Map<String, double>> getCategoryExpenses({DateTime? forMonth}) async {
    final targetMonth = forMonth ?? DateTime.now();
    final start = DateTime(
      targetMonth.year,
      targetMonth.month,
      1,
    ).toIso8601String();
    final end = DateTime(
      targetMonth.year,
      targetMonth.month + 1,
      1,
    ).toIso8601String();

    final db = await _dbProvider.database;
    final result = await db.rawQuery(
      '''
      SELECT ${TransactionsTable.colCategory} as category,
             SUM(${TransactionsTable.colAmount}) as total
      FROM ${TransactionsTable.tableName}
      WHERE UPPER(${TransactionsTable.colType}) = 'EXPENSE'
        AND (${TransactionsTable.colStatus} IS NULL OR UPPER(${TransactionsTable.colStatus}) != 'FAILED')
        AND LOWER(${TransactionsTable.colCategory}) != 'self transfer'
        AND ${TransactionsTable.colDate} >= ?
        AND ${TransactionsTable.colDate} < ?
      GROUP BY ${TransactionsTable.colCategory}
      ORDER BY total DESC
    ''',
      [start, end],
    );

    final breakdown = <String, double>{};
    for (final row in result) {
      final cat = row['category'] as String;
      final total = (row['total'] as num).toDouble();
      breakdown[cat] = total;
    }
    return breakdown;
  }

  /// Looks up user's previously chosen category for this merchant/payee (Memory Learning)
  Future<String?> getCategoryForMerchant(String merchant) async {
    final trimmed = merchant.trim();
    if (trimmed.isEmpty ||
        trimmed == 'Unknown' ||
        trimmed == 'Unknown Merchant')
      return null;

    final db = await _dbProvider.database;
    final maps = await db.query(
      TransactionsTable.tableName,
      columns: [TransactionsTable.colCategory],
      where:
          'LOWER(${TransactionsTable.colMerchant}) = ? AND ${TransactionsTable.colCategory} != ?',
      whereArgs: [trimmed.toLowerCase(), 'Other'],
      orderBy: '${TransactionsTable.colDate} DESC',
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return maps.first[TransactionsTable.colCategory] as String?;
    }
    return null;
  }

  /// Bulk updates category for multiple transactions in an atomic SQLite transaction
  Future<int> bulkUpdateCategory(
    List<int> transactionIds,
    String newCategory,
  ) async {
    if (transactionIds.isEmpty) return 0;
    final db = await _dbProvider.database;
    return await db.transaction((txn) async {
      final placeholders = List.filled(transactionIds.length, '?').join(',');
      return await txn.rawUpdate(
        '''
        UPDATE ${TransactionsTable.tableName}
        SET ${TransactionsTable.colCategory} = ?
        WHERE ${TransactionsTable.colId} IN ($placeholders)
      ''',
        [newCategory, ...transactionIds],
      );
    });
  }

  /// Scans database and cleans up duplicate NACH/ACH transactions or identical raw messages
  Future<int> cleanupDuplicateTransactions() => _queued(_cleanupDuplicates);

  /// Removes second copies of one bank message left by older builds. The first copy stays (with
  /// the user's category if either copy has one). Copies are not blacklisted: that would also
  /// block other real payments to the same shop on that day.
  Future<int> _removeRepeatedMessages() async {
    final db = await _dbProvider.database;
    final groups = <String, List<TransactionModel>>{};
    for (final t in await getAllTransactions()) {
      if (t.id == null || t.source.toUpperCase() == 'MANUAL' || t.rawText.trim().isEmpty) continue;
      groups.putIfAbsent('${t.type}|${t.amount.toStringAsFixed(2)}', () => []).add(t);
    }

    var removed = 0;
    for (final g in groups.values.where((g) => g.length > 1)) {
      g.sort((a, b) => a.id!.compareTo(b.id!));
      final kept = <TransactionModel>[];
      for (final t in g) {
        final date = DateTime.tryParse(t.date);
        final i = kept.indexWhere((k) {
          final kd = DateTime.tryParse(k.date);
          return date != null &&
              kd != null &&
              date.difference(kd).abs() <= _sameMessageWindow &&
              isSameMessage(k.rawText, t.rawText);
        });
        if (i < 0) {
          kept.add(t);
          continue;
        }
        final first = kept[i];
        // A balance reported by the bank in or after this message is already right
        final covered = await isCoveredByNewerBankBalance(t, orSame: true);
        final useOtherCategory = first.category == 'Other' && t.category != 'Other';
        final cleaned = first.copyWith(
          rawText: t.rawText.length < first.rawText.length ? t.rawText : first.rawText,
          category: useOtherCategory ? t.category : first.category,
        );
        await db.transaction((txn) async {
          await txn.update(
            TransactionsTable.tableName,
            {
              TransactionsTable.colRawText: cleaned.rawText,
              TransactionsTable.colCategory: cleaned.category,
            },
            where: '${TransactionsTable.colId} = ?',
            whereArgs: [first.id],
          );
          await txn.delete(
            TransactionsTable.tableName,
            where: '${TransactionsTable.colId} = ?',
            whereArgs: [t.id],
          );
          if (!covered && !t.isFailed && !t.isPendingHold) {
            await txn.rawUpdate(
              'UPDATE ${AccountsTable.tableName} SET ${AccountsTable.colBalance} = ${AccountsTable.colBalance} + ? '
              'WHERE ${AccountsTable.colId} = ?',
              [t.isExpense ? t.amount : -t.amount, t.accountId],
            );
          }
        });
        kept[i] = cleaned;
        removed++;
      }
    }
    return removed;
  }

  Future<int> _cleanupDuplicates() async {
    final db = await _dbProvider.database;
    final repeated = await _removeRepeatedMessages();
    final all = await getAllTransactions();
    final toDeleteIds = <int>{};

    // 1. Clean up duplicate NACH vs ACH records (prefer NACH with merchant and UMRN over premature ACH-DR).
    // Count-based, so two separate SIPs of the same amount on one day are both kept.
    bool isNachText(String t) => t.contains('NACH debit') || t.contains('UMRN');
    final groups = <String, List<TransactionModel>>{};
    for (final t in all) {
      if (t.id == null) continue;
      final nach = isNachText(t.rawText);
      final ach = t.rawText.contains('ACH-DR') && !nach;
      if (!nach && !ach) continue;
      final d = t.date.length >= 10 ? t.date.substring(0, 10) : '';
      if (d.isEmpty) continue;
      groups.putIfAbsent('${t.accountId}|${t.amount.toStringAsFixed(2)}|$d', () => []).add(t);
    }
    for (final g in groups.values) {
      final achs = g.where((t) => !isNachText(t.rawText)).toList();
      final nachCount = g.length - achs.length;
      final removeCount = achs.length < nachCount ? achs.length : nachCount;
      for (var i = 0; i < removeCount; i++) {
        toDeleteIds.add(achs[i].id!);
      }
    }

    if (toDeleteIds.isNotEmpty) {
      for (final id in toDeleteIds) {
        final match = all.firstWhere((e) => e.id == id, orElse: () => all.first);
        if (match.id == id) {
          try {
            await db.insert(
              DeletedTransactionsTable.tableName,
              {
                DeletedTransactionsTable.colRawText: match.rawText.trim(),
                DeletedTransactionsTable.colRawTextHash: match.rawText.trim().hashCode.toString(),
                DeletedTransactionsTable.colReferenceNumber: match.referenceNumber?.trim(),
                DeletedTransactionsTable.colMerchant: match.merchant.trim().toLowerCase(),
                DeletedTransactionsTable.colAmount: match.amount,
                DeletedTransactionsTable.colDate: match.date,
                DeletedTransactionsTable.colDeletedAt: DateTime.now().toIso8601String(),
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          } catch (_) {}
        }
      }
      final placeholders = List.filled(toDeleteIds.length, '?').join(',');
      await db.delete(
        TransactionsTable.tableName,
        where: '${TransactionsTable.colId} IN ($placeholders)',
        whereArgs: toDeleteIds.toList(),
      );
    }

    // 2. Heal misclassified Salary / Corporate Payroll entries that got marked as Transfer
    try {
      await db.rawUpdate('''
        UPDATE ${TransactionsTable.tableName}
        SET ${TransactionsTable.colCategory} = 'Salary',
            ${TransactionsTable.colMerchant} = 'UNIHEIG (Salary)'
        WHERE (LOWER(${TransactionsTable.colRawText}) LIKE '%uniheig%' 
               OR LOWER(${TransactionsTable.colRawText}) LIKE '%/cdp/%'
               OR ${TransactionsTable.colAmount} = 50367.0)
          AND UPPER(${TransactionsTable.colType}) = 'INCOME'
          AND LOWER(${TransactionsTable.colCategory}) = 'transfer'
      ''');

      // 3. Heal other incoming bank credits that got wrongly categorized as Transfer
      await db.rawUpdate('''
        UPDATE ${TransactionsTable.tableName}
        SET ${TransactionsTable.colCategory} = 'Income'
        WHERE ${TransactionsTable.colMerchant} = 'Bank Credit'
          AND UPPER(${TransactionsTable.colType}) = 'INCOME'
          AND LOWER(${TransactionsTable.colCategory}) = 'transfer'
      ''');
    } catch (_) {}

    try {
      await markSelfTransfers();
    } catch (_) {}

    return repeated + toDeleteIds.length;
  }

  /// Finds money moved between the user's OWN accounts (same amount leaves one account and
  /// arrives in another within 10 minutes) and labels both sides 'Self Transfer', so they are
  /// not counted as income or spending. Returns how many rows were marked.
  Future<int> markSelfTransfers({int sinceDays = 400}) async {
    final db = await _dbProvider.database;
    final since = DateTime.now().subtract(Duration(days: sinceDays)).toIso8601String();
    final rows = await db.query(
      TransactionsTable.tableName,
      where: '''
        UPPER(${TransactionsTable.colType}) IN ('EXPENSE', 'INCOME')
        AND (${TransactionsTable.colStatus} IS NULL OR UPPER(${TransactionsTable.colStatus}) != 'FAILED')
        AND LOWER(${TransactionsTable.colCategory}) NOT IN ('self transfer', 'salary')
        AND ${TransactionsTable.colDate} >= ?
      ''',
      whereArgs: [since],
    );
    final txs = rows.map((e) => TransactionModel.fromMap(e)).toList();

    final incomesByAmount = <int, List<TransactionModel>>{};
    for (final t in txs) {
      if (t.id != null && t.type.toUpperCase() == 'INCOME') {
        incomesByAmount.putIfAbsent((t.amount * 100).round(), () => []).add(t);
      }
    }

    final used = <int>{};
    final toMark = <int>{};
    for (final e in txs) {
      if (e.id == null || !e.isExpense) continue;
      final ed = DateTime.tryParse(e.date);
      if (ed == null) continue;
      final candidates = incomesByAmount[(e.amount * 100).round()];
      if (candidates == null) continue;
      for (final i in candidates) {
        if (used.contains(i.id) || i.accountId == e.accountId) continue;
        final idt = DateTime.tryParse(i.date);
        if (idt == null) continue;
        if (ed.difference(idt).abs() > const Duration(minutes: 10)) continue;
        used.add(i.id!);
        toMark..add(e.id!)..add(i.id!);
        break;
      }
    }
    if (toMark.isEmpty) return 0;

    final placeholders = List.filled(toMark.length, '?').join(',');
    await db.rawUpdate(
      "UPDATE ${TransactionsTable.tableName} SET ${TransactionsTable.colCategory} = 'Self Transfer' "
      'WHERE ${TransactionsTable.colId} IN ($placeholders)',
      toMark.toList(),
    );
    return toMark.length;
  }
}
