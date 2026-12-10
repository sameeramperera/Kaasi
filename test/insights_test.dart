import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/insights.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/data/subscription.dart';
import 'package:kaasi/widgets/insight_cards.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

final today = DateTime(2026, 12, 10, 12);

/// 100,000 in Main bank, a salary of 150,000 on the 25th, food most Saturdays and a bill now and then.
KaasiStore store() {
  SharedPreferences.setMockInitialValues({});
  final s = KaasiStore();
  s.entries.clear();
  s.subscriptions.clear();
  for (final a in s.accounts) {
    a.balance = a.id == 'main' ? 100000 : 0;
    a.dueDate = null;
  }
  void add(EntryKind k, double v, DateTime d, String title, String cat) =>
      s.entries.add(Entry(id: 'e${s.entries.length}', kind: k, amount: v, date: d, accountId: 'main', categoryId: cat, title: title));
  for (final m in [9, 10, 11]) {
    add(EntryKind.income, 150000, DateTime(2026, m, 25, 9), 'Salary', 'salary');
    add(EntryKind.expense, 9000, DateTime(2026, m, 3, 10), 'Electricity', 'bills');
  }
  // Every Saturday from September: lunch out in the evening.
  for (var d = DateTime(2026, 9, 5, 19); d.isBefore(today); d = d.add(const Duration(days: 7))) {
    add(EntryKind.expense, 4500, d, 'Corner Cafe', 'food');
  }
  // Groceries on a weekday morning, twice a month.
  for (var d = DateTime(2026, 9, 8, 9); d.isBefore(today); d = d.add(const Duration(days: 14))) {
    add(EntryKind.expense, 4000, d, 'City Market', 'groceries');
  }
  s.saveSubscription(Subscription(id: 'nf', name: 'Netflix', icon: 'movie', hue: Hue.pink, price: 1500, cycle: BillingCycle.monthly, start: DateTime(2026, 1, 15)));
  return s;
}

void main() {
  test('a salary that came on the 25th three months running is regular income', () {
    final r = recurringIncome(store(), today);
    expect((r.length, r.single.label, r.single.amount, r.single.dayOfMonth), (1, 'Salary', 150000.0, 25));
    expect(r.single.nextAfter(today), DateTime(2026, 12, 25));
  });

  test('Spendable runs to payday and keeps bills, card dues, essentials, savings and the buffer out', () {
    final s = store();
    s.accounts.firstWhere((a) => a.id == 'card').balance = -13500;
    var a = spendable(s, today);
    expect((a.until, a.days, a.toPayday), (DateTime(2026, 12, 25), 15, true));
    // Netflix on the 15th and the card due on the 15th; the card balance isn't money you have.
    expect((a.cash, a.billTotal), (100000.0, 15000.0));
    expect(a.bills.map((b) => b.label), ['Netflix', 'Credit card due']);
    expect(a.essentials, greaterThan(0));
    s.setSpendable(payday: 0, savingsGoal: 10000, buffer: 5000, essentials: s.essentialCategories);
    a = spendable(s, today);
    expect(a.amount, closeTo(100000 - 15000 - a.essentials - 10000 - 5000, 0.01));
    expect(a.perDay, closeTo(a.amount / 15, 0.01));
    // Moving 6,000 to Savings counts towards the goal; spending 2,000 from it takes that back.
    void add(EntryKind k, double v, String from, {String? to}) =>
        s.entries.add(Entry(id: 'x${s.entries.length}', kind: k, amount: v, date: DateTime(2026, 12, 2), accountId: from, toAccountId: to));
    add(EntryKind.transfer, 6000, 'main', to: 'savings');
    s.accounts.firstWhere((x) => x.id == 'savings').balance = 6000;
    a = spendable(s, today);
    expect((a.savedThisMonth, a.savings), (6000.0, 4000.0));
    add(EntryKind.expense, 2000, 'savings');
    expect(spendable(s, today).savings, 6000);
    // A savings account isn't everyday money.
    s.accounts.firstWhere((x) => x.id == 'main').savings = true;
    s.setSpendable(payday: -1, savingsGoal: 0, buffer: 0, essentials: {});
    a = spendable(s, today);
    expect((a.until, a.toPayday, a.cash, a.amount, a.essentials), (DateTime(2027, 1), false, 0.0, 0.0, 0.0));
    expect(a.short, 15000);
    s.setSpendable(payday: 20, savingsGoal: 0, buffer: 0, essentials: {});
    expect(spendable(s, today).until, DateTime(2026, 12, 20));
  });

  test('with under 3 weeks of entries, essentials wait instead of guessing', () {
    final s = store();
    expect(spendable(s, today).essentialsPending, isFalse);
    s.entries.removeWhere((e) => e.date.isBefore(DateTime(2026, 11, 25)));
    final a = spendable(s, today);
    expect((a.essentialsPending, a.essentials), (true, 0.0));
  });

  test('the fingerprint names the spender type, sizes against your own month, and lists favourite places', () {
    String money(double v) => 'Rs ${v.round()}';
    final s = store();
    var f = spendingFingerprint(s, today, money: money)!;
    expect((f.count, f.type, f.payment, f.recurring), (6, SpenderType.saver, AccountGroup.bank, 0.0));
    expect((f.smallBelow, f.largeAbove), (340.0, 3400.0));
    expect(f.places.map((p) => (p.$1, p.$2)).toList(), [('Corner Cafe', 4), ('City Market', 2)]);
    // Without the salary, a handful of big purchases is the story.
    s.entries.removeWhere((e) => e.kind == EntryKind.income);
    f = spendingFingerprint(s, today, money: money)!;
    expect(f.type, SpenderType.bigSpender);
    expect(f.why, contains('6 large purchases'));
    expect(spendingFingerprint(s, DateTime(2026, 9, 6), money: money), isNull);
  });

  testWidgets('the cards show, and Spendable settings save', (t) async {
    t.view.physicalSize = const Size(1500, 9000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = store();
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: Scaffold(
            body: ListView(padding: const EdgeInsets.all(20), children: const [SpendableCard(), SpendingFingerprintCard()]),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect((find.text('Spendable').evaluate().length, find.text('Spending fingerprint').evaluate().length), (1, 1));
    await t.tap(find.text('Add a savings goal or a safety buffer'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '20000');
    await t.tap(find.text('End of month'));
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect((s.savingsGoal, s.payday), (20000.0, -1));
    expect(find.text('Savings goal'), findsOneWidget);
  });
}
