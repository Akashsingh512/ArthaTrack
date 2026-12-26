import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../../lib/data/database/app_database.dart';
import '../../lib/data/models/transaction_model.dart';
import '../../lib/data/repositories/account_repository.dart';
import '../../lib/data/repositories/transaction_repository.dart';
import '../../lib/services/ingestion/gmail_reader_service.dart';
import '../../lib/services/ingestion/notification_listener_channel.dart';
import '../../lib/services/ingestion/sms_sync_service.dart';

class FakeAccount extends Fake implements GoogleSignInAccount {
  @override
  Future<Map<String, String>> get authHeaders async => {'Authorization': 'Bearer test'};
}

class FakeSignIn extends Fake implements GoogleSignIn {
  int silentCalls = 0;
  @override
  Stream<GoogleSignInAccount?> get onCurrentUserChanged => const Stream.empty();
  @override
  Future<GoogleSignInAccount?> signIn() async => FakeAccount();
  @override
  Future<GoogleSignInAccount?> signInSilently({bool suppressErrors = true, bool reAuthenticate = false}) async {
    silentCalls++;
    return FakeAccount();
  }
}

/// Just enough of the Gmail API: message list and message get.
class FakeGmail {
  final Map<String, Map<String, dynamic>> mails = {};
  final Set<String> broken = {};
  int downloads = 0;

  void add(String id, String from, String html, DateTime at) => mails[id] = {
        'id': id,
        'internalDate': '${at.millisecondsSinceEpoch}',
        'payload': {
          'mimeType': 'multipart/alternative',
          'headers': [
            {'name': 'From', 'value': from},
            {'name': 'Subject', 'value': 'Transaction alert'},
          ],
          'parts': [
            {'mimeType': 'text/html', 'body': {'data': base64Url.encode(utf8.encode(html)).replaceAll('=', '')}},
          ],
        },
      };

  http.Client client() => MockClient((req) async {
        final id = req.url.pathSegments.last;
        const headers = {'content-type': 'application/json; charset=utf-8'};
        if (id == 'messages') {
          return http.Response(jsonEncode({'messages': [for (final k in mails.keys) {'id': k}]}), 200, headers: headers);
        }
        downloads++;
        if (broken.contains(id)) return http.Response('{}', 500, headers: headers);
        return http.Response(jsonEncode(mails[id]), 200, headers: headers);
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final repo = TransactionRepository();
  final at = DateTime(2027, 1, 2, 10);
  late Directory dir;
  late FakeGmail gmail;
  late FakeSignIn signIn;
  var inbox = <Map<String, Object>>[];
  var pending = <Map<String, Object>>[];

  Map<String, Object> sms(String body, {DateTime? date, String sender = 'VM-HDFCBK'}) =>
      {'sender': sender, 'body': body, 'date': (date ?? at).millisecondsSinceEpoch};
  Map<String, Object> live(String body, {DateTime? date, String sender = 'VM-HDFCBK', int id = 1}) => {
        'id': id, 'packageName': 'sms.provider.telephony', 'title': sender, 'text': body, 'bigText': body,
        'subText': 'SMS', 'postTime': (date ?? at).millisecondsSinceEpoch,
      };
  GmailReaderService reader() => GmailReaderService(googleSignIn: signIn, httpClientFactory: gmail.client);
  Future<List<TransactionModel>> all() => repo.getAllTransactions();
  Future<void> syncSms() async =>
      expect((await SmsSyncService().syncInbox(limit: 50, isSilent: true)).status, SmsSyncStatus.success);
  String upiMail(String amount, String ref, [String shop = 'RAJU TEA']) =>
      '<p>Dear Customer,</p><p>Rs.$amount has been debited from account 1234 to VPA q1@ybl $shop on 02-01-27.</p>'
      '<p>Your UPI transaction reference number is $ref.</p><p>Never share your OTP.</p>';
  const from = 'HDFC Bank InstaAlerts <alerts@hdfcbank.net>';

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    dir = await Directory.systemTemp.createTemp('arthatrack_flow');
    await databaseFactory.setDatabasesPath(dir.path);
    messenger.setMockMethodCallHandler(const MethodChannel('com.arthatrack.app/sms_reader'),
        (c) async => c.method == 'readInboxSms' ? inbox : true);
    messenger.setMockMethodCallHandler(const MethodChannel('com.arthatrack.app/notification_control'),
        (c) async => c.method == 'getPendingNotifications' ? pending : true);
  });
  tearDownAll(() async {
    await (await AppDatabase.instance.database).close();
    await dir.delete(recursive: true);
  });
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    final db = await AppDatabase.instance.database;
    await db.delete('transactions');
    await db.delete('deleted_transactions');
    await db.update('accounts', {'balance': 0.0});
    gmail = FakeGmail();
    signIn = FakeSignIn();
    inbox = [];
    pending = [];
  });

  const noRef = 'Rs 600.00 debited from HDFC Bank A/c XX1234 on 02-01-27 to RAJU STORES.';

  group('SMS duplicates', () {
    test('live capture then inbox sync adds one', () async {
      pending = [live(noRef)];
      await NotificationListenerChannel().drainPendingNotifications();
      inbox = [sms(noRef, date: at.add(const Duration(minutes: 3)))];
      await syncSms();
      final rows = await all();
      expect(rows, hasLength(1));
      expect(rows.single.rawText, noRef);
    });

    test('live capture and inbox sync at the same moment add one', () async {
      pending = [live(noRef)];
      inbox = [sms(noRef)];
      await Future.wait([
        NotificationListenerChannel().drainPendingNotifications(),
        NotificationListenerChannel().drainPendingNotifications(),
        syncSms(),
      ]);
      expect(await all(), hasLength(1));
    });

    test('different spacing or line breaks is still the same SMS', () async {
      inbox = [sms(noRef)];
      await syncSms();
      inbox = [sms('${noRef.replaceFirst(' on ', '\r\non  ')} ')];
      await syncSms();
      expect(await all(), hasLength(1));
    });

    test('two bank SMS quoting one UPI number add one', () async {
      inbox = [
        sms('Rs 600.00 debited from HDFC Bank A/c XX1234 to RAJU STORES. UPI Ref No 700212345678.'),
        sms('HDFC Bank: You have paid Rs 600.00 to RAJU STORES (700212345678).', date: at.add(const Duration(hours: 2))),
      ];
      await syncSms();
      expect(await all(), hasLength(1));
    });

    test('two real payments of the same amount are both kept', () async {
      inbox = [
        sms('Rs 20.00 debited from HDFC Bank A/c XX1234 to RAJU TEA. UPI Ref No 700212345678.'),
        sms('Rs 20.00 debited from HDFC Bank A/c XX1234 to RAJU TEA. UPI Ref No 700212349999.', date: at.add(const Duration(minutes: 5))),
      ];
      await syncSms();
      expect(await all(), hasLength(2));
    });

    test('a shared helpline number does not merge payments', () {
      expect(TransactionRepository.isSameMessage('Rs 20 paid to A. SMS BLOCK to 919951860002', 'Rs 20 paid to B. SMS BLOCK to 919951860002'), isFalse);
    });

    test('bank comes from the SMS sender, the same way in both paths', () async {
      const body = 'Rs 75.00 debited from A/c XX1234 on 02-01-27 to RAJU STORES.';
      pending = [live(body, sender: 'VM-HDFCBK-S')];
      await NotificationListenerChannel().drainPendingNotifications();
      expect((await all()).single.paymentSource, 'HDFC Bank');
    });

    test('old double copies are cleaned once and the balance is corrected', () async {
      final account = (await AccountRepository().getOrCreateAccountByName('HDFC Bank')).id!;
      TransactionModel row(String raw, String source) => TransactionModel(
          accountId: account, amount: 600, type: 'EXPENSE', category: source == 'SMS' ? 'Food' : 'Other', merchant: 'Raju Stores',
          rawText: raw, date: at.toIso8601String(), source: source, engine: 'REGEX');
      await repo.insertTransaction(row('VM-HDFCBK $noRef $noRef SMS', 'NOTIFICATION'));
      await repo.insertTransaction(row(noRef, 'SMS'));
      expect(await repo.cleanupDuplicateTransactions(), 1);
      expect(await repo.cleanupDuplicateTransactions(), 0);
      final left = (await all()).single;
      expect(left.rawText, noRef);
      expect(left.category, 'Food');
      expect((await AccountRepository().getAccountById(account))!.balance, -600);
      inbox = [sms(noRef)];
      await syncSms();
      expect(await all(), hasLength(1));
    });

    test('a deleted payment does not come back', () async {
      pending = [live(noRef)];
      await NotificationListenerChannel().drainPendingNotifications();
      await repo.deleteTransaction((await all()).single.id!);
      inbox = [sms(noRef)];
      await syncSms();
      expect(await all(), isEmpty);
    });
  });

  group('Gmail', () {
    test('imports bank emails once, keeps two equal payments, ignores other senders', () async {
      gmail.add('m1', from, upiMail('20.00', '700212345671'), at);
      gmail.add('m2', from, upiMail('20.00', '700212345672'), at.add(const Duration(minutes: 4)));
      gmail.add('m3', 'Shop <offers@shop.com>', upiMail('99.00', '700212345673'), at);
      final r = reader();
      await r.signIn();
      expect((await r.scanEmails()).importedCount, 2);
      expect((await reader().scanEmails()).importedCount, 0);
      final rows = await all();
      expect(rows, hasLength(2));
      expect(rows.every((t) => t.source == 'EMAIL' && t.paymentSource == 'HDFC Bank' && t.merchant == 'RAJU TEA'), isTrue);
    });

    test('same payment by SMS and email adds one, whichever comes first', () async {
      const body = 'Rs.600.00 debited from HDFC Bank A/c XX1234 to RAJU TEA. UPI Ref No 700212345671.';
      gmail.add('m1', from, upiMail('600.00', '700212345671'), at.add(const Duration(minutes: 1)));
      inbox = [sms(body)];
      await syncSms();
      await reader().scanEmails();
      expect(await all(), hasLength(1));

      await (await AppDatabase.instance.database).delete('transactions');
      await reader().scanEmails();
      await syncSms();
      expect(await all(), hasLength(1));
    });

    test('a deleted email payment does not come back', () async {
      gmail.add('m1', from, upiMail('20.00', '700212345671'), at);
      await reader().scanEmails();
      await repo.deleteTransaction((await all()).single.id!);
      expect((await reader().scanEmails()).importedCount, 0);
    });

    test('auto sync does nothing until the user connects Gmail', () async {
      gmail.add('m1', from, upiMail('20.00', '700212345671'), at);
      expect(await reader().autoSync(), isNull);
      expect(signIn.silentCalls, 0);
      await reader().signIn();
      expect((await reader().autoSync())!.importedCount, 1); // new instance = app restarted
    });

    test('an email that failed to download is picked up next time', () async {
      gmail.add('m1', from, upiMail('20.00', '700212345671'), at);
      gmail.broken.add('m1');
      final r = reader();
      await r.signIn();
      final first = await r.scanEmails();
      expect(first.failedCount, 1);
      gmail.broken.clear();
      expect((await r.scanEmails()).importedCount, 1);
    });
  });
}
