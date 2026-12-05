import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kasi/data/kasi_store.dart';
import 'package:kasi/data/models.dart';
import 'package:kasi/screens/onboarding_screen.dart';
import 'package:kasi/theme/kasi_theme.dart';

void main() {
  testWidgets('setup picks the currency and creates accounts with their balances', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(400, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = KasiStore()
      ..accounts.clear()
      ..needsSetup = true;
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KasiColors.light), home: const OnboardingScreen()),
      ),
    );

    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    await t.tap(find.text('US dollar'));
    await t.pump();
    expect(s.currencyCode, 'USD');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();

    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'Wallet');
    await t.enterText(fields.at(1), '1500');
    await t.enterText(fields.at(2), 'HNB');
    await t.enterText(fields.at(3), '250000.50');
    await t.scrollUntilVisible(find.text('Credit card'), 100, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    await t.ensureVisible(find.text('Credit card'));
    await t.pumpAndSettle();
    await t.tap(find.text('Credit card'));
    await t.pumpAndSettle();
    // Credit card's name and balance are the last two fields.
    await t.ensureVisible(find.byType(TextField).last);
    await t.enterText(find.byType(TextField).last, '4000');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();

    expect(s.accounts.map((a) => (a.name, a.group, a.balance)), [
      ('Wallet', AccountGroup.cash, 1500),
      ('HNB', AccountGroup.bank, 250000.5),
      ('Credit card', AccountGroup.credit, -4000),
    ]);
    expect(find.text("You're all set"), findsOneWidget);
    await t.tap(find.text('Start using Kasi'));
    expect(s.needsSetup, isFalse);
  });

  testWidgets('two accounts with the same name are stopped', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = KasiStore()
      ..accounts.clear()
      ..needsSetup = true;
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KasiColors.light), home: const OnboardingScreen()),
      ),
    );
    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(2), 'cash');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text("Two accounts can't share a name."), findsOneWidget);
    expect(s.accounts, isEmpty);
  });

  testWidgets('swiping right goes back a step, but not past the last', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = KasiStore()
      ..accounts.clear()
      ..needsSetup = true;
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KasiColors.light), home: const OnboardingScreen()),
      ),
    );
    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('Your accounts'), findsOneWidget);
    await t.fling(find.text('Your accounts'), const Offset(400, 0), 1000);
    await t.pumpAndSettle();
    expect(find.text('Your currency'), findsOneWidget);
    await t.fling(find.text('Your currency'), const Offset(-400, 0), 1000);
    await t.pumpAndSettle();
    expect(find.text('Your currency'), findsOneWidget);
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text("You're all set"), findsOneWidget);
    await t.fling(find.text("You're all set"), const Offset(400, 0), 1000);
    await t.pumpAndSettle();
    expect(find.text("You're all set"), findsOneWidget);
  });
}
