import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';
import 'rows.dart';
import 'spreadsheet_import.dart';

/// Everything Kaasi keeps, and the backup file format. Lists hold database rows as [Rows] makes them, so
/// BackupKit.kt can write the same file.
class KaasiData {
  KaasiData({required this.accounts, required this.entries, required this.categories, this.detections = const [], this.settings = const {}, this.created});

  KaasiData.empty() : this(accounts: [], entries: [], categories: []);

  final List<Account> accounts;
  final List<Entry> entries;

  /// Own categories and changed built-ins.
  final List<Category> categories;
  final List<Detection> detections;

  final Map<String, Object?> settings;

  final DateTime? created;

  static const format = 1;

  /// Backups made while the app was called Kasi still restore.
  static const apps = {'kaasi', 'kasi'};

  Map<String, Object?> toJson() => {
    'app': 'kaasi',
    'format': format,
    'created': (created ?? DateTime.now()).millisecondsSinceEpoch,
    'accounts': [for (var i = 0; i < accounts.length; i++) Rows.account(accounts[i], i)],
    'entries': [for (final e in entries) Rows.entry(e)],
    'categories': [for (final c in categories) Rows.category(c)],
    'detections': [for (final d in detections) Rows.detection(d)],
    'settings': settings,
  };

  String encode() => const JsonEncoder.withIndent(' ').convert(toJson());

  static KaasiData fromJson(Map<String, Object?> j) {
    if (!apps.contains(j['app'])) throw const FormatException('This file is not a Kaasi backup.');
    if ((j['format'] as num? ?? 0) > format) throw const FormatException('This backup was made by a newer Kaasi. Update the app to restore it.');
    List<Map<String, Object?>> rows(String key) => [for (final r in (j[key] as List? ?? const [])) Map<String, Object?>.from(r as Map)];
    try {
      final accountRows = rows('accounts')..sort((a, b) => ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0));
      return KaasiData(
        accounts: [for (final r in accountRows) Rows.toAccount(r)],
        entries: [for (final r in rows('entries')) Rows.toEntry(r)]..sort((a, b) => a.date.compareTo(b.date)),
        categories: [for (final r in rows('categories')) Rows.toCategory(r)],
        detections: [for (final r in rows('detections')) Rows.toDetection(r)],
        settings: Map<String, Object?>.from(j['settings'] as Map? ?? const {}),
        created: j['created'] is num ? DateTime.fromMillisecondsSinceEpoch((j['created'] as num).toInt()) : null,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('This backup is damaged: some of it could not be read.');
    }
  }
}

/// A file picked for Restore.
class DataFile {
  DataFile(this.data, {required this.fromSpreadsheet, this.notes = const []});
  final KaasiData data;

  final bool fromSpreadsheet;

  /// Warnings from reading a spreadsheet.
  final List<String> notes;

  /// Reads a Kaasi backup or an .xlsx file. Throws [FormatException] with a readable message.
  static DataFile read(String name, Uint8List bytes) {
    // .xlsx files are zips.
    if (bytes.length > 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      final r = readSpreadsheet(bytes);
      return DataFile(r.data, fromSpreadsheet: true, notes: r.notes);
    }
    Object? j;
    try {
      j = jsonDecode(utf8.decode(bytes, allowMalformed: true));
    } catch (_) {
      throw FormatException('Kaasi can\'t read "$name". Pick a Kaasi backup (.json) or an Excel file (.xlsx).');
    }
    if (j is Map && KaasiData.apps.contains(j['app'])) return DataFile(KaasiData.fromJson(Map<String, Object?>.from(j)), fromSpreadsheet: false);
    if (j is Map && j.containsKey('txns')) {
      throw const FormatException('This is a backup from another app. Put its entries in an Excel file laid out for Kaasi, then restore that.');
    }
    throw FormatException('"$name" is not a Kaasi backup.');
  }
}
