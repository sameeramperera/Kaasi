import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/history_filter.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/screens/history_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

Entry _e(EntryKind kind, DateTime date, {String? cat, String acct = 'cash', String? to}) =>
    Entry(id: '$date$cat$kind', kind: kind, amount: 100, date: date, accountId: acct, toAccountId: to, categoryId: cat);

void main() {
  final now = DateTime(2026, 12, 3, 15);
  String? parentOf(String id) => id == 'bills_power' ? 'bills' : null;
  bool m(HistoryFilter f, Entry e) => f.matches(e, parentOf, now);

  group('periods', () {
    test('this week starts on Monday and ends after Sunday', () {
      const f = HistoryFilter(period: HistoryPeriod.thisWeek);
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 11, 29, 23, 59))), isFalse);
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 11, 30))), isTrue);
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 12, 6, 23, 59))), isTrue);
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 12, 7))), isFalse);
    });

    test('last month and last 3 months cross the year boundary correctly', () {
      final jan = DateTime(2027, 1, 10);
      const last = HistoryFilter(period: HistoryPeriod.lastMonth);
      expect(last.range(jan), (DateTime(2026, 12), DateTime(2027, 1)));
      const three = HistoryFilter(period: HistoryPeriod.last3Months);
      expect(three.range(jan), (DateTime(2026, 11), DateTime(2027, 2)));
    });

    test('a custom range includes both its first and last day', () {
      final f = HistoryFilter(period: HistoryPeriod.custom, from: DateTime(2026, 11, 3), to: DateTime(2026, 11, 17));
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 11, 3, 0, 1))), isTrue);
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 11, 17, 23, 59))), isTrue);
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 11, 18))), isFalse);
      expect(m(f, _e(EntryKind.expense, DateTime(2026, 11, 2, 23, 59))), isFalse);
      expect(f.periodLabel(now), '3 – 17 Nov');
    });

    test('range labels add the year only when it is not this year', () {
      expect(HistoryFilter.rangeLabel(DateTime(2026, 10, 28), DateTime(2026, 11, 4), now), '28 Oct – 4 Nov');
      expect(HistoryFilter.rangeLabel(DateTime(2025, 12, 20), DateTime(2026, 1, 5), now), '20 Dec 2025 – 5 Jan 2026');
      expect(HistoryFilter.rangeLabel(DateTime(2026, 5, 1), DateTime(2026, 5, 1), now), '1 May');
    });
  });

  test('a main category takes in its sub-categories, not the other way', () {
    final power = _e(EntryKind.expense, now, cat: 'bills_power');
    expect(m(const HistoryFilter(categoryIds: {'bills'}), power), isTrue);
    expect(m(const HistoryFilter(categoryIds: {'bills_power'}), _e(EntryKind.expense, now, cat: 'bills')), isFalse);
    expect(m(const HistoryFilter(categoryIds: {'food'}), _e(EntryKind.transfer, now)), isFalse);
  });

  test('an account matches money leaving it or arriving in it', () {
    const f = HistoryFilter(accountIds: {'main'});
    expect(m(f, _e(EntryKind.transfer, now, acct: 'cash', to: 'main')), isTrue);
    expect(m(f, _e(EntryKind.expense, now, acct: 'main')), isTrue);
    expect(m(f, _e(EntryKind.expense, now, acct: 'cash')), isFalse);
  });

  test('filters combine, and count how many are in use', () {
    final f = HistoryFilter(period: HistoryPeriod.thisMonth, kinds: const {EntryKind.income}, categoryIds: const {'salary'});
    expect(f.activeCount, 3);
    expect(m(f, _e(EntryKind.income, now, cat: 'salary')), isTrue);
    expect(m(f, _e(EntryKind.expense, now, cat: 'salary')), isFalse);
    expect(m(f, _e(EntryKind.income, DateTime(2026, 11, 30), cat: 'salary')), isFalse);
  });

  testWidgets('History groups by month with totals and filters by category', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.runAsync(() async {
      final l = FontLoader('Inter');
      for (final n in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
        l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$n.ttf').readAsBytesSync())));
      }
      await l.load();
    });
    t.view.physicalSize = const Size(390 * 3, 2400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = KaasiStore()..entries.clear();
    final today = DateTime.now();
    final lastYear = DateTime(today.year - 1, 6, 15, 10);
    s.addEntry(kind: EntryKind.expense, amount: 1200, accountId: 'cash', categoryId: 'food', title: 'Lunch', date: today);
    s.addEntry(kind: EntryKind.expense, amount: 800, accountId: 'cash', categoryId: 'transport', title: 'Bus', date: today);
    s.addEntry(kind: EntryKind.income, amount: 5000, accountId: 'cash', categoryId: 'salary', title: 'Pay', date: lastYear);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const HistoryScreen()),
      ),
    );
    await t.pump();

    expect(find.text('3 entries'), findsOneWidget);
    expect(find.text('June ${today.year - 1}'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);

    await t.tap(find.text('Category'));
    await t.pumpAndSettle();
    await t.tap(find.text('Food').last);
    await t.pump();
    await t.tap(find.text('Show 1 entry'));
    await t.pumpAndSettle();

    expect(find.text('1 entry'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Bus'), findsNothing);
    expect(find.text('Clear'), findsOneWidget);

    await t.tap(find.text('Clear'));
    await t.pump();
    expect(find.text('3 entries'), findsOneWidget);
  });
}
