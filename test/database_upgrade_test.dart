import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/data/kaasi_db.dart';
import 'package:kaasi/data/models.dart';

void main() {
  sqfliteFfiInit();

  test('a database from release 2.0.0 (version 9) opens, keeps its data, and takes splits and goal transfers', () async {
    final path = '${await databaseFactoryFfi.getDatabasesPath()}/kaasi_v9_${DateTime.now().microsecondsSinceEpoch}.db';
    // The tables exactly as version 9 created them.
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 9,
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT NOT NULL, subtitle TEXT NOT NULL DEFAULT '', icon TEXT NOT NULL, hue TEXT NOT NULL,
            grp TEXT NOT NULL, balance REAL NOT NULL DEFAULT 0, due_note TEXT, is_loan INTEGER NOT NULL DEFAULT 0, since INTEGER, last_paid INTEGER,
            position INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0, due_day INTEGER, due_date INTEGER, savings INTEGER NOT NULL DEFAULT 0,
            note TEXT NOT NULL DEFAULT '')''');
          await db.execute('''CREATE TABLE entries (id TEXT PRIMARY KEY, kind TEXT NOT NULL, amount REAL NOT NULL, date INTEGER NOT NULL, account_id TEXT NOT NULL,
            to_account_id TEXT, category_id TEXT, title TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '', auto INTEGER NOT NULL DEFAULT 0)''');
          await db.execute('CREATE INDEX entries_date ON entries(date)');
          await db.execute('''CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, icon TEXT NOT NULL, hue TEXT NOT NULL, income INTEGER NOT NULL DEFAULT 0,
            parent_id TEXT, archived INTEGER NOT NULL DEFAULT 0, deleted INTEGER NOT NULL DEFAULT 0)''');
          await db.execute('''CREATE TABLE detections (id TEXT PRIMARY KEY, merchant TEXT NOT NULL, amount REAL NOT NULL, income INTEGER NOT NULL DEFAULT 0,
            source TEXT NOT NULL DEFAULT '', account_id TEXT NOT NULL, at INTEGER NOT NULL, text TEXT NOT NULL DEFAULT '', category_id TEXT, reason TEXT, to_account_id TEXT)''');
        },
      ),
    );
    await old.insert('accounts', {'id': 'main', 'name': 'Bank', 'icon': 'account_balance', 'hue': 'blue', 'grp': 'bank', 'balance': 5000});
    await old.insert('entries', {'id': 'e1', 'kind': 'expense', 'amount': 120.0, 'date': 1700000000000, 'account_id': 'main', 'category_id': 'food', 'title': 'Lunch'});
    await old.insert('detections', {'id': 'd1', 'merchant': 'Shop', 'amount': 40.0, 'source': 'Bank', 'account_id': 'main', 'at': 1700000000000, 'text': 'USD 40 debited'});
    await old.close();

    final db = await KaasiDb.open(path: path, factory: databaseFactoryFfi);
    final entries = await db.entries();
    expect((entries.single.title, entries.single.amount, entries.single.isSplit, entries.single.toGoalId), ('Lunch', 120.0, false, null));
    final det = await db.detections();
    expect(det.single.merchant, 'Shop');
    expect(det.single.suggestedCategoryIds, isEmpty);

    await db.save(
      entries: [
        Entry(
          id: 'e2',
          kind: EntryKind.expense,
          amount: 100,
          date: DateTime(2026, 12, 1),
          accountId: 'main',
          categoryId: 'food',
          splits: const [CategoryShare('food', 60), CategoryShare('groceries', 40)],
        ),
        Entry(id: 'e3', kind: EntryKind.transfer, amount: 30, date: DateTime(2026, 12, 2), accountId: 'main', toGoalId: 'goal1'),
      ],
    );
    await db.close();
    final again = await KaasiDb.open(path: path, factory: databaseFactoryFfi);
    final all = {for (final e in await again.entries()) e.id: e};
    expect((all['e2']!.isSplit, all['e2']!.amountIn('groceries'), all['e3']!.toGoalId), (true, 40, 'goal1'));
    expect(all['e1']!.title, 'Lunch');
    await again.close();
  });
}
