import 'package:flutter/services.dart';

import '../../core/constants/indian_banking_constants.dart';
import '../../data/models/transaction_model.dart';
import '../../data/repositories/account_repository.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../cards/card_due_scanner.dart';
import '../parsing/transaction_parser_pipeline.dart';

enum SmsSyncStatus { success, permissionDenied, error }

class SmsSyncResult {
  final SmsSyncStatus status;
  final int importedCount;
  final int scannedCount;
  final String? errorMessage;

  const SmsSyncResult({
    required this.status,
    required this.importedCount,
    required this.scannedCount,
    this.errorMessage,
  });
}

typedef SmsSyncProgressCallback = void Function(
  int processedCount,
  int totalCount,
  int importedCount,
);

class SmsSyncService {
  static const MethodChannel _channel = MethodChannel(
    'com.arthatrack.app/sms_reader',
  );

  final TransactionParserPipeline _pipeline;
  final TransactionRepository _transactionRepo;
  final AccountRepository _accountRepo;
  final CategoryRepository _categoryRepo;

  static Future<SmsSyncResult>? _activeSyncFuture;
  static bool get isSyncing => _activeSyncFuture != null;
  bool get isCurrentSyncing => isSyncing;

  SmsSyncService({
    TransactionParserPipeline? pipeline,
    TransactionRepository? transactionRepo,
    AccountRepository? accountRepo,
    CategoryRepository? categoryRepo,
  }) : _pipeline = pipeline ?? TransactionParserPipeline(),
       _transactionRepo = transactionRepo ?? TransactionRepository(),
       _accountRepo = accountRepo ?? AccountRepository(),
       _categoryRepo = categoryRepo ?? CategoryRepository();

  /// Checks if SMS read permission is granted by the user
  Future<bool> isPermissionGranted() async {
    try {
      final bool? granted = await _channel.invokeMethod<bool>(
        'checkSmsPermission',
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Prompts runtime permission dialog to read incoming and inbox SMS
  Future<bool> requestPermission() async {
    try {
      final bool? granted = await _channel.invokeMethod<bool>(
        'requestSmsPermission',
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system application details settings page
  Future<void> openAppSettings() async {
    try {
      await _channel.invokeMethod('openAppSettings');
    } catch (_) {}
  }

  /// Scans recent bank and UPI SMS messages from inbox and imports valid financial transactions.
  /// If a sync is already in progress, awaits the in-flight sync rather than throwing an error.
  Future<SmsSyncResult> syncInbox({
    int limit = 0,
    DateTime? startDate,
    DateTime? endDate,
    bool isSilent = false,
    SmsSyncProgressCallback? onProgress,
  }) async {
    if (_activeSyncFuture != null) {
      try {
        return await _activeSyncFuture!;
      } catch (_) {
        return const SmsSyncResult(
          status: SmsSyncStatus.success,
          importedCount: 0,
          scannedCount: 0,
        );
      }
    }

    final future = _doSyncInbox(
      limit: limit,
      startDate: startDate,
      endDate: endDate,
      isSilent: isSilent,
      onProgress: onProgress,
    );
    _activeSyncFuture = future;

    try {
      return await future;
    } finally {
      _activeSyncFuture = null;
    }
  }

  /// Cancels any active or stale SMS sync notification in the Android status bar
  Future<void> cancelSyncNotification() async {
    try {
      await _channel.invokeMethod('cancelSyncNotification');
    } catch (_) {}
  }

  Future<SmsSyncResult> _doSyncInbox({
    required int limit,
    DateTime? startDate,
    DateTime? endDate,
    bool isSilent = false,
    SmsSyncProgressCallback? onProgress,
  }) async {
    try {
      // 1. Verify or prompt for SMS permission
      var hasPermission = await isPermissionGranted();
      if (!hasPermission) {
        hasPermission = await requestPermission();
        if (!hasPermission) {
          return const SmsSyncResult(
            status: SmsSyncStatus.permissionDenied,
            importedCount: 0,
            scannedCount: 0,
            errorMessage: 'SMS permission was denied. Please grant permission to sync bank transactions.',
          );
        }
      }

      // 2. Fetch SMS messages from native Telephony Provider
      final Map<String, dynamic> channelArgs = {'limit': limit};
      if (startDate != null) {
        channelArgs['startDate'] = startDate.millisecondsSinceEpoch;
      }
      if (endDate != null) {
        channelArgs['endDate'] = endDate.millisecondsSinceEpoch;
      }

      final List<dynamic>? rawMessages = await _channel
          .invokeMethod<List<dynamic>>('readInboxSms', channelArgs)
          .timeout(const Duration(minutes: 3));

      if (rawMessages == null || rawMessages.isEmpty) {
        return const SmsSyncResult(
          status: SmsSyncStatus.success,
          importedCount: 0,
          scannedCount: 0,
        );
      }

      final defaultAccount = await _accountRepo.getDefaultAccount();
      final accountId = defaultAccount?.id ?? 1;

      int importedCount = 0;
      int scannedCount = rawMessages.length;
      int processedCount = 0;
      final seenAccountsWithBalance = <int>{};
      // Newest 'Avl bal' per account, applied AFTER all imports so imported transactions are not double counted
      final balanceSnapshots = <int, double>{};
      final balanceSnapshotTimes = <int, DateTime>{};

      // 2.2 PRE-LOAD IN-MEMORY CHECKPOINT & DELETED BLACKLIST: Instant resume from where it stopped
      final existingRawTexts = await _transactionRepo.getAllRawTextsSet();
      final deletedRawTexts = await _transactionRepo.getDeletedRawTextsSet();

      onProgress?.call(0, scannedCount, 0);

      // 2.3 Post ongoing background notification ONLY for user-initiated manual sync
      if (!isSilent) {
        try {
          _channel.invokeMethod('updateSyncNotification', {
            'title': 'ArthaTrack SMS Sync',
            'message': 'Scanning $scannedCount messages...',
            'progress': 0,
            'max': scannedCount,
            'isOngoing': true,
          });
        } catch (_) {}
      }

      try {
        for (final item in rawMessages) {
          processedCount++;
          onProgress?.call(processedCount, scannedCount, importedCount);
          if (item is! Map) continue;
          final sender = item['sender']?.toString() ?? '';
          final body = item['body']?.toString() ?? '';
          final dateMs = item['date'];

          final trimmedBody = body.trim();
          if (trimmedBody.isEmpty) continue;

          // FAST CHECKPOINT RESUME: Skip messages already in database or blacklisted by user in 0.001ms
          if (existingRawTexts.contains(trimmedBody) || deletedRawTexts.contains(trimmedBody)) {
            continue;
          }

          // Update ongoing Android notification every 25 messages (only for manual sync)
          if (!isSilent && (processedCount % 25 == 0 || processedCount == scannedCount)) {
            try {
              _channel.invokeMethod('updateSyncNotification', {
                'title': 'ArthaTrack SMS Sync',
                'message':
                    'Scanned $processedCount of $scannedCount messages ($importedCount new)...',
                'progress': processedCount,
                'max': scannedCount,
                'isOngoing': true,
              });
            } catch (_) {}
          }

          // 3. STRICT SECURITY SHIELD: Drop any OTP or verification code messages unconditionally
          if (IndianBankingConstants.otpBlocklistRegex.hasMatch(body)) {
            continue;
          }

          // 3.05 MANDATE PRE-DEBIT & REGISTRATION SHIELD: Drop informational mandate notices (0 money moved)
          if (IndianBankingConstants.mandateNoticeBlocklistRegex.hasMatch(
            body,
          )) {
            continue;
          }

          // 3.05b Capture card due dates from bill notices before they are dropped
          await CardDueScanner.capture(
            body,
            at: (dateMs is int && dateMs > 0) ? DateTime.fromMillisecondsSinceEpoch(dateMs) : null,
          );

          // 3.1 PROMOTIONAL & EMI SHIELD: Drop non-transactional marketing and EMI pitches
          if (IndianBankingConstants.promotionalBlocklistRegex.hasMatch(body)) {
            continue;
          }

          // 3.2 TRANSACTION PRE-FILTER: Drop non-financial chat, delivery, and notice messages
          final lower = body.toLowerCase();
          if (!IndianBankingConstants.incomeTriggerRegex.hasMatch(lower) &&
              !IndianBankingConstants.expenseTriggerRegex.hasMatch(lower)) {
            continue;
          }

          // 4. Parse via Dual-Engine (AI or Local Regex Heuristics)
          final parsed = await _pipeline.processText(body, packageName: sender);
          if (parsed != null && parsed.amount > 0.0) {
            DateTime? txDate;
            if (dateMs is int && dateMs > 0) {
              txDate = DateTime.fromMillisecondsSinceEpoch(dateMs);
            }

            if (startDate != null &&
                txDate != null &&
                txDate.isBefore(startDate)) {
              continue;
            }
            if (endDate != null && txDate != null && txDate.isAfter(endDate)) {
              continue;
            }

            int resolvedAccountId = accountId;
            if (parsed.paymentSource != null &&
                parsed.paymentSource!.trim().isNotEmpty) {
              final acc = await _accountRepo.getOrCreateAccountByName(
                parsed.paymentSource!.trim(),
              );
              resolvedAccountId = acc.id ?? accountId;
            }

            final rememberedCat =
                await _categoryRepo.getRememberedCategory(parsed.merchant) ??
                await _transactionRepo.getCategoryForMerchant(parsed.merchant);
            final String finalCategory =
                (rememberedCat != null && rememberedCat.isNotEmpty)
                ? rememberedCat
                : parsed.category;

            final tx = TransactionModel.fromParsed(
              parsed: parsed.copyWith(category: finalCategory),
              accountId: resolvedAccountId,
              source: 'SMS',
              date: txDate,
            );

            // 4.1 Update Account Balance from Bank SMS if available balance is present (Savings / Bank accounts only)
            if (parsed.updatedBalance != null && parsed.updatedBalance! > 0) {
              final acc = await _accountRepo.getAccountById(resolvedAccountId);
              if (acc != null && !acc.isCreditCard) {
                if (!seenAccountsWithBalance.contains(resolvedAccountId)) {
                  seenAccountsWithBalance.add(resolvedAccountId);
                  balanceSnapshots[resolvedAccountId] = parsed.updatedBalance!;
                  balanceSnapshotTimes[resolvedAccountId] = txDate ?? DateTime.now();
                }
              }
            }

            // 5. Smart Deduplication: Drop if exact, matching UPI ref, or within time window
            final isDup = await _transactionRepo.isDuplicate(tx);
            if (isDup) continue;

            await _transactionRepo.insertTransaction(tx);
            existingRawTexts.add(trimmedBody);
            importedCount++;
            onProgress?.call(processedCount, scannedCount, importedCount);
          }
        }
      } finally {
        if (!isSilent) {
          try {
            await _channel.invokeMethod('cancelSyncNotification');
          } catch (_) {}
        }
      }

      // 6. Set each account to its real bank balance (from the newest SMS), now that every import is done.
      // Skipped when a newer transaction already exists, so an old date-range sync cannot roll a balance back.
      for (final entry in balanceSnapshots.entries) {
        try {
          final latest = await _transactionRepo.getLatestTransactionDate(entry.key);
          final snapAt = balanceSnapshotTimes[entry.key];
          if (latest != null && snapAt != null && snapAt.isBefore(latest.subtract(const Duration(minutes: 1)))) {
            continue;
          }
          await _accountRepo.updateBalance(entry.key, entry.value);
        } catch (_) {}
      }

      return SmsSyncResult(
        status: SmsSyncStatus.success,
        importedCount: importedCount,
        scannedCount: scannedCount,
      );
    } catch (e) {
      return SmsSyncResult(
        status: SmsSyncStatus.error,
        importedCount: 0,
        scannedCount: 0,
        errorMessage: e.toString(),
      );
    }
  }
}
