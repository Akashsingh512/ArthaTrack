import '../../core/constants/indian_banking_constants.dart';

/// Turns a bank alert email into one short SMS-like sentence that the normal
/// parsing engines understand. Pure functions only, so it can be unit tested.
class BankEmailExtractor {
  /// Domains banks send alerts from. Subdomains are accepted too.
  static const Map<String, String> bankDomains = {
    'hdfcbank.net': 'HDFC Bank',
    'hdfcbank.com': 'HDFC Bank',
    'hdfcbank.bank.in': 'HDFC Bank',
    'hdfc.bank.in': 'HDFC Bank',
    'icicibank.com': 'ICICI Bank',
    'icici.bank.in': 'ICICI Bank',
    'axisbank.com': 'Axis Bank',
    'axis.bank.in': 'Axis Bank',
    'sbi.co.in': 'SBI',
    'sbi.bank.in': 'SBI',
    'sbicard.com': 'SBI Card',
    'kotak.com': 'Kotak Bank',
    'kotak.bank.in': 'Kotak Bank',
    'indusind.com': 'IndusInd Bank',
    'indusind.bank.in': 'IndusInd Bank',
    'idfcfirstbank.com': 'IDFC FIRST Bank',
    'idfcfirst.bank.in': 'IDFC FIRST Bank',
    'yesbank.in': 'Yes Bank',
    'yes.bank.in': 'Yes Bank',
    'federalbank.co.in': 'Federal Bank',
    'federal.bank.in': 'Federal Bank',
    'pnb.co.in': 'PNB',
    'pnb.bank.in': 'PNB',
    'canarabank.com': 'Canara Bank',
    'canarabank.bank.in': 'Canara Bank',
    'bankofbaroda.com': 'Bank of Baroda',
    'bankofbaroda.co.in': 'Bank of Baroda',
    'bankofbaroda.bank.in': 'Bank of Baroda',
    'unionbankofindia.com': 'Union Bank',
    'unionbankofindia.bank': 'Union Bank',
    'unionbankofindia.bank.in': 'Union Bank',
    'airtelbank.com': 'Airtel Payments Bank',
    'airtel.bank.in': 'Airtel Payments Bank',
    'jiopaymentsbank.com': 'Jio Payments Bank',
    'jio.bank.in': 'Jio Payments Bank',
    'rblbank.com': 'RBL Bank',
    'rbl.bank.in': 'RBL Bank',
    'aubank.in': 'AU Small Finance Bank',
    'au.bank.in': 'AU Small Finance Bank',
    'sc.com': 'Standard Chartered Bank',
    'hsbc.co.in': 'HSBC',
    'dbs.com': 'DBS Bank',
    'getonecard.app': 'OneCard',
  };

  static final RegExp _markerRegex = RegExp(r'\[mail:([^\]]+)\]');

  /// Gmail search limited to bank senders, so shop receipts and offers are never read.
  static String searchQuery({DateTime? after}) {
    final from = 'from:(${bankDomains.keys.join(' OR ')})';
    if (after == null) return from;
    return '$from after:${after.millisecondsSinceEpoch ~/ 1000}';
  }

  /// Bank name for a From header, or null when the sender is not a known bank.
  static String? bankForSender(String fromHeader) {
    // The real address is the last <...>; the display name can say anything.
    final angle = RegExp(r'<([^<>]+)>\s*$').firstMatch(fromHeader.trim());
    final address = (angle?.group(1) ?? fromHeader).trim().toLowerCase();
    final at = address.lastIndexOf('@');
    if (at < 0) return null;
    final host = address.substring(at + 1);
    for (final e in bankDomains.entries) {
      if (host == e.key || host.endsWith('.${e.key}')) return e.value;
    }
    return null;
  }

  /// Tag stored with an imported email so the same email is never imported twice.
  static String marker(String messageId) => '[mail:$messageId]';

  static Set<String> messageIdsIn(Iterable<String> rawTexts) => {
        for (final t in rawTexts)
          for (final m in _markerRegex.allMatches(t)) m.group(1)!,
      };

  static final RegExp _otpEmail = RegExp(
    r'\b(?:otp|one[\s\-]time\s+password)\b[^.\n]{0,100}\b\d{4,8}\b|\b\d{4,8}\b[^.\n]{0,40}\b(?:otp|one[\s\-]time\s+password)\b',
    caseSensitive: false,
  );

  static final RegExp _footer = RegExp(
    r"\b(?:if\s+(?:you|this|not|the)\b|in\s+case\b|not\s+you\b|was\s+this\b|please\s+(?:do\s+not|call|contact|report|note)|"
    r"(?:do\s+not|never)\s+share|for\s+(?:any|more|further)\b|to\s+(?:report|block|dispute)\b|call\s+(?:us|on|18)|"
    r"(?:warm\s+|kind\s+|best\s+)?regards\b|sincerely\b|thank\s+you\b(?!\s+for\s+using)|this\s+is\s+(?:a\s+system|an\s+auto)|"
    r"disclaimer\b|we(?:'|’)re\s+here|always\s+open|assuring\s+you|important\s*:)",
    caseSensitive: false,
  );

  static final RegExp _greeting = RegExp(
    r'\b(?:dear|hi|hello)\s+[A-Za-z][A-Za-z .]{0,50}[,!]?',
    caseSensitive: false,
  );

  /// Returns the transaction sentence, or null when the email is not a transaction alert.
  /// [bodies] are tried in order (plain text first, then HTML converted to text).
  static String? extract({
    required String subject,
    required List<String> bodies,
    required String bank,
  }) {
    if (IndianBankingConstants.otpBlocklistRegex.hasMatch(subject)) return null;
    for (final body in bodies) {
      if (_otpEmail.hasMatch(body)) return null;
    }
    for (final body in bodies) {
      final segment = _segment(body);
      if (segment != null) return _withBank(segment, bank);
    }
    return null;
  }

  static String? _segment(String body) {
    final text = _normalizeWording(body);
    for (final amount in IndianBankingConstants.amountRegex.allMatches(text)) {
      // Start at the paragraph holding the amount; tables may need a few lines above it.
      var start = amount.start;
      for (var up = 0; up < 4; up++) {
        final nl = start <= 0 ? -1 : text.lastIndexOf('\n', start - 1);
        start = nl < 0 ? 0 : nl;
        if (_hasTrigger(text.substring(start, amount.end)) ||
            _hasTrigger(_cutFooter(text, amount.end, 120, singleLine: true))) {
          break;
        }
        if (start == 0) break;
      }
      if (amount.start - start > 300) start = amount.start - 300;

      var head = text.substring(start, amount.end);
      final greetings = _greeting.allMatches(head).toList();
      if (greetings.isNotEmpty) head = head.substring(greetings.last.end);

      final segment = _flatten('$head${_cutFooter(text, amount.end, 400)}');
      if (!_hasTrigger(segment)) continue;
      if (IndianBankingConstants.mandateNoticeBlocklistRegex.hasMatch(segment)) return null;
      return segment;
    }
    return null;
  }

  static bool _hasTrigger(String s) =>
      IndianBankingConstants.expenseTriggerRegex.hasMatch(s) ||
      IndianBankingConstants.incomeTriggerRegex.hasMatch(s);

  static String _cutFooter(String text, int from, int max, {bool singleLine = false}) {
    var tail = text.substring(from, (from + max).clamp(0, text.length));
    if (singleLine) tail = tail.split('\n').first;
    final footer = _footer.firstMatch(tail);
    return footer == null ? tail : tail.substring(0, footer.start);
  }

  /// Joins lines into sentences: "Label:" lines keep their value, others end with a full stop.
  static String _flatten(String s) {
    final out = StringBuffer();
    for (final raw in s.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (out.isNotEmpty) {
        out.write(RegExp(r'[.:,;]$').hasMatch(out.toString()) ? ' ' : '. ');
      }
      out.write(line);
    }
    return out
        .toString()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst(RegExp(r'^[\s,.:;!\-]+'), '')
        .trim();
  }

  /// Rewrites wording that only appears in emails into the wording used in bank SMS.
  static String _normalizeWording(String s) {
    var t = s;
    // "to VPA q123@ybl SHOP NAME on" / "towards VPA q123@ybl (SHOP NAME) on" -> use the shop name
    t = t.replaceAllMapped(
      RegExp(
        r'\b(to|towards|by|from)\s+(?:VPA\s+)?([A-Za-z0-9.\-_]+@[A-Za-z0-9.]+)\s+\(?([A-Za-z][A-Za-z0-9 .&\-]*?)\)?\s+on\s+(?=\d)',
        caseSensitive: false,
      ),
      (m) => '${m[1]} ${m[3]!.trim()} on ',
    );
    // Axis style "UPI/P2M/636012345678/SHOP NAME"
    t = t.replaceAllMapped(
      RegExp(r'(?:Transaction\s+Info\s*:?\s*)?\bUPI/P2[AMP]/(\d{6,})/([^/\n.]+)[^\n]*', caseSensitive: false),
      (m) => 'UPI Ref No ${m[1]}. Info ${m[2]!.trim()}.',
    );
    // ICICI style "used for a transaction of INR 20 ... Info: SHOP."
    t = t.replaceAll(RegExp(r'\bused\s+for\s+a\s+transaction\s+of\b', caseSensitive: false), 'charged for');
    t = t.replaceAll(RegExp(r'\bInfo\s*:\s*', caseSensitive: false), 'Info ');
    t = t.replaceAll(RegExp(r'\bthank\s+you\s+for\s+using\b', caseSensitive: false), 'Spent using');
    t = t.replaceAll(RegExp(r'\btransaction\s+(?:id|no\.?|number)\b', caseSensitive: false), 'Txn Id');
    return t;
  }

  /// Puts the bank name in front when the sentence does not mention it, so the
  /// payment goes to the right account instead of the default one.
  static String _withBank(String segment, String bank) {
    final withoutVpas = segment.toLowerCase().replaceAll(RegExp(r'@\S+'), '');
    final key = bank.toLowerCase().split(' ').first;
    if (RegExp('\\b${RegExp.escape(key)}').hasMatch(withoutVpas)) return segment;
    return '$bank: $segment';
  }

  /// Plain text parts wrap long lines, so only blank lines separate paragraphs.
  static String plainToText(String plain) => plain
      .replaceAll('\r\n', '\n')
      .split(RegExp(r'\n[ \t]*\n'))
      .map((p) => p.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((p) => p.isNotEmpty)
      .join('\n');

  static String htmlToText(String html) {
    var t = html
        .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ' ')
        .replaceAll(
          RegExp(r'<(style|script|head|title)\b[^>]*>.*?</\1\s*>', caseSensitive: false, dotAll: true),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'<br\s*/?>|</(?:p|div|tr|table|li|h[1-6])\s*>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</?(?:td|th)\b[^>]*>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]*>'), '');
    t = _decodeEntities(t);
    return t
        .split('\n')
        .map((l) => l.replaceAll(RegExp(r'[\s\u00A0\u200B-\u200D\uFEFF]+'), ' ').trim())
        .where((l) => l.isNotEmpty)
        .join('\n');
  }

  static String _decodeEntities(String s) {
    const named = {
      'nbsp': ' ', 'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'",
      'rsquo': "'", 'lsquo': "'", 'ndash': '-', 'mdash': '-', 'zwnj': '', 'inr': '₹',
    };
    return s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]{1,6}|#\d{1,7}|[A-Za-z]+);'), (m) {
      final e = m[1]!;
      if (!e.startsWith('#')) return named[e.toLowerCase()] ?? m[0]!;
      final code = e[1] == 'x' || e[1] == 'X'
          ? int.tryParse(e.substring(2), radix: 16)
          : int.tryParse(e.substring(1));
      return (code == null || code > 0x10FFFF) ? ' ' : String.fromCharCode(code);
    });
  }
}
