import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../data/bill_parser.dart';
import '../screens/browser_gate.dart';

const isBrowser = true;

Future<Widget> startApp() async => const BrowserGate();

/// Phone only.
Future<Widget> startQuickAdd() => startApp();

Future<ScannedBill?> scanBill({void Function()? onReading}) async => null;

Widget billImage(String path, {double? width, double? height, BoxFit? fit, int? cacheWidth}) => SizedBox(width: width, height: height);

class BrowserAccessTile extends StatelessWidget {
  const BrowserAccessTile({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void saveTextFile(String name, String text, {String type = 'text/csv'}) {
  final blob = web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: '$type;charset=utf-8'));
  final url = web.URL.createObjectURL(blob);
  web.HTMLAnchorElement()
    ..href = url
    ..download = name
    ..click();
  web.URL.revokeObjectURL(url);
}

Future<({String name, Uint8List bytes})?> pickDataFile() {
  final done = Completer<({String name, Uint8List bytes})?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.json,.xlsx,application/json,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  input.onchange = (web.Event _) {
    final file = input.files?.item(0);
    if (file == null) return done.complete(null);
    file.arrayBuffer().toDart.then((b) => done.complete((name: file.name, bytes: b.toDart.asUint8List())), onError: (Object _) => done.complete(null));
  }.toJS;
  // Not every browser reports a cancelled chooser.
  input.addEventListener('cancel', ((web.Event _) => done.isCompleted ? null : done.complete(null)).toJS);
  input.click();
  return done.future;
}

Future<bool> saveDataFile(String name, String mime, Uint8List bytes) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  web.HTMLAnchorElement()
    ..href = url
    ..download = name
    ..click();
  web.URL.revokeObjectURL(url);
  return true;
}
