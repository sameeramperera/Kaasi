import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/data/remote_storage.dart';
import 'package:kaasi/data/kaasi_data.dart';
import 'package:kaasi/services/backup_control.dart';
import 'package:kaasi/services/lan_server.dart';

import 'helpers.dart';

void main() {
  sqfliteFfiInit();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late KaasiStore phone;
  late LanServer server;
  late Uri url;
  late _FakeBackup backup;

  setUp(() async {
    final path = '${await databaseFactoryFfi.getDatabasesPath()}/kaasi_lan_${DateTime.now().microsecondsSinceEpoch}.db';
    phone = KaasiStore(db: await openWithStarters(path));
    await phone.loadSettings();
    await phone.loadData();
    backup = _FakeBackup();
    server = LanServer(
      store: phone,
      backup: backup,
      port: 0,
      files: {'index.html': Uint8List.fromList(utf8.encode('<!DOCTYPE html><title>Kaasi</title>')), 'main.dart.js': Uint8List.fromList(utf8.encode('// app'))},
    );
    url = await server.start(bindTo: InternetAddress.loopbackIPv4);
  });

  tearDown(() => server.stop());

  Future<KaasiStore> browser() async {
    final token = await RemoteStorage.login(url, server.pin.value);
    final remote = RemoteStorage(url, token);
    final s = KaasiStore(db: remote);
    await s.loadData();
    s.applySharedSettings(remote.settings);
    s.pushSettings = remote.saveSettings;
    return s;
  }

  test('serves the app files without a PIN, and the data only with one', () async {
    final page = await http.get(url);
    expect(page.statusCode, 200);
    expect(page.headers['content-type'], contains('text/html'));
    expect(page.headers['content-security-policy'], contains("default-src 'self'"));
    expect((await http.get(url.resolve('/main.dart.js'))).headers['content-type'], contains('javascript'));
    expect((await http.get(url.resolve('/nothing.js'))).statusCode, 404);

    expect((await http.get(url.resolve('/api/data'))).statusCode, 401);
    expect((await http.get(url.resolve('/api/data'), headers: {'Authorization': 'Bearer made-up'})).statusCode, 401);
  });

  test('a wrong PIN is refused, and five of them change the PIN', () async {
    final first = server.pin.value;
    final wrong = first == '000000' ? '111111' : '000000';
    for (var i = 0; i < 4; i++) {
      await expectLater(RemoteStorage.login(url, wrong), throwsA(isA<LoginFailed>()));
      expect(server.pin.value, first);
    }
    await expectLater(RemoteStorage.login(url, wrong), throwsA(isA<LoginFailed>()));
    expect(server.pin.value, isNot(first));
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('refuses a request made to another name for the phone (DNS rebinding)', () async {
    final c = HttpClient();
    final req = await c.getUrl(url.resolve('/'));
    req.headers.host = 'evil.example';
    req.headers.port = url.port;
    final res = await req.close();
    expect(res.statusCode, 403);
    c.close();
  });

  test('the browser sees the phone’s data, and its changes reach the phone', () async {
    phone.addEntry(kind: EntryKind.expense, amount: 250, accountId: 'cash', title: 'Tea');
    phone.setCurrency('USD');
    await phone.flush();

    final web = await browser();
    expect(web.entries.map((e) => e.title), contains('Tea'));
    expect(web.account('cash').balance, -250);
    expect(web.currencyCode, 'USD');

    web.addEntry(kind: EntryKind.income, amount: 1000, accountId: 'main', title: 'Salary');
    await web.flush();
    expect(phone.entries.map((e) => e.title), contains('Salary'));
    expect(phone.account('main').balance, 1000);

    final tea = web.entries.firstWhere((e) => e.title == 'Tea');
    web.deleteEntry(tea.id);
    await web.flush();
    expect(phone.entries.where((e) => e.title == 'Tea'), isEmpty);
    expect(phone.account('cash').balance, 0);

    await phone.loadData();
    expect(phone.account('main').balance, 1000);

    web.setUse24h(true);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(phone.use24h, isTrue);
  });

  test('a change made on the phone shows up in the browser by itself', () async {
    final token = await RemoteStorage.login(url, server.pin.value);
    final remote = RemoteStorage(url, token);
    final web = KaasiStore(db: remote);
    await web.loadData();
    remote.watch(
      every: const Duration(milliseconds: 100),
      onPhoneChanged: () async {
        await web.flush();
        await remote.refresh();
        await web.loadData();
      },
    );
    expect(web.entries.where((e) => e.title == 'Bus'), isEmpty);

    phone.addEntry(kind: EntryKind.expense, amount: 120, accountId: 'cash', title: 'Bus');
    await phone.flush();
    for (var i = 0; i < 30 && web.entries.every((e) => e.title != 'Bus'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(web.entries.map((e) => e.title), contains('Bus'));
    expect(web.account('cash').balance, -120);
    remote.close();
  });

  test('signing out on the phone ends the browser’s session', () async {
    final token = await RemoteStorage.login(url, server.pin.value);
    server.signOutAll();
    await expectLater(RemoteStorage(url, token).fetch(), throwsA(isA<SessionEnded>()));
  });

  test('reads the tar file the build script makes', () {
    Uint8List header(String name, int size) {
      final h = Uint8List(512);
      h.setAll(0, utf8.encode(name));
      h.setAll(124, utf8.encode('${size.toRadixString(8).padLeft(11, '0')}\u0000'));
      h[156] = 0x30;
      return h;
    }

    final body = utf8.encode('hello');
    final tar = BytesBuilder()
      ..add(header('assets/hello.txt', body.length))
      ..add(body)
      ..add(Uint8List(512 - body.length))
      ..add(Uint8List(1024));
    final files = LanServer.readTar(tar.takeBytes());
    expect(utf8.decode(files['assets/hello.txt']!), 'hello');
  });

  test('only home-network addresses count as local', () {
    expect(LanServer.isLocal(InternetAddress('192.168.1.20')), isTrue);
    expect(LanServer.isLocal(InternetAddress('10.0.0.5')), isTrue);
    expect(LanServer.isLocal(InternetAddress('172.20.1.1')), isTrue);
    expect(LanServer.isLocal(InternetAddress('127.0.0.1')), isTrue);
    expect(LanServer.isLocal(InternetAddress('8.8.8.8')), isFalse);
    expect(LanServer.isLocal(InternetAddress('172.32.0.1')), isFalse);
  });

  test('the browser restores a backup and deletes all data on the phone', () async {
    phone.addEntry(kind: EntryKind.expense, amount: 100, accountId: 'cash', categoryId: 'food');
    await phone.flush();
    final b = await browser();
    final saved = b.snapshot;
    final file = DataFile.read('Kaasi backup.json', Uint8List.fromList(utf8.encode(saved.encode())));

    await b.deleteAll();
    expect(phone.entries, isEmpty);
    expect(phone.needsSetup, isTrue);
    expect(b.needsSetup, isTrue);

    await b.restore(file.data);
    expect(phone.entries.length, 1);
    expect(phone.account('cash').balance, -100);
    expect(b.entries.length, 1);
  });

  test('the browser sees and changes the phone\'s backup', () async {
    final b = await browser();
    final control = BackupControl.of(b);
    expect((await control.status()).on, isFalse);
    final s = await control.setSchedule(on: true, hour: 21, minute: 30);
    expect((s.on, s.hour, s.minute), (true, 21, 30));
    expect(backup.state.hour, 21);
    expect((await control.backupNow()).lastAt, isNotNull);
    expect(await control.choosePlace(), isNull, reason: "the phone's Save dialog can't open from a browser");
  });
}

class _FakeBackup implements BackupControl {
  BackupStatus state = const BackupStatus(fileName: 'Kaasi backup.json', folder: 'Kaasi');

  @override
  Future<BackupStatus> status() async => state;

  @override
  Future<BackupStatus> setSchedule({required bool on, required int hour, required int minute}) async =>
      state = BackupStatus(on: on, hour: hour, minute: minute, fileName: state.fileName, folder: state.folder, lastAt: state.lastAt);

  @override
  Future<BackupStatus> backupNow() async =>
      state = BackupStatus(on: state.on, hour: state.hour, minute: state.minute, fileName: state.fileName, folder: state.folder, lastAt: DateTime.now());

  @override
  Future<BackupStatus?> choosePlace() async => state;
}
