import 'package:flutter/services.dart';
import '../../core/utils/currency_formatter.dart';
import '../../data/models/credit_card_model.dart';
import '../../data/repositories/credit_card_repository.dart';

/// What a single credit-card due message says.
class ParsedCardDue {
  final DateTime? dueDate;
  final double? totalDue;
  final double? minDue;
  final String? last4;
  final String? bank;

  const ParsedCardDue({this.dueDate, this.totalDue, this.minDue, this.last4, this.bank});

  bool get hasDue => dueDate != null;
}

/// Outcome of looking for a due notice for one (possibly unsaved) card.
class CardDueFind {
  final ParsedCardDue? due;
  final DateTime? messageTime;
  final bool permissionMissing;
  final List<String> ambiguousLast4; // several cards of this bank were found

  const CardDueFind({this.due, this.messageTime, this.permissionMissing = false, this.ambiguousLast4 = const []});

  bool get found => due != null;
}

class CardDueScanResult {
  final int messagesScanned;
  final int cardsUpdated;
  const CardDueScanResult(this.messagesScanned, this.cardsUpdated);
}

/// Finds credit-card payment-due details in bank SMS and attaches them to the
/// matching card by last 4 digits, or by bank name when the bank has one card.
/// Runs entirely on-device; nothing is sent anywhere.
class CardDueScanner {
  static const MethodChannel _channel = MethodChannel('com.arthatrack.app/sms_reader');

  static const Map<String, int> _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  static const List<String> _banks = [
    'hdfc', 'axis', 'icici', 'sbi', 'kotak', 'amex', 'american express', 'yes bank', 'idfc',
    'indusind', 'rbl', 'au small', 'federal', 'bob', 'hsbc', 'standard chartered', 'citi', 'onecard',
  ];

  static final RegExp _quickCheck = RegExp(r'due', caseSensitive: false);
  static final RegExp _cardWord = RegExp(r'credit\s*card|\bcard\b', caseSensitive: false);

  static const String _monthPattern = 'jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec';
  static final RegExp _dateKeyword = RegExp(
    r'(?:payment\s+)?due\s*(?:date|on|by)|pay(?:ment)?\s+(?:by|before|on)|payable\s+by|on\s+or\s+before',
    caseSensitive: false,
  );
  static final RegExp _dateTextual = RegExp(
    r'(\d{1,2})(?:st|nd|rd|th)?[\s\-\/\.,]*(' + _monthPattern + r')[a-z]*[\s\-\/\.,' + "'" + r']*(\d{2,4})?',
    caseSensitive: false,
  );
  static final RegExp _dateNumeric = RegExp(r'(\d{1,2})[\-\/\.](\d{1,2})[\-\/\.](\d{2,4})');
  static final RegExp _amountSuffix = RegExp(r'[^\d]{0,30}?(?:rs\.?|inr|₹)?\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false);
  static final RegExp _last4 = RegExp(
    r'(?:card|a/c|ac)\s*(?:no\.?|number|ending|ending\s+with|ending\s+in)?\s*[:\-]?\s*(?:[xX*•]+\s*)?(\d{4})\b',
    caseSensitive: false,
  );

  /// Pure text parser. Returns null when the message is not a card due notice.
  static ParsedCardDue? parse(String text, {DateTime? now}) {
    if (!_quickCheck.hasMatch(text) || !_cardWord.hasMatch(text)) return null;
    final lower = text.toLowerCase();
    // Receipts ("payment received towards your card") are not due notices.
    if (RegExp(r'(?:payment|amount)\s+(?:of\s+.*?)?(?:has\s+been\s+)?received|thank\s+you\s+for\s+(?:your\s+)?payment')
        .hasMatch(lower)) {
      return null;
    }

    final today = now ?? DateTime.now();
    DateTime? due;
    for (final m in _dateKeyword.allMatches(text)) {
      final tail = text.substring(m.end, (m.end + 40).clamp(0, text.length));
      due = _readDate(tail, today);
      if (due != null) break;
    }
    // Some banks put the date first: "...dated 05-Dec-2026 is the due date"
    if (due == null) {
      final idx = lower.indexOf('due date');
      if (idx > 0) {
        final head = text.substring((idx - 25).clamp(0, text.length), idx);
        due = _readDate(head, today);
      }
    }

    final total = _readAmount(text, r'(?:total\s+(?:amount\s+)?due|total\s+outstanding|amount\s+due|total\s+amt\s+due|outstanding)');
    final min = _readAmount(text, r'(?:min(?:imum)?\.?\s*(?:amount\s+|amt\s+)?due|min\.?\s*amt)');

    if (due == null && total == null && min == null) return null;
    // A date-less message is only useful if it clearly is a bill notice.
    if (due == null && !RegExp(r'(?:statement|bill)').hasMatch(lower)) return null;

    String? bank;
    for (final b in _banks) {
      if (lower.contains(b)) {
        bank = b;
        break;
      }
    }
    final l4 = _last4.firstMatch(text)?.group(1);
    return ParsedCardDue(dueDate: due, totalDue: total, minDue: min, last4: l4, bank: bank);
  }

  static DateTime? _readDate(String s, DateTime today) {
    final t = _dateTextual.firstMatch(s);
    if (t != null) {
      final day = int.tryParse(t.group(1)!);
      final month = _months[t.group(2)!.toLowerCase().substring(0, 3)];
      if (day == null || month == null || day < 1 || day > 31) return null;
      return _build(day, month, t.group(3), today);
    }
    final n = _dateNumeric.firstMatch(s);
    if (n != null) {
      final day = int.tryParse(n.group(1)!);
      final month = int.tryParse(n.group(2)!);
      if (day == null || month == null || day < 1 || day > 31 || month < 1 || month > 12) return null;
      return _build(day, month, n.group(3), today);
    }
    return null;
  }

  static DateTime _build(int day, int month, String? yearRaw, DateTime today) {
    int year = today.year;
    if (yearRaw != null) {
      final y = int.tryParse(yearRaw);
      if (y != null) year = y < 100 ? 2000 + y : y;
    } else if (DateTime(year, month, day).isBefore(DateTime(today.year, today.month, today.day - 45))) {
      year += 1;
    }
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > lastDay ? lastDay : day);
  }

  static double? _readAmount(String text, String keywordPattern) {
    final m = RegExp(keywordPattern + _amountSuffix.pattern, caseSensitive: false).firstMatch(text);
    if (m == null) return null;
    final v = IndianCurrencyFormatter.parse(m.group(1) ?? '');
    return v > 0 ? v : null;
  }

  /// Which saved card does this message belong to?
  static CreditCardModel? matchCard(ParsedCardDue due, List<CreditCardModel> cards) {
    if (cards.isEmpty) return null;
    if (due.last4 != null) {
      final hit = cards.where((c) => (c.last4 ?? '') == due.last4).toList();
      if (hit.length == 1) return hit.first;
    }
    if (due.bank != null) {
      final sameBank = cards.where((c) => c.name.toLowerCase().contains(due.bank!)).toList();
      if (sameBank.length == 1) return sameBank.first;
    }
    return null;
  }

  /// Live hook: call with every incoming bank message (notification, SMS, sync).
  /// Cheap pre-check first, so it is safe to call for every message.
  static Future<void> capture(String body, {DateTime? at}) async {
    try {
      if (!_quickCheck.hasMatch(body) || !_cardWord.hasMatch(body)) return;
      final parsed = parse(body);
      if (parsed == null) return;
      final repo = CreditCardRepository();
      final cards = await repo.getAll();
      final card = matchCard(parsed, cards);
      if (card == null) return;
      await _apply(repo, card, parsed, at ?? DateTime.now());
    } catch (_) {
      // Due detection must never break transaction ingestion.
    }
  }

  static Future<bool> _apply(
    CreditCardRepository repo,
    CreditCardModel card,
    ParsedCardDue due,
    DateTime messageTime,
  ) async {
    // Never overwrite a due day the user set by hand, and ignore older messages.
    if (card.dueSource == 'MANUAL') return false;
    final prev = card.dueDetectedAt == null ? null : DateTime.tryParse(card.dueDetectedAt!);
    if (prev != null && messageTime.isBefore(prev)) return false;
    if (due.dueDate == null && due.totalDue == null) return false;

    await repo.update(CreditCardModel(
      id: card.id,
      name: card.name,
      last4: card.last4,
      creditLimit: card.creditLimit,
      statementDay: card.statementDay,
      dueDay: due.dueDate?.day ?? card.dueDay,
      accountId: card.accountId,
      usedOverride: card.usedOverride,
      pointsBalance: card.pointsBalance,
      pointValue: card.pointValue,
      bestFor: card.bestFor,
      loungeAccess: card.loungeAccess,
      loungeVisitsLeft: card.loungeVisitsLeft,
      notes: card.notes,
      updatedAt: DateTime.now().toIso8601String(),
      dueSource: due.dueDate != null ? 'SMS' : card.dueSource,
      totalDue: due.totalDue ?? card.totalDue,
      minDue: due.minDue ?? card.minDue,
      dueDetectedAt: messageTime.toIso8601String(),
      factsSource: card.factsSource,
    ));
    return true;
  }

  /// Looks through recent SMS for the newest due notice for a card described by
  /// [name] (contains the bank) and optional [last4]. Does not write anything.
  static Future<CardDueFind> findFor({required String name, String? last4, int days = 120, int limit = 2000}) async {
    var granted = await _channel.invokeMethod<bool>('checkSmsPermission') ?? false;
    if (!granted) {
      granted = await _channel.invokeMethod<bool>('requestSmsPermission') ?? false;
    }
    if (!granted) return const CardDueFind(permissionMissing: true);

    final start = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    final raw = await _channel
        .invokeMethod<List<dynamic>>('readInboxSms', {'limit': limit, 'startDate': start})
        .timeout(const Duration(seconds: 60));
    if (raw == null || raw.isEmpty) return const CardDueFind();

    final lowerName = name.toLowerCase();
    final wantedBank = _banks.where((b) => lowerName.contains(b)).toList();
    final msgs = raw.whereType<Map>().toList()
      ..sort((a, b) => ((b['date'] as num?) ?? 0).compareTo((a['date'] as num?) ?? 0)); // newest first

    final matches = <MapEntry<ParsedCardDue, DateTime>>[];
    for (final item in msgs) {
      final body = item['body']?.toString() ?? '';
      if (!_quickCheck.hasMatch(body) || !_cardWord.hasMatch(body)) continue;
      final dateMs = item['date'];
      final at = dateMs is num && dateMs > 0 ? DateTime.fromMillisecondsSinceEpoch(dateMs.toInt()) : DateTime.now();
      final p = parse(body, now: at);
      if (p == null || !p.hasDue) continue;
      final bankOk = wantedBank.isEmpty || (p.bank != null && wantedBank.contains(p.bank));
      if (!bankOk) continue;
      if (last4 != null && last4.isNotEmpty) {
        if (p.last4 == last4) matches.add(MapEntry(p, at));
      } else {
        matches.add(MapEntry(p, at));
      }
    }
    if (matches.isEmpty) return const CardDueFind();

    if (last4 == null || last4.isEmpty) {
      final distinct = matches.map((e) => e.key.last4).whereType<String>().toSet();
      if (distinct.length > 1) {
        return CardDueFind(ambiguousLast4: distinct.toList()..sort());
      }
    }
    return CardDueFind(due: matches.first.key, messageTime: matches.first.value);
  }

  /// One-off scan of recent SMS for the given cards (used right after adding a card).
  /// Returns null if SMS permission is missing.
  static Future<CardDueScanResult?> scanInbox({int days = 120, int limit = 2000}) async {
    var granted = await _channel.invokeMethod<bool>('checkSmsPermission') ?? false;
    if (!granted) {
      granted = await _channel.invokeMethod<bool>('requestSmsPermission') ?? false;
    }
    if (!granted) return null;

    final start = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    final raw = await _channel
        .invokeMethod<List<dynamic>>('readInboxSms', {'limit': limit, 'startDate': start})
        .timeout(const Duration(seconds: 60));
    if (raw == null || raw.isEmpty) return const CardDueScanResult(0, 0);

    final repo = CreditCardRepository();
    var updated = 0;
    // Messages are applied oldest-first so the newest notice wins.
    final msgs = raw.whereType<Map>().toList()
      ..sort((a, b) => ((a['date'] as num?) ?? 0).compareTo((b['date'] as num?) ?? 0));
    for (final item in msgs) {
      final body = item['body']?.toString() ?? '';
      if (!_quickCheck.hasMatch(body) || !_cardWord.hasMatch(body)) continue;
      final dateMs = item['date'];
      final at = dateMs is num && dateMs > 0 ? DateTime.fromMillisecondsSinceEpoch(dateMs.toInt()) : DateTime.now();
      final parsed = parse(body, now: at);
      if (parsed == null) continue;
      final cards = await repo.getAll();
      final card = matchCard(parsed, cards);
      if (card == null) continue;
      if (await _apply(repo, card, parsed, at)) updated++;
    }
    return CardDueScanResult(msgs.length, updated);
  }
}
