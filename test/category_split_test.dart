import 'package:flutter_test/flutter_test.dart';
import 'package:kaasi/data/category_split.dart';
import 'package:kaasi/data/models.dart';

void main() {
  test('untouched parts share the total equally', () {
    expect(fillShares(1000, [null, null]), [500, 500]);
    expect(fillShares(100, [null, null, null]), [33.33, 33.33, 33.34]);
  });

  test('the others fill what is left after a typed amount', () {
    expect(fillShares(1000, [700, null]), [700, 300]);
    expect(fillShares(1000, [null, 250, null]), [375, 250, 375]);
  });

  test('over-typing leaves nothing for the rest', () {
    expect(fillShares(1000, [1200, null]), [1200, 0]);
  });

  test('currencies without decimals round to whole units', () {
    expect(fillShares(100, [null, null, null], decimals: 0), [33, 33, 34]);
  });

  test('tidyShares merges, drops empty parts and needs two', () {
    expect(tidyShares([const CategoryShare('a', 5), const CategoryShare('a', 5)]), isEmpty);
    final t = tidyShares([const CategoryShare('a', 3), const CategoryShare('b', 7), const CategoryShare('c', 0)]);
    expect([for (final p in t) p.categoryId], ['b', 'a']);
  });

  test('an unsplit entry counts whole in its category', () {
    final e = Entry(id: 'x', kind: EntryKind.expense, amount: 10, date: DateTime(2026), accountId: 'a', categoryId: 'food');
    expect(e.amountIn('food'), 10);
    expect(e.amountIn('fun'), 0);
  });
}
