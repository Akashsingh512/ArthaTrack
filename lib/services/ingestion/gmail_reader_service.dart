import 'dart:convert';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/gmail/v1.dart' as gmail;
import 'package:http/http.dart' as http;
import '../../data/models/transaction_model.dart';
import '../../data/repositories/account_repository.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/secure_storage/secure_storage_service.dart';
import '../parsing/bank_email_extractor.dart';
import '../parsing/transaction_parser_pipeline.dart';

class GoogleHttpClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client;

  GoogleHttpClient(this._headers, [http.Client? client]) : _client = client ?? http.Client();

  @override
  void close() => _client.close();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _client.send(request..headers.addAll(_headers));
  }
}

class GmailScanResult {
  final int scannedCount;
  final int importedCount;
  final int failedCount; // emails that could not be downloaded
  final String? errorMessage;

  const GmailScanResult({
    required this.scannedCount,
    required this.importedCount,
    this.failedCount = 0,
    this.errorMessage,
  });
}

class GmailReaderService {
  final GoogleSignIn _googleSignIn;
  final TransactionParserPipeline _pipeline;
  final TransactionRepository _transactionRepo;
  final AccountRepository _accountRepo;
  final CategoryRepository _categoryRepo;
  final SecureStorageService _secureStorage;
  final http.Client Function() _httpClientFactory;

  GoogleSignInAccount? _currentUser;
  bool _isScanning = false;
  String? _lastError;
  int _lastScannedCount = 0;

  /// Emails already read in this app session (including ones that were not transactions).
  final Set<String> _seenIds = {};
  DateTime? _lastAutoAttempt;

  GmailReaderService({
    GoogleSignIn? googleSignIn,
    TransactionParserPipeline? pipeline,
    TransactionRepository? transactionRepo,
    AccountRepository? accountRepo,
    CategoryRepository? categoryRepo,
    SecureStorageService? secureStorage,
    http.Client Function()? httpClientFactory,
  })  : _googleSignIn = googleSignIn ??
            GoogleSignIn(
              scopes: [
                'https://www.googleapis.com/auth/gmail.readonly',
                'email',
              ],
            ),
        _pipeline = pipeline ?? TransactionParserPipeline(),
        _transactionRepo = transactionRepo ?? TransactionRepository(),
        _accountRepo = accountRepo ?? AccountRepository(),
        _categoryRepo = categoryRepo ?? CategoryRepository(),
        _secureStorage = secureStorage ?? SecureStorageService(),
        _httpClientFactory = httpClientFactory ?? http.Client.new {
    _googleSignIn.onCurrentUserChanged.listen((account) {
      _currentUser = account;
    });
  }

  GoogleSignInAccount? get currentUser => _currentUser;
  bool get isSignedIn => _currentUser != null;
  bool get isScanning => _isScanning;
  String? get lastError => _lastError;
  int get lastScannedCount => _lastScannedCount;

  Future<GoogleSignInAccount?> signIn() async {
    _lastError = null;
    try {
      _currentUser = await _googleSignIn.signIn();
      if (_currentUser != null) await _secureStorage.setGmailAutoSync(true);
      return _currentUser;
    } catch (e) {
      _lastError = e.toString();
      print('Google Sign-In Error: $e');
      rethrow;
    }
  }

  /// Reconnects quietly after an app restart. Never shows a Google screen, and does
  /// nothing unless the user has connected Gmail before.
  Future<bool> restoreSession() async {
    if (_currentUser != null) return true;
    if (!await _secureStorage.getGmailAutoSync()) return false;
    _currentUser = await _googleSignIn.signInSilently();
    return _currentUser != null;
  }

  /// Imports bank emails that arrived since the last sync. Safe to call on every app open.
  Future<GmailScanResult?> autoSync() async {
    final now = DateTime.now();
    if (_isScanning) return null;
    if (_lastAutoAttempt != null && now.difference(_lastAutoAttempt!) < const Duration(minutes: 2)) {
      return null;
    }
    _lastAutoAttempt = now;
    if (!await restoreSession()) return null;

    final last = await _secureStorage.getGmailLastSync();
    // One day of overlap catches emails that were delivered late.
    final after = last?.subtract(const Duration(days: 1)) ?? now.subtract(const Duration(days: 14));
    final result = await scanEmails(maxEmails: 500, after: after);
    if (result.failedCount == 0) await _secureStorage.setGmailLastSync(now);
    return result;
  }

  Future<void> signOut() async {
    try {
      await _secureStorage.setGmailAutoSync(false);
      await _secureStorage.setGmailLastSync(null);
      _seenIds.clear();
      await _googleSignIn.signOut();
      _currentUser = null;
    } catch (e) {
      print('Google Sign-Out Error: $e');
    }
  }

  /// Scans transaction confirmation emails from Gmail (backward-compatible)
  Future<int> scanRecentEmails({int maxEmails = 100}) async {
    final result = await scanEmails(maxEmails: maxEmails);
    return result.importedCount;
  }

  /// Scans bank alert emails from Gmail with pagination and concurrent batching
  Future<GmailScanResult> scanEmails({int maxEmails = 100, DateTime? after}) async {
    if (_isScanning) {
      return const GmailScanResult(scannedCount: 0, importedCount: 0, errorMessage: 'Gmail sync is already running');
    }
    if (_currentUser == null) {
      // Attempt silent sign in if possible
      _currentUser = await _googleSignIn.signInSilently();
      if (_currentUser == null) {
        throw Exception('User is not signed in with Google');
      }
    }

    _isScanning = true;
    _lastScannedCount = 0;
    int importedCount = 0;
    int failedCount = 0;
    GoogleHttpClient? httpClient;

    try {
      final authHeaders = await _currentUser!.authHeaders;
      httpClient = GoogleHttpClient(authHeaders, _httpClientFactory());
      final gmailApi = gmail.GmailApi(httpClient);

      String? pageToken;
      final List<gmail.Message> allMessageRefs = [];

      // 1. Fetch message references with pagination up to maxEmails
      while (allMessageRefs.length < maxEmails) {
        final remaining = maxEmails - allMessageRefs.length;
        final batchSize = remaining > 100 ? 100 : remaining;

        final response = await gmailApi.users.messages.list(
          'me',
          q: BankEmailExtractor.searchQuery(after: after),
          maxResults: batchSize,
          pageToken: pageToken,
        );

        final messages = response.messages;
        if (messages == null || messages.isEmpty) {
          break;
        }

        allMessageRefs.addAll(messages);
        pageToken = response.nextPageToken;
        if (pageToken == null || pageToken.isEmpty) {
          break;
        }
      }

      // Skip emails that were already imported, or imported and then deleted by the user
      final knownIds = BankEmailExtractor.messageIdsIn([
        ...await _transactionRepo.getAllRawTextsSet(),
        ...await _transactionRepo.getDeletedRawTextsSet(),
      ]);
      allMessageRefs.removeWhere((m) => m.id == null || knownIds.contains(m.id) || _seenIds.contains(m.id));

      if (allMessageRefs.isEmpty) {
        return const GmailScanResult(scannedCount: 0, importedCount: 0);
      }

      final defaultAccount = await _accountRepo.getDefaultAccount();
      final accountId = defaultAccount?.id ?? 1;

      // 2. Fetch message details in concurrent batches (chunks of 5)
      const int chunkSize = 5;
      for (int i = 0; i < allMessageRefs.length; i += chunkSize) {
        final end = (i + chunkSize < allMessageRefs.length) ? i + chunkSize : allMessageRefs.length;
        final chunk = allMessageRefs.sublist(i, end);

        final fetchedMessages = await Future.wait(
          chunk.map((gmail.Message ref) async {
            final msgId = ref.id;
            if (msgId == null) return null;
            try {
              return await gmailApi.users.messages.get(
                'me',
                msgId,
                format: 'full',
              );
            } catch (e) {
              print('Error fetching email $msgId: $e');
              failedCount++;
              return null;
            }
          }),
        );

        for (final fullMsg in fetchedMessages) {
          if (fullMsg == null) continue;
          _lastScannedCount++;

          final messageId = fullMsg.id!;
          _seenIds.add(messageId);

          // 1. Only real bank senders; the Gmail search alone is not proof
          final bank = BankEmailExtractor.bankForSender(_header(fullMsg, 'From'));
          if (bank == null) continue;

          // 2. Reduce the email to its transaction sentence (drops OTPs, footers and notices)
          final text = BankEmailExtractor.extract(
            subject: _header(fullMsg, 'Subject'),
            bodies: _bodies(fullMsg),
            bank: bank,
          );
          if (text == null) continue;

          // 3. Parse through dual-engine pipeline
          final result = await _pipeline.processText(text);
          final parsed = result?.copyWith(
            rawText: '$text ${BankEmailExtractor.marker(messageId)}',
            paymentSource: (result.paymentSource ?? '').trim().isEmpty ? bank : result.paymentSource,
          );
          if (parsed != null && parsed.amount > 0.0) {
            final internalDateMs = int.tryParse(fullMsg.internalDate ?? '');
            final emailDate = (internalDateMs != null && internalDateMs > 0)
                ? DateTime.fromMillisecondsSinceEpoch(internalDateMs)
                : DateTime.now();

            // 4. Resolve payment source / bank account
            int resolvedAccountId = accountId;
            if (parsed.paymentSource != null && parsed.paymentSource!.trim().isNotEmpty) {
              final acc = await _accountRepo.getOrCreateAccountByName(parsed.paymentSource!.trim());
              resolvedAccountId = acc.id ?? accountId;
            }

            // 5. Category memory
            final rememberedCat = await _categoryRepo.getRememberedCategory(parsed.merchant)
                ?? await _transactionRepo.getCategoryForMerchant(parsed.merchant);
            final String finalCategory = (rememberedCat != null && rememberedCat.isNotEmpty)
                ? rememberedCat
                : parsed.category;

            final tx = TransactionModel.fromParsed(
              parsed: parsed.copyWith(category: finalCategory),
              accountId: resolvedAccountId,
              source: 'EMAIL',
              date: emailDate,
            );

            // 6. Cross-Channel Smart Deduplication (matches against SMS and Notifications by Ref ID, Amount, Merchant, Date)
            if (await _transactionRepo.insertIfNew(tx) == null) continue;
            importedCount++;
          }
        }
      }

      return GmailScanResult(
        scannedCount: _lastScannedCount,
        importedCount: importedCount,
        failedCount: failedCount,
      );
    } catch (e) {
      print('Gmail scan error: $e');
      rethrow;
    } finally {
      httpClient?.close();
      _isScanning = false;
    }
  }

  String _header(gmail.Message message, String name) {
    for (final h in message.payload?.headers ?? const <gmail.MessagePartHeader>[]) {
      if (h.name?.toLowerCase() == name.toLowerCase()) return h.value ?? '';
    }
    return '';
  }

  /// Body as text: plain part first, then the HTML part (many banks send only HTML).
  List<String> _bodies(gmail.Message message) {
    final plain = StringBuffer();
    final html = StringBuffer();

    void walk(gmail.MessagePart part) {
      final data = part.body?.data;
      final isAttachment = (part.filename ?? '').isNotEmpty;
      if (data != null && !isAttachment) {
        try {
          final decoded = utf8.decode(base64Url.decode(base64Url.normalize(data)), allowMalformed: true);
          if (part.mimeType == 'text/plain') plain.writeln(decoded);
          if (part.mimeType == 'text/html') html.writeln(decoded);
        } catch (_) {}
      }
      part.parts?.forEach(walk);
    }

    if (message.payload != null) walk(message.payload!);
    return [
      BankEmailExtractor.plainToText(plain.toString()),
      BankEmailExtractor.htmlToText(html.toString()),
    ].where((t) => t.isNotEmpty).toList();
  }
}
