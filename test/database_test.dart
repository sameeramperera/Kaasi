import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/data/kaasi_db.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

import 'helpers.dart';

void main() {
  sqfliteFfiInit();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(KaasiStore, String)> fresh() async {
    final path = '${(await databaseFactoryFfi.getDatabasesPath())}/kaasi_test_${DateTime.now().microsecondsSinceEpoch}.db';
    final s = KaasiStore(db: await openWithStarters(path));
    await s.loadSettings();
    await s.loadData();
    return (s, path);
  }

  Future<KaasiStore> reopen(KaasiStore old, String path) async {
    await old.flush();
    await (old.db! as KaasiDb).close();
    final s = KaasiStore(
      db: await KaasiDb.open(path: path, factory: databaseFactoryFfi),
    );
    await s.loadSettings();
    await s.loadData();
    return s;
  }

  test('first launch has no accounts and asks for setup', () async {
    final path = '${(await databaseFactoryFfi.getDatabasesPath())}/kaasi_first_${DateTime.now().microsecondsSinceEpoch}.db';
    final s = KaasiStore(
      db: await KaasiDb.open(path: path, factory: databaseFactoryFfi),
    );
    await s.loadSettings();
    await s.loadData();
    expect(s.needsSetup, isTrue);
    expect(s.accounts, isEmpty);
    s.addAccount(name: 'Cash', group: AccountGroup.cash, iconName: 'payments', hue: Hue.gray, balance: 1500);
    s.addAccount(name: 'Visa', group: AccountGroup.credit, iconName: 'credit_card', hue: Hue.purple, balance: 4000);
    s.finishSetup();
    expect(s.needsSetup, isFalse);
    expect(s.totalBalance, 1500 - 4000);
    final again = await reopen(s, path);
    expect(again.needsSetup, isFalse);
    expect(again.accounts.map((a) => a.balance), [1500, -4000]);
  });

  test('entries, charges, balances, loans and categories survive a restart', () async {
    final (s, path) = await fresh();
    s.fixBalance('main', 50000, asEntry: false);
    s.addEntry(kind: EntryKind.expense, amount: 1200, accountId: 'main', categoryId: 'food', note: 'Lunch with Amal', fee: 25);
    s.addEntry(kind: EntryKind.transfer, amount: 5000, accountId: 'main', toAccountId: 'cash');
    s.addLoan(person: 'Ravi', amount: 2000, lent: true, accountId: 'cash', date: DateTime(2026, 11, 20));
    final loanId = s.accounts.last.id;
    s.repayLoan(loanId, 500, accountId: 'cash', date: DateTime(2026, 12, 1));
    final gym = s.addCategory(name: 'Gym', iconName: 'fitness_center', hue: Hue.green, income: false);
    s.addCategory(name: 'Gas', iconName: 'local_fire_department', hue: Hue.blue, income: false, parentId: 'bills');

    final again = await reopen(s, path);
    expect(again.account('main').balance, 50000 - 1200 - 25 - 5000);
    expect(again.account('cash').balance, 5000 - 2000 + 500);
    expect(again.entries.where((e) => e.note == 'Lunch with Amal').single.amount, 1200);
    expect(again.entries.where((e) => e.categoryId == 'fees').single.amount, 25);
    final ravi = again.account(loanId);
    expect(ravi.balance, 1500);
    expect(ravi.since, DateTime(2026, 11, 20));
    expect(ravi.lastPaid, DateTime(2026, 12, 1));
    expect(again.category(gym.id)?.name, 'Gym');
    expect(again.subcategoriesOf('bills').any((c) => c.name == 'Gas' && c.hue == Hue.purple), isTrue);
  });

  test('a deleted category stays deleted in the database', () async {
    final (s, path) = await fresh();
    final gym = s.addCategory(name: 'Gym', iconName: 'fitness_center', hue: Hue.green, income: false);
    s.deleteCategory(gym.id);
    s.deleteCategory('travel');
    final again = await reopen(s, path);
    expect(again.category(gym.id), isNull);
    expect(again.category('travel'), isNull);
    expect(again.category('food'), isNotNull);
  });

  test('a fully paid loan is gone after a restart', () async {
    final (s, path) = await fresh();
    s.addLoan(person: 'Kasun', amount: 1000, lent: false, accountId: 'cash');
    final id = s.accounts.last.id;
    s.repayLoan(id, 1000, accountId: 'cash');
    final again = await reopen(s, path);
    expect(again.accounts.any((a) => a.id == id), isFalse);
  });

  test('categories saved by the older version move into the database', () async {
    SharedPreferences.setMockInitialValues({'customCategories': '[{"id":"c1","name":"Tips","icon":"paid","hue":"orange","income":true}]'});
    final (s, path) = await fresh();
    expect(s.category('c1')?.name, 'Tips');
    SharedPreferences.setMockInitialValues({});
    final again = await reopen(s, path);
    expect(again.category('c1')?.name, 'Tips');
  });

  test('a new account is saved and a credit card balance is what you owe', () async {
    final (s, path) = await fresh();
    expect(s.accountNameProblem('cash'), contains('Cash'));
    expect(s.accountNameProblem('  '), isNotNull);
    final bank = s.addAccount(name: 'City Bank', group: AccountGroup.bank, iconName: 'account_balance', hue: Hue.blue, balance: 120000);
    final card = s.addAccount(name: 'Visa', group: AccountGroup.credit, iconName: 'credit_card', hue: Hue.purple, balance: 15000);
    expect(s.account(card.id).balance, -15000);
    expect(s.totalBalance, 120000 - 15000);
    final again = await reopen(s, path);
    expect(again.account(bank.id).name, 'City Bank');
    expect(again.account(card.id).group, AccountGroup.credit);
    expect(again.account(card.id).balance, -15000);
  });

  test('an account is edited, then archived only once empty, and comes back', () async {
    final (s, path) = await fresh();
    final w = s.addAccount(name: 'eZ Cash', group: AccountGroup.cash, iconName: 'wallet', hue: Hue.orange, balance: 800);
    s.addEntry(kind: EntryKind.expense, amount: 300, accountId: w.id, categoryId: 'food');
    s.updateAccount(w.id, name: 'eZ Cash wallet', iconName: 'contactless', hue: Hue.teal);
    expect(s.accountNameProblem('ez cash wallet', exceptId: w.id), isNull);
    expect(s.archiveProblem(w.id), contains('still has'));
    s.fixBalance(w.id, 0, asEntry: false);
    expect(s.archiveProblem(w.id), isNull);
    s.archiveAccount(w.id);
    expect(s.moneyAccounts.any((a) => a.id == w.id), isFalse);
    expect(s.entries.where((e) => e.accountId == w.id), isNotEmpty);

    final again = await reopen(s, path);
    final back = again.account(w.id);
    expect(back.name, 'eZ Cash wallet');
    expect(back.hue, Hue.teal);
    expect(back.archived, isTrue);
    again.unarchiveAccount(w.id);
    expect(again.moneyAccounts.any((a) => a.id == w.id), isTrue);
  });

  test('the last account in use cannot be archived', () async {
    final (s, _) = await fresh();
    s.archiveAccount('main');
    expect(s.archiveProblem('cash'), contains('at least one'));
  });

  test('a version 1 database gains the archived column without losing data', () async {
    final path = '${(await databaseFactoryFfi.getDatabasesPath())}/v1_${DateTime.now().microsecondsSinceEpoch}.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            "CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT NOT NULL, subtitle TEXT NOT NULL DEFAULT '', icon TEXT NOT NULL, hue TEXT NOT NULL, grp TEXT NOT NULL, balance REAL NOT NULL DEFAULT 0, due_note TEXT, is_loan INTEGER NOT NULL DEFAULT 0, since INTEGER, last_paid INTEGER, position INTEGER NOT NULL DEFAULT 0)",
          );
          await db.execute(
            "CREATE TABLE entries (id TEXT PRIMARY KEY, kind TEXT NOT NULL, amount REAL NOT NULL, date INTEGER NOT NULL, account_id TEXT NOT NULL, to_account_id TEXT, category_id TEXT, title TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '', auto INTEGER NOT NULL DEFAULT 0)",
          );
          await db.execute(
            "CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, icon TEXT NOT NULL, hue TEXT NOT NULL, income INTEGER NOT NULL DEFAULT 0, parent_id TEXT)",
          );
          await db.insert('accounts', {'id': 'cash', 'name': 'Cash', 'icon': 'payments', 'hue': 'gray', 'grp': 'cash', 'balance': 4200});
          await db.insert('accounts', {'id': 'sv', 'name': 'Home Savings', 'icon': 'savings', 'hue': 'teal', 'grp': 'bank', 'balance': 9000});
        },
      ),
    );
    await old.close();
    final s = KaasiStore(
      db: await KaasiDb.open(path: path, factory: databaseFactoryFfi),
    );
    await s.loadData();
    expect(s.account('cash').balance, 4200);
    expect(s.account('cash').archived, isFalse);
    // Accounts named for saving start as savings accounts.
    expect((s.account('cash').savings, s.account('sv').savings), (false, true));
  });

  test('the savings switch is saved, and a credit card is never a savings account', () async {
    final (s, path) = await fresh();
    final pot = s.addAccount(name: 'Rainy day', group: AccountGroup.bank, iconName: 'savings', hue: Hue.teal, balance: 5000, savings: true);
    final card = s.addAccount(name: 'Visa', group: AccountGroup.credit, iconName: 'credit_card', hue: Hue.purple, savings: true);
    expect((pot.savings, card.savings), (true, false));
    expect(s.accountLine(pot), 'Savings · Bank account');
    final again = await reopen(s, path);
    expect(again.account(pot.id).savings, isTrue);
    again.updateAccount(pot.id, name: 'Rainy day', iconName: 'savings', hue: Hue.teal);
    expect(again.account(pot.id).savings, isFalse);
  });

  test('an upgrade cut short after adding the column still opens', () async {
    final path = '${(await databaseFactoryFfi.getDatabasesPath())}/half_${DateTime.now().microsecondsSinceEpoch}.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            "CREATE TABLE accounts (id TEXT PRIMARY KEY, name TEXT NOT NULL, subtitle TEXT NOT NULL DEFAULT '', icon TEXT NOT NULL, hue TEXT NOT NULL, grp TEXT NOT NULL, balance REAL NOT NULL DEFAULT 0, due_note TEXT, is_loan INTEGER NOT NULL DEFAULT 0, since INTEGER, last_paid INTEGER, position INTEGER NOT NULL DEFAULT 0, archived INTEGER NOT NULL DEFAULT 0)",
          );
          await db.execute(
            "CREATE TABLE entries (id TEXT PRIMARY KEY, kind TEXT NOT NULL, amount REAL NOT NULL, date INTEGER NOT NULL, account_id TEXT NOT NULL, to_account_id TEXT, category_id TEXT, title TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '', auto INTEGER NOT NULL DEFAULT 0)",
          );
          await db.execute(
            "CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, icon TEXT NOT NULL, hue TEXT NOT NULL, income INTEGER NOT NULL DEFAULT 0, parent_id TEXT)",
          );
          await db.insert('accounts', {'id': 'cash', 'name': 'Cash', 'icon': 'payments', 'hue': 'gray', 'grp': 'cash', 'balance': 900});
        },
      ),
    );
    await old.close();
    final s = KaasiStore(
      db: await KaasiDb.open(path: path, factory: databaseFactoryFfi),
    );
    await s.loadData();
    expect(s.account('cash').balance, 900);
  });

  test('editing an entry moves balances; deleting takes them back; both survive a restart', () async {
    final (s, path) = await fresh();
    s.fixBalance('main', 10000, asEntry: false);
    s.addEntry(kind: EntryKind.expense, amount: 1000, accountId: 'main', categoryId: 'food');
    final id = s.entries.last.id;
    expect(s.entries.last.title, 'Food');
    s.updateEntry(id, kind: EntryKind.expense, amount: 1500, accountId: 'cash', categoryId: 'groceries', note: 'weekly', date: DateTime(2026, 12, 1));
    expect(s.account('main').balance, 10000);
    expect(s.account('cash').balance, -1500);
    expect(s.entries.firstWhere((e) => e.id == id).title, 'Groceries');
    s.updateEntry(id, kind: EntryKind.transfer, amount: 2000, accountId: 'main', toAccountId: 'cash', date: DateTime(2026, 12, 1));
    expect(s.account('main').balance, 8000);
    expect(s.account('cash').balance, 2000);
    var again = await reopen(s, path);
    expect(again.entries.firstWhere((e) => e.id == id).kind, EntryKind.transfer);
    again.deleteEntry(id);
    expect(again.account('main').balance, 10000);
    expect(again.account('cash').balance, 0);
    again = await reopen(again, path);
    expect(again.entries.any((e) => e.id == id), isFalse);
    final fix = again.entries.firstWhere((e) => e.kind == EntryKind.balanceFix);
    expect(again.canEdit(fix), isFalse);
    again.deleteEntry(fix.id);
    expect(again.entries.any((e) => e.id == fix.id), isTrue);
  });

  test('built-in categories can be renamed and archived; locked ones stay', () async {
    final (s, path) = await fresh();
    s.updateCategory('bills', name: 'Utilities', iconName: 'bolt', hue: Hue.teal);
    expect(s.category('bills')!.name, 'Utilities');
    expect(s.subcategoriesOf('bills').every((c) => c.hue == Hue.teal), isTrue);
    s.setCategoryArchived('education', true);
    expect(s.categoriesFor(income: false).any((c) => c.id == 'education'), isFalse);
    expect(s.category('education'), isNotNull);
    s.setCategoryArchived('fees', true);
    expect(s.categoriesFor(income: false).any((c) => c.id == 'fees'), isTrue);
    s.setCategoryArchived('bills_water', true);
    expect(s.subcategoriesOf('bills').any((c) => c.id == 'bills_water'), isFalse);
    expect(s.categoryNameProblem('utilities', income: false, exceptId: 'bills'), isNull);
    final again = await reopen(s, path);
    expect(again.category('bills')!.name, 'Utilities');
    expect(again.archivedCategories.map((c) => c.id), containsAll(['education', 'bills_water']));
    again.setCategoryArchived('education', false);
    expect(again.categoriesFor(income: false).any((c) => c.id == 'education'), isTrue);
  });

  test('a credit card due day shows the next due date and is saved', () async {
    final (s, path) = await fresh();
    final card = s.addAccount(name: 'Visa', group: AccountGroup.credit, iconName: 'credit_card', hue: Hue.purple, dueDay: 31);
    expect(s.dueLine(card, today: DateTime(2026, 2, 10)), 'Due 28 Feb');
    expect(s.dueLine(card, today: DateTime(2026, 3, 31)), 'Due 31 Mar');
    s.updateAccount(card.id, name: 'Visa', iconName: 'credit_card', hue: Hue.purple, dueDay: 15);
    expect(s.dueLine(card, today: DateTime(2026, 12, 16)), 'Due 15 Jan');
    expect(s.dueLine(s.account('cash')), isNull);
    final again = await reopen(s, path);
    expect(again.account(card.id).dueDay, 15);
  });
}
