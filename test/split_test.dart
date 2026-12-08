import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kasi/data/kasi_store.dart';
import 'package:kasi/data/models.dart';
import 'package:kasi/data/split.dart';
import 'package:kasi/screens/quick_split_screen.dart';
import 'package:kasi/screens/settings_screen.dart' show KasiSwitch;
import 'package:kasi/theme/kasi_theme.dart';
import 'package:kasi/widgets/amount_keypad.dart';

void main() {
  test('charges are shared by spending or equally, and shares add up to the bill', () {
    // The worked example: 4,680 bill, 1,200 + 1,800 + 900 spent.
    final by = splitBill(468000, [120000, 180000, 90000], SplitBy.spending);
    expect((by.subtotal, by.difference), (390000, 78000));
    expect(by.shares, [144000, 216000, 108000]);
    expect(splitBill(468000, [120000, 180000, 90000], SplitBy.equally).shares, [146000, 206000, 116000]);
  });

  test('leftover cents go to the largest remainders, the same way every time', () {
    final r = splitBill(1000, [1, 1, 1], SplitBy.equally);
    expect(r.shares, [334, 333, 333]);
    expect(r.shares.reduce((a, b) => a + b), 1000);
    for (final by in SplitBy.values) {
      final s = splitBill(100003, [33333, 33333, 33334, 7], by);
      expect(s.shares.reduce((a, b) => a + b), 100003);
      expect(splitBill(100003, [33333, 33333, 33334, 7], by).shares, s.shares);
    }
  });

  test('discounts lower shares; nobody spending means equal; no charges means no change', () {
    final d = splitBill(270000, [120000, 180000], SplitBy.spending);
    expect(d.difference, -30000);
    expect(d.shares, [108000, 162000]);
    expect(splitBill(90000, [0, 0, 0], SplitBy.spending).shares, [30000, 30000, 30000]);
    expect(splitBill(300000, [100000, 200000], SplitBy.equally).shares, [100000, 200000]);
    // Someone who spent nothing still shares a fixed charge.
    expect(splitBill(31000, [30000, 0], SplitBy.equally).shares, [30500, 500]);
    // A discount bigger than what someone spent, shared equally, would pay them.
    expect(splitBill(10000, [1000, 19000], SplitBy.equally).hasNegative, isTrue);
  });

  KasiStore store() {
    SharedPreferences.setMockInitialValues({});
    final s = KasiStore();
    s.entries.clear();
    s.detections.clear();
    for (final a in s.accounts) {
      a.balance = a.id == 'main' ? 10000 : 0;
    }
    s.accounts.removeWhere((a) => a.isLoan);
    return s;
  }

  test('when you pay, only your share is spending and the rest is owed to you', () {
    final s = store();
    final undo = s.saveSplit(myShare: 1440, others: {'Nimal': 2160, 'Sara': 1080}, accountId: 'main', title: 'Dinner', categoryId: 'food');
    expect(s.account('main').balance, 10000 - 4680);
    expect(s.entries.single.amount, 1440);
    final owed = {for (final a in s.accounts.where((a) => a.isLoan)) a.name: a.balance};
    expect(owed, {'Nimal': 2160.0, 'Sara': 1080.0});
    // Paying back in parts is not income.
    final nimal = s.accounts.firstWhere((a) => a.name == 'Nimal');
    s.repayLoan(nimal.id, 1000, accountId: 'main');
    expect((nimal.balance, s.account('main').balance, s.entries.length), (1160.0, 10000 - 4680 + 1000.0, 1));
    s.repayLoan(nimal.id, 1160, accountId: 'main');
    expect(s.accounts.any((a) => a.id == nimal.id), isFalse);
    // A second split with Sara adds to what she already owes.
    s.saveSplit(myShare: 500, others: {'sara': 500}, accountId: 'main');
    expect(s.accounts.where((a) => a.isLoan && a.name == 'Sara').single.balance, 1580);
    undo();
  });

  test('splitting a recorded expense reuses it instead of adding another', () {
    final s = store();
    s.addEntry(kind: EntryKind.expense, amount: 4680, accountId: 'main', categoryId: 'food', title: 'Dinner');
    final e = s.entries.single;
    final undo = s.saveSplit(myShare: 1440, others: {'Nimal': 3240}, accountId: 'main', entry: e);
    expect((s.entries.length, s.entries.single.amount, s.account('main').balance), (1, 1440.0, 10000 - 4680.0));
    undo();
    expect((s.entries.single.amount, s.account('main').balance, s.accounts.any((a) => a.isLoan)), (4680.0, 10000 - 4680.0, false));
  });

  test('when someone else pays, your share is owed to them and no account moves until you pay', () {
    final s = store();
    s.saveSplit(myShare: 1440, others: const {}, accountId: 'main', payer: 'Nimal', title: 'Dinner', categoryId: 'food');
    final loan = s.accounts.firstWhere((a) => a.isLoan);
    expect((loan.name, loan.balance, s.account('main').balance), ('Nimal', -1440.0, 10000.0));
    expect(s.entries.single.accountId, loan.id);
    s.repayLoan(loan.id, 1440, accountId: 'main');
    // Settled, but kept (out of sight) because the expense points at it.
    expect((s.account('main').balance, loan.archived, s.archivedAccounts.contains(loan)), (10000 - 1440.0, true, false));
    expect(s.entries.single.amount, 1440);
  });

  test('a Review payment can settle what someone owes', () {
    final s = store();
    s.saveSplit(myShare: 0, others: {'Nimal': 2000}, accountId: 'main');
    s.detections.add(Detection(id: 'd1', merchant: 'Nimal', amount: 2000, isIncome: true, source: 'Bank', accountId: 'main', at: DateTime.now()));
    s.settleWithDetection(s.detections.single, s.accounts.firstWhere((a) => a.isLoan).id);
    expect((s.detections.isEmpty, s.accounts.any((a) => a.isLoan), s.account('main').balance, s.entries.isEmpty), (true, false, 10000.0, true));
  });

  testWidgets('three steps: the bill, who is in (equal, then by amount), and a check that says what happens', (t) async {
    t.view.physicalSize = const Size(1500, 7200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = store();
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KasiColors.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(onPressed: () => openQuickSplit(context), child: const Text('open')),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    Future<void> keys(String typed) async {
      for (final k in typed.split('')) {
        await t.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(k)));
        await t.pump();
      }
    }

    // 1: the bill, with a sum on the keypad.
    expect(find.text('New split'), findsOneWidget);
    await t.tap(find.text('Bill total'));
    await t.pump();
    await keys('4000+340×2');
    expect(find.text('= 4,680'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Dinner');
    await t.tap(find.text('Food').first);
    await t.pump();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    // 2: who's in, equal by default.
    expect(find.text("Who's in?"), findsOneWidget);
    // Only you to start: people are added when needed.
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('+ Add person'));
    await t.pump();
    await t.enterText(find.byType(TextField).first, 'Nimal');
    await t.pump();
    await t.tap(find.text('+ Add person'));
    await t.pump();
    await t.enterText(find.byType(TextField).last, 'Sara');
    await t.pump();
    // No amounts here: the Check page shows them.
    expect(find.textContaining('pays'), findsNothing);
    // Different amounts: the rows read what each pays.
    await t.tap(find.byType(KasiSwitch));
    await t.pump();
    expect(find.textContaining('Type what each person had'), findsOneWidget);
    for (final v in ['1200', '1800', '900']) {
      await t.tap(find.text('had').first);
      await t.pump();
      await keys(v);
    }
    expect(find.text('+Rs 780.00'), findsOneWidget);
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    // 3: check: the bill to share, and what happens in plain words.
    expect(find.text('Rs 1,440.00'), findsOneWidget);
    expect(find.text('Had Rs 1,200.00 · tax and service +Rs 240.00'), findsOneWidget);
    expect(find.text('Share the bill'), findsOneWidget);
    expect(find.textContaining('Only your Rs 1,440.00 counts as your Food spending'), findsOneWidget);
    await t.tap(find.text('Save split'));
    await t.pumpAndSettle();
    expect(s.entries.single.amount, 1440);
    final loans = s.accounts.where((a) => a.isLoan).toList();
    expect({for (final a in loans) a.name: a.balance}, {'Nimal': 2160.0, 'Sara': 1080.0});
    expect(loans.first.subtitle, 'Owes you · Dinner split');
  });
}
