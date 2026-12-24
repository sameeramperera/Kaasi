import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'kaasi_data.dart';
import 'models.dart';
import 'rows.dart';
import 'storage.dart';

/// The phone's SQLite database.
class KaasiDb implements KaasiStorage {
  KaasiDb(this._db);
  final Database _db;

  static Future<KaasiDb> open({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final file = path ?? p.join(await f.getDatabasesPath(), 'kaasi.db');
    final db = await f.openDatabase(
      file,
      options: OpenDatabaseOptions(version: 13, onCreate: _create, onUpgrade: _upgrade),
    );
    return KaasiDb(db);
  }

  static Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        subtitle TEXT NOT NULL DEFAULT '',
        icon TEXT NOT NULL,
        hue TEXT NOT NULL,
        grp TEXT NOT NULL,
        balance REAL NOT NULL DEFAULT 0,
        due_note TEXT,
        is_loan INTEGER NOT NULL DEFAULT 0,
        since INTEGER,
        last_paid INTEGER,
        position INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        due_day INTEGER,
        due_date INTEGER,
        savings INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE entries (
        id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        amount REAL NOT NULL,
        date INTEGER NOT NULL,
        account_id TEXT NOT NULL,
        to_account_id TEXT,
        category_id TEXT,
        title TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        auto INTEGER NOT NULL DEFAULT 0,
        splits TEXT,
        to_goal_id TEXT
      )''');
    await db.execute('CREATE INDEX entries_date ON entries(date)');
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        icon TEXT NOT NULL,
        hue TEXT NOT NULL,
        income INTEGER NOT NULL DEFAULT 0,
        parent_id TEXT,
        archived INTEGER NOT NULL DEFAULT 0,
        deleted INTEGER NOT NULL DEFAULT 0
      )''');
    await _createDetections(db);
  }

  static Future<void> _createDetections(DatabaseExecutor db) => db.execute('''
      CREATE TABLE IF NOT EXISTS detections (
        id TEXT PRIMARY KEY,
        merchant TEXT NOT NULL,
        amount REAL NOT NULL,
        income INTEGER NOT NULL DEFAULT 0,
        source TEXT NOT NULL DEFAULT '',
        account_id TEXT NOT NULL,
        at INTEGER NOT NULL,
        text TEXT NOT NULL DEFAULT '',
        category_id TEXT,
        reason TEXT,
        to_account_id TEXT,
        category_ids TEXT
      )''');

  /// Each step checks first, so an interrupted upgrade can run again.
  static Future<void> _upgrade(Database db, int from, int to) async {
    Future<void> add(String table, String column, String type) async {
      if (!await _hasColumn(db, table, column)) await db.execute('ALTER TABLE $table ADD COLUMN $column $type');
    }

    if (from < 2) await add('accounts', 'archived', 'INTEGER NOT NULL DEFAULT 0');
    if (from < 3) {
      await add('accounts', 'due_day', 'INTEGER');
      await add('categories', 'archived', 'INTEGER NOT NULL DEFAULT 0');
    }
    if (from < 4) await _createDetections(db);
    if (from < 5) await add('categories', 'deleted', 'INTEGER NOT NULL DEFAULT 0');
    if (from < 6) await add('accounts', 'due_date', 'INTEGER');
    if (from < 7) await add('detections', 'to_account_id', 'TEXT');
    if (from < 8) {
      await add('accounts', 'savings', 'INTEGER NOT NULL DEFAULT 0');
      // A first guess the person can change: accounts already named for saving.
      await db.execute("UPDATE accounts SET savings = 1 WHERE lower(name) LIKE '%saving%' AND grp != 'credit' AND is_loan = 0");
    }
    if (from < 9) await add('accounts', 'note', "TEXT NOT NULL DEFAULT ''");
    if (from < 10) await add('entries', 'splits', 'TEXT');
    if (from < 12) await add('detections', 'category_ids', 'TEXT');
    if (from < 13) await add('entries', 'to_goal_id', 'TEXT');
  }

  static Future<bool> _hasColumn(Database db, String table, String column) async =>
      (await db.rawQuery('PRAGMA table_info($table)')).any((r) => r['name'] == column);

  Future<void> close() => _db.close();

  @override
  Future<List<Account>> accounts() async => [for (final r in await _db.query('accounts', orderBy: 'position')) Rows.toAccount(r)];

  @override
  Future<List<Entry>> entries() async => [for (final r in await _db.query('entries', orderBy: 'date')) Rows.toEntry(r)];

  @override
  Future<List<Detection>> detections() async => [for (final r in await _db.query('detections', orderBy: 'at DESC')) Rows.toDetection(r)];

  @override
  Future<List<Category>> categories() async => [for (final r in await _db.query('categories', orderBy: 'rowid')) Rows.toCategory(r)];

  @override
  Future<void> save({
    List<Account> accounts = const [],
    List<int> positions = const [],
    List<Entry> entries = const [],
    List<Category> categories = const [],
    List<String> deleteAccounts = const [],
    List<String> deleteEntries = const [],
    List<Detection> detections = const [],
    List<String> deleteDetections = const [],
  }) {
    return _db.transaction((t) async {
      final b = t.batch();
      for (var i = 0; i < accounts.length; i++) {
        b.insert('accounts', Rows.account(accounts[i], i < positions.length ? positions[i] : 0), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final e in entries) {
        b.insert('entries', Rows.entry(e), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final c in categories) {
        b.insert('categories', Rows.category(c), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final id in deleteAccounts) {
        b.delete('accounts', where: 'id = ?', whereArgs: [id]);
      }
      for (final id in deleteEntries) {
        b.delete('entries', where: 'id = ?', whereArgs: [id]);
      }
      for (final d in detections) {
        b.insert('detections', Rows.detection(d), conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      for (final id in deleteDetections) {
        b.delete('detections', where: 'id = ?', whereArgs: [id]);
      }
      await b.commit(noResult: true);
    });
  }

  /// One transaction: on failure nothing changes.
  @override
  Future<void> replaceAll(KaasiData data) {
    return _db.transaction((t) async {
      final b = t.batch();
      for (final table in ['accounts', 'entries', 'categories', 'detections']) {
        b.delete(table);
      }
      for (var i = 0; i < data.accounts.length; i++) {
        b.insert('accounts', Rows.account(data.accounts[i], i));
      }
      for (final e in data.entries) {
        b.insert('entries', Rows.entry(e), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final c in data.categories) {
        b.insert('categories', Rows.category(c), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final d in data.detections) {
        b.insert('detections', Rows.detection(d), conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await b.commit(noResult: true);
    });
  }
}
