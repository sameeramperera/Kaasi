import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  double fees(KaasiStore s) => s.entries.where((e) => e.categoryId == 'fees').fold(0, (t, e) => t + e.amount);

  test('an expense with a charge costs both and the charge counts as Fees', () {
    final s = KaasiStore();
    final before = s.account('main').balance;
    s.addEntry(kind: EntryKind.expense, amount: 1000, accountId: 'main', categoryId: 'shopping', fee: 25);
    expect(s.account('main').balance, before - 1025);
    expect(fees(s), 25);
  });

  test('an income with a charge keeps the amount minus the charge', () {
    final s = KaasiStore();
    final before = s.account('main').balance;
    s.addEntry(kind: EntryKind.income, amount: 50000, accountId: 'main', categoryId: 'freelance', fee: 750);
    expect(s.account('main').balance, before + 49250);
  });

  test('a transfer charge is paid by the account money leaves', () {
    final s = KaasiStore();
    final from = s.account('main').balance, to = s.account('cash').balance;
    s.addEntry(kind: EntryKind.transfer, amount: 5000, accountId: 'main', toAccountId: 'cash', fee: 30);
    expect(s.account('main').balance, from - 5030);
    expect(s.account('cash').balance, to + 5000);
    expect(s.entries.last.title, 'Charge · Transfer');
  });

  test('no charge adds no extra entry', () {
    final s = KaasiStore();
    final n = s.entries.length;
    s.addEntry(kind: EntryKind.expense, amount: 100, accountId: 'cash', categoryId: 'food');
    expect(s.entries.length, n + 1);
  });
}
