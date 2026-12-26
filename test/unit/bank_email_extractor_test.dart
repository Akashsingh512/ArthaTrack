import 'package:flutter_test/flutter_test.dart';
import '../../lib/data/models/parsed_transaction.dart';
import '../../lib/services/parsing/bank_email_extractor.dart';
import '../../lib/services/parsing/engine_b_regex_parser.dart';

String? html(String body, String bank, {String subject = 'Alert'}) =>
    BankEmailExtractor.extract(subject: subject, bodies: [BankEmailExtractor.htmlToText(body)], bank: bank);

void main() {
  test('HDFC UPI debit, HTML only, with security footer', () {
    final t = html(
      '<html><head><style>.a{color:red}</style></head><body><p>Dear Customer,</p>'
      '<p>Rs.20.00 has been debited from account 1234 to VPA q12345@ybl RAJU TEA STALL on 02-01-27.</p>'
      '<p>Your UPI transaction reference number is 700212345678.</p>'
      '<p>If you did not authorize this transaction, please report it. Never share your OTP or PIN.</p></body></html>',
      'HDFC Bank',
    )!;
    final p = EngineBRegexParser.parse(t)!;
    expect(p.amount, 20);
    expect(p.type, TransactionType.EXPENSE);
    expect(p.merchant.toLowerCase(), 'raju tea stall');
    expect(p.referenceNumber, '700212345678');
    expect(p.paymentSource, 'HDFC Bank');
    expect(p.accountSnippet, '1234');
  });

  test('UPI debit with shop name in brackets', () {
    final p = EngineBRegexParser.parse(html(
      '<p>Dear Customer,<br>Rs. 45.00 is debited from your account ending 1234 towards VPA paytmqr1@paytm (FRESH MART) on 02-01-27.<br>'
      'UPI transaction reference no.: 700212345679.</p>',
      'HDFC Bank',
    )!)!;
    expect(p.amount, 45);
    expect(p.merchant.toLowerCase(), 'fresh mart');
    expect(p.referenceNumber, '700212345679');
    expect(p.paymentSource, 'HDFC Bank');
  });

  test('UPI credit', () {
    final p = EngineBRegexParser.parse(html(
      '<p>Dear Customer,</p><p>Rs.150.00 is successfully credited to your account **1234 by VPA amit@okaxis AMIT KUMAR on 02-01-27. '
      'Your UPI transaction reference number is 700212345680.</p><p>Thank you for banking with us.</p>',
      'HDFC Bank',
    )!)!;
    expect(p.type, TransactionType.INCOME);
    expect(p.amount, 150);
    expect(p.merchant.toLowerCase(), 'amit kumar');
    expect(p.paymentSource, 'HDFC Bank');
  });

  test('Table style alert (Axis)', () {
    final p = EngineBRegexParser.parse(html(
      '<p>Dear Customer,</p><p>Thank you for banking with us.</p><table><tr><td>Amount Debited:</td><td>INR 60.00</td></tr>'
      '<tr><td>Account Number:</td><td>XX6535</td></tr><tr><td>Date &amp; Time:</td><td>02-01-27, 10:11:12 IST</td></tr>'
      '<tr><td>Transaction Info:</td><td>UPI/P2M/700212345681/CITY BAKERY</td></tr></table><p>If this was not you, call us.</p>',
      'Axis Bank',
    )!)!;
    expect(p.amount, 60);
    expect(p.type, TransactionType.EXPENSE);
    expect(p.merchant.toLowerCase(), 'city bakery');
    expect(p.referenceNumber, '700212345681');
    expect(p.paymentSource, 'Axis Bank');
  });

  test('Credit card alert (ICICI) uses the spend, not the limit', () {
    final p = EngineBRegexParser.parse(html(
      '<p>Dear Customer,</p><p>Your ICICI Bank Credit Card XX4321 has been used for a transaction of INR 249.00 on Jan 02, 2027 at 10:10:10. '
      'Info: SWIGGY. The Available Credit Limit on your card is INR 1,00,000.00.</p>',
      'ICICI Bank',
    )!)!;
    expect(p.amount, 249);
    expect(p.merchant.toLowerCase(), 'swiggy');
    expect(p.paymentSource, contains('4321'));
  });

  test('Wrapped plain text', () {
    final t = BankEmailExtractor.extract(
      subject: 'Alert',
      bodies: [BankEmailExtractor.plainToText('Dear Customer,\r\n\r\nRs.20.00 has been debited from account 1234 to VPA\r\nq1@ybl RAJU TEA on 02-01-27.\r\n\r\nRegards')],
      bank: 'HDFC Bank',
    )!;
    expect(EngineBRegexParser.parse(t)!.merchant.toLowerCase(), 'raju tea');
  });

  test('Emails that are not transactions are ignored', () {
    expect(html('<p>123456 is your OTP for the payment of Rs 500.00 at AMAZON. Amount will be debited.</p>', 'HDFC Bank'), isNull);
    expect(html('<p>Rs 199.00 will be debited on 05-01-27 for NETFLIX.</p>', 'HDFC Bank'), isNull);
    expect(html('<p>Your statement is ready to view.</p>', 'HDFC Bank'), isNull);
    final offer = html('<p>Congratulations! You are pre-approved. Get Rs 500 cashback.</p>', 'HDFC Bank');
    expect(offer == null ? null : EngineBRegexParser.parse(offer), isNull);
  });

  test('Only real bank senders are trusted', () {
    expect(BankEmailExtractor.bankForSender('HDFC Bank InstaAlerts <alerts@hdfcbank.net>'), 'HDFC Bank');
    expect(BankEmailExtractor.bankForSender('alerts@mail.hdfc.bank.in'), 'HDFC Bank');
    expect(BankEmailExtractor.bankForSender('"alerts@hdfcbank.net" <x@evil.com>'), isNull);
    expect(BankEmailExtractor.bankForSender('x@fakehdfcbank.net'), isNull);
    expect(BankEmailExtractor.bankForSender('x@hdfcbank.net.evil.com'), isNull);
  });
}
