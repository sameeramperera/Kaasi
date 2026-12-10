import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;

import '../theme/kaasi_theme.dart';
import 'kaasi_data.dart';
import 'models.dart';
import 'rows.dart';
import 'storage.dart';

class LoginFailed implements Exception {
  const LoginFailed(this.message);
  final String message;
  @override
  String toString() => message;
}

class SessionEnded implements Exception {
  const SessionEnded();
}

/// Browser version: the phone's data over the local network.
class RemoteStorage implements KaasiStorage {
  RemoteStorage(this.base, this.token, {http.Client? client}) : _client = client ?? http.Client();

  final Uri base;
  final String token;
  final http.Client _client;

  final online = ValueNotifier<bool>(true);

  Map<String, Object?> settings = const {};

  /// The phone's wallpaper colours, if it has them.
  WallpaperPalette? palette;

  Map<String, Object?>? _data;
  Timer? _ping;

  /// The phone's change count at the last read.
  int _rev = 0;

  Map<String, String> get _headers => {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};

  static Future<String> login(Uri base, String pin, {http.Client? client}) async {
    final c = client ?? http.Client();
    final http.Response r;
    try {
      r = await c.post(base.resolve('/api/pin'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'pin': pin}));
    } catch (_) {
      throw const LoginFailed("Can't reach your phone. Is Kaasi open on Settings → Use in browser?");
    }
    if (r.statusCode == 403) throw const LoginFailed('Wrong PIN. Check the PIN on your phone. After 5 wrong tries it changes.');
    if (r.statusCode != 200) throw LoginFailed('The phone said no (${r.statusCode}).');
    return (jsonDecode(r.body) as Map)['token'] as String;
  }

  Future<void> fetch() async {
    final r = await _client.get(base.resolve('/api/data'), headers: _headers);
    if (r.statusCode == 401) throw const SessionEnded();
    if (r.statusCode != 200) throw Exception('The phone answered ${r.statusCode}');
    _data = Map<String, Object?>.from(jsonDecode(r.body) as Map);
    settings = Map<String, Object?>.from(_data!['settings'] as Map? ?? const {});
    final p = _data!['palette'];
    palette = p is Map ? WallpaperPalette.fromMap(p) : null;
    _rev = (_data!['rev'] as num? ?? 0).toInt();
    online.value = true;
  }

  /// Polls the phone and calls [onPhoneChanged] when its data changed.
  void watch({Future<void> Function()? onPhoneChanged, Duration every = const Duration(seconds: 3)}) {
    _ping?.cancel();
    var busy = false;
    _ping = Timer.periodic(every, (_) async {
      if (busy) return;
      busy = true;
      try {
        final r = await _client.get(base.resolve('/api/ping'), headers: _headers).timeout(const Duration(seconds: 4));
        online.value = r.statusCode == 200;
        final rev = r.statusCode == 200 ? ((jsonDecode(r.body) as Map)['rev'] as num?)?.toInt() : null;
        if (rev != null && rev != _rev) await onPhoneChanged?.call();
      } catch (_) {
        online.value = false;
      } finally {
        busy = false;
      }
    });
  }

  Future<void> refresh() => fetch();

  void close() {
    _ping?.cancel();
    _client.close();
  }

  Future<List<Map<String, Object?>>> _rows(String key) async {
    if (_data == null) await fetch();
    return [for (final r in (_data![key] as List? ?? const [])) Map<String, Object?>.from(r as Map)];
  }

  @override
  Future<List<Account>> accounts() async {
    final rows = await _rows('accounts')
      ..sort((a, b) => ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0));
    return [for (final r in rows) Rows.toAccount(r)];
  }

  @override
  Future<List<Entry>> entries() async => [for (final r in await _rows('entries')) Rows.toEntry(r)]..sort((a, b) => a.date.compareTo(b.date));

  @override
  Future<List<Detection>> detections() async => [for (final r in await _rows('detections')) Rows.toDetection(r)];

  @override
  Future<List<Category>> categories() async => [for (final r in await _rows('categories')) Rows.toCategory(r)];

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
  }) => _post('save', {
    'accounts': [for (var i = 0; i < accounts.length; i++) Rows.account(accounts[i], i < positions.length ? positions[i] : 0)],
    'entries': [for (final e in entries) Rows.entry(e)],
    'categories': [for (final c in categories) Rows.category(c)],
    'detections': [for (final d in detections) Rows.detection(d)],
    'deleteAccounts': deleteAccounts,
    'deleteEntries': deleteEntries,
    'deleteDetections': deleteDetections,
  });

  @override
  Future<void> replaceAll(KaasiData data) async {
    await _post('restore', data.toJson());
    await fetch();
  }

  Future<Map<String, Object?>> backupStatus() => _call('GET', 'backup');

  Future<Map<String, Object?>> setBackupSchedule({required bool on, required int hour, required int minute}) =>
      _call('POST', 'backup/schedule', {'on': on, 'hour': hour, 'minute': minute});

  Future<Map<String, Object?>> backupNow() => _call('POST', 'backup/now');

  Future<Map<String, Object?>> notifications() => _call('GET', 'notifications');

  Future<void> notificationsSeen() => _call('POST', 'notifications/seen');

  Future<void> removeNotification(DateTime at) => _call('POST', 'notifications/remove', {'at': at.millisecondsSinceEpoch});

  Future<void> clearNotifications() => _call('POST', 'notifications/clear');

  Future<Map<String, Object?>> _call(String method, String route, [Map<String, Object?>? body]) async {
    final uri = base.resolve('/api/$route');
    final r = method == 'GET' ? await _client.get(uri, headers: _headers) : await _client.post(uri, headers: _headers, body: jsonEncode(body ?? const {}));
    if (r.statusCode == 401) throw const SessionEnded();
    final j = Map<String, Object?>.from(jsonDecode(r.body) as Map);
    if (r.statusCode != 200) throw Exception(j['error'] ?? 'The phone answered ${r.statusCode}');
    return j;
  }

  void saveSettings(Map<String, Object?> s) => _post('settings', s).catchError((Object _) {});

  Future<void> _post(String route, Map<String, Object?> body) async {
    try {
      final r = await _client.post(base.resolve('/api/$route'), headers: _headers, body: jsonEncode(body));
      if (r.statusCode != 200) throw Exception('The phone answered ${r.statusCode}');
      online.value = true;
    } catch (_) {
      online.value = false;
      rethrow;
    }
  }
}
