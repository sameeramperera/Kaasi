import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/screens/accounts_screen.dart';
import 'package:kaasi/screens/lend_borrow_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  Future<KaasiStore> store() async {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    for (final l in s.accounts.where((a) => a.isLoan).toList()) {
      s.accounts.remove(l);
    }
    return s;
  }

  testWidgets('Lend & borrow lists who owes you and whom you owe, and Accounts no longer shows loans', (t) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = await store();
    s.addLoan(person: 'Dilani', amount: 1000, lent: true, accountId: 'cash');
    s.addLoan(person: 'Malik', amount: 400, lent: false, accountId: 'cash');
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const LendBorrowScreen()),
      ),
    );
    expect(find.text('Owed to you'), findsWidgets);
    expect(find.text('You owe'), findsWidgets);
    expect(find.text('Dilani'), findsOneWidget);
    expect(find.text('Malik'), findsOneWidget);

    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const Scaffold(body: AccountsScreen())),
      ),
    );
    await t.pump();
    expect(find.text('Dilani'), findsNothing);
    expect(find.text('Malik'), findsNothing);
    expect(find.text('Lend & borrow'), findsNothing);
  });
}
