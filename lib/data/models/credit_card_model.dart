class CreditCardModel {
  final int? id;
  final String name;
  final String? last4;
  final double creditLimit;
  final int? statementDay;
  final int? dueDay;
  final int? accountId;
  final double? usedOverride;
  final double pointsBalance;
  final double pointValue;
  final String? bestFor;
  final String loungeAccess; // NONE, DOMESTIC, INTERNATIONAL, BOTH
  final int? loungeVisitsLeft;
  final String? notes;
  final String updatedAt;
  final String? dueSource; // 'SMS' or 'MANUAL'
  final double? totalDue;
  final double? minDue;
  final String? dueDetectedAt;
  final String? factsSource; // 'AI' or 'MANUAL'

  const CreditCardModel({
    this.id,
    required this.name,
    this.last4,
    this.creditLimit = 0.0,
    this.statementDay,
    this.dueDay,
    this.accountId,
    this.usedOverride,
    this.pointsBalance = 0.0,
    this.pointValue = 0.25,
    this.bestFor,
    this.loungeAccess = 'NONE',
    this.loungeVisitsLeft,
    this.notes,
    required this.updatedAt,
    this.dueSource,
    this.totalDue,
    this.minDue,
    this.dueDetectedAt,
    this.factsSource,
  });

  bool get hasLounge => loungeAccess != 'NONE';

  /// Rupee value of the points currently held.
  double get pointsWorth => pointsBalance * pointValue;

  String get loungeLabel {
    switch (loungeAccess) {
      case 'DOMESTIC':
        return 'Domestic lounge';
      case 'INTERNATIONAL':
        return 'International lounge';
      case 'BOTH':
        return 'Domestic + International lounge';
      default:
        return 'No lounge access';
    }
  }

  /// Next due date on or after [from], clamped to the month length.
  DateTime? nextDueDate({DateTime? from}) {
    final d = dueDay;
    if (d == null) return null;
    final now = from ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thisMonth = _clamped(today.year, today.month, d);
    if (!thisMonth.isBefore(today)) return thisMonth;
    return _clamped(today.year, today.month + 1, d);
  }

  /// Most recent statement date on or before [from].
  DateTime? lastStatementDate({DateTime? from}) {
    final d = statementDay;
    if (d == null) return null;
    final now = from ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thisMonth = _clamped(today.year, today.month, d);
    if (!thisMonth.isAfter(today)) return thisMonth;
    return _clamped(today.year, today.month - 1, d);
  }

  static DateTime _clamped(int year, int month, int day) {
    // DateTime normalises month overflow/underflow (month 13 -> Jan next year).
    final first = DateTime(year, month, 1);
    final lastDay = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, day > lastDay ? lastDay : day);
  }

  CreditCardModel copyWith({
    int? id,
    String? name,
    String? last4,
    double? creditLimit,
    int? statementDay,
    int? dueDay,
    int? accountId,
    double? usedOverride,
    double? pointsBalance,
    double? pointValue,
    String? bestFor,
    String? loungeAccess,
    int? loungeVisitsLeft,
    String? notes,
    String? updatedAt,
    String? dueSource,
    double? totalDue,
    double? minDue,
    String? dueDetectedAt,
    String? factsSource,
  }) {
    return CreditCardModel(
      id: id ?? this.id,
      name: name ?? this.name,
      last4: last4 ?? this.last4,
      creditLimit: creditLimit ?? this.creditLimit,
      statementDay: statementDay ?? this.statementDay,
      dueDay: dueDay ?? this.dueDay,
      accountId: accountId ?? this.accountId,
      usedOverride: usedOverride ?? this.usedOverride,
      pointsBalance: pointsBalance ?? this.pointsBalance,
      pointValue: pointValue ?? this.pointValue,
      bestFor: bestFor ?? this.bestFor,
      loungeAccess: loungeAccess ?? this.loungeAccess,
      loungeVisitsLeft: loungeVisitsLeft ?? this.loungeVisitsLeft,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
      dueSource: dueSource ?? this.dueSource,
      totalDue: totalDue ?? this.totalDue,
      minDue: minDue ?? this.minDue,
      dueDetectedAt: dueDetectedAt ?? this.dueDetectedAt,
      factsSource: factsSource ?? this.factsSource,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'last4': last4,
      'credit_limit': creditLimit,
      'statement_day': statementDay,
      'due_day': dueDay,
      'account_id': accountId,
      'used_override': usedOverride,
      'points_balance': pointsBalance,
      'point_value': pointValue,
      'best_for': bestFor,
      'lounge_access': loungeAccess,
      'lounge_visits_left': loungeVisitsLeft,
      'notes': notes,
      'updated_at': updatedAt,
      'due_source': dueSource,
      'total_due': totalDue,
      'min_due': minDue,
      'due_detected_at': dueDetectedAt,
      'facts_source': factsSource,
    };
  }

  factory CreditCardModel.fromMap(Map<String, dynamic> map) {
    return CreditCardModel(
      id: map['id'] as int?,
      name: map['name'] as String,
      last4: map['last4'] as String?,
      creditLimit: (map['credit_limit'] as num?)?.toDouble() ?? 0.0,
      statementDay: map['statement_day'] as int?,
      dueDay: map['due_day'] as int?,
      accountId: map['account_id'] as int?,
      usedOverride: (map['used_override'] as num?)?.toDouble(),
      pointsBalance: (map['points_balance'] as num?)?.toDouble() ?? 0.0,
      pointValue: (map['point_value'] as num?)?.toDouble() ?? 0.25,
      bestFor: map['best_for'] as String?,
      loungeAccess: (map['lounge_access'] as String?) ?? 'NONE',
      loungeVisitsLeft: map['lounge_visits_left'] as int?,
      notes: map['notes'] as String?,
      updatedAt: map['updated_at'] as String,
      dueSource: map['due_source'] as String?,
      totalDue: (map['total_due'] as num?)?.toDouble(),
      minDue: (map['min_due'] as num?)?.toDouble(),
      dueDetectedAt: map['due_detected_at'] as String?,
      factsSource: map['facts_source'] as String?,
    );
  }
}

/// A card plus its computed live figures.
class CreditCardSummary {
  final CreditCardModel card;
  final double used;
  final bool usedIsManual;

  const CreditCardSummary({
    required this.card,
    required this.used,
    required this.usedIsManual,
  });

  double get available {
    final v = card.creditLimit - used;
    return v < 0 ? 0 : v;
  }

  double get utilization =>
      card.creditLimit <= 0 ? 0 : (used / card.creditLimit).clamp(0.0, 1.0);

  int? get daysToDue {
    final due = card.nextDueDate();
    if (due == null) return null;
    final now = DateTime.now();
    return due.difference(DateTime(now.year, now.month, now.day)).inDays;
  }
}
