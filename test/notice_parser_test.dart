import 'package:flutter_test/flutter_test.dart';
import 'package:kaasi/data/notice_parser.dart';

void main() {
  test('a card purchase: amount out and the shop, not the balance', () {
    final n = readNotice('City Bank', 'Dear Customer, LKR 2,350.00 debited from A/C ****1234 for POS txn at PHARMACY PLUS on 03/12/26. Avl Bal LKR 45,000.00')!;
    expect(n.amount, 2350.00);
    expect(n.isIncome, isFalse);
    expect(n.party, 'Pharmacy Plus');
  });

  test('money in, with who sent it', () {
    final n = readNotice('First Bank', 'Your account 1234 credited with Rs. 15,000.00 on 03-12-2026 from ALEX MORGAN. Ref 8891')!;
    expect(n.amount, 15000.00);
    expect(n.isIncome, isTrue);
    expect(n.party, 'Alex Morgan');
  });

  test('a credit card purchase is money out', () {
    final n = readNotice('Union Bank', 'Purchase of LKR 1,200.00 at FUEL STATION 21 on your credit card ending 5678 was successful.')!;
    expect(n.amount, 1200.00);
    expect(n.isIncome, isFalse);
    expect(n.party, 'Fuel Station 21');
  });

  test('amount after the number, and a withdrawal', () {
    final n = readNotice('Metro Bank', '5,000.00 LKR withdrawn from ATM on 03/12. Balance: 12,450.00 LKR')!;
    expect(n.amount, 5000.00);
    expect(n.isIncome, isFalse);
  });

  test('a wallet payment to a person', () {
    final n = readNotice('Pay Wallet', 'You have sent Rs.750.00 to JORDAN 0700000000 successfully.')!;
    expect(n.amount, 750.00);
    expect(n.isIncome, isFalse);
    expect(n.party, 'Jordan');
  });

  test('messages that are not a transaction give nothing', () {
    expect(readNotice('Bank', 'Your OTP is 123456. Do not share it.'), isNull);
    expect(readNotice('Bank', 'Your balance is LKR 45,000.00'), isNull);
    expect(readNotice('Chat', 'Lunch was Rs 500, see you later'), isNull);
  });

  group('around the world', () {
    void check(String title, String text, double amount, bool income, [String? party]) {
      final n = readNotice(title, text);
      expect(n, isNotNull, reason: text);
      expect(n!.amount, amount, reason: text);
      expect(n.isIncome, income, reason: text);
      if (party != null) expect(n.party, party, reason: text);
    }

    test('United States', () => check('Bank', 'You made a \$42.17 transaction with COFFEE HOUSE on Dec 3', 42.17, false));
    test('India: Rs and lakh grouping', () => check('Bank', 'Rs.1,23,456.00 debited from a/c **1234 on 03-12-26 to VPA foodapp@bank', 123456.00, false));
    test('India: money in', () => check('Bank', 'Your A/c X1234 is credited by INR 25,000.00 on 03Dec26 by NEFT from SUNRISE LTD', 25000.00, true));
    test('Germany: 1.234,56 €', () => check('Bank', 'Zahlung von 1.234,56 € an Bio Markt belastet', 1234.56, false));
    test('Spain', () => check('Banco', 'Compra de 23,50 EUR en SUPERMERCADO SOL con tu tarjeta', 23.50, false));
    test('Brazil', () => check('Banco', 'Compra aprovada: R\$ 89,90 em LANCHONETE', 89.90, false));
    test('Brazil: money in', () => check('Banco', 'Você recebeu uma transferência de R\$ 1.500,00', 1500.00, true));
    test('France: 1 234,56', () => check('Banque', 'Paiement de 1 234,56 € chez LIBRAIRIE', 1234.56, false));
    test('United Kingdom', () => check('Bank', 'You spent £12.40 at Corner Shop', 12.40, false, 'Corner Shop'));
    test('Indonesia: Rp 150.000', () => check('Bank', 'Pembayaran Rp 150.000 berhasil', 150000, false));
    test('Russia', () => check('Банк', 'Покупка 1 250,00 ₽ в магазине', 1250.00, false));
    test('a balance is never the amount', () => check('Bank', 'Card purchase EUR 30.00. Saldo disponible EUR 970,00', 30.00, false));
    test('refund is money in', () => check('Card', 'Refund of USD 59.99 from ONLINE SHOP has been credited', 59.99, true));
  });
  test('fees and charges in the message', () {
    expect(feeIn('LKR 5,000.00 transferred to AC 1234. Charges LKR 25.00'), 25.00);
    expect(feeIn('ATM withdrawal \$100.00, fee of \$2.50'), 2.50);
    expect(feeIn('Transferencia 100,00 € comisión 1,50 €'), 1.50);
    expect(feeIn('LKR 265.00 debited via POS at CORNER STORES'), isNull);
  });
}
