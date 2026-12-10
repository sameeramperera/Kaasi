import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  String newLoan(KaasiStore s) => s.accounts.lastWhere((a) => a.isLoan).id;

  test('someone pays back half of what they owe', () {
    final s = KaasiStore();
    s.addLoan(person: 'Ravi', amount: 5000, lent: true, accountId: 'cash');
    final id = newLoan(s);
    final cash = s.account('cash').balance;
    final net = s.netWorth;
    s.repayLoan(id, 2000, accountId: 'cash');
    expect(s.account(id).balance, 3000);
    expect(s.account('cash').balance, cash + 2000);
    expect(s.netWorth, net);
  });

  test('you pay back part of what you borrowed, then the rest', () {
    final s = KaasiStore();
    s.addLoan(person: 'Amal', amount: 4000, lent: false, accountId: 'main');
    final id = newLoan(s);
    final bank = s.account('main').balance;
    s.repayLoan(id, 1500, accountId: 'main');
    expect(s.account(id).balance, -2500);
    expect(s.account('main').balance, bank - 1500);
    s.repayLoan(id, 2500, accountId: 'main');
    expect(s.accounts.any((a) => a.id == id), isFalse);
  });

  test('paying more than is owed only clears the loan', () {
    final s = KaasiStore();
    s.addLoan(person: 'Kasun', amount: 1000, lent: true, accountId: 'cash');
    final id = newLoan(s);
    final cash = s.account('cash').balance;
    s.repayLoan(id, 9999, accountId: 'cash');
    expect(s.account('cash').balance, cash + 1000);
    expect(s.accounts.any((a) => a.id == id), isFalse);
  });

  test('a loan remembers when it started and when it was last paid', () {
    final s = KaasiStore();
    final thisYear = DateTime.now().year;
    s.addLoan(person: 'Maya', amount: 3000, lent: true, accountId: 'cash', date: DateTime(thisYear, 1, 12));
    final id = newLoan(s);
    expect(s.account(id).subtitle, 'Owes you · since 12 Jan');
    s.repayLoan(id, 1000, accountId: 'cash', date: DateTime(thisYear, 1, 20));
    expect(s.account(id).subtitle, 'Owes you · last paid 20 Jan');
  });
}
