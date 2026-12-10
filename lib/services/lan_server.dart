import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../data/kaasi_data.dart';
import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../data/rows.dart';
import 'backup_control.dart';
import 'notification_log.dart';

class NoWifi implements Exception {
  const NoWifi();
}

class NoWebFiles implements Exception {
  const NoWebFiles();
}

/// Serves the browser version on the Wi-Fi. Private addresses only, Host header checked (DNS rebinding), 6-digit
/// PIN; keys live in memory and 5 wrong PINs change the PIN.
class LanServer {
  LanServer({required this.store, required this.files, this.port = 8080, Random? random, BackupControl? backup})
    : _random = random ?? Random.secure(),
      backup = backup ?? PhoneBackup(store) {
    pin.value = _newPin();
  }

  final KaasiStore store;

  final BackupControl backup;

  final Map<String, Uint8List> files;

  final int port;
  final Random _random;

  final pin = ValueNotifier<String>('');

  final browsers = ValueNotifier<List<String>>(const []);

  VoidCallback? onIdleStop;
  static const idleLimit = Duration(minutes: 30);

  HttpServer? _http;
  Uri? _address;

  /// Goes up on every change; browsers poll it to know when to read again.
  int _rev = 0;
  void _changed() => _rev++;
  final _sessions = <String, String>{};
  var _wrong = 0;
  Timer? _idle;
  Future<void> _writes = Future.value();

  Uri? get address => _address;
  bool get running => _http != null;

  Future<Uri> start({InternetAddress? bindTo}) async {
    final ip = bindTo ?? await wifiAddress();
    if (ip == null) throw const NoWifi();
    HttpServer http;
    try {
      http = await HttpServer.bind(ip, port);
    } on SocketException {
      http = await HttpServer.bind(ip, 0);
    }
    http.autoCompress = true; // The script is a few MB; gzip helps.
    http.idleTimeout = const Duration(seconds: 30);
    _http = http;
    _address = Uri(scheme: 'http', host: ip.address, port: http.port);
    http.listen(_handle, onError: (Object e) => debugPrint('Kaasi server: $e'));
    store.addListener(_changed);
    _touch();
    return _address!;
  }

  Future<void> stop() async {
    store.removeListener(_changed);
    _idle?.cancel();
    _sessions.clear();
    browsers.value = const [];
    final h = _http;
    _http = null;
    await h?.close(force: true);
  }

  void signOutAll() {
    _sessions.clear();
    browsers.value = const [];
    pin.value = _newPin();
  }

  void _touch() {
    _idle?.cancel();
    _idle = Timer(idleLimit, () async {
      await stop();
      onIdleStop?.call();
    });
  }

  String _newPin() => List.generate(6, (_) => _random.nextInt(10)).join();
  String _newKey() => [for (var i = 0; i < 32; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

  static Future<InternetAddress?> wifiAddress() async {
    final all = await NetworkInterface.list(type: InternetAddressType.IPv4);
    InternetAddress? pick(bool Function(String name) ok) {
      for (final n in all) {
        if (!ok(n.name.toLowerCase())) continue;
        for (final a in n.addresses) {
          if (isLocal(a) && !a.isLoopback) return a;
        }
      }
      return null;
    }

    // Wi-Fi first, then a hotspot. Never mobile data.
    return pick((n) => n.startsWith('wlan')) ?? pick((n) => n.contains('wlan') || n.startsWith('ap') || n.startsWith('eth'));
  }

  /// Private network addresses, and loopback.
  static bool isLocal(InternetAddress a) {
    if (a.isLoopback) return true;
    if (a.type != InternetAddressType.IPv4) return a.isLinkLocal;
    final b = a.rawAddress;
    return b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || (b[0] == 192 && b[1] == 168);
  }

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    res.headers
      ..set('X-Content-Type-Options', 'nosniff')
      ..set('X-Frame-Options', 'DENY')
      ..set('Referrer-Policy', 'no-referrer')
      ..set('Cache-Control', 'no-store');
    try {
      final from = req.connectionInfo?.remoteAddress;
      if (from == null || !isLocal(from)) return await _reply(res, 403, {'error': 'Only devices on this Wi-Fi'});
      if (req.headers.value(HttpHeaders.hostHeader) != _address!.authority) return await _reply(res, 403, {'error': 'Wrong address'});
      _touch();
      final path = req.uri.path;
      if (path.startsWith('/api/')) return await _api(req, path.substring(5), from.address);
      if (req.method != 'GET' && req.method != 'HEAD') return await _reply(res, 405, {'error': 'Not allowed'});
      await _file(res, path);
    } catch (e) {
      debugPrint('Kaasi server: $e');
      try {
        await _reply(res, 500, {'error': 'Something went wrong on the phone'});
      } catch (_) {}
    }
  }

  Future<void> _file(HttpResponse res, String path) async {
    final name = path == '/' ? 'index.html' : Uri.decodeComponent(path.substring(1));
    final bytes = files[name];
    if (bytes == null) {
      res.statusCode = 404;
      return res.close();
    }
    res.headers.contentType = ContentType.parse(_type(name));
    if (name == 'index.html') {
      res.headers.set('Content-Security-Policy', "default-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval' blob: data:");
    }
    res.contentLength = -1;
    res.add(bytes);
    await res.close();
  }

  static String _type(String name) {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'html' => 'text/html; charset=utf-8',
      'js' || 'mjs' => 'text/javascript; charset=utf-8',
      'json' => 'application/json; charset=utf-8',
      'wasm' => 'application/wasm',
      'svg' => 'image/svg+xml',
      'png' => 'image/png',
      'ico' => 'image/x-icon',
      'ttf' => 'font/ttf',
      'otf' => 'font/otf',
      'css' => 'text/css; charset=utf-8',
      'txt' => 'text/plain; charset=utf-8',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _api(HttpRequest req, String route, String from) async {
    final res = req.response;
    if (route == 'pin' && req.method == 'POST') {
      final body = await _body(req);
      if (body['pin'] != pin.value) {
        await Future<void>.delayed(const Duration(seconds: 1)); // Slows guessing.
        if (++_wrong >= 5) {
          _wrong = 0;
          pin.value = _newPin();
        }
        return _reply(res, 403, {'error': 'Wrong PIN'});
      }
      _wrong = 0;
      final key = _newKey();
      _sessions[key] = from;
      browsers.value = _sessions.values.toSet().toList();
      return _reply(res, 200, {'token': key});
    }

    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    if (!auth.startsWith('Bearer ') || !_sessions.containsKey(auth.substring(7))) {
      return _reply(res, 401, {'error': 'Enter the PIN shown on the phone'});
    }

    switch ((req.method, route)) {
      case ('GET', 'ping'):
        return _reply(res, 200, {'rev': _rev});
      case ('GET', 'data'):
        await store.flush(); // Include changes just made on the phone.
        return _reply(res, 200, {
          'accounts': [for (var i = 0; i < store.accounts.length; i++) Rows.account(store.accounts[i], i)],
          'entries': [for (final e in store.entries) Rows.entry(e)],
          'categories': [for (final c in store.customCategories) Rows.category(c)],
          'detections': [for (final d in store.detections) Rows.detection(d)],
          'settings': store.sharedSettings,
          'palette': store.palette?.toMap(),
          'rev': _rev,
        });
      case ('POST', 'save'):
        final body = await _body(req);
        // One change at a time, in arrival order.
        final done = _writes.then((_) => _save(body));
        _writes = done.catchError((_) {});
        await done;
        return _reply(res, 200, {'ok': true});
      case ('POST', 'settings'):
        store.applySharedSettings(await _body(req));
        return _reply(res, 200, {'ok': true});
      case ('POST', 'restore'):
        final data = KaasiData.fromJson(await _body(req));
        final done = _writes.then((_) => store.restore(data));
        _writes = done.catchError((_) {});
        await done;
        return _reply(res, 200, {'ok': true});
      case ('GET', 'backup'):
        return _reply(res, 200, (await backup.status()).toMap());
      case ('POST', 'backup/schedule'):
        final b = await _body(req);
        final st = await backup.setSchedule(on: b['on'] == true, hour: (b['hour'] as num? ?? 23).toInt(), minute: (b['minute'] as num? ?? 0).toInt());
        return _reply(res, 200, st.toMap());
      case ('POST', 'backup/now'):
        return _reply(res, 200, (await backup.backupNow()).toMap());
      case ('GET', 'notifications'):
        return _reply(res, 200, (await PhoneNotificationLog().read()).toMap());
      case ('POST', 'notifications/seen'):
        await PhoneNotificationLog().markSeen();
        return _reply(res, 200, {'ok': true});
      case ('POST', 'notifications/remove'):
        final at = (await _body(req))['at'];
        if (at is num) await PhoneNotificationLog().remove(DateTime.fromMillisecondsSinceEpoch(at.toInt()));
        return _reply(res, 200, {'ok': true});
      case ('POST', 'notifications/clear'):
        await PhoneNotificationLog().clear();
        return _reply(res, 200, {'ok': true});
      default:
        return _reply(res, 404, {'error': 'No such request'});
    }
  }

  Future<void> _save(Map<String, Object?> b) async {
    final db = store.db;
    if (db == null) throw StateError('no database');
    List<Map<String, Object?>> rows(String key) => [for (final r in (b[key] as List? ?? const [])) Map<String, Object?>.from(r as Map)];
    List<String> ids(String key) => [for (final x in (b[key] as List? ?? const [])) x as String];
    final accountRows = rows('accounts');
    await db.save(
      accounts: [for (final r in accountRows) Rows.toAccount(r)],
      positions: [for (final r in accountRows) (r['position'] as num? ?? 0).toInt()],
      entries: [for (final r in rows('entries')) Rows.toEntry(r)],
      categories: [for (final r in rows('categories')) Rows.toCategory(r)],
      detections: <Detection>[for (final r in rows('detections')) Rows.toDetection(r)],
      deleteAccounts: ids('deleteAccounts'),
      deleteEntries: ids('deleteEntries'),
      deleteDetections: ids('deleteDetections'),
    );
    await store.loadData();
  }

  static const _maxBody = 20 * 1024 * 1024;

  static Future<Map<String, Object?>> _body(HttpRequest req) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in req) {
      bytes.add(chunk);
      if (bytes.length > _maxBody) throw const FormatException('too large');
    }
    final v = jsonDecode(utf8.decode(bytes.takeBytes()));
    return v is Map ? Map<String, Object?>.from(v) : const {};
  }

  static Future<void> _reply(HttpResponse res, int status, Map<String, Object?> body) {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    return res.close();
  }

  static const webFilesAsset = 'assets/web/kaasi_web.tar';

  static Future<Map<String, Uint8List>> loadWebFiles() async {
    ByteData data;
    try {
      data = await rootBundle.load(webFilesAsset);
    } catch (_) {
      throw const NoWebFiles();
    }
    final files = readTar(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    if (!files.containsKey('index.html')) throw const NoWebFiles();
    return files;
  }

  /// Reads a plain (ustar) tar file.
  static Map<String, Uint8List> readTar(Uint8List b) {
    final out = <String, Uint8List>{};
    var o = 0;
    while (o + 512 <= b.length) {
      final h = Uint8List.sublistView(b, o, o + 512);
      if (h.every((x) => x == 0)) break;
      String field(int start, int len) {
        var end = start;
        while (end < start + len && h[end] != 0) {
          end++;
        }
        return utf8.decode(h.sublist(start, end)).trim();
      }

      var name = field(0, 100);
      final prefix = field(345, 155);
      if (prefix.isNotEmpty) name = '$prefix/$name';
      if (name.startsWith('./')) name = name.substring(2);
      final sizeText = field(124, 12);
      final size = sizeText.isEmpty ? 0 : int.parse(sizeText, radix: 8);
      final type = h[156];
      o += 512;
      if ((type == 0x30 || type == 0) && o + size <= b.length) out[name] = Uint8List.sublistView(b, o, o + size);
      o += (size + 511) ~/ 512 * 512;
    }
    return out;
  }
}
