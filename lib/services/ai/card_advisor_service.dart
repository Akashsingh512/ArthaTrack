import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/constants/app_constants.dart';
import '../../data/models/credit_card_model.dart';
import '../../data/secure_storage/secure_storage_service.dart';

class CardFacts {
  final String? bestFor;
  final String loungeAccess; // NONE, DOMESTIC, INTERNATIONAL, BOTH
  final double? pointValue;
  final String? notes;

  const CardFacts({this.bestFor, required this.loungeAccess, this.pointValue, this.notes});
}

/// Uses the user's own BYOK AI key (Gemini / Groq / Bedrock) to advise on cards.
/// Only card names, limits and point balances are sent. Never card numbers.
class CardAdvisorService {
  static const Duration _timeout = Duration(seconds: 40);
  final SecureStorageService _storage;

  CardAdvisorService({SecureStorageService? storage}) : _storage = storage ?? SecureStorageService();

  static const String _adviceSystem = '''
You are a credit card rewards advisor for an Indian user. You get a list of their credit cards
with limit, amount used, points balance and notes. Reply in short plain text (no markdown tables, max ~180 words):
1) For each card: one line on what it is best used for (use the card's known reward structure, and the user's own notes).
2) What the points are roughly worth and the best way to redeem them.
3) Which cards have lounge access, if known.
4) Any warning (high utilisation above 30%, due date soon).
You are working from general knowledge of Indian cards, which may be outdated. If you are not sure about a card, say so
instead of guessing, and tell the user to confirm with the bank.
''';

  static const String _factsSystem = '''
You are an expert on Indian credit cards. Given a card name, return ONLY valid JSON:
{"best_for":"short phrase e.g. online shopping, fuel, travel","lounge_access":"NONE|DOMESTIC|INTERNATIONAL|BOTH","point_value_inr":0.25,"notes":"one short line on reward rate / lounge rule"}
If you are not sure about the card, use "lounge_access":"NONE", point_value_inr null, and say "unverified" in notes. Never invent.
''';

  Future<String> advise(List<CreditCardSummary> cards) async {
    final lines = cards.map((s) {
      final c = s.card;
      final due = s.daysToDue;
      return '- ${c.name}: limit ${c.creditLimit.toStringAsFixed(0)}, used ${s.used.toStringAsFixed(0)}, '
          'points ${c.pointsBalance.toStringAsFixed(0)} (~Rs ${c.pointValue}/pt), '
          'lounge: ${c.loungeAccess}${c.loungeVisitsLeft != null ? ' (${c.loungeVisitsLeft} visits left)' : ''}, '
          'due in ${due ?? 'unknown'} days'
          '${(c.bestFor ?? '').isNotEmpty ? ', user says best for: ${c.bestFor}' : ''}';
    }).join('\n');
    return _ask(_adviceSystem, 'My cards:\n$lines');
  }

  Future<CardFacts> lookup(String cardName) async {
    final text = await _ask(_factsSystem, 'Card: $cardName');
    var clean = text.trim();
    if (clean.startsWith('```')) {
      clean = clean.replaceFirst(RegExp(r'^```(?:json)?\s*'), '').replaceFirst(RegExp(r'\s*```$'), '').trim();
    }
    final map = jsonDecode(clean) as Map<String, dynamic>;
    final lounge = (map['lounge_access'] as String? ?? 'NONE').toUpperCase();
    return CardFacts(
      bestFor: map['best_for'] as String?,
      loungeAccess: const ['NONE', 'DOMESTIC', 'INTERNATIONAL', 'BOTH'].contains(lounge) ? lounge : 'NONE',
      pointValue: (map['point_value_inr'] as num?)?.toDouble(),
      notes: map['notes'] as String?,
    );
  }

  Future<String> _ask(String system, String user) async {
    final key = await _storage.getActiveApiKey();
    if (key == null || key.trim().isEmpty) {
      throw Exception('No AI key set. Add one in Settings to use the card advisor.');
    }
    final provider = await _storage.getAiProvider();
    if (provider == AppConstants.providerGroq) return _groq(key.trim(), system, user);
    if (provider == AppConstants.providerBedrock) {
      return _bedrock(key.trim(), system, user, await _storage.getBedrockModel(), await _storage.getBedrockRegion());
    }
    return _gemini(key.trim(), system, user);
  }

  Future<String> _gemini(String key, String system, String user) async {
    const models = ['gemini-flash-latest', 'gemini-flash-lite-latest', 'gemini-2.5-flash'];
    Object? lastError;
    for (final model in models) {
      try {
        final res = await http
            .post(
              Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$key'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'contents': [
                  {
                    'parts': [
                      {'text': '$system\n\n$user'}
                    ]
                  }
                ],
                'generationConfig': {'temperature': 0.3},
              }),
            )
            .timeout(_timeout);
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final text = data['candidates']?[0]?['content']?['parts']?[0]?['text'] as String?;
          if (text != null && text.trim().isNotEmpty) return text.trim();
        } else {
          lastError = 'Gemini status ${res.statusCode}';
        }
      } catch (e) {
        lastError = e;
      }
    }
    throw Exception('AI request failed: $lastError');
  }

  Future<String> _groq(String key, String system, String user) async {
    final res = await http
        .post(
          Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $key'},
          body: jsonEncode({
            'model': AppConstants.defaultGroqModel,
            'messages': [
              {'role': 'system', 'content': system},
              {'role': 'user', 'content': user},
            ],
            'temperature': 0.3,
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) throw Exception('Groq status ${res.statusCode}');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final text = data['choices']?[0]?['message']?['content'] as String?;
    if (text == null || text.trim().isEmpty) throw Exception('Empty AI response');
    return text.trim();
  }

  Future<String> _bedrock(String key, String system, String user, String model, String region) async {
    final auth = key.toLowerCase().startsWith('bearer ') ? key : 'Bearer $key';
    final res = await http
        .post(
          Uri.parse('https://bedrock-runtime.$region.amazonaws.com/model/$model/converse'),
          headers: {'Content-Type': 'application/json', 'Authorization': auth},
          body: jsonEncode({
            'system': [
              {'text': system}
            ],
            'messages': [
              {
                'role': 'user',
                'content': [
                  {'text': user}
                ]
              }
            ],
            'inferenceConfig': {'temperature': 0.3, 'maxTokens': 1000},
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) throw Exception('Bedrock status ${res.statusCode}');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final text = data['output']?['message']?['content']?[0]?['text'] as String?;
    if (text == null || text.trim().isEmpty) throw Exception('Empty AI response');
    return text.trim();
  }
}
