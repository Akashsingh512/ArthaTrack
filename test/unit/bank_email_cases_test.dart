import 'package:flutter_test/flutter_test.dart';
import '../../lib/data/models/parsed_transaction.dart';
import '../../lib/services/parsing/bank_email_extractor.dart';
import '../../lib/services/parsing/engine_b_regex_parser.dart';

/// Email versions of the bank SMS cases in engine_b_v3_test.dart.
/// Wording is modelled on typical bank alerts, not copied from real customer emails.
class Case {
  final String name, bank, body;
  final double amount;
  final TransactionType type;
  final String? merchant, ref, source, status;
  final double? balance;
  const Case(this.name, this.bank, this.body, this.amount,
      {this.type = TransactionType.EXPENSE, this.merchant, this.ref, this.source, this.status, this.balance});
}

const footer = '<p>If you have not done this transaction, call 18001234567. Do not share your OTP, PIN or CVV with anyone.</p>'
    '<p>Warm Regards,<br>Your Bank</p><p>This is a system generated email.</p>';

ParsedTransaction? parse(String body, String bank, {String subject = 'Transaction alert'}) {
  final t = BankEmailExtractor.extract(
      subject: subject, bodies: [BankEmailExtractor.htmlToText('<html><body>$body$footer</body></html>')], bank: bank);
  return t == null ? null : EngineBRegexParser.parse(t);
}

const cases = [
  Case('SBI UPI debit', 'SBI',
      '<p>Dear Customer,</p><p>Your A/c ending 4321 is debited by Rs 85.00 on 02Jan27 transfer to swiggy@icici Ref No 700212345601.</p>', 85,
      merchant: 'swiggy', ref: '700212345601', source: 'SBI'),
  Case('ICICI UPI credit', 'ICICI Bank',
      '<p>Dear Customer,</p><p>ICICI Bank Acct XX5678 is credited with Rs 300.00 on 02-Jan-27 from RAMESH KUMAR. UPI Ref no 700212345602.</p>', 300,
      type: TransactionType.INCOME, merchant: 'ramesh kumar', ref: '700212345602', source: 'ICICI Bank'),
  Case('HDFC credit card', 'HDFC Bank',
      '<p>Dear Customer,</p><p>Rs.349.00 is debited from your HDFC Bank Credit Card ending 7890 towards ZOMATO on 02 Jan, 2027 at 15:30:12.</p>', 349,
      merchant: 'zomato', source: '7890'),
  Case('HDFC card, "Thank you for using" wording', 'HDFC Bank',
      '<p>Dear Card Member,</p><p>Thank you for using your HDFC Bank Credit Card ending 7890 for Rs 120.00 at BLINKIT on 02-01-2027 10:20:30.</p>', 120,
      merchant: 'blinkit', source: '7890'),
  Case('SBI Card', 'SBI Card',
      '<p>Dear Cardholder,</p><p>Rs. 250.00 spent on your SBI Credit Card ending 6543 at RELIANCE RETAIL on 02/01/2027.</p>', 250,
      merchant: 'reliance retail', source: 'SBI Card'),
  Case('Axis IMPS with balance', 'Axis Bank',
      '<p>Dear Customer,</p><p>Your A/c no. XX9012 has been debited for INR 400.00 on 02-01-2027 14:22:10 via IMPS (Ref no 700233445566) to RAHUL SHARMA. Avail Bal: INR 12,300.50.</p>', 400,
      merchant: 'rahul sharma', ref: '700233445566', source: 'Axis Bank', balance: 12300.50),
  Case('Kotak UPI', 'Kotak Bank',
      '<p>Dear Customer,</p><p>Rs 35.00 is debited from your Kotak Bank a/c X4411 to METRO CAFE on 02-01-27. UPI Ref 700212345603.</p>', 35,
      merchant: 'metro cafe', ref: '700212345603', source: 'Kotak Bank'),
  Case('Comma right before INR', 'HSBC',
      '<p>Dear Customer, INR 875.00 has been debited from your HSBC Account XX9988 on 02-Jan-2027 for transaction at FLIPKART INDIA.</p>', 875,
      merchant: 'flipkart'),
  Case('Account number right before INR', 'IndusInd Bank',
      '<p>Dear Customer,</p><p>Debited from A/c 1234 INR 42.50 on 02-01-27 to TEA POINT.</p>', 42.5,
      merchant: 'tea point', source: 'IndusInd Bank'),
  Case('Rupee sign as HTML entity', 'IDFC FIRST Bank',
      '<p>Hi Amit,</p><p>&#8377;15.00 debited from your A/c XX1111 to CITY PARKING on 02-01-27.</p>', 15,
      merchant: 'city parking', source: 'IDFC FIRST Bank'),
  Case('Amount in bold inside the sentence', 'HDFC Bank',
      '<p>Dear Customer,<br/><br/>Rs.&nbsp;<b>99.00</b>&nbsp;has been debited from account <b>1234</b> to VPA jio@ybl JIO RECHARGE on 02-01-27.</p>', 99,
      merchant: 'jio recharge', source: 'HDFC Bank'),
  Case('ATM withdrawal', 'Kotak Bank',
      '<p>Dear Customer,</p><p>Cash withdrawal of INR 500.00 done on your Kotak Bank Debit Card ending 4411 at ATM KTK001 MUMBAI on 02-Jan-2027.</p>', 500,
      merchant: 'atm'),
  Case('FASTag toll', 'ICICI Bank',
      '<p>Dear Customer,</p><p>Rs 150.00 deducted for FASTag XX3456 at Kherki Daula Toll Plaza on 02-Jan-27.</p>', 150, merchant: 'toll plaza'),
  Case('Autopay that went through', 'HDFC Bank',
      '<p>Dear Customer,</p><p>Rs. 199.00 debited from A/c XX5678 for NETFLIX INDIA mandate on 02-Jan-27.</p>', 199, merchant: 'netflix'),
  Case('Refund', 'HDFC Bank',
      '<p>Dear Customer,</p><p>Refund of Rs.150.00 credited to HDFC Bank A/c **8910 on 02-JAN-27. Ref: 700219874521.</p>', 150,
      type: TransactionType.REFUND, ref: '700219874521', source: 'HDFC Bank'),
  Case('Declined payment is kept as failed', 'Axis Bank',
      '<p>Dear Customer,</p><p>Txn of INR 120.00 on Axis Bank Card ending 7890 was charged but DECLINED due to insufficient balance on 02-Jan-27.</p>', 120,
      status: 'FAILED'),
  Case('Large amount with Indian commas', 'SBI',
      '<p>Dear Customer,</p><p>Your A/c XX4321 is credited by Rs 1,24,500.00 on 02-Jan-27.</p>', 124500, type: TransactionType.INCOME, source: 'SBI'),
];

/// Emails that must never create a transaction.
const ignored = {
  'OTP': '<p>Your OTP is 482913 for the payment of Rs 250.00 to AMAZON. Rs 250.00 will be charged.</p>',
  'Upcoming autopay': '<p>Dear Customer, Rs. 599.00 for NETFLIX will be debited from A/c XX5678 on 15-Jan-27.</p>',
  'Autopay scheduled': '<p>AutoPay alert: debit request for Rs 299.00 from Spotify has been scheduled for 20-Jan-27.</p>',
  'Mandate registered': '<p>NACH mandate registered successfully for Rs 1500 towards Bajaj Finance on A/c **8910, to be debited monthly.</p>',
  'Debit in process': '<p>NACH debit of Rs 350.00 towards BAJAJ FINANCE is in process on your account.</p>',
  'Card bill': '<p>Your credit card statement is ready. Total amount due Rs 4,500.00. Payment due date 15-Jan-27. Please pay by 15-Jan-27.</p>',
  'Loan offer': '<p>You are pre-approved for a loan of Rs 5,00,000. Get it credited today. Apply now.</p>',
  'Collect request': '<p>AMIT has requested a payment of Rs 200.00. Amount will be paid after you approve collect request.</p>',
  'Login alert': '<p>You logged in to NetBanking on 02-Jan-27 at 10:10.</p>',
  'Card bill payment receipt': '<p>Payment of Rs 4,500.00 has been received towards your credit card ending 7890.</p>',
};

void main() {
  for (final c in cases) {
    test(c.name, () {
      final p = parse(c.body, c.bank);
      expect(p, isNotNull);
      expect(p!.amount, c.amount);
      expect(p.type, c.type);
      if (c.merchant != null) expect(p.merchant.toLowerCase(), contains(c.merchant));
      if (c.ref != null) expect(p.referenceNumber, c.ref);
      if (c.source != null) expect(p.paymentSource, contains(c.source));
      if (c.balance != null) expect(p.updatedBalance, c.balance);
      expect(p.status, c.status ?? 'SUCCESS');
    });
  }
  ignored.forEach((name, body) => test('Ignored: $name', () => expect(parse(body, 'HDFC Bank'), isNull)));

  test('OTP in the subject blocks the email', () {
    expect(parse('<p>Rs 20.00 debited to SHOP on 02-01-27.</p>', 'SBI', subject: 'Your OTP for payment'), isNull);
  });
  test('Empty and broken emails do not crash', () {
    for (final b in ['', '<p>', '<html><style>', '&#99999999;', 'Rs', 'Rs.', '₹ , debited']) {
      expect(parse(b, 'SBI'), isNull);
    }
  });
  test('Bad plain text part falls back to HTML', () {
    final t = BankEmailExtractor.extract(
      subject: '', bank: 'HDFC Bank',
      bodies: ['Please view this email in an HTML reader', 'Rs.20.00 has been debited from account 1234 to VPA a@ybl RAJU TEA on 02-01-27.'],
    )!;
    expect(EngineBRegexParser.parse(t)!.amount, 20);
  });
}
