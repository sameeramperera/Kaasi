import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' hide Border, BorderStyle;

import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import 'emoji_catalog.dart';
import 'icon_catalog.dart';
import 'kaasi_data.dart';
import 'models.dart';

/// Reads an .xlsx workbook with Accounts, Categories, Entries, Loans and Settings sheets.
({KaasiData data, List<String> notes}) readSpreadsheet(Uint8List bytes) {
  final Excel book;
  try {
    book = Excel.decodeBytes(_relativeParts(bytes));
  } catch (_) {
    throw const FormatException('This Excel file could not be opened. Save it again as .xlsx and try once more.');
  }
  return _Reader(book).read();
}

/// Some tools write absolute part paths, which the excel package can't follow.
Uint8List _relativeParts(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    return bytes;
  }
  var changed = false;
  final out = Archive();
  for (final f in zip.files) {
    final cut = f.name.indexOf('_rels/');
    if (f.isFile && f.name.endsWith('.rels') && cut >= 0) {
      final dir = f.name.substring(0, cut);
      final text = utf8.decode(f.content as List<int>);
      final fixed = text.replaceAll('Target="/$dir', 'Target="');
      if (fixed != text) {
        changed = true;
        final b = utf8.encode(fixed);
        out.addFile(ArchiveFile(f.name, b.length, b));
        continue;
      }
    }
    out.addFile(f);
  }
  if (!changed) return bytes;
  return Uint8List.fromList(ZipEncoder().encode(out)!);
}

class _Table {
  _Table(this.name, this.rows);
  final String name;
  final List<Map<String, CellValue>> rows;
}

class _Reader {
  _Reader(this.book);
  final Excel book;
  final notes = <String>[];

  final accounts = <Account>[];
  final entries = <Entry>[];
  final loans = <Account>[];
  final loanPeople = <String>[];
  final settings = <String, Object?>{};

  final cats = <Category>[...expenseCategories, ...builtInSubcategories, ...incomeCategories];
  final changed = <String, Category>{};
  final givenBalance = <String, double>{};
  var _n = 0;
  String _id(String p) => '$p${DateTime.now().millisecondsSinceEpoch}_${_n++}';

  static String _key(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z]'), '');

  _Table? _sheet(List<String> names) {
    for (final e in book.tables.entries) {
      if (!names.contains(_key(e.key))) continue;
      final rows = e.value.rows;
      var h = 0;
      while (h < rows.length && rows[h].every((c) => _text(c?.value).isEmpty)) {
        h++;
      }
      if (h >= rows.length) return _Table(e.key, []);
      final heads = [for (final c in rows[h]) _key(_text(c?.value))];
      final out = <Map<String, CellValue>>[];
      for (final r in rows.skip(h + 1)) {
        final m = <String, CellValue>{};
        for (var i = 0; i < r.length && i < heads.length; i++) {
          final v = r[i]?.value;
          if (v != null && heads[i].isNotEmpty && _text(v).isNotEmpty) m[heads[i]] = v;
        }
        if (m.isNotEmpty) out.add(m);
      }
      return _Table(e.key, out);
    }
    return null;
  }

  static String _text(CellValue? v) => switch (v) {
    null => '',
    TextCellValue t => (t.value.text ?? t.value.toString()).trim(),
    IntCellValue i => '${i.value}',
    DoubleCellValue d => d.value == d.value.roundToDouble() ? d.value.toStringAsFixed(0) : '${d.value}',
    _ => v.toString().trim(),
  };

  static String _get(Map<String, CellValue> r, List<String> keys) {
    for (final k in keys) {
      final v = _text(r[k]);
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static CellValue? _cell(Map<String, CellValue> r, List<String> keys) {
    for (final k in keys) {
      if (r[k] != null) return r[k];
    }
    return null;
  }

  static double? _number(CellValue? v) {
    if (v is IntCellValue) return v.value.toDouble();
    if (v is DoubleCellValue) return v.value;
    final s = _text(v);
    if (s.isEmpty) return null;
    final negative = s.startsWith('-') || s.startsWith('−') || (s.startsWith('(') && s.endsWith(')'));
    final n = double.tryParse(s.replaceAll(RegExp(r'[^0-9.]'), ''));
    return n == null ? null : (negative ? -n : n);
  }

  static DateTime? _date(CellValue? v) {
    switch (v) {
      case DateCellValue d:
        return DateTime(d.year, d.month, d.day);
      case DateTimeCellValue d:
        return DateTime(d.year, d.month, d.day, d.hour, d.minute, d.second);
      case IntCellValue i when i.value > 20000 && i.value < 80000:
        return DateTime(1899, 12, 30).add(Duration(days: i.value));
      case DoubleCellValue x when x.value > 20000 && x.value < 80000:
        return DateTime(1899, 12, 30).add(Duration(milliseconds: (x.value * 86400000).round()));
      default:
        final s = _text(v);
        final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
        if (iso != null) return DateTime(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
        final dmy = RegExp(r'^(\d{1,2})[/.](\d{1,2})[/.](\d{4})').firstMatch(s);
        if (dmy != null) return DateTime(int.parse(dmy[3]!), int.parse(dmy[2]!), int.parse(dmy[1]!));
        return null;
    }
  }

  static (int, int)? _time(CellValue? v) {
    switch (v) {
      case TimeCellValue t:
        return (t.hour, t.minute);
      case DateTimeCellValue d:
        return (d.hour, d.minute);
      case DoubleCellValue x when x.value >= 0 && x.value < 1:
        final m = (x.value * 1440).round();
        return (m ~/ 60 % 24, m % 60);
      default:
        final m = RegExp(r'^(\d{1,2}):(\d{2})\s*([ap]m)?', caseSensitive: false).firstMatch(_text(v));
        if (m == null) return null;
        var h = int.parse(m[1]!);
        final pm = m[3]?.toLowerCase() == 'pm';
        if (m[3] != null) h = h % 12 + (pm ? 12 : 0);
        return (h % 24, int.parse(m[2]!) % 60);
    }
  }

  static bool _yes(String s) => ['yes', 'y', 'true', '1', 'archived', 'hidden'].contains(s.toLowerCase());

  static Hue? _hue(String s) {
    if (s.isEmpty) return null;
    final hex = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s);
    if (hex != null) return Hue.parse('#${hex[1]!.toUpperCase()}');
    final named = Hue.values.where((h) => h.name == s.toLowerCase()).firstOrNull;
    return named;
  }

  /// Only emoji in the bundled font, so the browser can draw them.
  static String? _icon(String s) {
    if (s.isEmpty) return null;
    final e = s.replaceAll('️', '');
    for (final x in emojiCatalog) {
      if (x.emoji.replaceAll('️', '') == e) return ms('$emojiIcon${x.emoji}');
    }
    final name = s.toLowerCase().replaceAll(' ', '_');
    if (iconCatalog.any((i) => i.name == name)) return ms(name);
    return null;
  }

  ({KaasiData data, List<String> notes}) read() {
    final a = _sheet(['accounts', 'account']);
    final c = _sheet(['categories', 'category']);
    final e = _sheet(['entries', 'transactions', 'entry']);
    final l = _sheet(['loans', 'loan']);
    final s = _sheet(['settings']);
    if (a == null && e == null) {
      throw const FormatException('This Excel file has no Accounts or Entries sheet. See the layout Kaasi reads under Restore from backup.');
    }
    if (s != null) _settings(s);
    if (a != null) _accounts(a);
    if (c != null) _categories(c);
    if (e != null) _entries(e);
    if (l != null) _loans(l);

    for (final acct in accounts) {
      acct.balance = givenBalance[acct.id] ?? _worked(acct.id);
      if (acct.group == AccountGroup.credit && givenBalance.containsKey(acct.id)) acct.balance = -acct.balance.abs();
    }
    if (loanPeople.isNotEmpty) settings['loanPeople'] = loanPeople;
    return (
      data: KaasiData(accounts: [...accounts, ...loans], entries: entries..sort((x, y) => x.date.compareTo(y.date)), categories: changed.values.toList(), settings: settings),
      notes: notes,
    );
  }

  /// Signed balance fixes, by entry id.
  final _fixSign = <String, double>{};

  double _worked(String id) {
    var b = 0.0;
    for (final e in entries) {
      switch (e.kind) {
        case EntryKind.expense when e.accountId == id:
          b -= e.amount;
        case EntryKind.income when e.accountId == id:
          b += e.amount;
        case EntryKind.transfer:
          if (e.accountId == id) b -= e.amount;
          if (e.toAccountId == id) b += e.amount;
        case EntryKind.balanceFix when e.accountId == id:
          b += _fixSign[e.id] ?? e.amount;
        default:
      }
    }
    return double.parse(b.toStringAsFixed(2));
  }

  void _settings(_Table t) {
    for (final r in t.rows) {
      final vals = r.values.map(_text).toList();
      if (vals.length < 2) continue;
      final k = _key(vals[0]), v = vals[1];
      if (k == 'currency' && currencies.any((x) => x.code == v.toUpperCase())) settings['currency'] = v.toUpperCase();
      if (k == 'timeformat') settings['use24h'] = v.contains('24');
    }
  }

  AccountGroup _group(String type) {
    final t = type.toLowerCase();
    if (t.contains('credit') || t.contains('card')) return AccountGroup.credit;
    if (t.contains('cash') || t.contains('wallet') || t.contains('pocket')) return AccountGroup.cash;
    return t.isEmpty ? AccountGroup.cash : AccountGroup.bank;
  }

  Account _newAccount(String name, AccountGroup g, {Hue? hue, String? icon}) => Account(
    id: _id('acct'),
    name: name,
    subtitle: switch (g) {
      AccountGroup.bank => 'Bank account',
      AccountGroup.credit => 'Credit card',
      _ => 'Cash or wallet',
    },
    icon:
        icon ??
        ms(switch (g) {
          AccountGroup.bank => 'account_balance',
          AccountGroup.credit => 'credit_card',
          _ => 'payments',
        }),
    hue: hue ?? (g == AccountGroup.bank ? Hue.blue : (g == AccountGroup.credit ? Hue.purple : Hue.gray)),
    group: g,
    balance: 0,
  );

  void _accounts(_Table t) {
    for (final (i, r) in t.rows.indexed) {
      final name = _get(r, ['name', 'account']);
      if (name.isEmpty) {
        notes.add('${t.name} row ${i + 2}: no name, skipped.');
        continue;
      }
      if (_account(name, make: false) != null) {
        notes.add('${t.name} row ${i + 2}: "$name" is there twice; the first one is kept.');
        continue;
      }
      final g = _group(_get(r, ['type', 'kind']));
      final acct = _newAccount(name, g, hue: _hue(_get(r, ['colour', 'color'])), icon: _icon(_get(r, ['icon', 'emoji'])))..archived = _yes(_get(r, ['archived', 'hidden']));
      if (g == AccountGroup.credit) acct.dueDay = int.tryParse(_get(r, ['dueday', 'due']))?.clamp(1, 31);
      final bal = _number(_cell(r, ['balance', 'balancenow', 'currentbalance']));
      if (bal != null) givenBalance[acct.id] = bal;
      accounts.add(acct);
    }
  }

  Account? _account(String name, {bool make = true}) {
    final n = name.trim().toLowerCase();
    final hit = accounts.where((a) => a.name.toLowerCase() == n).firstOrNull;
    if (hit != null || !make) return hit;
    final a = _newAccount(name.trim(), AccountGroup.cash);
    accounts.add(a);
    notes.add('Made the account "${a.name}" (as Cash): an entry uses it but the Accounts sheet doesn\'t list it.');
    return a;
  }

  Category? _findCategory(String name, {required bool income, String? parentId}) {
    final n = name.trim().toLowerCase();
    return cats.where((c) => c.name.toLowerCase() == n && c.isIncome == income && c.parentId == parentId).firstOrNull;
  }

  void _put(Category c) {
    final i = cats.indexWhere((x) => x.id == c.id);
    i < 0 ? cats.add(c) : cats[i] = c;
    changed[c.id] = c;
  }

  Category _category(String name, {required bool income, Category? parent, Hue? hue, String? icon, bool? archived}) {
    final found = _findCategory(name, income: income, parentId: parent?.id);
    if (found != null) {
      final archive = (archived ?? found.archived) && !_locked.contains(found.id);
      if (hue != null || icon != null || archive != found.archived) {
        _put(found.copyWith(hue: found.isSub ? null : hue, icon: icon, archived: archive));
      }
      return cats.firstWhere((c) => c.id == found.id);
    }
    final made = Category(
      id: _id('c'),
      name: name.trim(),
      icon: icon ?? parent?.icon ?? ms('category'),
      hue: parent?.hue ?? hue ?? Hue.gray,
      isIncome: income,
      parentId: parent?.id,
      archived: archived ?? false,
    );
    _put(made);
    return made;
  }

  static const _locked = {'other', 'other_in', 'fees'};

  bool _income(String type) {
    final t = type.toLowerCase();
    return t.startsWith('in') || t == 'earning' || t == 'in';
  }

  void _categories(_Table t) {
    // Main categories first, so sub-categories find theirs.
    final rows = [...t.rows]..sort((a, b) => (_get(a, ['maincategory', 'parent', 'main']).isEmpty ? 0 : 1).compareTo(_get(b, ['maincategory', 'parent', 'main']).isEmpty ? 0 : 1));
    for (final r in rows) {
      final name = _get(r, ['name', 'category']);
      if (name.isEmpty) continue;
      final income = _income(_get(r, ['type', 'kind']));
      final parentName = _get(r, ['maincategory', 'parent', 'main']);
      final parent = parentName.isEmpty ? null : _category(parentName, income: income);
      _category(
        name,
        income: income,
        parent: parent,
        hue: _hue(_get(r, ['colour', 'color'])),
        icon: _icon(_get(r, ['icon', 'emoji'])),
        archived: _yes(_get(r, ['archived', 'hidden'])),
      );
    }
  }

  String _categoryFor(String text, String sub, {required bool income}) {
    var main = text, child = sub;
    final split = RegExp(r'\s*[›>/]\s*').firstMatch(text);
    if (child.isEmpty && split != null) {
      main = text.substring(0, split.start);
      child = text.substring(split.end);
    }
    if (main.isEmpty) return income ? 'other_in' : 'other';
    final parent = _category(main, income: income);
    return child.isEmpty ? parent.id : _category(child, income: income, parent: parent).id;
  }

  EntryKind? _kind(String s, double? amount) {
    final t = _key(s);
    if (t.startsWith('exp') || t == 'out' || t == 'spent' || t == 'debit') return EntryKind.expense;
    if (t.startsWith('inc') || t == 'in' || t == 'credit') return EntryKind.income;
    if (t.startsWith('trans')) return EntryKind.transfer;
    if (t.contains('fix') || t.startsWith('adjust') || t.startsWith('balance')) return EntryKind.balanceFix;
    if (t.isEmpty && amount != null) return amount < 0 ? EntryKind.expense : EntryKind.income;
    return null;
  }

  void _entries(_Table t) {
    for (final (i, r) in t.rows.indexed) {
      final where = '${t.name} row ${i + 2}';
      final amount = _number(_cell(r, ['amount', 'value', 'sum']));
      final kind = _kind(_get(r, ['type', 'kind']), amount);
      final day = _date(_cell(r, ['date', 'day', 'when']));
      final accountName = _get(r, ['account', 'from', 'fromaccount', 'paidfrom']);
      if (amount == null || amount == 0 || kind == null || day == null || accountName.isEmpty) {
        final missing = [if (day == null) 'date', if (kind == null) 'type', if (amount == null || amount == 0) 'amount', if (accountName.isEmpty) 'account'];
        notes.add('$where: no ${missing.join(', ')}; skipped.');
        continue;
      }
      final time = _time(_cell(r, ['time'])) ?? (day.hour == 0 && day.minute == 0 ? (12, 0) : (day.hour, day.minute));
      final at = DateTime(day.year, day.month, day.day, time.$1, time.$2);
      final from = _account(accountName)!;
      String? to;
      if (kind == EntryKind.transfer) {
        final toName = _get(r, ['toaccount', 'to', 'into']);
        if (toName.isEmpty || toName.toLowerCase() == from.name.toLowerCase()) {
          notes.add('$where: a transfer needs a different To account; skipped.');
          continue;
        }
        to = _account(toName)!.id;
      }
      final income = kind == EntryKind.income;
      final cat = kind == EntryKind.expense || kind == EntryKind.income ? _categoryFor(_get(r, ['category', 'maincategory']), _get(r, ['subcategory']), income: income) : null;
      final party = _get(r, ['paidtoreceivedfrom', 'paidto', 'receivedfrom', 'payee', 'party', 'shop', 'title', 'description']);
      final id = _id('e');
      if (kind == EntryKind.balanceFix) _fixSign[id] = amount;
      entries.add(
        Entry(
          id: id,
          kind: kind,
          amount: amount.abs(),
          date: at,
          accountId: from.id,
          toAccountId: to,
          categoryId: cat,
          title: party.isNotEmpty ? party : (kind == EntryKind.transfer ? 'Transfer' : (kind == EntryKind.balanceFix ? 'Balance fix' : cats.firstWhere((c) => c.id == cat).name)),
          note: _get(r, ['note', 'notes', 'memo']),
        ),
      );
    }
  }

  void _loans(_Table t) {
    for (final (i, r) in t.rows.indexed) {
      final person = _get(r, ['person', 'name', 'who']);
      final owed = _number(_cell(r, ['owed', 'amountowed', 'amount', 'balance', 'left']));
      if (person.isEmpty || owed == null || owed == 0) {
        if (person.isNotEmpty && owed == 0) {
          if (!loanPeople.contains(person)) loanPeople.add(person);
        } else {
          notes.add('${t.name} row ${i + 2}: needs a person and what is owed; skipped.');
        }
        continue;
      }
      final type = _get(r, ['type', 'kind', 'direction']).toLowerCase();
      final lent = !(type.startsWith('borrow') || type.contains('owe') && !type.contains('owes me'));
      final loan = Account(
        id: _id('loan'),
        name: person,
        subtitle: '',
        icon: ms('person'),
        hue: lent ? Hue.green : Hue.pink,
        group: AccountGroup.loans,
        balance: lent ? owed.abs() : -owed.abs(),
        isLoan: true,
      );
      loan.since = _date(_cell(r, ['since', 'date', 'started']));
      loan.lastPaid = _date(_cell(r, ['lastpaid', 'paid']));
      loans.add(loan);
      if (!loanPeople.contains(person)) loanPeople.add(person);
    }
  }
}
