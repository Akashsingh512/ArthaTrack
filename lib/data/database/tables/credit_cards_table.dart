class CreditCardsTable {
  static const String tableName = 'credit_cards';

  static const String colId = 'id';
  static const String colName = 'name';
  static const String colLast4 = 'last4';
  static const String colCreditLimit = 'credit_limit';
  static const String colStatementDay = 'statement_day'; // 1-31
  static const String colDueDay = 'due_day'; // 1-31
  static const String colAccountId = 'account_id'; // optional link to accounts.id
  static const String colUsedOverride = 'used_override'; // manual outstanding, nullable
  static const String colPointsBalance = 'points_balance';
  static const String colPointValue = 'point_value'; // rupees per point
  static const String colBestFor = 'best_for';
  static const String colLoungeAccess = 'lounge_access'; // NONE, DOMESTIC, INTERNATIONAL, BOTH
  static const String colLoungeVisitsLeft = 'lounge_visits_left';
  static const String colNotes = 'notes';
  static const String colUpdatedAt = 'updated_at';

  static const String createTableQuery = '''
    CREATE TABLE $tableName (
      $colId INTEGER PRIMARY KEY AUTOINCREMENT,
      $colName TEXT NOT NULL,
      $colLast4 TEXT,
      $colCreditLimit REAL NOT NULL DEFAULT 0.0,
      $colStatementDay INTEGER,
      $colDueDay INTEGER,
      $colAccountId INTEGER,
      $colUsedOverride REAL,
      $colPointsBalance REAL NOT NULL DEFAULT 0.0,
      $colPointValue REAL NOT NULL DEFAULT 0.25,
      $colBestFor TEXT,
      $colLoungeAccess TEXT NOT NULL DEFAULT 'NONE',
      $colLoungeVisitsLeft INTEGER,
      $colNotes TEXT,
      $colUpdatedAt TEXT NOT NULL
    )
  ''';
}
