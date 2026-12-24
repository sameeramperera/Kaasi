import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/data/subscription.dart';
import 'package:kaasi/screens/subscriptions_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

Subscription sub({
  String id = 's',
  double price = 942,
  BillingCycle cycle = BillingCycle.monthly,
  required DateTime start,
  DateTime? end,
  DateTime? trialEnd,
  bool remind = false,
  int remindDays = 1,
}) => Subscription(
  id: id,
  name: 'Video',
  icon: 'movie',
  hue: Hue.pink,
  price: price,
  cycle: cycle,
  start: start,
  end: end,
  trialEnd: trialEnd,
  remind: remind,
  remindDays: remindDays,
);

void main() {
  test('monthly renewals keep the day, and month ends stay at month ends', () {
    final x = sub(start: DateTime(2026, 1, 31));
    expect(x.paymentsBetween(DateTime(2026, 1, 1), DateTime(2026, 4, 30)).toList(), [DateTime(2026, 1, 31), DateTime(2026, 2, 28), DateTime(2026, 3, 31), DateTime(2026, 4, 30)]);
    expect(sub(start: DateTime(2026, 12, 8)).nextPayment(DateTime(2026, 12, 9)), DateTime(2027, 1, 8));
  });

  test('a trial moves the first payment, and an end date stops renewals', () {
    final trial = sub(start: DateTime(2026, 12, 1), trialEnd: DateTime(2026, 12, 31));
    expect(trial.nextPayment(DateTime(2026, 12, 2)), DateTime(2026, 12, 31));
    final ending = sub(start: DateTime(2026, 1, 5), end: DateTime(2026, 3, 1));
    expect(ending.paymentsBetween(DateTime(2026, 1, 1), DateTime(2026, 12, 31)).length, 2);
    expect((ending.isEnded(DateTime(2026, 3, 2)), ending.nextPayment(DateTime(2026, 3, 2))), (true, null));
  });

  test('cost per month evens out weekly and yearly prices; saved ones load back', () {
    expect(sub(start: DateTime(2026), price: 1200, cycle: BillingCycle.yearly).monthlyCost, 100);
    expect(sub(start: DateTime(2026), price: 100, cycle: BillingCycle.weekly).monthlyCost, closeTo(434.8, 0.1));
    final x = sub(start: DateTime(2026, 2, 3), trialEnd: DateTime(2026, 3, 3), remind: true, remindDays: 3);
    final back = Subscription.fromJson(x.toJson())!;
    expect((back.trialEnd, back.remindDays, back.hue, back.cycle), (DateTime(2026, 3, 3), 3, Hue.pink, BillingCycle.monthly));
  });

  test('reminders are worded for Android on the right days', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore()..saveSubscription(sub(start: DateTime(2026, 12, 20), remind: true, remindDays: 1));
    final first = s.subscriptionReminders(DateTime(2026, 12, 8)).first;
    expect(first, {'day': '2026-12-19', 'title': 'Video renews tomorrow', 'text': 'Rs 942.00 on Sun 20 Dec.'});
    expect(KaasiStore()..applySharedSettings(s.sharedSettings), isA<KaasiStore>().having((x) => x.subscriptions.single.name, 'name', 'Video'));
  });

  testWidgets('the bubbles, calendar and list views show the subscriptions', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 4800);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final now = DateTime.now();
    final s = KaasiStore()
      ..saveSubscription(sub(id: 'a', start: DateTime(now.year, now.month, now.day)))
      ..saveSubscription(
        Subscription(id: 'b', name: 'Cloud', icon: 'cloud', hue: Hue.blue, price: 300, cycle: BillingCycle.monthly, start: DateTime(now.year, now.month, now.day + 3)),
      );
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const SubscriptionsScreen()),
      ),
    );
    expect(find.text('Next: Video'), findsOneWidget);
    expect(find.text('Rs 1,242.00'), findsWidgets);
    expect(find.text('Still to pay'), findsOneWidget);
    await t.tap(find.text('Analytics'));
    await t.pump();
    expect(find.text('Top estimated spending'), findsOneWidget);
    expect(find.text('Estimated total'), findsOneWidget);
    await t.tap(find.text('Calendar'));
    await t.pump();
    expect(find.text('Due this month'), findsOneWidget);
    await t.tap(find.text('Cloud').last);
    await t.pumpAndSettle();
    expect(find.text('Edit subscription'), findsOneWidget);
  });

  testWidgets('a new subscription is added from the editor on a narrow phone', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 9000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = KaasiStore();
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const SubscriptionsScreen()),
      ),
    );
    await t.tap(find.text('Add subscription'));
    await t.pumpAndSettle();
    // Only listed services can be added; there is no custom one.
    expect(find.text('Custom'), findsNothing);
    await t.tap(find.text('Spotify'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Music');
    await t.enterText(find.widgetWithText(TextField, '0'), '450');
    await t.tap(find.text('Yearly'));
    await t.pump();
    await t.tap(find.text('Add subscription').last);
    await t.pump(const Duration(seconds: 1));
    final x = s.subscriptions.single;
    expect((x.name, x.price, x.cycle, x.categoryId), ('Spotify', 450, BillingCycle.yearly, 'recurring'));
  });

  testWidgets('a popular service is picked from the list and needs no icon or name', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 9000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = KaasiStore();
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const SubscriptionsScreen()),
      ),
    );
    await t.tap(find.text('Add subscription'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'netf');
    await t.pump();
    expect(find.text('Spotify'), findsNothing);
    await t.tap(find.text('Netflix'));
    await t.pumpAndSettle();
    expect(find.text('ICON'), findsNothing);
    await t.enterText(find.widgetWithText(TextField, '0'), '1500');
    await t.pump();
    await t.tap(find.text('Add subscription').last);
    await t.pump(const Duration(seconds: 1));
    expect((s.subscriptions.single.name, s.subscriptions.single.service), ('Netflix', 'netflix'));
  });

  test("a month's payment is written once as an expense, and undo takes it back", () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore()..addAccount(name: 'Cash', group: AccountGroup.cash, iconName: 'wallet', hue: Hue.green, balance: 5000);
    final now = DateTime.now();
    s.saveSubscription(sub(start: DateTime(now.year, now.month, 1)));
    final x = s.subscriptions.single, day = x.paymentsInMonth(now).single;
    final ids = s.paySubscription(x, day);
    final e = s.entries.firstWhere((e) => e.id == ids.first);
    expect((e.amount, e.title, e.kind, s.subscriptionPaid(s.subscriptions.single, day)), (942, 'Video', EntryKind.expense, true));
    expect(Subscription.fromJson(s.subscriptions.single.toJson())!.paid, {payKey(day): ids.first});
    s.undoSubscriptionPayment(s.subscriptions.single, day, ids);
    expect((s.subscriptionPaid(s.subscriptions.single, day), s.entries.any((e) => e.id == ids.first)), (false, false));
  });

  test('recurring payments are kept apart from subscriptions in lists and totals', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    s.saveSubscription(sub(id: 'v', price: 942, start: DateTime(now.year, now.month, 1)));
    s.saveSubscription(
      Subscription(
        id: 'rent',
        name: 'Rent',
        icon: 'receipt_long',
        hue: Hue.blue,
        price: 50000,
        cycle: BillingCycle.monthly,
        start: DateTime(now.year, now.month, 1),
        end: DateTime(now.year, now.month + 2, 1),
        recurring: true,
      ),
    );
    expect(s.activeSubscriptions(today).map((x) => x.id), ['v']);
    expect(s.activeSubscriptions(today, recurring: true).map((x) => x.id), ['rent']);
    expect(s.subscriptionsPerMonth(today), 942);
    expect(s.subscriptionsPerMonth(today, recurring: true), 50000);
    expect(s.subscriptionsThisMonth(today, recurring: true).pending, 50000);
    expect(s.subscriptionsThisMonth(today).pending, 942);
    final back = Subscription.fromJson(s.subscriptions.last.toJson())!;
    expect(back.recurring, isTrue);
    expect(s.subscriptions.first.toJson().containsKey('recurring'), isFalse);
  });

  test('a skipped month is not due, reminded or counted, and can be undone', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    s.saveSubscription(sub(start: DateTime(now.year, now.month, 1), remind: true));
    var x = s.subscriptions.single;
    final day = x.paymentsInMonth(now).single;
    expect(s.subscriptionsThisMonth(now).pending, 942);
    s.skipSubscription(x, day);
    x = s.subscriptions.single;
    expect(s.subscriptionSkipped(x, day), isTrue);
    expect(s.subscriptionsThisMonth(now).pending, 0);
    expect(s.subscriptionNextDue(x, today)?.isAfter(day), isTrue);
    expect(Subscription.fromJson(x.toJson())!.skipped, {payKey(day)});
    s.unskipSubscription(x, day);
    expect((s.subscriptionSkipped(s.subscriptions.single, day), s.subscriptionsThisMonth(now).pending), (false, 942));
  });

  test("this month's payments split into paid, early ones too, and still to pay", () {
    final s = KaasiStore();
    final now = DateTime.now();
    s
      ..saveSubscription(sub(id: 'a', start: DateTime(now.year, now.month, 1)))
      ..saveSubscription(sub(id: 'b', price: 300, start: DateTime(now.year, now.month, 1), cycle: BillingCycle.yearly))
      ..saveSubscription(sub(id: 'c', price: 50, start: DateTime(now.year, now.month + 1, 1)));
    expect(s.subscriptionsThisMonth(now), (paid: 0.0, pending: 1242.0));
    final b = s.subscriptions.firstWhere((x) => x.id == 'b');
    s.paySubscription(b, b.paymentsInMonth(now).single);
    expect(s.subscriptionsThisMonth(now), (paid: 300.0, pending: 942.0));
  });

  testWidgets('tapping a bubble opens what that subscription has cost', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final now = DateTime.now();
    final s = KaasiStore()..saveSubscription(sub(start: DateTime(now.year - 1, now.month, 1)));
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(KaasiColors.light), home: const SubscriptionsScreen()),
      ),
    );
    await t.tap(find.bySemanticsLabel(RegExp('^Video, ')));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Subscribed'), findsOneWidget);
    expect(find.text('Mark paid'), findsWidgets);
    expect(find.text('Paid so far'), findsOneWidget);
    expect(find.text('13 payments in 1 year'), findsOneWidget);
  });

  test('the pay button is offered all month; before the last few days it pays early', () {
    final today = DateTime(2026, 12, 8);
    expect(
      [
        for (final d in [5, 8, 11, 12, 31]) PayButton.isThisMonth(DateTime(2026, 12, d), today),
      ],
      [true, true, true, true, true],
    );
    expect(PayButton.isThisMonth(DateTime(2026, 11, 30), today), false);
    expect(PayButton.isThisMonth(DateTime(2027, 1, 2), today), false);
    // Due (Mark as paid) when passed or at most 3 days away; Pay early after that.
    expect(
      [
        for (final d in [5, 8, 11, 12, 31]) PayButton.isDueSoon(DateTime(2026, 12, d), today),
      ],
      [true, true, true, false, false],
    );
  });
}
