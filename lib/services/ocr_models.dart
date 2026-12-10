import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'bill_scanner.dart' show canScanBills;

enum OcrState { checking, unsupported, off, downloading, ready }

/// PaddleOCR's PP-OCRv6 small models, downloaded when the person turns bill scanning on.
class OcrModels {
  OcrModels._();

  /// Path in the model folder → where PaddlePaddle publishes it, its SHA-256 and size.
  static const _files = {
    'det/inference.onnx': (
      'https://huggingface.co/PaddlePaddle/PP-OCRv6_small_det_onnx/resolve/main/inference.onnx',
      'd73e0058b7a8086bbd57f3d10b8bcd4ff95363f67e06e2762b5e814fe9c9410e',
      9880512,
    ),
    'rec/inference.onnx': (
      'https://huggingface.co/PaddlePaddle/PP-OCRv6_small_rec_onnx/resolve/main/inference.onnx',
      '5435fd747c9e0efe15a96d0b378d5bd157e9492ed8fd80edf08f30d02fa24634',
      21159378,
    ),
    'rec/inference.yml': (
      'https://huggingface.co/PaddlePaddle/PP-OCRv6_small_rec_onnx/resolve/main/inference.yml',
      'ab078671bb49f06228eadccd34f1bb501e157f7a047095ffb943ba81512c77d1',
      0,
    ),
  };

  static int get totalBytes => _files.values.fold(0, (t, f) => t + f.$3);

  static final state = ValueNotifier<OcrState>(OcrState.checking);

  /// 0 to 1 while downloading.
  static final progress = ValueNotifier<double>(0);

  static HttpClient? _client;

  static Future<Directory> dir() async => Directory('${(await getApplicationSupportDirectory()).path}/ocr_models');

  /// Works out [state] from the phone and the files on it.
  static Future<void> check() async {
    if (state.value == OcrState.downloading) return;
    if (!await canScanBills()) {
      state.value = OcrState.unsupported;
      return;
    }
    final d = await dir();
    final all = await Future.wait([for (final p in _files.keys) File('${d.path}/$p').exists()]);
    state.value = all.every((x) => x) ? OcrState.ready : OcrState.off;
  }

  /// Downloads and checks every file; throws if one fails, leaving nothing half-written.
  static Future<void> download() async {
    if (state.value == OcrState.downloading) return;
    state.value = OcrState.downloading;
    progress.value = 0;
    final d = await dir();
    final client = _client = HttpClient()..userAgent = 'Kaasi';
    var done = 0;
    try {
      for (final e in _files.entries) {
        final file = File('${d.path}/${e.key}');
        if (await file.exists() && await _hash(file) == e.value.$2) {
          done += e.value.$3;
          continue;
        }
        await file.parent.create(recursive: true);
        final part = File('${file.path}.part');
        final res = await (await client.getUrl(Uri.parse(e.value.$1))).close();
        if (res.statusCode != 200) throw HttpException('Download failed (${res.statusCode})');
        final sink = part.openWrite();
        try {
          await for (final chunk in res) {
            sink.add(chunk);
            done += chunk.length;
            progress.value = (done / totalBytes).clamp(0, 1);
          }
        } finally {
          await sink.close();
        }
        // A changed or broken file is never used.
        if (await _hash(part) != e.value.$2) {
          await part.delete();
          throw const FormatException('The downloaded file did not match.');
        }
        await part.rename(file.path);
      }
      progress.value = 1;
      state.value = OcrState.ready;
    } catch (_) {
      state.value = OcrState.off;
      rethrow;
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  static void cancel() => _client?.close(force: true);

  static Future<void> remove() async {
    final d = await dir();
    if (await d.exists()) await d.delete(recursive: true);
    state.value = OcrState.off;
  }

  static Future<String> _hash(File f) async => (await sha256.bind(f.openRead()).first).toString();
}
