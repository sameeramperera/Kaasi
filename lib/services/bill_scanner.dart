import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:paddle_ocr_native/paddle_ocr_native.dart';

import '../data/bill_parser.dart';
import 'ocr_models.dart';

export '../data/bill_parser.dart' show ScannedBill;

export 'package:image_picker/image_picker.dart' show ImageSource;

const _system = MethodChannel('kaasi/system');
bool? _canScan;

/// PaddleOCR ships for 64-bit ARM on Android 8 and later; other phones can't turn scanning on.
Future<bool> canScanBills() async {
  if (_canScan != null) return _canScan!;
  try {
    _canScan = await _system.invokeMethod<bool>('canScanBills') ?? false;
  } catch (_) {
    _canScan = false;
  }
  return _canScan!;
}

/// Returns null if the person backs out. Everything runs on the phone: the camera or gallery for the photo,
/// PaddleOCR for the text.
Future<ScannedBill?> scanBill({required ImageSource source, void Function()? onReading}) async {
  final photo = await ImagePicker().pickImage(source: source, maxWidth: 2400, maxHeight: 2400, imageQuality: 92);
  if (photo == null) return null;
  onReading?.call();
  final lines = await readTextRows(photo.path);
  return ScannedBill(imagePath: photo.path, lines: lines, reading: readBill(lines));
}

/// Text at the same height becomes one row, so a label stays with its amount.
Future<List<String>> readTextRows(String imagePath) async {
  final ocr = PaddleOcr();
  await ocr.init(modelDir: (await OcrModels.dir()).path);
  final run = await ocr.recognize(imagePath);
  final pieces = [
    for (final r in run.results)
      if (r.text.trim().isNotEmpty && r.boundingBox != Rect.zero) r,
  ]..sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));
  final rows = <List<OcrResult>>[];
  for (final p in pieces) {
    final row = rows.isEmpty ? null : rows.last;
    final mid = row == null ? 0.0 : row.map((x) => x.boundingBox.center.dy).reduce((a, b) => a + b) / row.length;
    final h = p.boundingBox.height;
    if (row != null && (p.boundingBox.center.dy - mid).abs() < h * 0.6) {
      row.add(p);
    } else {
      rows.add([p]);
    }
  }
  return [for (final r in rows) (r..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left))).map((x) => x.text.trim()).join('  ')];
}
