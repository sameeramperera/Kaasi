import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/app.dart';
import 'package:kaasi/widgets/common.dart';

void main() {
  group('KaasiStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('adding an expense lowers the account and counts as spending', () {
      final s = KaasiStore();
      final before = s.account('cash').balance;
      final spentBefore = s.spentIn(DateTime.now());
      s.addEntry(kind: EntryKind.expense, amount: 500, accountId: 'cash', categoryId: 'food');
      expect(s.account('cash').balance, before - 500);
      expect(s.spentIn(DateTime.now()), spentBefore + 500);
    });

    test('a transfer moves money without changing the total', () {
      final s = KaasiStore();
      final total = s.totalBalance;
      s.addEntry(kind: EntryKind.transfer, amount: 1000, accountId: 'main', toAccountId: 'cash');
      expect(s.totalBalance, total);
    });

    test('a balance fix sets the balance and stays out of spending', () {
      final s = KaasiStore();
      final spent = s.spentIn(DateTime.now());
      s.fixBalance('cash', 7650, asEntry: false);
      expect(s.account('cash').balance, 7650);
      expect(s.spentIn(DateTime.now()), spent);
    });

    test('lending keeps net worth the same, paid back clears the loan', () {
      final s = KaasiStore();
      final net = s.netWorth;
      s.addLoan(person: 'Amal', amount: 2000, lent: true, accountId: 'cash');
      expect(s.netWorth, closeTo(net, 0.001));
      final loan = s.accounts.lastWhere((a) => a.isLoan);
      s.repayLoan(loan.id, 2000);
      expect(s.accounts.contains(loan), isFalse);
      expect(s.netWorth, closeTo(net, 0.001));
    });

    test('money is formatted with the currency symbol', () {
      final s = KaasiStore();
      expect(s.money(-23450), '−Rs 23,450.00');
      expect(s.money(1250, sign: true), '+Rs 1,250.00');
    });
  });

  test('amount field adds up sums', () {
    expect(parseAmount('1000+250'), 1250);
    expect(parseAmount('3×2.75'), 8.25);
    expect(parseAmount('1,250.50'), 1250.5);
    expect(parseAmount('abc'), isNull);
  });

  testWidgets('the app opens on the Overview screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = KaasiStore();
    await tester.pumpWidget(ChangeNotifierProvider.value(value: store, child: const KaasiApp()));
    await tester.pump();
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Total balance'), findsOneWidget);
  });
}
