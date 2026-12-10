import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../data/kaasi_db.dart';
import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../screens/app_lock.dart';
import '../screens/quick_add.dart';
import '../services/backup_control.dart';
import '../services/phone_system.dart';

export '../screens/browser_access_screen.dart' show BrowserAccessTile;
export '../screens/app_lock.dart' show AppLockTile;
export '../screens/bill_scan_tile.dart' show BillScanTile;
export '../services/bill_scanner.dart' show ImageSource, scanBill;
export '../services/ocr_models.dart' show OcrModels, OcrState;

const isBrowser = false;

Future<Widget> startApp() async {
  final store = KaasiStore(db: await KaasiDb.open());
  await store.loadSettings();
  await store.loadData();
  store.setPalette(await PhoneSystem.palette());
  // Backup and reminders run without the app, so Android keeps the settings.
  store.onSettingsSaved = (s) {
    PhoneBackup.sendSettings(s);
    PhoneSystem.sendReminders(store);
  };
  PhoneBackup.sendSettings(store.sharedSettings);
  PhoneSystem.sendReminders(store);
  // The icon badge counts found payments; written first, as Android reads the database.
  var waiting = store.detections.length;
  store.addListener(() {
    if (store.detections.length == waiting) return;
    // The review reminder is on by default, so permission is asked when the first payment arrives.
    if (waiting == 0 && store.reminders[ReminderKind.review]!.on) PhoneSystem.askToNotify();
    waiting = store.detections.length;
    store.flush().then((_) => PhoneSystem.reviewChanged());
  });
  WidgetsBinding.instance.addPostFrameCallback((_) => PhoneSystem.warmQuickAdd());
  return ChangeNotifierProvider.value(value: store, child: const KaasiApp());
}

Future<Widget> startQuickAdd() async {
  final store = KaasiStore(db: await KaasiDb.open());
  await store.loadSettings();
  await store.loadData();
  store.setPalette(await PhoneSystem.palette());
  return ChangeNotifierProvider.value(value: store, child: const QuickAddApp());
}

Widget billImage(String path, {double? width, double? height, BoxFit? fit, int? cacheWidth}) =>
    Image.file(File(path), width: width, height: height, fit: fit, cacheWidth: cacheWidth);

void saveTextFile(String name, String text, {String type = 'text/csv'}) {}

Future<({String name, Uint8List bytes})?> pickDataFile() => PhoneBackup.openFile();

Future<bool> saveDataFile(String name, String mime, Uint8List bytes) async => await PhoneBackup.saveFile(name, mime, bytes) != null;

/// Covered until the fingerprint is given, when App lock is on.
Widget lockGate(Widget child) => AppLockGate(child: child);

/// Android's share sheet, with the picture and a line of text.
Future<void> shareImage(Uint8List png, String text, String name) =>
    const MethodChannel('kaasi/system').invokeMethod('shareImage', {'bytes': png, 'text': text, 'name': name}).catchError((Object _) => null);
