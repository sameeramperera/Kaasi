import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/data/icon_catalog.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('custom categories', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('a new category sits before Other and only in its own kind', () {
      final s = KaasiStore();
      final cat = s.addCategory(name: '  Gym ', iconName: 'fitness_center', hue: Hue.green, income: false);
      final expense = s.categoriesFor(income: false);
      expect(cat.name, 'Gym');
      expect(expense.last.id, 'other');
      expect(expense[expense.length - 2].id, cat.id);
      expect(s.categoriesFor(income: true).any((c) => c.id == cat.id), isFalse);
      expect(s.category(cat.id)?.name, 'Gym');
    });

    test('names must be present, short and not already used', () {
      final s = KaasiStore();
      expect(s.categoryNameProblem('   ', income: false), isNotNull);
      expect(s.categoryNameProblem('A' * 21, income: false), isNotNull);
      expect(s.categoryNameProblem('food', income: false), contains('Food'));
      expect(s.categoryNameProblem('Food', income: true), isNull);
      expect(s.categoryNameProblem('Gym', income: false), isNull);
    });

    test('they are saved on the phone and come back on the next launch', () async {
      SharedPreferences.setMockInitialValues({});
      final s = KaasiStore();
      s.addCategory(name: 'Tips', iconName: 'paid', hue: Hue.orange, income: true);
      await Future<void>.delayed(Duration.zero);
      final again = KaasiStore();
      await again.loadSettings();
      final tips = again.categoriesFor(income: true).where((c) => c.name == 'Tips').single;
      expect(tips.hue, Hue.orange);
      expect(tips.icon, 'assets/icons/material/paid.svg');
    });

    test('a damaged saved value does not stop the app opening', () async {
      SharedPreferences.setMockInitialValues({'customCategories': 'not json'});
      final s = KaasiStore();
      await s.loadSettings();
      expect(s.customCategories, isEmpty);
    });

    test('every icon in the picker is bundled', () {
      for (final i in iconCatalog) {
        expect(File('assets/icons/material/${i.name}.svg').existsSync(), isTrue, reason: i.name);
      }
    });

    test('a sub-category sits inside its main one and adds up into it', () {
      final s = KaasiStore();
      final gas = s.addCategory(name: 'Gas', iconName: 'local_fire_department', hue: Hue.green, income: false, parentId: 'bills');
      expect(gas.hue, Hue.purple);
      expect(s.subcategoriesOf('bills').map((c) => c.name), containsAll(['Electricity', 'Water', 'Internet', 'Phone', 'Gas']));
      expect(s.categoriesFor(income: false).any((c) => c.id == gas.id), isFalse);
      expect(s.mainCategory(gas.id)!.id, 'bills');
      final month = DateTime.now();
      final before = s.spendingByCategory(month).where((e) => e.key.id == 'bills').firstOrNull?.value ?? 0;
      s.addEntry(kind: EntryKind.expense, amount: 900, accountId: 'cash', categoryId: gas.id);
      expect(s.spendingByCategory(month).firstWhere((e) => e.key.id == 'bills').value, before + 900);
    });

    test('sub-category names only clash within the same main category', () {
      final s = KaasiStore();
      expect(s.categoryNameProblem('water', income: false, parentId: 'bills'), contains('Bills already has Water'));
      expect(s.categoryNameProblem('Water', income: false, parentId: 'food'), isNull);
    });

    test('sub-categories are saved with their main category', () async {
      final s = KaasiStore();
      s.addCategory(name: 'Gas', iconName: 'local_fire_department', hue: Hue.green, income: false, parentId: 'bills');
      await Future<void>.delayed(Duration.zero);
      final again = KaasiStore();
      await again.loadSettings();
      expect(again.subcategoriesOf('bills').any((c) => c.name == 'Gas'), isTrue);
    });
  });
}
