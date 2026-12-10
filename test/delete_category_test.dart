import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a category no entry uses can be deleted, and stays gone after a restart', () async {
    final s = KaasiStore();
    final gym = s.addCategory(name: 'Gym', iconName: 'fitness_center', hue: Hue.green, income: false);
    expect(s.categoryDeleteProblem(gym.id), isNull);
    expect(s.categoryDeleteProblem('travel'), isNull);
    s.deleteCategory(gym.id);
    s.deleteCategory('travel');
    expect(s.category(gym.id), isNull);
    expect(s.categoriesFor(income: false).map((c) => c.id), isNot(contains('travel')));
    // The name is free again.
    expect(s.categoryNameProblem('Travel', income: false), isNull);

    await Future<void>.delayed(Duration.zero);
    final again = KaasiStore();
    await again.loadSettings();
    expect(again.category(gym.id), isNull);
    expect(again.category('travel'), isNull);
    expect(again.allCategories.any((c) => c.id == 'travel'), isFalse);
  });

  test('a category in use, or one the app needs, is kept', () {
    final s = KaasiStore();
    expect(s.categoryDeleteProblem('food'), contains('Archive it instead'));
    expect(s.categoryDeleteProblem('other'), contains('stays'));
    expect(s.categoryDeleteProblem('fees'), contains('stays'));
    s.deleteCategory('food');
    expect(s.category('food'), isNotNull);
  });

  test('a main category goes with its sub-categories, unless one of them is used', () {
    final s = KaasiStore();
    // Bills: Electricity is used by an entry.
    expect(s.entries.any((e) => e.categoryId == 'bills_power'), isTrue);
    expect(s.categoryDeleteProblem('bills'), contains('sub-categories'));
    expect(s.categoryDeleteProblem('bills_phone'), isNull);
    s.deleteCategory('bills_phone');
    expect(s.subcategoriesOf('bills').map((c) => c.id), isNot(contains('bills_phone')));

    final gym = s.addCategory(name: 'Gym', iconName: 'fitness_center', hue: Hue.green, income: false);
    final yoga = s.addCategory(name: 'Yoga', iconName: 'self_improvement', hue: Hue.green, income: false, parentId: gym.id);
    s.addEntry(kind: EntryKind.expense, amount: 10, accountId: 'cash', categoryId: yoga.id);
    expect(s.categoryDeleteProblem(gym.id), isNotNull);
    expect(s.categoryDeleteProblem(yoga.id), isNotNull);

    final swim = s.addCategory(name: 'Swim', iconName: 'pool', hue: Hue.blue, income: false);
    final laps = s.addCategory(name: 'Laps', iconName: 'pool', hue: Hue.blue, income: false, parentId: swim.id);
    s.deleteCategory(swim.id);
    expect(s.category(swim.id), isNull);
    expect(s.category(laps.id), isNull);
  });
}
