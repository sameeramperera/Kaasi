import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/goal.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/screens/desktop_shell.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

Future<KaasiStore> _open(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  await t.runAsync(() async {
    final l = FontLoader('Inter');
    for (final n in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$n.ttf').readAsBytesSync())));
    }
    await l.load();
  });
  t.view.physicalSize = const Size(1280, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final s = KaasiStore();
  await t.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const DesktopShell()),
    ),
  );
  await t.pump();
  return s;
}

void main() {
  testWidgets('every desktop page opens without layout errors', (t) async {
    await _open(t);
    expect(find.text('Total balance'), findsOneWidget);
    for (final (page, shows) in [
      ('Transactions', 'This view'),
      ('Analytics', 'Month by month'),
      ('Accounts', 'Fix balance'),
      ('Assets', 'No assets yet'),
      ('Review', 'Found payments'),
      ('Subscriptions', 'No subscriptions yet'),
      ('Goals', 'No goals yet'),
      ('Bills', 'No bills yet'),
      ('Lend & borrow', 'Owed to you'),
      ('Settings', 'Time format'),
    ]) {
      await t.tap(find.text(page).first);
      await t.pump();
      expect(find.text(shows), findsWidgets, reason: page);
    }
  });

  testWidgets('searching from the top bar shows the matches in Transactions', (t) async {
    await _open(t);
    await t.enterText(find.byType(TextField).first, 'Lunch');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump();
    expect(find.text('Matching "Lunch"'), findsOneWidget);
    expect(find.text('1 entry'), findsOneWidget);
  });

  testWidgets('New entry saves an expense', (t) async {
    final s = await _open(t);
    final before = s.entries.length;
    await t.tap(find.text('New entry'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(1), 'Fresh Mart');
    await t.enterText(find.byType(TextField).at(2), '1000+250');
    await t.pump();
    expect(find.text('= Rs 1,250.00'), findsOneWidget);
    await t.tap(find.text('Food').last);
    await t.pump();
    await t.tap(find.text('Save expense'));
    await t.pumpAndSettle();
    expect(s.entries.length, before + 1);
    final e = s.entries.last;
    expect((e.kind, e.amount, e.categoryId, e.title), (EntryKind.expense, 1250, 'food', 'Fresh Mart'));
  });

  testWidgets('New entry can be split between categories, and a transfer can go into a goal', (t) async {
    final s = await _open(t);
    s.saveGoal(
      Goal(id: 'g', name: 'Laptop', icon: 'savings', hue: Hue.green, target: 50000),
    );
    await t.tap(find.text('New entry'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(1), 'Fresh Mart');
    await t.enterText(find.byType(TextField).at(2), '1000');
    await t.tap(find.text('Groceries').last);
    await t.pump();
    await t.tap(find.text('Split between categories'));
    await t.pump();
    await t.tap(find.text('Food').last);
    await t.pump();
    expect(find.text('SPLIT BETWEEN'), findsOneWidget);
    expect(find.text('Rs 1,000.00 of Rs 1,000.00 assigned'), findsOneWidget);
    await t.tap(find.text('Save expense'));
    await t.pumpAndSettle();
    final e = s.entries.last;
    expect((e.isSplit, e.amountIn('groceries'), e.amountIn('food')), (true, 500, 500));

    await t.tap(find.text('New entry'));
    await t.pumpAndSettle();
    await t.tap(find.text('Transfer'));
    await t.pump();
    await t.enterText(find.byType(TextField).at(1), '300');
    await t.pump();
    await t.tap(find.text(s.account(s.defaultAccountId(1)).name).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Goal · Laptop'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save transfer'));
    await t.pumpAndSettle();
    final tr = s.entries.last;
    expect((tr.kind, tr.toGoalId, tr.toAccountId, tr.amount), (EntryKind.transfer, 'g', null, 300));
  });

  testWidgets('Accounts: Delete explains why an account with entries can only be archived', (t) async {
    await _open(t);
    await t.tap(find.text('Accounts').first);
    await t.pump();
    await t.tap(find.text('Edit account'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Delete'));
    await t.tap(find.text('Delete'));
    await t.pump();
    expect(find.textContaining('so it can only be archived'), findsOneWidget);
  });

  testWidgets('a transfer\'s From and To swap with the arrows, and amounts group as typed', (t) async {
    final s = await _open(t);
    await t.tap(find.text('New entry'));
    await t.pumpAndSettle();
    await t.tap(find.text('Transfer'));
    await t.pump();
    await t.enterText(find.byType(TextField).at(1), '250000');
    await t.pump();
    expect(find.text('250,000'), findsOneWidget);
    String name(String id) => s.account(id).name;
    final from = s.defaultAccountId(), to = s.defaultAccountId(1);
    expect(find.text(name(from)), findsWidgets);
    await t.tap(find.byTooltip('Swap From and To'));
    await t.pump();
    await t.tap(find.text('Save transfer'));
    await t.pumpAndSettle();
    // More than Savings holds, so Kaasi asks first.
    expect(find.text('Below zero?'), findsOneWidget);
    await t.tap(find.text('Save anyway'));
    await t.pumpAndSettle();
    final e = s.entries.last;
    expect((e.kind, e.amount, e.accountId, e.toAccountId), (EntryKind.transfer, 250000, to, from));
  });
}
