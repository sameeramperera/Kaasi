import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

import '../widgets/app_icon.dart';

/// Sharp at the largest tile on a 3x screen, and small to store.
const iconPictureSize = 160;

Future<String?> pickIconPicture() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
  if (file == null) return null;
  try {
    return await iconPictureFrom(await file.readAsBytes());
  } catch (_) {
    return null;
  }
}

Future<String> iconPictureFrom(Uint8List bytes) async {
  // Decode already shrunk, so large photos never sit in memory whole.
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      final scale = math.min(1.0, iconPictureSize * 2 / math.min(w, h));
      return ui.TargetImageSize(width: (w * scale).round(), height: (h * scale).round());
    },
  );
  final source = (await codec.getNextFrame()).image;
  codec.dispose();

  final side = math.min(source.width, source.height).toDouble();
  final crop = ui.Rect.fromLTWH((source.width - side) / 2, (source.height - side) / 2, side, side);
  final size = math.min(iconPictureSize, side.round());
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(source, crop, ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), ui.Paint()..filterQuality = ui.FilterQuality.medium);
  final icon = await recorder.endRecording().toImage(size, size);
  source.dispose();
  final png = await icon.toByteData(format: ui.ImageByteFormat.png);
  icon.dispose();
  return '$imageIcon${base64Encode(png!.buffer.asUint8List())}';
}
