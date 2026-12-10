import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/app.dart';
import 'package:kaasi/data/history_filter.dart';
import 'package:kaasi/data/kaasi_db.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/services/phone_system.dart';
import 'package:kaasi/theme/kaasi_theme.dart';
import 'package:kaasi/widgets/common.dart';

import 'helpers.dart';

void main() {
  sqfliteFfiInit();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('undo', () {
    test('an income into the bank goes, and the bank balance is back', () {
      final s = KaasiStore();
      final bank = s.account('main').balance, count = s.entries.length;
      final ids = s.addEntry(kind: EntryKind.income, amount: 15000, accountId: 'main', categoryId: 'salary');
      expect(s.account('main').balance, bank + 15000);
      s.undoAdd(ids);
      expect(s.account('main').balance, bank);
      expect(s.entries.length, count);
    });

    test('a transfer with a charge: both entries go and both accounts are back', () {
      final s = KaasiStore();
      final bank = s.account('main').balance, cash = s.account('cash').balance;
      final ids = s.addEntry(kind: EntryKind.transfer, amount: 5000, accountId: 'main', toAccountId: 'cash', fee: 30);
      expect(ids, hasLength(2));
      s.undoAdd(ids);
      expect((s.account('main').balance, s.account('cash').balance), (bank, cash));
      expect(s.entries.where((e) => ids.contains(e.id)), isEmpty);
    });

    test('a second undo, or one after the entry was deleted, changes nothing', () {
      final s = KaasiStore();
      final ids = s.addEntry(kind: EntryKind.expense, amount: 500, accountId: 'cash', categoryId: 'food');
      final cash = s.account('cash').balance;
      s.deleteEntry(ids.first);
      s.undoAdd(ids);
      expect(s.account('cash').balance, cash + 500);
      s.undoAdd(ids);
      expect(s.account('cash').balance, cash + 500);
    });

    test('an accepted payment goes back to Review', () {
      final s = KaasiStore();
      final d = s.detections.first;
      final bank = s.account(d.accountId).balance;
      final ids = s.acceptDetection(d, categoryId: 'health');
      expect(s.detections, isNot(contains(d)));
      s.undoAccept(d, ids);
      expect(s.detections, contains(d));
      expect(s.account(d.accountId).balance, bank);
    });

    test('an undone entry is gone after a restart', () async {
      final path = '${await databaseFactoryFfi.getDatabasesPath()}/kaasi_undo_${DateTime.now().microsecondsSinceEpoch}.db';
      final s = KaasiStore(db: await openWithStarters(path));
      await s.loadData();
      s.undoAdd(s.addEntry(kind: EntryKind.income, amount: 900, accountId: 'main', categoryId: 'salary'));
      await s.flush();
      await (s.db! as KaasiDb).close();
      final again = KaasiStore(
        db: await KaasiDb.open(path: path, factory: databaseFactoryFfi),
      );
      await again.loadData();
      expect(again.entries, isEmpty);
      expect(again.account('main').balance, 0);
    });
  });

  group('overdraw warning', () {
    test('cash going below zero is caught; a credit card is not', () {
      final s = KaasiStore();
      final cash = s.account('cash').balance;
      final low = s.overdraws(s.balanceChanges(kind: EntryKind.expense, amount: cash + 100, accountId: 'cash'));
      expect(low.single.$1.id, 'cash');
      expect(low.single.$2, closeTo(-100, 0.001));
      expect(s.overdraws(s.balanceChanges(kind: EntryKind.expense, amount: 999999, accountId: 'card')), isEmpty);
    });

    test('spending exactly what is there is fine; the charge counts', () {
      final s = KaasiStore();
      final cash = s.account('cash').balance;
      expect(s.overdraws(s.balanceChanges(kind: EntryKind.expense, amount: cash, accountId: 'cash')), isEmpty);
      expect(s.overdraws(s.balanceChanges(kind: EntryKind.expense, amount: cash, accountId: 'cash', fee: 1)), hasLength(1));
    });

    test('a transfer only warns about the account money leaves', () {
      final s = KaasiStore();
      final low = s.overdraws(s.balanceChanges(kind: EntryKind.transfer, amount: s.account('wallet').balance + 1, accountId: 'wallet', toAccountId: 'cash'));
      expect(low.map((x) => x.$1.id), ['wallet']);
    });

    test("an edit counts only the difference from what's already saved", () {
      final s = KaasiStore();
      final cash = s.account('cash').balance;
      s.addEntry(kind: EntryKind.expense, amount: cash, accountId: 'cash', categoryId: 'food');
      final e = s.entries.last;
      expect(s.overdraws(s.balanceChanges(kind: EntryKind.expense, amount: cash, accountId: 'cash', replacing: e)), isEmpty);
      expect(s.overdraws(s.balanceChanges(kind: EntryKind.expense, amount: cash + 1, accountId: 'cash', replacing: e)), hasLength(1));
    });
  });

  group('first day of the week', () {
    final wed = DateTime(2026, 12, 9);
    test('the week starts on the chosen day', () {
      expect(weekStartOf(wed, DateTime.monday), DateTime(2026, 12, 7));
      expect(weekStartOf(wed, DateTime.sunday), DateTime(2026, 12, 6));
      expect(weekStartOf(wed, DateTime.saturday), DateTime(2026, 12, 5));
      expect(weekStartOf(DateTime(2026, 12, 5), DateTime.saturday), DateTime(2026, 12, 5));
    });

    test('"This week" follows it', () {
      const f = HistoryFilter(period: HistoryPeriod.thisWeek);
      expect(f.range(wed, weekStart: DateTime.sunday), (DateTime(2026, 12, 6), DateTime(2026, 12, 13)));
      expect(f.range(wed), (DateTime(2026, 12, 7), DateTime(2026, 12, 14)));
    });
  });

  group('loan due dates', () {
    test('show on the loan and can be cleared', () {
      final s = KaasiStore();
      s.addLoan(person: 'Alex', amount: 3000, lent: true, accountId: 'cash', dueDate: DateTime(2027, 1, 20));
      final loan = s.accounts.last;
      expect(loan.subtitle, contains('due 20 Jan'));
      s.setLoanDue(loan.id, null);
      expect(loan.dueDate, isNull);
      expect(loan.subtitle, isNot(contains('due')));
    });

    test('survive a restart', () async {
      final path = '${await databaseFactoryFfi.getDatabasesPath()}/kaasi_due_${DateTime.now().microsecondsSinceEpoch}.db';
      final s = KaasiStore(db: await openWithStarters(path));
      await s.loadData();
      s.addLoan(person: 'Alex', amount: 3000, lent: false, accountId: 'cash', dueDate: DateTime(2027, 2, 1));
      await s.flush();
      await (s.db! as KaasiDb).close();
      final again = KaasiStore(
        db: await KaasiDb.open(path: path, factory: databaseFactoryFfi),
      );
      await again.loadData();
      expect(again.accounts.last.dueDate, DateTime(2027, 2, 1));
    });
  });

  group('morning check', () {
    test('asks until the balances are confirmed today', () {
      final s = KaasiStore();
      expect(s.needsMorningCheck, isTrue);
      s.confirmBalances();
      expect(s.needsMorningCheck, isFalse);
    });

    test('turned off, it only shows when the balance reminder opens Kaasi', () {
      final s = KaasiStore()..setMorningCheck(false);
      expect(s.needsMorningCheck, isFalse);
      s.showMorningCheck();
      expect(s.needsMorningCheck, isTrue);
      s.confirmBalances();
      expect(s.needsMorningCheck, isFalse);
    });
  });

  test('week start, reminders and the morning check are kept and shared with the browser', () async {
    final s = KaasiStore()
      ..setWeekStart(DateTime.sunday)
      ..setMorningCheck(false)
      ..setWallpaperColors(false)
      ..setReminder(ReminderKind.nudge, on: true, minutes: 21 * 60 + 15);
    await Future<void>.delayed(Duration.zero);
    final again = KaasiStore();
    await again.loadSettings();
    expect((again.weekStart, again.morningCheck, again.wallpaperColors), (DateTime.sunday, false, false));
    expect(again.reminders[ReminderKind.nudge], const Reminder(on: true, minutes: 21 * 60 + 15));
    expect(again.reminders[ReminderKind.loans]!.on, isFalse);

    final browser = KaasiStore()..applySharedSettings(s.sharedSettings);
    expect((browser.weekStart, browser.morningCheck), (DateTime.sunday, false));
    expect(browser.reminders[ReminderKind.nudge]!.minutes, 21 * 60 + 15);
  });

  test('widget and reminder launches are read', () {
    expect(LaunchAction.fromMap({'open': 'add', 'kind': 'transfer'}), isA<AddAction>().having((a) => a.kind, 'kind', EntryKind.transfer));
    expect(LaunchAction.fromMap({'open': 'loan', 'id': 'loan1'}), isA<LoanAction>().having((a) => a.loanId, 'id', 'loan1'));
    expect(LaunchAction.fromMap({'open': 'check'}), isA<CheckAction>());
    expect(LaunchAction.fromMap({'open': 'loan'}), isNull);
    expect(LaunchAction.fromMap(null), isNull);
  });

  testWidgets("the toast's Undo button runs the undo once", (t) async {
    var undone = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(KaasiColors.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showToast(context, 'Income of Rs 900 saved.', onUndo: () => undone++),
              child: const Text('save'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('the morning check shows on Overview and goes once confirmed', (t) async {
    final store = KaasiStore();
    await t.pumpWidget(ChangeNotifierProvider.value(value: store, child: const KaasiApp()));
    await t.pumpAndSettle();
    expect(find.text('Morning check'), findsOneWidget);
    await t.ensureVisible(find.text('Yes, they all match'));
    await t.pumpAndSettle();
    await t.tap(find.text('Yes, they all match'));
    await t.pumpAndSettle();
    expect(find.text('Morning check'), findsNothing);
    expect(store.needsMorningCheck, isFalse);
  });
}
