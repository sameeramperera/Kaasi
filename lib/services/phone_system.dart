import 'dart:convert';

import 'package:flutter/services.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';

/// What a home-screen widget button or a reminder asked Kaasi to open.
sealed class LaunchAction {
  const LaunchAction();

  static LaunchAction? fromMap(Map<Object?, Object?>? m) => switch (m?['open']) {
    'add' => AddAction(EntryKind.values.firstWhere((k) => k.name == m!['kind'], orElse: () => EntryKind.expense)),
    'check' => const CheckAction(),
    'loan' when m!['id'] is String => LoanAction(m['id'] as String),
    'review' => const ReviewAction(),
    'subs' => const SubscriptionsAction(),
    _ => null,
  };
}

class AddAction extends LaunchAction {
  const AddAction(this.kind);
  final EntryKind kind;
}

/// The balance reminder: show the morning check.
class CheckAction extends LaunchAction {
  const CheckAction();
}

/// A renewal reminder: open Subscriptions.
class SubscriptionsAction extends LaunchAction {
  const SubscriptionsAction();
}

/// The review reminder: open Review.
class ReviewAction extends LaunchAction {
  const ReviewAction();
}

class LoanAction extends LaunchAction {
  const LoanAction(this.loanId);
  final String loanId;
}

/// Android pieces: wallpaper colours, reminders and launches from the widget or a notification.
abstract final class PhoneSystem {
  static const _channel = MethodChannel('kaasi/system');

  /// [onReload]: quick add changed the database.
  static void listen(void Function(LaunchAction action) onLaunch, {required void Function() onReload}) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'launch':
          final a = LaunchAction.fromMap(call.arguments as Map<Object?, Object?>?);
          if (a != null) onLaunch(a);
        case 'reload':
          onReload();
      }
    });
  }

  /// Quick add: one call per widget tap.
  static void listenQuick(void Function(EntryKind kind) onOpen) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') onOpen(EntryKind.values.firstWhere((k) => k.name == call.arguments, orElse: () => EntryKind.expense));
    });
  }

  /// Quick add: tells a running Kaasi to read the database again.
  static Future<void> dataChanged() async {
    try {
      await _channel.invokeMethod('dataChanged');
    } on MissingPluginException {
      // Tests.
    }
  }

  static Future<LaunchAction?> takeLaunch() async {
    try {
      return LaunchAction.fromMap(await _channel.invokeMethod<Map<Object?, Object?>>('takeLaunch'));
    } on MissingPluginException {
      return null;
    }
  }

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

  /// Schedules the reminders that are on and cancels the rest.
  static Future<void> sendReminders(KaasiStore s) async {
    final subs = s.subscriptionReminders(DateTime.now());
    try {
      await _channel.invokeMethod(
        'setReminders',
        jsonEncode({
          for (final e in s.reminders.entries) e.key.name: e.value.toJson(),
          'symbol': s.currency.symbol,
          'hide': s.hideAmounts,
          // Subscription renewals: a check every day at 9 AM while any are coming.
          'subs': {'on': subs.isNotEmpty, 'minutes': 9 * 60},
          'subEvents': subs,
        }),
      );
    } on MissingPluginException {
      // Tests.
    }
  }

  /// Found payments changed: updates the icon badge and the review reminder.
  static Future<void> reviewChanged() async {
    try {
      await _channel.invokeMethod('reviewChanged');
    } on MissingPluginException {
      // Tests.
    }
  }

  /// Starts the quick-add engine once Kaasi has opened the database.
  static Future<void> warmQuickAdd() async {
    try {
      await _channel.invokeMethod('warmQuickAdd');
    } on MissingPluginException {
      // Tests.
    }
  }

  /// Asks Android 13+ for permission to notify. True when Kaasi may notify.
  static Future<bool> askToNotify() async {
    try {
      return await _channel.invokeMethod<bool>('askToNotify') ?? false;
    } on MissingPluginException {
      return true;
    }
  }

  static Future<void> openNotificationSettings() => _channel.invokeMethod('openNotificationSettings').catchError((Object _) => null);
}
