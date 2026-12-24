import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/goal.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/screens/goals_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

Goal goal({double target = 12000, DateTime? date}) => Goal(id: 'g', name: 'Laptop', icon: 'savings', hue: Hue.green, target: target, targetDate: date);

void main() {
  test('progress follows what was put in and taken out, and a monthly amount is worked out from the date', () {
    var g = goal(date: DateTime(2027, 6, 15));
    expect((g.saved, g.progress, g.isDone), (0, 0, false));
    g = g.copyWith(
      savings: [
        GoalSaving(id: '1', date: DateTime(2026, 12, 1), amount: 5000),
        GoalSaving(id: '2', date: DateTime(2026, 12, 5), amount: -1000),
      ],
    );
    expect((g.saved, g.remaining), (4000, 8000));
    expect(g.progress, closeTo(1 / 3, 1e-9));
    // Six months to go from 15 Dec 2026 to 15 Jun 2027.
    expect(g.monthlyNeeded(DateTime(2026, 12, 15)), closeTo(8000 / 6, 1e-9));
    final done = g.copyWith(savings: [...g.savings, GoalSaving(id: '3', date: DateTime(2026, 12, 6), amount: 8000)]);
    expect((done.isDone, done.progress, done.monthlyNeeded(DateTime(2026, 12, 15))), (true, 1, null));
    expect(goal().monthlyNeeded(DateTime(2026, 12, 15)), isNull);
  });

  test('a goal saves, takes money in and out, survives JSON, and reaches the backup settings', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    s.saveGoal(goal(date: DateTime(2027, 6, 15)));
    final id = s.addToGoal('g', 3000, note: 'Bonus');
    s.addToGoal('g', -500);
    expect(s.goals.single.saved, 2500);
    s.removeGoalSaving('g', id!);
    expect(s.goals.single.saved, -500);
    final back = Goal.fromJson(s.goals.single.toJson())!;
    expect((back.name, back.target, back.targetDate, back.savings.length), ('Laptop', 12000, DateTime(2027, 6, 15), 1));
    expect((s.sharedSettings['goals'] as List).length, 1);
    final other = KaasiStore()..applySharedSettings({'goals': s.sharedSettings['goals']});
    expect(other.goals.single.name, 'Laptop');
    s.deleteGoal('g');
    expect(s.goals, isEmpty);
  });

  test('a transfer into a goal leaves the account, counts for the goal, keeps net worth, and deleting the goal returns it', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore()..saveGoal(goal());
    final acct = s.moneyAccounts.first;
    final before = acct.balance, worth = s.netWorth;
    final ids = s.addEntry(kind: EntryKind.transfer, amount: 2000, accountId: acct.id, toGoalId: 'g');
    final e = s.entries.firstWhere((x) => x.id == ids.first);
    expect((e.toGoalId, e.toAccountId), ('g', null));
    expect(acct.balance, before - 2000);
    expect(s.goalView(s.goals.single).saved, 2000);
    expect(s.netWorth, worth, reason: 'money moved into a goal is still yours');
    expect(s.transferTarget(e), 'Laptop');
    // A tally on top adds to it; only the transfer touches the account.
    s.addToGoal('g', 500);
    expect(s.goalView(s.goals.single).saved, 2500);
    expect(acct.balance, before - 2000);
    s.deleteGoal('g');
    expect(acct.balance, before);
    expect(s.entries.any((x) => x.toGoalId == 'g'), isFalse);
  });

  testWidgets('the Goals page lists a goal with its progress, and opens it', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = KaasiStore()..saveGoal(goal());
    s.addToGoal('g', 6000);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const GoalsScreen()),
      ),
    );
    expect(find.text('Laptop'), findsOneWidget);
    expect(find.text('50%'), findsWidgets);
    await t.tap(find.text('Laptop'));
    await t.pumpAndSettle();
    expect(find.text('HISTORY'), findsOneWidget);
    expect(find.text('Add money'), findsOneWidget);
  });
}
