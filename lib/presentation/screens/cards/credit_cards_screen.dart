import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_haptics.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/models/account_model.dart';
import '../../../data/models/credit_card_model.dart';
import '../../../data/repositories/account_repository.dart';
import '../../../data/repositories/credit_card_repository.dart';
import '../../../services/ai/card_advisor_service.dart';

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
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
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

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        elevation: 0,
        iconTheme: IconThemeData(color: colors.textPrimary),
        title: Text('Credit Cards',
            style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: colors.emerald,
        foregroundColor: Colors.white,
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: const Text('Add card'),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: colors.emerald))
          : RefreshIndicator(
              color: colors.emerald,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  if (_cards.isEmpty)
                    _emptyState(colors)
                  else ...[
                    _totalsCard(colors, totalLimit, totalUsed, totalPoints),
                    const SizedBox(height: 12),
                    ..._cards.map((s) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _cardTile(colors, s),
                        )),
                    _aiCard(colors),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _emptyState(AppThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          Icon(Icons.credit_card, size: 56, color: colors.textMuted),
          const SizedBox(height: 12),
          Text('No cards yet',
              style: TextStyle(color: colors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Add a card to track its limit, due date, points and lounge access.',
              textAlign: TextAlign.center, style: TextStyle(color: colors.textMuted, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _totalsCard(AppThemeColors colors, double limit, double used, double pointsWorth) {
    final avail = (limit - used) < 0 ? 0.0 : (limit - used);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          _stat(colors, 'Total limit', IndianCurrencyFormatter.formatCompact(limit)),
          _stat(colors, 'Used', IndianCurrencyFormatter.formatCompact(used)),
          _stat(colors, 'Available', IndianCurrencyFormatter.formatCompact(avail)),
          _stat(colors, 'Points worth', IndianCurrencyFormatter.formatCompact(pointsWorth)),
        ],
      ),
    );
  }

  Widget _stat(AppThemeColors colors, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: colors.textMuted, fontSize: 10.5)),
        ],
      ),
    );
  }

  Widget _cardTile(AppThemeColors colors, CreditCardSummary s) {
    final c = s.card;
    final days = s.daysToDue;
    final due = c.nextDueDate();
    final dueColor = days == null
        ? colors.textMuted
        : (days <= 3 ? colors.ruby : (days <= 7 ? colors.amber : colors.emerald));
    final utilColor = s.utilization > 0.7 ? colors.ruby : (s.utilization > 0.3 ? colors.amber : colors.emerald);

    return InkWell(
      onTap: () => _openEditor(c),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.credit_card, size: 20, color: colors.royalBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.last4 != null && c.last4!.isNotEmpty ? '${c.name} •• ${c.last4}' : c.name,
                    style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 15),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.edit_outlined, size: 16, color: colors.textMuted),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: s.utilization,
                minHeight: 7,
                backgroundColor: colors.borderSubtle,
                valueColor: AlwaysStoppedAnimation(utilColor),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Used ${IndianCurrencyFormatter.format(s.used, showDecimals: false)}${s.usedIsManual ? ' (manual)' : ''}',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
                Text(
                  c.creditLimit > 0
                      ? 'Left ${IndianCurrencyFormatter.format(s.available, showDecimals: false)} of ${IndianCurrencyFormatter.formatCompact(c.creditLimit)}'
                      : 'Limit not set',
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip(
                  colors,
                  Icons.event,
                  due == null
                      ? 'Due date not set'
                      : 'Due ${due.day}/${due.month}${days == null ? '' : (days == 0 ? ' (today)' : ' (in $days d)')}',
                  dueColor,
                ),
                _chip(
                  colors,
                  Icons.stars,
                  '${c.pointsBalance.toStringAsFixed(0)} pts ≈ ${IndianCurrencyFormatter.format(c.pointsWorth, showDecimals: false)}',
                  colors.amber,
                ),
                _chip(
                  colors,
                  Icons.flight,
                  c.hasLounge
                      ? '${c.loungeLabel}${c.loungeVisitsLeft != null ? ' • ${c.loungeVisitsLeft} left' : ''}'
                      : 'No lounge',
                  c.hasLounge ? colors.indigo : colors.textMuted,
                ),
              ],
            ),
            if ((c.bestFor ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Best for: ${c.bestFor}', style: TextStyle(color: colors.textSecondary, fontSize: 12.5)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chip(AppThemeColors colors, IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _aiCard(AppThemeColors colors) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.aiEngine.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, size: 18, color: colors.aiEngine),
              const SizedBox(width: 8),
              Expanded(
                child: Text('AI card advisor',
                    style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              TextButton(
                onPressed: _aiLoading ? null : _askAi,
                child: _aiLoading
                    ? SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: colors.aiEngine))
                    : Text(_aiText == null ? 'Analyse' : 'Refresh'),
              ),
            ],
          ),
          if (_aiText == null && _aiError == null && !_aiLoading)
            Text(
              'Which card to use for what, what your points are worth, and lounge access. '
              'Uses your own AI key; only card names, limits and points are sent.',
              style: TextStyle(color: colors.textMuted, fontSize: 12.5),
            ),
          if (_aiError != null) Text(_aiError!, style: TextStyle(color: colors.ruby, fontSize: 12.5)),
          if (_aiText != null) ...[
            Text(_aiText!, style: TextStyle(color: colors.textPrimary, fontSize: 13, height: 1.45)),
            const SizedBox(height: 8),
            Text('AI answers come from general knowledge and can be outdated. Confirm with your bank.',
                style: TextStyle(color: colors.textMuted, fontSize: 11)),
          ],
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
  String? _error;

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

  Future<void> _fillWithAi() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter the card name first (e.g. HDFC Regalia).');
      return;
    }
    setState(() {
      _lookingUp = true;
      _error = null;
    });
    try {
      final facts = await _advisor.lookup(_name.text.trim());
      if (!mounted) return;
      setState(() {
        if ((facts.bestFor ?? '').isNotEmpty) _bestFor.text = facts.bestFor!;
        _lounge = facts.loungeAccess;
        if (facts.pointValue != null) _pointValue.text = facts.pointValue.toString();
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('AI suggestion: ${facts.notes ?? 'filled'}. Please verify with your bank.'),
      ));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _lookingUp = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Card name is required.');
      return;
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
      notes: widget.card?.notes,
      updatedAt: DateTime.now().toIso8601String(),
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

  Widget _field(String label, TextEditingController ctrl,
      {TextInputType? type, String? hint, int? maxLength}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        keyboardType: type,
        maxLength: maxLength,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          counterText: '',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const numType = TextInputType.numberWithOptions(decimal: true);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.card == null ? 'Add credit card' : 'Edit credit card',
                style: TextStyle(color: colors.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            _field('Card name', _name, hint: 'e.g. HDFC Regalia'),
            Row(children: [
              Expanded(child: _field('Last 4 digits', _last4, type: TextInputType.number, maxLength: 4)),
              const SizedBox(width: 12),
              Expanded(child: _field('Credit limit (₹)', _limit, type: numType)),
            ]),
            Row(children: [
              Expanded(child: _field('Statement day (1-31)', _statementDay, type: TextInputType.number, maxLength: 2)),
              const SizedBox(width: 12),
              Expanded(child: _field('Due day (1-31)', _dueDay, type: TextInputType.number, maxLength: 2)),
            ]),
            if (_accounts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<int?>(
                  value: _accountId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Link to tracked card account (for live spend)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Not linked')),
                    ..._accounts.map((a) => DropdownMenuItem<int?>(value: a.id, child: Text(a.name))),
                  ],
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              ),
            _field('Amount used / outstanding (₹), optional', _used,
                type: numType, hint: 'Leave blank to calculate from transactions'),
            Row(children: [
              Expanded(child: _field('Reward points', _points, type: numType)),
              const SizedBox(width: 12),
              Expanded(child: _field('₹ per point', _pointValue, type: numType)),
            ]),
            DropdownButtonFormField<String>(
              value: _lounge,
              decoration: InputDecoration(
                labelText: 'Lounge access',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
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
            _field('Best for', _bestFor, hint: 'e.g. Amazon, fuel, travel'),
            OutlinedButton.icon(
              onPressed: _lookingUp ? null : _fillWithAi,
              icon: _lookingUp
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_awesome, size: 16),
              label: const Text('Suggest lounge / best use with AI'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: colors.ruby, fontSize: 12.5)),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.card != null)
                  TextButton(
                    onPressed: _delete,
                    child: Text('Delete', style: TextStyle(color: colors.ruby)),
                  ),
                const Spacer(),
                FilledButton(onPressed: _save, child: const Text('Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
