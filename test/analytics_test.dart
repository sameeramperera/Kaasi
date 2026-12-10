import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/screens/analytics_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  testWidgets('Where it went shows every category spent in, not just six', (t) async {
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
    final s = KaasiStore();
    final cats = ['groceries', 'food', 'transport', 'bills', 'shopping', 'health', 'fun', 'rent', 'education'];
    final now = DateTime.now();
    for (var i = 0; i < cats.length; i++) {
      s.addEntry(kind: EntryKind.expense, amount: 1000.0 * (i + 1), accountId: 'cash', categoryId: cats[i], date: DateTime(now.year, now.month, 1, 10));
    }
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: const Scaffold(body: AnalyticsScreen()),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    for (final id in cats) {
      final name = s.category(id)!.name;
      expect(find.textContaining(name), findsWidgets, reason: name);
    }
  });
}
