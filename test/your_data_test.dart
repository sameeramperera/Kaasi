import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/data/entries_csv.dart';
import 'package:kaasi/data/kaasi_data.dart';
import 'package:kaasi/data/kaasi_db.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/theme/kaasi_theme.dart';
import 'package:kaasi/widgets/app_icon.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(KaasiStore, String)> fresh() async {
    final path = '${await databaseFactoryFfi.getDatabasesPath()}/data_${DateTime.now().microsecondsSinceEpoch}.db';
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

  Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

  group('backup and restore', () {
    test('a backup restores everything on another phone, and it survives a restart', () async {
      final (a, _) = await fresh();
      a.addEntry(kind: EntryKind.expense, amount: 1250, accountId: 'cash', categoryId: 'food', title: 'Fresh Mart', note: 'lunch', fee: 25);
      a.addEntry(kind: EntryKind.transfer, amount: 500, accountId: 'main', toAccountId: 'cash');
      final pizza = a.addCategory(name: 'Pizza', iconName: '$emojiIcon🍕', hue: Hue.custom(const Color(0xFFE0457B)), income: false);
      a.addLoan(person: 'Dilani', amount: 300, lent: true, accountId: 'cash');
      a.setCurrency('USD');
      await a.flush();
      final file = DataFile.read('Kaasi backup.json', bytes(a.snapshot.encode()));
      expect(file.fromSpreadsheet, isFalse);

      final (b, path) = await fresh();
      await b.restore(file.data);
      for (final s in [b, await reopen(b, path)]) {
        expect(s.entries.length, a.entries.length);
        expect(s.account('cash').balance, a.account('cash').balance);
        expect(s.account('main').balance, a.account('main').balance);
        expect(s.category(pizza.id)?.icon, '$emojiIcon🍕');
        expect(s.accounts.where((x) => x.isLoan).single.name, 'Dilani');
        expect(s.entries.firstWhere((e) => e.title == 'Fresh Mart').note, 'lunch');
      }
      expect(b.currencyCode, 'USD');
      expect(b.loanPeople, ['Dilani']);
    });

    test('the file the phone writes in the background restores, also one Kaasi wrote as Kasi', () async {
      final (a, path) = await fresh();
      a.addEntry(kind: EntryKind.income, amount: 5000, accountId: 'main', categoryId: 'salary');
      await a.flush();
      await (a.db! as KaasiDb).close();
      final raw = await databaseFactoryFfi.openDatabase(path);
      final json = {
        'app': 'kasi',
        'format': 1,
        'created': 1796000000000,
        for (final t in ['accounts', 'entries', 'categories', 'detections']) t: await raw.query(t),
        'settings': {'currency': 'LKR'},
      };
      await raw.close();
      final (b, _) = await fresh();
      await b.restore(DataFile.read('Kaasi backup.json', bytes(jsonEncode(json))).data);
      expect(b.entries.single.amount, 5000);
      expect(b.account('main').balance, 5000);
    });

    test('a damaged or foreign file is refused, and nothing changes', () async {
      expect(() => DataFile.read('x.json', bytes('{"hello": 1}')), throwsFormatException);
      expect(() => DataFile.read('x.json', bytes('not json')), throwsFormatException);
      expect(() => DataFile.read('t.json', bytes('{"v": 8, "txns": []}')), throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('another app'))));
      expect(() => DataFile.read('k.json', bytes('{"app": "kaasi", "format": 99}')), throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('newer'))));
    });

    test('delete all data empties everything and opens setup; theme and currency stay', () async {
      final (s, path) = await fresh();
      s.addEntry(kind: EntryKind.expense, amount: 10, accountId: 'cash', categoryId: 'food');
      s.addLoan(person: 'Dilani', amount: 300, lent: true, accountId: 'cash');
      s.setCurrency('EUR');
      await s.deleteAll();
      expect(s.accounts, isEmpty);
      expect(s.entries, isEmpty);
      expect(s.loanPeople, isEmpty);
      expect(s.needsSetup, isTrue);
      expect(s.currencyCode, 'EUR');
      final again = await reopen(s, path);
      expect(again.accounts, isEmpty);
      expect(again.needsSetup, isTrue);
    });
  });

  test('the CSV export lists every entry, money out negative, sub-categories as Main › Sub', () {
    final s = KaasiStore();
    s.entries.clear();
    s.addEntry(kind: EntryKind.expense, amount: 1250, accountId: 'cash', categoryId: 'bills_power', title: 'CEB, "Nov"');
    final csv = entriesCsv(s, s.entries).trim().split('\r\n');
    expect(csv.first, startsWith('Date,Time,Type'));
    expect(csv[1], contains('"CEB, ""Nov"""'));
    expect(csv[1], contains('"Bills › Electricity"'));
    expect(csv[1], contains('-1250.00'));
  });

  group('Excel files', () {
    Uint8List book(Map<String, List<List<CellValue?>>> sheets) {
      final x = Excel.createExcel();
      for (final e in sheets.entries) {
        final sh = x[e.key];
        for (final r in e.value) {
          sh.appendRow(r);
        }
      }
      x.delete('Sheet1');
      return Uint8List.fromList(x.encode()!);
    }

    TextCellValue t(String s) => TextCellValue(s);

    test('accounts, categories, entries, loans and settings are read', () async {
      final file = DataFile.read(
        'Kaasi.xlsx',
        book({
          'Accounts': [
            [t('Name'), t('Type'), t('Balance'), t('Colour'), t('Icon')],
            [t('Union Bank'), t('Bank'), const DoubleCellValue(1000.5), t('#DF5F2B'), t('🏦')],
            [t('Wallet'), t('Cash')], // balance worked out from entries
          ],
          'Categories': [
            [t('Name'), t('Type'), t('Main category'), t('Colour'), t('Icon'), t('Archived')],
            [t('Groceries'), t('Expense'), null, t('#15A06F'), t('🛒')], // changes the built-in one
            [t('Gym'), t('Expense'), null, null, t('fitness_center')],
            [t('Gas'), t('Expense'), t('Bills')],
            [t('Old'), t('Expense'), null, null, null, t('Yes')],
          ],
          'Entries': [
            [t('Date'), t('Time'), t('Type'), t('Amount'), t('Account'), t('To account'), t('Category'), t('Paid to / Received from'), t('Note')],
            [
              const DateCellValue(year: 2026, month: 11, day: 10),
              t('9:05 PM'),
              t('Expense'),
              const IntCellValue(250),
              t('Wallet'),
              null,
              t('Groceries'),
              t('Fresh Mart'),
              t('milk'),
            ],
            [t('2026-11-11'), t('08:00'), t('Income'), const IntCellValue(1000), t('Wallet'), null, t('Salary')],
            [t('11/11/2026'), null, t('Transfer'), const IntCellValue(100), t('Wallet'), t('Union Bank')],
            [t('2026-11-12'), null, t('Balance fix'), const DoubleCellValue(-50), t('Wallet')],
            [t('2026-11-12'), null, t('Expense'), const IntCellValue(80), t('Wallet'), null, t('Bills › Gas')],
            [t('2026-11-13'), null, t('Expense'), const IntCellValue(40), t('Pocket'), null, t('Snacks')], // new account and category
            [null, null, t('Expense'), const IntCellValue(10), t('Wallet')], // no date: skipped
          ],
          'Loans': [
            [t('Person'), t('Type'), t('Owed'), t('Account'), t('Since')],
            [t('Ravi'), t('Lent'), const IntCellValue(500), t('Wallet'), t('2026-11-01')],
            [t('Nangi'), t('Borrowed'), const IntCellValue(0)], // paid back: only the name
          ],
          'Settings': [
            [t('Setting'), t('Value')],
            [t('Currency'), t('USD')],
            [t('Time format'), t('24')],
          ],
        }),
      );
      expect(file.fromSpreadsheet, isTrue);
      final s = KaasiStore();
      await s.restore(file.data);

      final hnb = s.accounts.firstWhere((a) => a.name == 'Union Bank');
      expect((hnb.group, hnb.balance, hnb.hue.name, hnb.icon), (AccountGroup.bank, 1000.5, '#DF5F2B', '$emojiIcon🏦'));
      final wallet = s.accounts.firstWhere((a) => a.name == 'Wallet');
      expect(wallet.balance, -250 + 1000 - 100 - 50 - 80, reason: 'worked out from its entries');
      expect(s.accounts.any((a) => a.name == 'Pocket'), isTrue);
      expect(file.notes.any((n) => n.contains('Pocket')), isTrue);
      expect(file.notes.any((n) => n.contains('no date')), isTrue);

      expect(s.category('groceries')!.hue.name, '#15A06F');
      expect(s.category('groceries')!.icon, '$emojiIcon🛒');
      expect(s.categoriesFor(income: false).any((c) => c.name == 'Gym'), isTrue);
      expect(s.subcategoriesOf('bills').any((c) => c.name == 'Gas'), isTrue);
      expect(s.allCategories.firstWhere((c) => c.name == 'Old').archived, isTrue);

      final fresh = s.entries.firstWhere((e) => e.title == 'Fresh Mart');
      expect((fresh.date, fresh.note, fresh.categoryId), (DateTime(2026, 11, 10, 21, 5), 'milk', 'groceries'));
      expect(s.entries.where((e) => e.kind == EntryKind.balanceFix).single.amount, 50);
      expect(s.category(s.entries.firstWhere((e) => e.amount == 80).categoryId)!.name, 'Gas');

      final ravi = s.accounts.firstWhere((a) => a.isLoan);
      expect((ravi.name, ravi.balance, ravi.since), ('Ravi', 500, DateTime(2026, 11, 1)));
      expect(s.loanPeople, containsAll(['Ravi', 'Nangi']));
      expect((s.currencyCode, s.use24h), ('USD', true));
    });

    test('a workbook without Accounts or Entries is refused', () {
      expect(
        () => DataFile.read(
          'x.xlsx',
          book({
            'Other': [
              [t('a')],
            ],
          }),
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
