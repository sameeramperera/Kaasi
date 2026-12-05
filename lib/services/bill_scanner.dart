import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../data/bill_parser.dart';

export '../data/bill_parser.dart' show ScannedBill;

/// Returns null if the person backs out. Runs on the phone: the scanner is in Google Play services and the text
/// model in the app.
Future<ScannedBill?> scanBill({void Function()? onReading}) async {
  final scanner = DocumentScanner(
    options: DocumentScannerOptions(documentFormats: const {DocumentFormat.jpeg}, pageLimit: 1, mode: ScannerMode.full, isGalleryImport: true),
  );
  try {
    final result = await scanner.scanDocument();
    final images = result.images;
    if (images == null || images.isEmpty) return null;
    final path = images.first;
    onReading?.call();
    final lines = await readTextRows(path);
    // Debug builds only.
    if (kDebugMode) debugPrint('Kasi bill lines:\n${lines.join('\n')}');
    return ScannedBill(imagePath: path, lines: lines, reading: readBill(lines));
  } on PlatformException catch (e) {
    // Backing out of the scanner arrives as an error.
    if ('${e.code} ${e.message}'.toLowerCase().contains('cancel')) return null;
    rethrow;
  } finally {
    await scanner.close();
  }
}

/// Text at the same height becomes one row, so a label stays with its amount.
Future<List<String>> readTextRows(String imagePath) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final text = await recognizer.processImage(InputImage.fromFilePath(imagePath));
    final pieces = [for (final b in text.blocks) ...b.lines]..sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));
    final rows = <List<TextLine>>[];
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
    return [for (final r in rows) (r..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left))).map((x) => x.text).join('  ')];
  } finally {
    await recognizer.close();
  }
}
