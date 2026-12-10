import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/kaasi_store.dart';
import '../data/remote_storage.dart';

enum NoticeKind { nudge, balance, loans, review, subscription, backup, backupFailed }

/// A reminder or backup Kaasi told the user about.
class AppNotification {
  const AppNotification({required this.kind, required this.title, required this.text, required this.at});

  factory AppNotification.fromMap(Map<Object?, Object?> m) => AppNotification(
    kind: NoticeKind.values.firstWhere((k) => k.name == m['kind'], orElse: () => NoticeKind.nudge),
    title: m['title'] as String? ?? '',
    text: m['text'] as String? ?? '',
    at: DateTime.fromMillisecondsSinceEpoch((m['at'] as num? ?? 0).toInt()),
  );

  final NoticeKind kind;
  final String title;
  final String text;
  final DateTime at;

  Map<String, Object?> toMap() => {'kind': kind.name, 'title': title, 'text': text, 'at': at.millisecondsSinceEpoch};
}

class NotificationList {
  const NotificationList(this.items, this.seenAt);

  factory NotificationList.fromMap(Map<Object?, Object?>? m) => NotificationList([
    for (final x in (m?['items'] as List? ?? const [])) AppNotification.fromMap(x as Map<Object?, Object?>),
  ], DateTime.fromMillisecondsSinceEpoch((m?['seenAt'] as num? ?? 0).toInt()));

  final List<AppNotification> items;
  final DateTime seenAt;

  bool isUnread(AppNotification n) => n.at.isAfter(seenAt);

  int get unread => items.where(isUnread).length;

  Map<String, Object?> toMap() => {
    'items': [for (final n in items) n.toMap()],
    'seenAt': seenAt.millisecondsSinceEpoch,
  };
}

/// Android keeps the list; the browser asks the phone for it.
abstract class NotificationLog {
  Future<NotificationList> read();
  Future<void> markSeen();
  Future<void> remove(DateTime at);
  Future<void> clear();

  /// For the bell badge.
  static final unread = ValueNotifier<int>(0);

  static NotificationLog of(KaasiStore s) => s.db is RemoteStorage ? _RemoteLog(s.db! as RemoteStorage) : PhoneNotificationLog();

  /// Reads the list and updates [unread].
  static Future<NotificationList> refresh(KaasiStore s) async {
    try {
      final list = await of(s).read();
      unread.value = list.unread;
      return list;
    } catch (_) {
      return NotificationList(const [], DateTime.now());
    }
  }
}

class PhoneNotificationLog extends NotificationLog {
  static const _channel = MethodChannel('kaasi/system');

  @override
  Future<NotificationList> read() async {
    try {
      return NotificationList.fromMap(await _channel.invokeMethod<Map<Object?, Object?>>('notifications'));
    } on MissingPluginException {
      return NotificationList(const [], DateTime.now());
    }
  }

  @override
  Future<void> markSeen() => _channel.invokeMethod('notificationsSeen').catchError((Object _) => null);

  @override
  Future<void> remove(DateTime at) => _channel.invokeMethod('removeNotification', {'at': at.millisecondsSinceEpoch}).catchError((Object _) => null);

  @override
  Future<void> clear() => _channel.invokeMethod('clearNotifications').catchError((Object _) => null);
}

class _RemoteLog extends NotificationLog {
  _RemoteLog(this.remote);
  final RemoteStorage remote;

  @override
  Future<NotificationList> read() async => NotificationList.fromMap(await remote.notifications());

  @override
  Future<void> markSeen() => remote.notificationsSeen();

  @override
  Future<void> remove(DateTime at) => remote.removeNotification(at);

  @override
  Future<void> clear() => remote.clearNotifications();
}
