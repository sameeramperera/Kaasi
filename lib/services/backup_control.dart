import 'dart:convert';

import 'package:flutter/services.dart';

import '../data/kaasi_store.dart';
import '../data/remote_storage.dart';

class BackupStatus {
  const BackupStatus({this.on = false, this.hour = 23, this.minute = 0, this.fileName, this.folder, this.lastAt, this.lastError, this.exact = true});

  factory BackupStatus.fromMap(Map<Object?, Object?> m) => BackupStatus(
    on: m['on'] == true,
    hour: (m['hour'] as num?)?.toInt() ?? 23,
    minute: (m['minute'] as num?)?.toInt() ?? 0,
    fileName: m['fileName'] as String?,
    folder: m['folder'] as String?,
    lastAt: m['lastAt'] is num ? DateTime.fromMillisecondsSinceEpoch((m['lastAt'] as num).toInt()) : null,
    lastError: m['lastError'] as String?,
    exact: m['exact'] != false,
  );

  final bool on;
  final int hour;
  final int minute;

  final String? fileName;

  final String? folder;
  final DateTime? lastAt;

  final String? lastError;

  /// False when Android may run it up to an hour late.
  final bool exact;

  bool get hasPlace => fileName != null;

  Map<String, Object?> toMap() => {
    'on': on,
    'hour': hour,
    'minute': minute,
    'fileName': fileName,
    'folder': folder,
    'lastAt': lastAt?.millisecondsSinceEpoch,
    'lastError': lastError,
    'exact': exact,
  };
}

/// From the phone, or from the browser through the phone.
abstract interface class BackupControl {
  Future<BackupStatus> status();
  Future<BackupStatus> setSchedule({required bool on, required int hour, required int minute});
  Future<BackupStatus> backupNow();

  Future<BackupStatus?> choosePlace();

  static BackupControl of(KaasiStore s) => s.db is RemoteStorage ? RemoteBackup(s.db! as RemoteStorage) : PhoneBackup(s);
}

class PhoneBackup implements BackupControl {
  PhoneBackup(this.store);
  final KaasiStore store;

  static const channel = MethodChannel('kaasi/data');

  static Future<BackupStatus> _status(String method, [Object? args]) async => BackupStatus.fromMap(await channel.invokeMethod<Map<Object?, Object?>>(method, args) ?? const {});

  @override
  Future<BackupStatus> status() => _status('status');

  @override
  Future<BackupStatus> setSchedule({required bool on, required int hour, required int minute}) => _status('setSchedule', {'on': on, 'hour': hour, 'minute': minute});

  @override
  Future<BackupStatus> backupNow() async {
    await store.flush(); // So the file has every change made so far.
    return _status('backupNow');
  }

  @override
  Future<BackupStatus?> choosePlace() async {
    await store.flush();
    final m = await channel.invokeMethod<Map<Object?, Object?>>('choosePlace');
    return m == null ? null : BackupStatus.fromMap(m);
  }

  /// Opens Android's page for alarms at an exact time.
  static Future<void> allowExact() => channel.invokeMethod('allowExact');

  /// The daily backup runs without Kaasi, so Android keeps the settings.
  static void sendSettings(Map<String, Object?> s) => channel.invokeMethod('setSettings', jsonEncode(s)).catchError((Object _) => null);

  static Future<({String name, Uint8List bytes})?> openFile() async {
    final m = await channel.invokeMethod<Map<Object?, Object?>>('openFile');
    if (m == null) return null;
    return (name: m['name'] as String? ?? 'file', bytes: m['bytes'] as Uint8List);
  }

  static Future<String?> saveFile(String name, String mime, Uint8List bytes) => channel.invokeMethod<String>('saveFile', {'name': name, 'mime': mime, 'bytes': bytes});
}

class RemoteBackup implements BackupControl {
  RemoteBackup(this.remote);
  final RemoteStorage remote;

  @override
  Future<BackupStatus> status() async => BackupStatus.fromMap(await remote.backupStatus());

  @override
  Future<BackupStatus> setSchedule({required bool on, required int hour, required int minute}) async =>
      BackupStatus.fromMap(await remote.setBackupSchedule(on: on, hour: hour, minute: minute));

  @override
  Future<BackupStatus> backupNow() async => BackupStatus.fromMap(await remote.backupNow());

  @override
  Future<BackupStatus?> choosePlace() async => null;
}
