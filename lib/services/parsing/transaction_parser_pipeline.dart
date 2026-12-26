import '../../core/constants/indian_banking_constants.dart';
import '../../data/models/parsed_transaction.dart';
import '../../data/secure_storage/secure_storage_service.dart';
import '../cards/card_due_scanner.dart';
import 'engine_a_ai_parser.dart';
import 'engine_b_regex_parser.dart';

class TransactionParserPipeline {
  final SecureStorageService _secureStorage;

  TransactionParserPipeline({SecureStorageService? secureStorage})
      : _secureStorage = secureStorage ?? SecureStorageService();

  /// Orchestrates parsing with Engine A (Primary BYOK AI) and Engine B (Fallback Offline Regex)
  Future<ParsedTransaction?> processText(String rawText, {String? packageName}) async {
    if (rawText.trim().isEmpty) return null;

    // 0. ABSOLUTE SECURITY SHIELD: Never parse or transmit any OTP or authentication message
    if (IndianBankingConstants.otpBlocklistRegex.hasMatch(rawText)) {
      return null;
    }

    // 0.05 CARD DUE CAPTURE: bill notices are not transactions, but they tell us the due date
    // of a saved credit card. Fire-and-forget, never blocks or breaks parsing.
    CardDueScanner.capture(rawText);

    // 0.1 PROMOTIONAL SHIELD: Drop non-transactional EMI offers and loan pitches
    if (IndianBankingConstants.promotionalBlocklistRegex.hasMatch(rawText)) {
      return null;
    }

    // 0.2 FINANCIAL CUE GUARD: If neither income nor expense keywords exist, skip LLM/regex
    final lower = rawText.toLowerCase();
    if (!IndianBankingConstants.incomeTriggerRegex.hasMatch(lower) &&
        !IndianBankingConstants.expenseTriggerRegex.hasMatch(lower)) {
      return null;
    }

    final hasApiKey = await _secureStorage.hasActiveApiKey();

    // 1. Attempt Primary: Engine A (User AI Key)
    if (hasApiKey) {
      try {
        final apiKey = await _secureStorage.getActiveApiKey();
        final provider = await _secureStorage.getAiProvider();

        if (apiKey != null && apiKey.isNotEmpty) {
          final aiParsed = await EngineAAiParser.parse(
            rawText: rawText,
            apiKey: apiKey,
            provider: provider,
            bedrockModel: await _secureStorage.getBedrockModel(),
            bedrockRegion: await _secureStorage.getBedrockRegion(),
          );

          if (aiParsed != null && aiParsed.amount > 0) {
            return _withSenderBank(aiParsed, rawText, packageName);
          }
        }
      } catch (e) {
        // Log & proceed to offline fallback
        print('Pipeline: Engine A failed, falling back to Engine B: $e');
      }
    }

    // 2. Attempt Fallback: Engine B (Offline Heuristic / Regex)
    final regexParsed = EngineBRegexParser.parse(rawText, packageName: packageName);
    return regexParsed == null ? null : _withSenderBank(regexParsed, rawText, packageName);
  }

  /// When the message text does not name the bank, use the SMS sender (e.g. "VM-HDFCBK").
  /// Live capture and inbox sync both come through here, so both pick the same account.
  ParsedTransaction _withSenderBank(ParsedTransaction parsed, String rawText, String? sender) {
    if ((parsed.paymentSource ?? '').trim().isNotEmpty || sender == null) return parsed;
    if (IndianBankingConstants.getBankFromHeader(sender) == null) return parsed;
    final source = EngineBRegexParser.parse(rawText, senderHeader: sender)?.paymentSource;
    return source == null ? parsed : parsed.copyWith(paymentSource: source);
  }
}
