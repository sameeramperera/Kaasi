import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/screens/notifications_screen.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/services/notification_log.dart';
import 'package:kaasi/services/phone_system.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  test('the review reminder is on by default, has no time to pick, and opens Review', () {
    SharedPreferences.setMockInitialValues({});
    final r = KaasiStore().reminders[ReminderKind.review]!;
    expect((r.on, ReminderKind.review.timed), (true, false));
    expect(LaunchAction.fromMap({'open': 'review'}), isA<ReviewAction>());
  });

  test('only notifications after seenAt count as unread', () {
    final l = NotificationList.fromMap({
      'items': [
        {'kind': 'backup', 'title': 'Backup saved', 'text': '', 'at': 3000},
        {'kind': 'loans', 'title': 'Pay Ann back today', 'text': '', 'at': 1000},
      ],
      'seenAt': 2000,
    });
    expect(l.unread, 1);
    expect(l.items.first.kind, NoticeKind.backup);
    expect(NotificationList.fromMap(l.toMap()).items.last.title, 'Pay Ann back today');
  });

  testWidgets('the list shows reminders and backups, marks them seen, clears one by swiping and clears all', (t) async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.now().millisecondsSinceEpoch;
    var items = <Map<String, Object?>>[
      {'kind': 'balance', 'title': 'Do your balances still match?', 'text': 'Cash 100', 'at': now},
      {'kind': 'backupFailed', 'title': 'Backup failed', 'text': 'Choose the place again.', 'at': now - 1000},
    ];
    final calls = <String>[];
    const channel = MethodChannel('kaasi/system');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'clearNotifications') items = [];
      return call.method == 'notifications' ? {'items': items, 'seenAt': 0} : null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: KaasiStore(),
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const NotificationsScreen()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Do your balances still match?'), findsOneWidget);
    expect(find.text('Backup failed'), findsOneWidget);
    // Opening marks them seen; the new ones keep their dot while open.
    expect((calls.contains('notificationsSeen'), NotificationLog.unread.value), (true, 0));
    await t.drag(find.text('Backup failed'), const Offset(-400, 0));
    await t.pumpAndSettle();
    expect((calls.contains('removeNotification'), find.text('Backup failed').evaluate().length), (true, 0));
    expect(find.text('Read all'), findsNothing);
    await t.tap(find.text('Clear all'));
    await t.pumpAndSettle();
    expect(calls, contains('clearNotifications'));
    expect(find.text('No notifications'), findsOneWidget);
  });
}
