import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/screens/home_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  testWidgets('tapping an entry shows it read-only; the pencil edits and the bin deletes', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = KaasiStore();
    s.addEntry(kind: EntryKind.expense, amount: 450, accountId: 'cash', categoryId: 'food', title: 'Lunch', date: DateTime.now());
    final e = s.entries.firstWhere((x) => x.title == 'Lunch');
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: Scaffold(body: EntryRow(entry: e)),
        ),
      ),
    );
    await t.tap(find.text('Lunch'));
    await t.pumpAndSettle();
    expect((find.text('Paid from').evaluate().length, find.byType(TextField).evaluate().length), (1, 0));
    expect(find.bySemanticsLabel('Edit entry'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('Edit entry'));
    await t.pumpAndSettle();
    expect(find.text('Edit entry'), findsOneWidget);
    Navigator.of(t.element(find.text('Edit entry'))).pop();
    await t.pumpAndSettle();

    await t.tap(find.text('Lunch'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Delete entry'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(s.entries.any((x) => x.id == e.id), false);
    expect(find.text('Entry deleted.'), findsOneWidget);
  });
}
