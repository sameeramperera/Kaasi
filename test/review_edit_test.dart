import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/screens/review_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  testWidgets('a found payment\'s name and amount can be fixed before adding', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = KaasiStore()..detections.clear();
    s.importNotices([
      {'id': 'p', 'app': 'Bank', 'title': 'Bank', 'text': 'Payment of USD 20.00 to JOHN', 'time': DateTime(2026, 12, 3, 9).millisecondsSinceEpoch},
    ]);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: const Scaffold(body: ReviewScreen()),
        ),
      ),
    );

    await t.tap(find.byTooltip('Edit name and amount'));
    await t.pumpAndSettle();
    expect(find.text('Edit payment'), findsOneWidget);
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'Corner cafe');
    await t.enterText(fields.at(1), '1,250.5');
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.text('Corner cafe'), findsOneWidget);

    await t.tap(find.text('Food'));
    await t.pump();
    await t.tap(find.text('Add expense'));
    await t.pump();
    expect(s.entries.last.title, 'Corner cafe');
    expect(s.entries.last.amount, 1250.5);
    expect(s.detections, isEmpty);
  });

  testWidgets('adding an edited payment leaves the ones below it as they were', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(400, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = KaasiStore()..detections.clear();
    s.importNotices([
      for (var i = 0; i < 3; i++)
        {
          'id': 'p$i',
          'app': 'Bank',
          'title': 'Bank',
          'text': 'Payment of USD ${(i + 1) * 10}.00 to SHOP$i',
          'time': DateTime(2026, 12, 3, 9 - i).millisecondsSinceEpoch,
        },
    ]);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: const Scaffold(body: ReviewScreen()),
        ),
      ),
    );

    await t.tap(find.byTooltip('Edit name and amount').first);
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'EDITED');
    await t.enterText(fields.at(1), '999');
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    await t.tap(find.text('Food').first);
    await t.pump();
    await t.tap(find.text('Add expense').first);
    await t.pumpAndSettle();

    expect(s.detections.map((d) => d.merchant), ['Shop1', 'Shop2']);
    expect(find.text('EDITED'), findsNothing);
    expect(find.text('Shop1'), findsOneWidget);
    expect(find.text('Shop2'), findsOneWidget);
  });
}
