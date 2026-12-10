import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';

Map<String, Object?> note(String id, String app, String text, {DateTime? at}) => {
  'id': id,
  'app': app,
  'title': app,
  'text': text,
  'time': (at ?? DateTime(2026, 12, 3, 9, 30)).millisecondsSinceEpoch,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('money notifications become payments in Review; others are dropped', () {
    final s = KaasiStore();
    s.detections.clear();
    final n = s.importNotices([
      note('a', 'Bank', 'You spent \$42.17 at COFFEE HOUSE on Dec 3'),
      note('b', 'WhatsApp', 'Sam: lunch was Rs 500, see you'),
      note('c', 'Banco', 'Você recebeu uma transferência de R\$ 1.500,00 de MARIA'),
      note('a', 'Bank', 'You spent \$42.17 at COFFEE HOUSE on Dec 3'),
    ]);
    expect(n, 2);
    final out = s.detections.firstWhere((d) => d.id == 'a');
    expect(out.amount, 42.17);
    expect(out.isIncome, isFalse);
    expect(out.merchant, 'Coffee House');
    expect(out.at, DateTime(2026, 12, 3, 9, 30));
    expect(s.detections.firstWhere((d) => d.id == 'c').isIncome, isTrue);
  });

  test('categories are learned from the person\'s own entries', () {
    final s = KaasiStore();
    s.addEntry(kind: EntryKind.expense, amount: 900, accountId: 'cash', categoryId: 'fun', title: 'Netflix');
    s.addEntry(kind: EntryKind.expense, amount: 900, accountId: 'cash', categoryId: 'fun', title: 'Netflix monthly');
    expect(s.learnedCategory('Card payment to NETFLIX.COM'), 'fun');
    s.detections.clear();
    s.importNotices([note('x', 'HSBC', 'GBP 10.99 spent at NETFLIX on your card')]);
    expect(s.detections.single.suggestedCategoryId, 'fun');
  });

  test('accepting adds the entry on the day it happened, flipped if asked', () {
    final s = KaasiStore();
    s.detections.clear();
    s.importNotices([note('r', 'Bank', 'Payment of USD 20.00 to JOHN', at: DateTime(2026, 12, 1, 18))]);
    final d = s.detections.single;
    final before = s.account('main').balance;
    s.acceptDetection(d, categoryId: 'gift_in', accountId: 'main', isIncome: true);
    final e = s.entries.last;
    expect(e.kind, EntryKind.income);
    expect(e.date, DateTime(2026, 12, 1, 18));
    expect(s.account('main').balance, before + 20);
    expect(s.detections, isEmpty);
  });

  test('the name and amount can be fixed before adding', () {
    final s = KaasiStore();
    s.detections.clear();
    s.importNotices([note('n', 'Bank', 'Payment of USD 20.00 to JOHN'), note('m', 'Bank', 'Payment of USD 50.00 to JANE')]);
    final before = s.account('main').balance;
    s.acceptDetection(s.detections.firstWhere((d) => d.id == 'n'), categoryId: 'food', accountId: 'main', title: '  Corner cafe ', amount: 18.5);
    expect(s.entries.last.title, 'Corner cafe');
    expect(s.entries.last.amount, 18.5);
    expect(s.account('main').balance, before - 18.5);
    // A blank name keeps the one from the message.
    s.acceptDetection(s.detections.single, categoryId: 'food', accountId: 'main', title: ' ', amount: 40);
    expect(s.entries.last.title, 'Jane');
    expect(s.entries.last.amount, 40);
  });

  test('a transfer from Review can carry a fixed amount', () {
    final s = KaasiStore();
    s.detections.clear();
    s.importNotices([note('t', 'Bank', 'Payment of USD 20.00 to JOHN')]);
    s.acceptTransfer(s.detections.single, fromId: 'main', toId: 'savings', amount: 25);
    expect(s.entries.last.kind, EntryKind.transfer);
    expect(s.entries.last.amount, 25);
  });

  test('a muted app is never read again', () {
    final s = KaasiStore();
    s.detections.clear();
    s.importNotices([note('1', 'ShopApp', 'Payment of USD 5.00 to SHOPAPP received')]);
    expect(s.detections, hasLength(1));
    s.muteApp('ShopApp');
    expect(s.detections, isEmpty);
    s.importNotices([note('2', 'ShopApp', 'Payment of USD 9.00 needed')]);
    expect(s.detections, isEmpty);
  });

  test('a payment can be added as a transfer between own accounts', () {
    final s = KaasiStore();
    s.detections.clear();
    s.importNotices([note('t', 'MyBank', 'USD 10,000.00 debited from AC **1234 transfer to own account')]);
    final d = s.detections.single;
    final bank = s.account('main').balance, cash = s.account('cash').balance, spent = s.spentIn(DateTime(2026, 12));
    s.acceptTransfer(d, fromId: 'main', toId: 'cash');
    expect(s.account('main').balance, bank - 10000);
    expect(s.account('cash').balance, cash + 10000);
    expect(s.spentIn(DateTime(2026, 12)), spent);
    expect(s.entries.last.kind, EntryKind.transfer);
    expect(s.detections, isEmpty);
  });

  test('a payment from Review can carry a charge, saved as Fees', () {
    final s = KaasiStore();
    s.detections.clear();
    s.importNotices([note('f', 'MyBank', 'USD 5,000.00 debited from AC **1234 transfer to ALEX. Charges USD 25.00')]);
    final before = s.account('main').balance;
    s.acceptDetection(s.detections.single, categoryId: 'gifts', accountId: 'main', fee: 25);
    expect(s.account('main').balance, before - 5025);
    expect(s.entries.where((e) => e.categoryId == 'fees').last.amount, 25);
  });
}
