import 'dart:convert';

import 'package:flutter/services.dart';

class NotificationCapture {
  static const _channel = MethodChannel('kaasi/notifications');

  static Future<bool> isEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isEnabled') ?? false;
    } on MissingPluginException {
      return false; // Tests, or a platform without it.
    }
  }

  static Future<void> openSettings() => _channel.invokeMethod('openSettings');

  /// Shows [text] as a real notification, to try a template.
  static Future<void> test(String title, String text) async {
    try {
      await _channel.invokeMethod('test', {'title': title, 'text': text});
    } catch (_) {
      // Tests, or notifications are off; Review still gets it.
    }
  }

  /// The list on the phone is emptied.
  static Future<List<Map<String, Object?>>> take() async {
    try {
      final raw = await _channel.invokeMethod<String>('take') ?? '[]';
      return [for (final o in jsonDecode(raw) as List) Map<String, Object?>.from(o as Map)];
    } on MissingPluginException {
      return const [];
    }
  }
}
