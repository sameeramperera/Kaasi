import 'package:flutter/services.dart';

import '../theme/kasi_theme.dart';

/// Android pieces: wallpaper colours.
abstract final class PhoneSystem {
  static const _channel = MethodChannel('kasi/system');

  /// Null before Android 12.
  static Future<WallpaperPalette?> palette() async {
    try {
      final m = await _channel.invokeMethod<Map<Object?, Object?>>('palette');
      final p = m == null ? null : WallpaperPalette.fromMap(m);
      return p != null && p.usable ? p : null;
    } on MissingPluginException {
      return null;
    }
  }
}
