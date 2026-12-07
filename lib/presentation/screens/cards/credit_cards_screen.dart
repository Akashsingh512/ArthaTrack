import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/models/account_model.dart';
import '../../../data/models/credit_card_model.dart';
import '../../../data/repositories/account_repository.dart';
import '../../../data/repositories/credit_card_repository.dart';
import '../../../services/ai/card_advisor_service.dart';
import '../../../services/cards/card_due_scanner.dart';

const List<List<Color>> _cardGradients = [
  [Color(0xFF1E3A8A), Color(0xFF3B82F6)],
  [Color(0xFF0F766E), Color(0xFF10B981)],
  [Color(0xFF581C87), Color(0xFF8B5CF6)],
  [Color(0xFF9F1239), Color(0xFFF43F5E)],
  [Color(0xFF9A3412), Color(0xFFF59E0B)],
  [Color(0xFF1F2937), Color(0xFF4B5563)],
];

List<Color> _gradientFor(CreditCardModel c) {
  final seed = c.name.toLowerCase().codeUnits.fold<int>(0, (a, b) => a + b);
  return _cardGradients[seed % _cardGradients.length];
}

String _inr(double v) => IndianCurrencyFormatter.format(v, showDecimals: false);
String _inrC(double v) => IndianCurrencyFormatter.formatCompact(v);

const List<String> _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

class CreditCardsScreen extends StatefulWidget {
  const CreditCardsScreen({super.key});

  @override
  State<CreditCardsScreen> createState() => _CreditCardsScreenState();
}

class _CreditCardsScreenState extends State<CreditCardsScreen> {
  final _repo = CreditCardRepository();
  final _advisor = CardAdvisorService();
  List<CreditCardSummary> _cards = [];
  bool _loading = true;
  bool _aiLoading = false;
  String? _aiText;
  String? _aiError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cards = await _repo.getSummaries();
    if (!mounted) return;
    setState(() {
      _cards = cards;
      _loading = false;
    });
  }

  Future<void> _askAi() async {
    AppHaptics.light();
    setState(() {
      _aiLoading = true;
      _aiError = null;
    });
    try {
      final text = await _advisor.advise(_cards);
      if (!mounted) return;
      setState(() => _aiText = text);
    } catch (e) {
      if (!mounted) return;
      setState(() => _aiError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _aiLoading = false);
    }
  }

  Future<void> _openEditor([CreditCardModel? card]) async {
    AppHaptics.light();
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _CardEditorSheet(card: card),
    );
    if (changed == true) {
      _aiText = null;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final totalLimit = _cards.fold<double>(0, (s, c) => s + c.card.creditLimit);
    final totalUsed = _cards.fold<double>(0, (s, c) => s + c.used);
    final totalPoints = _cards.fold<double>(0, (s, c) => s + c.card.pointsWorth);

    // Nearest upcoming due date across all cards
    CreditCardSummary? nextDue;
    for (final s in _cards) {
      final d = s.daysToDue;
      if (d == null) continue;
      if (nextDue == null || d < nextDue.daysToDue!) nextDue = s;
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: colors.textPrimary),
        title: Text('My Cards',
            style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 20)),
        actions: [
          IconButton(
            tooltip: 'Add card',
            onPressed: () => _openEditor(),
            icon: Icon(Icons.add_circle_outline, color: colors.emerald),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: colors.emerald))
          : RefreshIndicator(
              color: colors.emerald,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  if (_cards.isEmpty)
                    _emptyState(colors)
                  else ...[
                    _hero(colors, totalLimit, totalUsed, totalPoints),
                    if (nextDue != null) ...[
                      const SizedBox(height: 12),
                      _dueBanner(colors, nextDue),
                    ],
                    const SizedBox(height: 20),
                    _sectionTitle(colors, 'Your cards'),
                    const SizedBox(height: 10),
                    ..._cards.map((s) => Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: _cardBlock(colors, s),
                        )),
                    const SizedBox(height: 2),
                    _aiCard(colors),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _sectionTitle(AppThemeColors colors, String text) {
    return Text(text.toUpperCase(),
        style: TextStyle(color: colors.textMuted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1));
  }

  Widget _emptyState(AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.only(top: 70),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: colors.surfaceElevated, shape: BoxShape.circle),
            child: Icon(Icons.credit_card, size: 44, color: colors.royalBlue),
          ),
          const SizedBox(height: 18),
          Text('Add your first card',
              style: TextStyle(color: colors.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('Track limit, due dates, reward points and lounge access in one place.',
              textAlign: TextAlign.center, style: TextStyle(color: colors.textMuted, fontSize: 13.5, height: 1.4)),
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: () => _openEditor(),
            style: FilledButton.styleFrom(
              backgroundColor: colors.emerald,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Add card', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  /// Gradient summary: total available credit + overall utilisation.
  Widget _hero(AppThemeColors colors, double limit, double used, double pointsWorth) {
    final avail = (limit - used) < 0 ? 0.0 : (limit - used);
    final util = limit <= 0 ? 0.0 : (used / limit).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
        ),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.25), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Available credit',
              style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(_inr(avail),
              style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: util,
              minHeight: 8,
              backgroundColor: Colors.white.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation(
                  util > 0.7 ? const Color(0xFFFB7185) : (util > 0.3 ? const Color(0xFFFBBF24) : const Color(0xFF34D399))),
            ),
          ),
          const SizedBox(height: 6),
          Text('${(util * 100).toStringAsFixed(0)}% of total limit used',
              style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11.5)),
          const SizedBox(height: 16),
          Row(
            children: [
              _heroStat('Total limit', _inrC(limit)),
              _heroStat('Spent', _inrC(used)),
              _heroStat('Points worth', _inrC(pointsWorth)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroStat(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 11)),
        ],
      ),
    );
  }

  Widget _dueBanner(AppThemeColors colors, CreditCardSummary s) {
    final days = s.daysToDue!;
    final color = days <= 3 ? colors.ruby : (days <= 7 ? colors.amber : colors.emerald);
    final text = days == 0 ? 'due today' : (days == 1 ? 'due tomorrow' : 'due in $days days');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.notifications_active_outlined, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${s.card.name} bill $text',
                style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
          ),
          Text(_inr(s.card.totalDue ?? s.used), style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13.5)),
        ],
      ),
    );
  }

  /// One card: a visual card face, then a tidy info grid underneath.
  Widget _cardBlock(AppThemeColors colors, CreditCardSummary s) {
    final c = s.card;
    final days = s.daysToDue;
    final due = c.nextDueDate();
    final dueColor = days == null
        ? colors.textMuted
        : (days <= 3 ? colors.ruby : (days <= 7 ? colors.amber : colors.emerald));
    final grad = _gradientFor(c);
    final util = s.utilization;

    return GestureDetector(
      onTap: () => _openEditor(c),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          children: [
            // Card face
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: grad),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      const Icon(Icons.contactless_outlined, color: Colors.white70, size: 22),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '••••  ••••  ••••  ${(c.last4 ?? '').isEmpty ? '••••' : c.last4}',
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.85), fontSize: 14, letterSpacing: 2, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Available',
                                style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 11)),
                            Text(c.creditLimit > 0 ? _inr(s.available) : 'Set limit',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Limit', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 11)),
                          Text(c.creditLimit > 0 ? _inrC(c.creditLimit) : '-',
                              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: util,
                      minHeight: 6,
                      backgroundColor: Colors.white.withOpacity(0.22),
                      valueColor: const AlwaysStoppedAnimation(Colors.white),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('${_inr(s.used)} used${s.usedIsManual ? ' (manual)' : ''}',
                      style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 11.5)),
                ],
              ),
            ),
            // Info grid
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _infoTile(
                    colors,
                    icon: Icons.event_outlined,
                    color: dueColor,
                    label: 'Due date',
                    value: due == null ? 'Not set' : '${due.day} ${_months[due.month - 1]}',
                    sub: days == null
                        ? 'Add due day'
                        : ((days == 0 ? 'Today' : 'in $days days') + (c.dueSource == 'SMS' ? ' • SMS' : '')),
                  ),
                  const SizedBox(width: 8),
                  _infoTile(
                    colors,
                    icon: Icons.stars_rounded,
                    color: colors.amber,
                    label: 'Points',
                    value: c.pointsBalance.toStringAsFixed(0),
                    sub: '₹${c.pointValue.toStringAsFixed(2)}/pt',
                  ),
                  const SizedBox(width: 8),
                  _infoTile(
                    colors,
                    icon: Icons.flight_takeoff_rounded,
                    color: c.hasLounge ? colors.indigo : colors.textMuted,
                    label: 'Lounge',
                    value: c.hasLounge
                        ? (c.loungeAccess == 'BOTH' ? 'Dom + Intl' : (c.loungeAccess == 'DOMESTIC' ? 'Domestic' : 'Intl'))
                        : 'No',
                    sub: c.hasLounge && c.loungeVisitsLeft != null ? '${c.loungeVisitsLeft} visits left' : (c.hasLounge ? 'Included' : 'Not included'),
                  ),
                ],
              ),
            ),
            if (c.totalDue != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 14, color: colors.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Bill: ${_inr(c.totalDue!)} due' + (c.minDue != null ? '  •  Min ${_inr(c.minDue!)}' : ''),
                        style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            if ((c.bestFor ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Row(
                  children: [
                    Icon(Icons.local_offer_outlined, size: 14, color: colors.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Best for ${c.bestFor}',
                          style: TextStyle(color: colors.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                    Text('Edit', style: TextStyle(color: colors.emerald, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            if ((c.notes ?? '').isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.factsSource == 'AI' ? 'Benefits  •  AI estimate, verify with your bank' : 'Benefits',
                      style: TextStyle(color: colors.textMuted, fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 5),
                    Text(c.notes!, style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.45)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _infoTile(AppThemeColors colors,
      {required IconData icon,
      required Color color,
      required String label,
      required String value,
      required String sub}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
                Text(label, style: TextStyle(color: colors.textMuted, fontSize: 10.5, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 6),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.textPrimary, fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 1),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _aiCard(AppThemeColors colors) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.aiEngine.withOpacity(0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: colors.aiEngine.withOpacity(0.15), shape: BoxShape.circle),
                child: Icon(Icons.auto_awesome, size: 18, color: colors.aiEngine),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('AI card advisor',
                    style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_aiText == null && _aiError == null && !_aiLoading)
            Text(
              'Get tips on which card to use for what, what your points are worth and where you get lounge access. '
              'Uses your own AI key. Card numbers are never sent.',
              style: TextStyle(color: colors.textMuted, fontSize: 12.5, height: 1.4),
            ),
          if (_aiLoading)
            Row(children: [
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: colors.aiEngine)),
              const SizedBox(width: 10),
              Text('Analysing your cards…', style: TextStyle(color: colors.textSecondary, fontSize: 13)),
            ]),
          if (_aiError != null) Text(_aiError!, style: TextStyle(color: colors.ruby, fontSize: 12.5)),
          if (_aiText != null && !_aiLoading) ...[
            Text(_aiText!, style: TextStyle(color: colors.textPrimary, fontSize: 13.5, height: 1.5)),
            const SizedBox(height: 10),
            Text('AI uses general knowledge and can be outdated. Confirm details with your bank.',
                style: TextStyle(color: colors.textMuted, fontSize: 11)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _aiLoading ? null : _askAi,
              style: FilledButton.styleFrom(
                backgroundColor: colors.aiEngine,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.auto_awesome, size: 16),
              label: Text(_aiText == null ? 'Analyse my cards' : 'Refresh advice',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardEditorSheet extends StatefulWidget {
  final CreditCardModel? card;
  const _CardEditorSheet({this.card});

  @override
  State<_CardEditorSheet> createState() => _CardEditorSheetState();
}

class _CardEditorSheetState extends State<_CardEditorSheet> {
  final _repo = CreditCardRepository();
  final _advisor = CardAdvisorService();

  late final TextEditingController _name;
  late final TextEditingController _last4;
  late final TextEditingController _limit;
  late final TextEditingController _statementDay;
  late final TextEditingController _dueDay;
  late final TextEditingController _used;
  late final TextEditingController _points;
  late final TextEditingController _pointValue;
  late final TextEditingController _bestFor;
  late final TextEditingController _visits;

  String _lounge = 'NONE';
  int? _accountId;
  List<AccountModel> _accounts = [];
  bool _lookingUp = false;
  bool _detectedOnce = false;
  String? _error;
  List<String> _detectLines = [];
  String? _factsSource;
  String? _dueSource;
  double? _totalDue;
  double? _minDue;
  String? _dueDetectedAt;
  String? _notes;

  @override
  void initState() {
    super.initState();
    final c = widget.card;
    String n(num? v) => v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());
    _name = TextEditingController(text: c?.name ?? '');
    _last4 = TextEditingController(text: c?.last4 ?? '');
    _limit = TextEditingController(text: c == null || c.creditLimit == 0 ? '' : n(c.creditLimit));
    _statementDay = TextEditingController(text: n(c?.statementDay));
    _dueDay = TextEditingController(text: n(c?.dueDay));
    _used = TextEditingController(text: n(c?.usedOverride));
    _points = TextEditingController(text: c == null || c.pointsBalance == 0 ? '' : n(c.pointsBalance));
    _pointValue = TextEditingController(text: n(c?.pointValue ?? 0.25));
    _bestFor = TextEditingController(text: c?.bestFor ?? '');
    _visits = TextEditingController(text: n(c?.loungeVisitsLeft));
    _lounge = c?.loungeAccess ?? 'NONE';
    _accountId = c?.accountId;
    _factsSource = c?.factsSource;
    _dueSource = c?.dueSource;
    _totalDue = c?.totalDue;
    _minDue = c?.minDue;
    _dueDetectedAt = c?.dueDetectedAt;
    _notes = c?.notes;
    AccountRepository().getAllAccounts().then((all) {
      if (!mounted) return;
      setState(() {
        _accounts = all.where((a) => a.isCreditCard).toList();
        if (_accountId != null && !_accounts.any((a) => a.id == _accountId)) _accountId = null;
      });
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _last4, _limit, _statementDay, _dueDay, _used, _points, _pointValue, _bestFor, _visits]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '').trim());

  int? _day(TextEditingController c) {
    final v = int.tryParse(c.text.trim());
    if (v == null || v < 1 || v > 31) return null;
    return v;
  }

  String _loungeText(String v) {
    switch (v) {
      case 'DOMESTIC':
        return 'Domestic lounge access';
      case 'INTERNATIONAL':
        return 'International lounge access';
      case 'BOTH':
        return 'Domestic + International lounge access';
      default:
        return 'No lounge access';
    }
  }

  static String _ordinal(int d) {
    if (d >= 11 && d <= 13) return d.toString() + 'th';
    switch (d % 10) {
      case 1:
        return d.toString() + 'st';
      case 2:
        return d.toString() + 'nd';
      case 3:
        return d.toString() + 'rd';
      default:
        return d.toString() + 'th';
    }
  }

  /// Finds everything it can from just the card name: benefits (AI) and due date (bank SMS).
  Future<void> _autoDetect() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter the card name first (e.g. HDFC Regalia).');
      return;
    }
    setState(() {
      _lookingUp = true;
      _error = null;
      _detectLines = [];
    });
    final lines = <String>[];

    // 1. Points conversion, lounge access and benefits (your AI key)
    try {
      final facts = await _advisor.lookup(name);
      if (!mounted) return;
      setState(() {
        if ((facts.bestFor ?? '').isNotEmpty) _bestFor.text = facts.bestFor!;
        _lounge = facts.loungeAccess;
        if (facts.pointValue != null) _pointValue.text = facts.pointValue!.toString();
        if (facts.summary.isNotEmpty) _notes = facts.summary;
        _factsSource = 'AI';
      });
      lines.add((facts.pointRule ?? '').isNotEmpty
          ? 'Points: ${facts.pointRule}'
          : (facts.pointValue != null ? 'Points: about ₹${facts.pointValue} per point' : 'Points value: not found, enter it below'));
      lines.add(_loungeText(facts.loungeAccess) + ((facts.loungeNote ?? '').isNotEmpty ? ' (${facts.loungeNote})' : ''));
      if (!facts.confident) lines.add('AI is not fully sure about this card. Please verify.');
    } catch (e) {
      lines.add('Benefits: ${e.toString().replaceFirst('Exception: ', '')}');
    }

    // 2. Due date from your bank SMS (on-device only)
    try {
      final find = await CardDueScanner.findFor(name: name, last4: _last4.text.trim());
      if (!mounted) return;
      if (find.permissionMissing) {
        lines.add('Due date: allow SMS access to find it automatically, or enter it below.');
      } else if (find.ambiguousLast4.isNotEmpty) {
        lines.add('Due date: found bills for cards ending ${find.ambiguousLast4.join(', ')}. Enter your last 4 digits and tap Find again.');
      } else if (find.found && find.due!.dueDate != null) {
        final d = find.due!;
        setState(() {
          _dueDay.text = d.dueDate!.day.toString();
          _dueSource = 'SMS';
          _totalDue = d.totalDue ?? _totalDue;
          _minDue = d.minDue ?? _minDue;
          _dueDetectedAt = find.messageTime?.toIso8601String();
          if ((d.last4 ?? '').isNotEmpty && _last4.text.trim().isEmpty) _last4.text = d.last4!;
        });
        lines.add('Due date: ${_ordinal(d.dueDate!.day)} of every month (from your SMS)');
      } else {
        lines.add('Due date: not found in your SMS. Please enter it below.');
      }
    } catch (_) {
      lines.add('Due date: could not read SMS. Please enter it below.');
    }

    if (!mounted) return;
    setState(() {
      _detectLines = lines;
      _detectedOnce = true;
      _lookingUp = false;
    });
  }

  Future<void> _save() async {
    if (_lookingUp) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Card name is required.');
      return;
    }
    // A new card with only a name: find the details automatically first.
    if (widget.card == null && !_detectedOnce) {
      await _autoDetect();
      if (!mounted) return;
    }
    final model = CreditCardModel(
      id: widget.card?.id,
      name: name,
      last4: _last4.text.trim().isEmpty ? null : _last4.text.trim(),
      creditLimit: _num(_limit) ?? 0,
      statementDay: _day(_statementDay),
      dueDay: _day(_dueDay),
      accountId: _accountId,
      usedOverride: _num(_used),
      pointsBalance: _num(_points) ?? 0,
      pointValue: _num(_pointValue) ?? 0.25,
      bestFor: _bestFor.text.trim().isEmpty ? null : _bestFor.text.trim(),
      loungeAccess: _lounge,
      loungeVisitsLeft: _lounge == 'NONE' ? null : int.tryParse(_visits.text.trim()),
      notes: _notes,
      updatedAt: DateTime.now().toIso8601String(),
      dueSource: _day(_dueDay) == null ? null : (_dueSource ?? 'MANUAL'),
      totalDue: _totalDue,
      minDue: _minDue,
      dueDetectedAt: _dueDetectedAt,
      factsSource: _factsSource,
    );
    if (widget.card == null) {
      await _repo.insert(model);
    } else {
      await _repo.update(model);
    }
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this card?'),
        content: const Text('This removes the card record only. Your transactions are not affected.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true && widget.card?.id != null) {
      await _repo.delete(widget.card!.id!);
      if (mounted) Navigator.pop(context, true);
    }
  }

  Widget _detectPanel(AppThemeColors colors) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.aiEngine.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.aiEngine.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Just enter the card name. We find the points value, lounge access, benefits and due date for you.',
            style: TextStyle(color: colors.textSecondary, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _lookingUp ? null : _autoDetect,
              style: FilledButton.styleFrom(
                backgroundColor: colors.aiEngine,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: _lookingUp
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome, size: 16),
              label: Text(_detectedOnce ? 'Find again' : 'Find details automatically',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          if (_detectLines.isNotEmpty) ...[
            const SizedBox(height: 10),
            ..._detectLines.map((l) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• ' + l, style: TextStyle(color: colors.textPrimary, fontSize: 12.5, height: 1.35)),
                )),
          ],
        ],
      ),
    );
  }

  Widget _dueHint(AppThemeColors colors) {
    final found = _dueSource == 'SMS' && _dueDay.text.trim().isNotEmpty;
    final text = found
        ? 'Found from your bank SMS' +
            (_totalDue != null ? '  •  Total due ₹' + _totalDue!.toStringAsFixed(0) : '') +
            (_minDue != null ? '  •  Min ₹' + _minDue!.toStringAsFixed(0) : '')
        : (_dueDay.text.trim().isEmpty
            ? 'Due date not found yet. Enter the day of the month it falls on.'
            : 'Set by you');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(found ? Icons.check_circle : Icons.info_outline, size: 14, color: found ? colors.emerald : colors.textMuted),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: TextStyle(color: colors.textMuted, fontSize: 11.5))),
        ],
      ),
    );
  }

  Widget _benefitsBox(AppThemeColors colors) {
    if ((_notes ?? '').isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.surfaceElevated, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Card benefits' + (_factsSource == 'AI' ? ' (AI estimate, verify with your bank)' : ''),
              style: TextStyle(color: colors.textMuted, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(_notes!, style: TextStyle(color: colors.textPrimary, fontSize: 12.5, height: 1.45)),
        ],
      ),
    );
  }

  Widget _section(AppThemeColors colors, IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 16, color: colors.emerald),
          const SizedBox(width: 8),
          Text(title.toUpperCase(),
              style: TextStyle(color: colors.textMuted, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
        ],
      ),
    );
  }

  InputDecoration _deco(AppThemeColors colors, String label, {String? hint, String? prefix}) {
    OutlineInputBorder b(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
      counterText: '',
      filled: true,
      fillColor: colors.surfaceElevated,
      labelStyle: TextStyle(color: colors.textMuted, fontSize: 13),
      hintStyle: TextStyle(color: colors.textMuted.withOpacity(0.7), fontSize: 12.5),
      enabledBorder: b(Colors.transparent),
      focusedBorder: b(colors.emerald, 1.5),
      border: b(Colors.transparent),
    );
  }

  Widget _field(String label, TextEditingController ctrl,
      {TextInputType? type, String? hint, int? maxLength, String? prefix, ValueChanged<String>? onChanged}) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        maxLength: maxLength,
        onChanged: onChanged,
        style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w600),
        decoration: _deco(colors, label, hint: hint, prefix: prefix),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const numType = TextInputType.numberWithOptions(decimal: true);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 10),
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: colors.border, borderRadius: BorderRadius.circular(4)),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.card == null ? 'Add credit card' : 'Edit credit card',
                      style: TextStyle(color: colors.textPrimary, fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  _section(colors, Icons.credit_card, 'Card'),
                  _field('Card name', _name, hint: 'e.g. HDFC Regalia'),
                  Row(children: [
                    Expanded(child: _field('Last 4 digits', _last4, type: TextInputType.number, maxLength: 4)),
                    const SizedBox(width: 12),
                    Expanded(child: _field('Credit limit', _limit, type: numType, prefix: '₹ ')),
                  ]),
                  _detectPanel(colors),
                  _section(colors, Icons.event_outlined, 'Billing cycle'),
                  Row(children: [
                    Expanded(child: _field('Statement day', _statementDay, type: TextInputType.number, maxLength: 2, hint: '1-31')),
                    const SizedBox(width: 12),
                    Expanded(child: _field('Due day', _dueDay, type: TextInputType.number, maxLength: 2, hint: '1-31', onChanged: (_) => _dueSource = 'MANUAL')),
                  ]),
                  _dueHint(colors),
                  if (_accounts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DropdownButtonFormField<int?>(
                        value: _accountId,
                        isExpanded: true,
                        dropdownColor: colors.surfaceElevated,
                        decoration: _deco(colors, 'Linked card account (live spend)'),
                        items: [
                          const DropdownMenuItem<int?>(value: null, child: Text('Not linked')),
                          ..._accounts.map((a) => DropdownMenuItem<int?>(value: a.id, child: Text(a.name))),
                        ],
                        onChanged: (v) => setState(() => _accountId = v),
                      ),
                    ),
                  _field('Outstanding amount (optional)', _used,
                      type: numType, prefix: '₹ ', hint: 'Blank = calculate from transactions'),
                  _section(colors, Icons.stars_rounded, 'Rewards'),
                  Row(children: [
                    Expanded(child: _field('Reward points', _points, type: numType)),
                    const SizedBox(width: 12),
                    Expanded(child: _field('Value per point', _pointValue, type: numType, prefix: '₹ ')),
                  ]),
                  _field('Best for', _bestFor, hint: 'e.g. Amazon, fuel, travel'),
                  _section(colors, Icons.flight_takeoff_rounded, 'Lounge access'),
                  DropdownButtonFormField<String>(
                    value: _lounge,
                    dropdownColor: colors.surfaceElevated,
                    decoration: _deco(colors, 'Lounge access'),
                    items: const [
                      DropdownMenuItem(value: 'NONE', child: Text('None')),
                      DropdownMenuItem(value: 'DOMESTIC', child: Text('Domestic')),
                      DropdownMenuItem(value: 'INTERNATIONAL', child: Text('International')),
                      DropdownMenuItem(value: 'BOTH', child: Text('Domestic + International')),
                    ],
                    onChanged: (v) => setState(() => _lounge = v ?? 'NONE'),
                  ),
                  const SizedBox(height: 12),
                  if (_lounge != 'NONE') _field('Lounge visits left', _visits, type: TextInputType.number),
                  _benefitsBox(colors),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(_error!, style: TextStyle(color: colors.ruby, fontSize: 12.5)),
                    ),
                ],
              ),
            ),
          ),
          // Sticky action bar
          Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                if (widget.card != null) ...[
                  IconButton(
                    onPressed: _delete,
                    tooltip: 'Delete card',
                    style: IconButton.styleFrom(
                      backgroundColor: colors.ruby.withOpacity(0.12),
                      padding: const EdgeInsets.all(14),
                    ),
                    icon: Icon(Icons.delete_outline, color: colors.ruby),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.emerald,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Save card', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
