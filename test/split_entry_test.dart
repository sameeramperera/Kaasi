import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/data/kaasi_db.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';

import 'helpers.dart';

void main() {
  sqfliteFfiInit();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(KaasiStore, String)> fresh() async {
    final path = '${(await databaseFactoryFfi.getDatabasesPath())}/kaasi_split_${DateTime.now().microsecondsSinceEpoch}.db';
    final s = KaasiStore(db: await openWithStarters(path));
    await s.loadSettings();
    await s.loadData();
    return (s, path);
  }

  test('a split counts each part in its own category, and survives a restart', () async {
    final (s, path) = await fresh();
    final day = DateTime(2026, 12, 10, 12);
    s.addEntry(
      kind: EntryKind.expense,
      amount: 1000,
      accountId: 'main',
      date: day,
      splits: const [CategoryShare('groceries', 700), CategoryShare('shopping', 300)],
    );
    final e = s.entries.last;
    expect(e.isSplit, isTrue);
    expect(e.categoryId, 'groceries');
    expect(s.spentIn(day), 1000);
    final by = {for (final m in s.spendingByCategory(day)) m.key.id: m.value};
    expect(by['groceries'], 700);
    expect(by['shopping'], 300);

    final again = await _reopen(s, path);
    final back = again.entries.last;
    expect(back.isSplit, isTrue);
    expect(back.amountIn('shopping'), 300);
  });

  test('parts that do not add up to the amount are not saved as a split', () async {
    final (s, _) = await fresh();
    s.addEntry(
      kind: EntryKind.expense,
      amount: 1000,
      accountId: 'main',
      categoryId: 'food',
      splits: const [CategoryShare('groceries', 700), CategoryShare('shopping', 200)],
    );
    expect(s.entries.last.isSplit, isFalse);
    expect(s.entries.last.categoryId, 'food');
  });
}

Future<KaasiStore> _reopen(KaasiStore old, String path) async {
  await old.flush();
  await (old.db! as KaasiDb).close();
  final s = KaasiStore(db: await KaasiDb.open(path: path, factory: databaseFactoryFfi));
  await s.loadSettings();
  await s.loadData();
  return s;
}
