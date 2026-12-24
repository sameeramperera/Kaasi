import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:kaasi/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/kaasi_theme.dart';
import 'bill_parser.dart';
import 'kaasi_data.dart';
import 'capture_rules.dart';
import 'goal.dart';
import 'insights.dart' show defaultEssentials;
import 'message_template.dart';
import 'subscription.dart';
import 'notice_parser.dart';
import 'models.dart';
import 'storage.dart';

/// App state. Changes are written to [db]; without one (tests) it starts with sample data.
class KaasiStore extends ChangeNotifier {
  KaasiStore({this.db}) {
    if (db == null) _seed();
  }

  final KaasiStorage? db;

  /// Browser only: sends shared settings to the phone.
  void Function(Map<String, Object?> settings)? pushSettings;

  /// Loads everything from [db]. No accounts means the first run.
  Future<void> loadData() async {
    final d = db;
    if (d == null) return;
    accounts
      ..clear()
      ..addAll(await d.accounts());
    entries
      ..clear()
      ..addAll(await d.entries());
    detections
      ..clear()
      ..addAll(await d.detections());
    final cats = await d.categories();
    if (cats.isEmpty && customCategories.isNotEmpty) {
      await d.save(categories: customCategories); // Moved over from preferences.
    } else {
      customCategories
        ..clear()
        ..addAll(cats);
    }
    needsSetup = accounts.isEmpty;
    notifyListeners();
  }

  /// Writes run in order.
  Future<void> _write({List<Entry> newEntries = const [], List<String> removedAccounts = const [], List<String> deletedEntries = const []}) {
    final d = db;
    if (d == null) return Future.value();
    final snapshot = List<Account>.of(accounts);
    return _queue(
      () => d.save(
        accounts: snapshot,
        positions: [for (var i = 0; i < snapshot.length; i++) i],
        entries: newEntries,
        deleteAccounts: removedAccounts,
        deleteEntries: deletedEntries,
      ),
    );
  }

  KaasiData get snapshot => KaasiData(
    accounts: List.of(accounts),
    entries: List.of(entries),
    categories: List.of(customCategories),
    detections: List.of(detections),
    settings: sharedSettings,
    created: DateTime.now(),
  );

  /// Replaces everything with [data].
  Future<void> restore(KaasiData data) async {
    final d = db;
    if (d != null) {
      // A failure reaches the caller and changes nothing.
      final job = _pending.then((_) => d.replaceAll(data));
      _pending = job.catchError((Object _) {});
      await job;
      await loadData();
    } else {
      accounts
        ..clear()
        ..addAll(data.accounts);
      entries
        ..clear()
        ..addAll(data.entries);
      customCategories
        ..clear()
        ..addAll(data.categories);
      detections
        ..clear()
        ..addAll(data.detections);
      needsSetup = accounts.isEmpty;
    }
    for (final loan in accounts.where((a) => a.isLoan)) {
      loan.subtitle = loanLine(loan);
    }
    applySharedSettings({
      ...data.settings,
      'loanPeople': data.settings['loanPeople'] ?? const <String>[],
      'mutedApps': data.settings['mutedApps'] ?? const <String>[],
      'assets': data.settings['assets'] ?? const <Object>[],
      'assetTypes': data.settings['assetTypes'] ?? const <Object>[],
      'templates': data.settings['templates'] ?? const <Object>[],
      'accountLinks': data.settings['accountLinks'] ?? const <Object>[],
      'rules': data.settings['rules'] ?? const <Object>[],
      'subscriptions': data.settings['subscriptions'] ?? const <Object>[],
      'goals': data.settings['goals'] ?? const <Object>[],
    }, replace: true);
  }

  /// Theme, currency and time format stay.
  Future<void> deleteAll() => restore(KaasiData(accounts: [], entries: [], categories: [], settings: {'currency': currencyCode, 'use24h': use24h}));

  /// Phone only: lets the background backup include the settings.
  void Function(Map<String, Object?> settings)? onSettingsSaved;

  /// True until first-run setup is done.
  bool needsSetup = false;

  void finishSetup() {
    needsSetup = false;
    notifyListeners();
  }

  Future<void> _pending = Future.value();
  Future<void> _queue(Future<void> Function() job) => _pending = _pending.then((_) => job()).catchError((Object e) => debugPrint('Kaasi could not save: $e'));

  /// Waits for pending writes.
  Future<void> flush() => _pending;

  ThemeMode themeMode = ThemeMode.system;
  String currencyCode = 'USD';
  bool use24h = false;
  bool hideAmounts = false;

  /// Android 12+: accent colours from the wallpaper.
  bool wallpaperColors = true;

  /// Null before Android 12; the browser gets the phone's.
  WallpaperPalette? palette;

  void setPalette(WallpaperPalette? p) {
    if (p == palette) return;
    palette = p;
    notifyListeners();
  }

  /// DateTime.monday … DateTime.sunday.
  int weekStart = DateTime.monday;

  /// Set aside each month; Safe to spend keeps it out.
  double savingsGoal = 0;

  /// Main categories Spendable treats as must-pay.
  Set<String> essentialCategories = {...defaultEssentials};

  /// 0: from regular income, -1: end of month, 1–31: that day of the month.
  int payday = 0;

  /// Never planned below this.
  double safetyBuffer = 0;

  /// Ask for the fingerprint when the app opens. This phone only, so not in [sharedSettings].
  bool appLock = false;

  bool morningCheck = true;

  /// The day the balances were last confirmed, as yyyy-mm-dd.
  String? checkedOn;

  final Map<ReminderKind, Reminder> reminders = {for (final k in ReminderKind.values) k: k.defaults};

  final Set<String> mutedApps = {};

  void muteApp(String app) {
    mutedApps.add(app);
    final gone = detections.where((d) => d.source == app).map((d) => d.id).toList();
    detections.removeWhere((d) => d.source == app);
    _queue(() async => db?.save(deleteDetections: gone));
    _save();
    notifyListeners();
  }

  void unmuteApp(String app) {
    mutedApps.remove(app);
    _save();
    notifyListeners();
  }

  /// Kept after a loan is repaid, for suggestions.
  final List<String> loanPeople = [];

  List<String> loanNameSuggestions(String typed) {
    final t = typed.trim().toLowerCase();
    final seen = <String>{};
    return [
      for (final n in [...accounts.where((a) => a.isLoan).map((a) => a.name).toList().reversed, ...loanPeople])
        if (seen.add(n.toLowerCase()) && n.toLowerCase().contains(t) && n.toLowerCase() != t) n,
    ].take(6).toList();
  }

  /// Most used first; titles that are only a category's name are skipped.
  List<String> partySuggestions(String typed, {required bool income}) {
    final t = typed.trim().toLowerCase();
    final kind = income ? EntryKind.income : EntryKind.expense;
    final count = <String, int>{};
    final shown = <String, String>{};
    for (final e in entries) {
      final name = e.title.trim();
      if (e.kind != kind || name.isEmpty || name == category(e.categoryId)?.name) continue;
      final k = name.toLowerCase();
      count[k] = (count[k] ?? 0) + 1;
      shown.putIfAbsent(k, () => name);
    }
    final hits = count.keys.where((k) => k != t && k.contains(t)).toList()
      ..sort((a, b) {
        final starts = (b.startsWith(t) ? 1 : 0) - (a.startsWith(t) ? 1 : 0);
        return starts != 0 ? starts : count[b]!.compareTo(count[a]!);
      });
    return [for (final k in hits.take(5)) shown[k]!];
  }

  bool seenSumTip = false;

  void markSumTipSeen() {
    if (seenSumTip) return;
    seenSumTip = true;
    _save();
  }

  /// The phone region's currency, or USD.
  static String localCurrency() => countryCurrency[ui.PlatformDispatcher.instance.locale.countryCode?.toUpperCase()] ?? 'USD';

  static final _byCode = {for (final c in currencies) c.code: c};
  Currency get currency => _byCode[currencyCode] ?? _byCode['USD']!;

  Future<void> loadSettings() async {
    final p = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values[p.getInt('themeMode') ?? ThemeMode.system.index];
    currencyCode = p.getString('currency') ?? localCurrency();
    use24h = p.getBool('use24h') ?? false;
    hideAmounts = p.getBool('hideAmounts') ?? false;
    seenSumTip = p.getBool('seenSumTip') ?? false;
    wallpaperColors = p.getBool('wallpaperColors') ?? true;
    weekStart = (p.getInt('weekStart') ?? DateTime.monday).clamp(1, 7);
    savingsGoal = p.getDouble('savingsGoal') ?? 0;
    essentialCategories = (p.getStringList('essentials') ?? defaultEssentials.toList()).toSet();
    payday = (p.getInt('payday') ?? 0).clamp(-1, 31);
    safetyBuffer = p.getDouble('safetyBuffer') ?? 0;
    appLock = p.getBool('appLock') ?? false;
    morningCheck = p.getBool('morningCheck') ?? true;
    checkedOn = p.getString('checkedOn');
    _readReminders(p.getString('reminders'));
    mutedApps
      ..clear()
      ..addAll(p.getStringList('mutedApps') ?? const []);
    loanPeople
      ..clear()
      ..addAll(p.getStringList('loanPeople') ?? const []);
    _readAssets(p.getString('assets'));
    _readAssetTypes(p.getString('assetTypes'));
    _readTemplates(p.getString('templates'));
    _readLinks(p.getString('accountLinks'));
    _readRules(p.getString('rules'));
    _readSubscriptions(p.getString('subscriptions'));
    _readGoals(p.getString('goals'));
    customCategories
      ..clear()
      ..addAll(_decodeCategories(p.getString('customCategories')));
    notifyListeners();
  }

  static List<Category> _decodeCategories(String? raw) {
    if (raw == null) return [];
    try {
      return [
        for (final m in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
          Category(
            id: m['id'] as String,
            name: m['name'] as String,
            icon: ms(m['icon'] as String),
            hue: Hue.parse(m['hue']),
            isIncome: m['income'] == true,
            parentId: m['parent'] as String?,
            archived: m['archived'] == true,
            deleted: m['deleted'] == true,
          ),
      ];
    } catch (_) {
      return []; // A damaged value must not stop the app.
    }
  }

  Future<void> _saveCategories() async {
    if (db != null) {
      final snapshot = List<Category>.of(customCategories);
      return _queue(() => db!.save(categories: snapshot));
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'customCategories',
      jsonEncode([
        for (final c in customCategories)
          {
            'id': c.id,
            'name': c.name,
            'icon': iconKey(c.icon),
            'hue': c.hue.name,
            'income': c.isIncome,
            if (c.parentId != null) 'parent': c.parentId,
            if (c.archived) 'archived': true,
            if (c.deleted) 'deleted': true,
          },
      ]),
    );
  }

  /// Settings shared by the phone and the browser.
  Map<String, Object?> get sharedSettings => {
    'currency': currencyCode,
    'use24h': use24h,
    'mutedApps': mutedApps.toList(),
    'loanPeople': loanPeople,
    'weekStart': weekStart,
    'savingsGoal': savingsGoal,
    'essentials': essentialCategories.toList(),
    'payday': payday,
    'safetyBuffer': safetyBuffer,
    'morningCheck': morningCheck,
    'checkedOn': checkedOn,
    'wallpaperColors': wallpaperColors,
    'reminders': {for (final e in reminders.entries) e.key.name: e.value.toJson()},
    'assets': [for (final a in assets) a.toJson()],
    'assetTypes': [for (final t in customAssetTypes) t.toJson()],
    'templates': [for (final t in templates) t.toJson()],
    'accountLinks': [for (final l in accountLinks) l.toJson()],
    'rules': [for (final r in rules) r.toJson()],
    'subscriptions': [for (final x in subscriptions) x.toJson()],
    'goals': [for (final g in goals) g.toJson()],
  };

  final List<Subscription> subscriptions = [];

  /// Things being saved for.
  final List<Goal> goals = [];

  void _readGoals(Object? raw) {
    Object? j = raw;
    if (raw is String) {
      try {
        j = jsonDecode(raw);
      } catch (_) {
        return;
      }
    }
    if (j is! List) return;
    goals
      ..clear()
      ..addAll(j.map(Goal.fromJson).whereType<Goal>());
  }

  String newGoalId() => _next('goal');

  void saveGoal(Goal g) {
    final i = goals.indexWhere((x) => x.id == g.id);
    if (i < 0) {
      goals.add(g);
    } else {
      goals[i] = g;
    }
    notifyListeners();
    _save();
  }

  /// Money moved from accounts into [goalId] by transfers.
  double goalHeld(String goalId) => entries.where((e) => e.kind == EntryKind.transfer && e.toGoalId == goalId).fold(0.0, (t, e) => t + e.amount);

  /// All of it, for net worth: it left the accounts but is still yours.
  double get goalsHeld => goals.fold(0.0, (t, g) => t + goalHeld(g.id));

  /// [g] with the transfers into it counted among its savings.
  Goal goalView(Goal g) {
    final moved = [
      for (final e in entries)
        if (e.kind == EntryKind.transfer && e.toGoalId == g.id) GoalSaving(id: 'e:${e.id}', date: e.date, amount: e.amount, note: 'From ${account(e.accountId).name}'),
    ];
    return moved.isEmpty ? g : g.copyWith(savings: [...g.savings, ...moved]);
  }

  /// The name of where a transfer went: an account or a goal.
  String? transferTarget(Entry e) => e.toGoalId != null ? goals.where((g) => g.id == e.toGoalId).firstOrNull?.name : accounts.where((a) => a.id == e.toAccountId).firstOrNull?.name;

  /// Deleting a goal sends what was moved into it back to the accounts it came from.
  void deleteGoal(String id) {
    for (final e in entries.where((e) => e.toGoalId == id).toList()) {
      deleteEntry(e.id);
    }
    goals.removeWhere((g) => g.id == id);
    notifyListeners();
    _save();
  }

  /// Puts [amount] towards the goal, or takes it back out when negative. Returns the new saving's id, for undo.
  String? addToGoal(String goalId, double amount, {String note = '', DateTime? date}) {
    final i = goals.indexWhere((g) => g.id == goalId);
    if (i < 0 || amount == 0) return null;
    final s = GoalSaving(id: _next('gs'), date: date ?? now, amount: amount, note: note);
    goals[i] = goals[i].copyWith(savings: [...goals[i].savings, s]);
    notifyListeners();
    _save();
    return s.id;
  }

  void removeGoalSaving(String goalId, String savingId) {
    final i = goals.indexWhere((g) => g.id == goalId);
    if (i < 0) return;
    goals[i] = goals[i].copyWith(savings: [for (final s in goals[i].savings) if (s.id != savingId) s]);
    notifyListeners();
    _save();
  }

  void _readSubscriptions(Object? raw) {
    Object? j = raw;
    if (raw is String) {
      try {
        j = jsonDecode(raw);
      } catch (_) {
        return;
      }
    }
    if (j is! List) return;
    subscriptions
      ..clear()
      ..addAll(j.map(Subscription.fromJson).whereType<Subscription>());
  }

  String newSubscriptionId() => _next('sub');

  void saveSubscription(Subscription x) {
    final i = subscriptions.indexWhere((y) => y.id == x.id);
    if (i < 0) {
      subscriptions.add(x);
    } else {
      subscriptions[i] = x;
    }
    notifyListeners();
    _save();
  }

  void deleteSubscription(String id) {
    subscriptions.removeWhere((x) => x.id == id);
    notifyListeners();
    _save();
  }

  /// True while the expense written for [day] still exists.
  bool subscriptionPaid(Subscription x, DateTime day) {
    final id = x.paid[payKey(day)];
    return id != null && entries.any((e) => e.id == id);
  }

  bool subscriptionSkipped(Subscription x, DateTime day) => x.skipped.contains(payKey(day)) && !subscriptionPaid(x, day);

  /// [day] won't be paid: it stops being due, reminded or counted as spend. Paying it later takes the skip back.
  void skipSubscription(Subscription x, DateTime day) {
    final i = subscriptions.indexWhere((y) => y.id == x.id);
    if (i >= 0) saveSubscription(subscriptions[i].copyWith(skipped: {...subscriptions[i].skipped, payKey(day)}));
  }

  void unskipSubscription(Subscription x, DateTime day) {
    final i = subscriptions.indexWhere((y) => y.id == x.id);
    if (i >= 0) saveSubscription(subscriptions[i].copyWith(skipped: {...subscriptions[i].skipped}..remove(payKey(day))));
  }

  /// The next payment on or after [today] not yet marked paid or skipped; null once ended.
  DateTime? subscriptionNextDue(Subscription x, DateTime today) =>
      x.paymentsBetween(today, DateTime(today.year + 2, today.month, today.day)).where((d) => !subscriptionPaid(x, d) && !subscriptionSkipped(x, d)).firstOrNull;

  /// Payments due by [today], plus any later ones already marked paid.
  List<DateTime> subscriptionPastPayments(Subscription x, DateTime today) => [
    ...x.paymentsBetween(x.firstPayment, today),
    ...x.paymentsBetween(today.add(const Duration(days: 1)), DateTime(today.year + 1, today.month, today.day)).where((d) => subscriptionPaid(x, d)),
  ];

  /// Writes [day]'s payment as an expense; a payment still ahead is dated today. Returns the ids for [undoAdd].
  /// [amount], [accountId], [date] and [note] override the subscription's own details for this one payment.
  List<String> paySubscription(Subscription x, DateTime day, {double? amount, String? accountId, DateTime? date, String note = ''}) {
    final today = DateTime(now.year, now.month, now.day);
    final acc = accountId ?? x.accountId;
    final ids = addEntry(
      kind: EntryKind.expense,
      amount: amount ?? x.price,
      accountId: acc != null && accounts.any((a) => a.id == acc) ? acc : defaultAccountId(),
      categoryId: category(x.categoryId) == null ? null : x.categoryId,
      title: x.name,
      note: note,
      date: date ?? (day.isAfter(today) ? now : DateTime(day.year, day.month, day.day, now.hour, now.minute)),
    );
    _markPaid(x, day, ids.first);
    return ids;
  }

  /// Marks [day]'s payment as paid by an expense that is already saved; writes nothing new.
  void linkSubscriptionPayment(Subscription x, DateTime day, String entryId) => _markPaid(x, day, entryId);

  /// Expenses not yet tied to any subscription payment, for linking.
  List<Entry> linkableExpenses() {
    final used = {for (final s in subscriptions) ...s.paid.values};
    return entries.where((e) => e.kind == EntryKind.expense && !used.contains(e.id)).toList();
  }

  void _markPaid(Subscription x, DateTime day, String entryId) {
    final i = subscriptions.indexWhere((y) => y.id == x.id);
    if (i >= 0) saveSubscription(subscriptions[i].copyWith(paid: {...subscriptions[i].paid, payKey(day): entryId}));
  }

  /// Undoes [linkSubscriptionPayment]; the expense stays.
  void unlinkSubscriptionPayment(Subscription x, DateTime day) {
    final i = subscriptions.indexWhere((y) => y.id == x.id);
    if (i >= 0) saveSubscription(subscriptions[i].copyWith(paid: {...subscriptions[i].paid}..remove(payKey(day))));
  }

  void undoSubscriptionPayment(Subscription x, DateTime day, List<String> ids) {
    undoAdd(ids);
    final i = subscriptions.indexWhere((y) => y.id == x.id);
    if (i >= 0) saveSubscription(subscriptions[i].copyWith(paid: {...subscriptions[i].paid}..remove(payKey(day))));
  }

  /// Not ended, cheapest per month last.
  List<Subscription> activeSubscriptions(DateTime today, {bool recurring = false}) =>
      subscriptions.where((x) => x.recurring == recurring && !x.isEnded(today)).toList()..sort((a, b) => b.monthlyCost.compareTo(a.monthlyCost));

  /// Renewal reminders for the next 400 days, worded here so Android only posts them.
  List<Map<String, String>> subscriptionReminders(DateTime today) {
    String day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final out = <Map<String, String>>[];
    for (final x in subscriptions.where((x) => x.remind)) {
      for (final pay in x.paymentsBetween(today, today.add(const Duration(days: 400)))) {
        if (subscriptionSkipped(x, pay)) continue;
        final on = DateTime(pay.year, pay.month, pay.day - x.remindDays);
        final verb = x.recurring ? 'is due' : 'renews';
        final when = switch (x.remindDays) {
          0 => '$verb today',
          1 => '$verb tomorrow',
          7 => '$verb in a week',
          final n => '$verb in $n days',
        };
        final account = accounts.where((a) => a.id == x.accountId).firstOrNull;
        out.add({
          'day': day(on),
          'title': '${x.name} $when',
          'text': '${hideAmounts ? 'A payment' : money(x.price)}${account == null ? '' : ' from ${account.name}'} on ${DateFormat('EEE d MMM').format(pay)}.',
        });
      }
    }
    return out;
  }

  double subscriptionsPerMonth(DateTime today, {bool recurring = false}) => activeSubscriptions(today, recurring: recurring).fold(0, (s, x) => s + x.monthlyCost);

  /// What falls due in [today]'s month: marked paid (early ones too), and still to pay.
  ({double paid, double pending}) subscriptionsThisMonth(DateTime today, {bool recurring = false}) {
    var paid = 0.0, pending = 0.0;
    for (final x in subscriptions.where((x) => x.recurring == recurring)) {
      for (final d in x.paymentsInMonth(today)) {
        if (subscriptionSkipped(x, d)) continue;
        if (subscriptionPaid(x, d)) {
          paid += x.price;
        } else {
          pending += x.price;
        }
      }
    }
    return (paid: paid, pending: pending);
  }

  /// Bank messages the user taught Kaasi to read.
  final List<MessageTemplate> templates = [];

  void _readTemplates(Object? raw) {
    Object? j = raw;
    if (raw is String) {
      try {
        j = jsonDecode(raw);
      } catch (_) {
        return;
      }
    }
    if (j is! List) return;
    templates
      ..clear()
      ..addAll(j.map(MessageTemplate.fromJson).whereType<MessageTemplate>());
  }

  String newTemplateId() => _next('tpl');

  /// Adds or replaces it, then fills in waiting Review items it matches. Returns how many.
  int saveTemplate(MessageTemplate t) {
    final i = templates.indexWhere((x) => x.id == t.id);
    if (i < 0) {
      templates.add(t);
    } else {
      templates[i] = t;
    }
    final n = _redoWaiting((d) => t.match(d.text) != null);
    notifyListeners();
    _save();
    return n;
  }

  /// Reads waiting Review items that [which] picks again, with the current templates, links and rules. Returns how many changed.
  int _redoWaiting(bool Function(Detection) which) {
    final redone = <Detection>[];
    for (var k = 0; k < detections.length; k++) {
      final d = detections[k];
      if (d.text.isEmpty || !which(d)) continue;
      final again = readCaptured(d.id, d.source, '', d.text, d.at);
      if (again == null) continue;
      detections[k] = again;
      redone.add(again);
    }
    if (redone.isNotEmpty) {
      // Inserts ignore rows that exist, so the old ones go first.
      _queue(() async => db?.save(deleteDetections: [for (final d in redone) d.id]));
      _queue(() async => db?.save(detections: redone));
    }
    return redone.length;
  }

  /// Card and account numbers tied to accounts.
  final List<AccountLink> accountLinks = [];

  void _readLinks(Object? raw) {
    final j = raw is String ? _json(raw) : raw;
    if (j is! List) return;
    accountLinks
      ..clear()
      ..addAll(j.map(AccountLink.fromJson).whereType<AccountLink>());
  }

  /// The account whose number is in [text].
  String? linkedAccount(String text) {
    for (final l in accountLinks) {
      if (l.matches(text) && moneyAccounts.any((a) => a.id == l.accountId)) return l.accountId;
    }
    return null;
  }

  List<AccountLink> linksOf(String accountId) => [
    for (final l in accountLinks)
      if (l.accountId == accountId) l,
  ];

  /// Numbers in waiting Review messages that no account has yet.
  List<String> unlinkedNumbers() => {
    for (final d in detections)
      for (final n in maskedNumbers(d.text))
        if (!accountLinks.any((l) => l.digits == n)) n,
  }.toList();

  /// Adds or replaces it; returns how many waiting Review items moved account.
  int saveLink(AccountLink l) {
    accountLinks
      ..removeWhere((x) => x.id == l.id || x.digits == l.digits)
      ..add(l);
    final n = _redoWaiting((d) => l.matches(d.text));
    notifyListeners();
    _save();
    return n;
  }

  void deleteLink(String id) {
    accountLinks.removeWhere((l) => l.id == id);
    notifyListeners();
    _save();
  }

  /// Renames shops and picks categories, first match wins.
  final List<CaptureRule> rules = [];

  void _readRules(Object? raw) {
    final j = raw is String ? _json(raw) : raw;
    if (j is! List) return;
    rules
      ..clear()
      ..addAll(j.map(CaptureRule.fromJson).whereType<CaptureRule>());
  }

  String newRuleId() => _next('rule');
  String newLinkId() => _next('link');

  /// Adds or replaces it; returns how many waiting Review items it filled in.
  int saveRule(CaptureRule r) {
    final i = rules.indexWhere((x) => x.id == r.id);
    if (i < 0) {
      rules.add(r);
    } else {
      rules[i] = r;
    }
    if (r.ignore) {
      // Waiting messages it matches are dropped, as if ignored one by one.
      final gone = detections.where((d) => r.ignores(app: d.source, title: '', text: d.text)).toList();
      if (gone.isNotEmpty) {
        detections.removeWhere(gone.contains);
        _queue(() async => db?.save(deleteDetections: [for (final d in gone) d.id]));
      }
      notifyListeners();
      _save();
      return gone.length;
    }
    final n = _redoWaiting((d) => r.matches(d.merchant, d.text));
    notifyListeners();
    _save();
    return n;
  }

  void deleteRule(String id) {
    rules.removeWhere((r) => r.id == id);
    notifyListeners();
    _save();
  }

  static Object? _json(String raw) {
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  void deleteTemplate(String id) {
    templates.removeWhere((t) => t.id == id);
    notifyListeners();
    _save();
  }

  /// A Review item filled in by the first template that matches, or by [only].
  Detection? _fromTemplate(String id, String source, String title, String text, DateTime at, {MessageTemplate? only}) {
    for (final t in only == null ? templates : [only]) {
      final m = t.match(text) ?? (title.isEmpty ? null : t.match('$title\n$text'));
      if (m == null) continue;
      bool usable(String? id) => id != null && moneyAccounts.any((a) => a.id == id);
      final account = usable(t.accountId) ? t.accountId! : (linkedAccount('$title\n$text') ?? _likelyAccount());
      final to = t.isTransfer && usable(t.toAccountId) && t.toAccountId != account ? t.toAccountId : null;
      final cat = category(t.categoryId);
      return Detection(
        id: id,
        merchant: m.party ?? t.party ?? (to != null ? 'Transfer' : (t.isIncome ? 'Money received' : 'Payment')),
        amount: m.amount,
        isIncome: to == null && t.isIncome,
        source: source,
        accountId: account,
        at: at,
        text: text,
        suggestedCategoryId: to == null && cat != null && !cat.archived && cat.isIncome == t.isIncome ? cat.id : null,
        reason: 'From your template "${t.name}"',
        toAccountId: to,
      );
    }
    return null;
  }

  final List<Asset> assets = [];

  double get assetsTotal => assets.fold(0, (s, a) => s + a.value);

  void _readAssets(Object? raw) {
    Object? j = raw;
    if (raw is String) {
      try {
        j = jsonDecode(raw);
      } catch (_) {
        return;
      }
    }
    if (j is! List) return;
    assets
      ..clear()
      ..addAll(j.map(Asset.fromJson).whereType<Asset>());
  }

  final List<AssetType> customAssetTypes = [];

  /// Built-in types first, "Other" last.
  List<AssetType> get assetTypes => [
    for (final k in AssetKind.values)
      if (k != AssetKind.other) k.type,
    ...customAssetTypes,
    AssetKind.other.type,
  ];

  /// Unknown ids fall back to "Other".
  AssetType assetType(String id) => assetTypes.where((t) => t.id == id).firstOrNull ?? AssetKind.other.type;

  void _readAssetTypes(Object? raw) {
    Object? j = raw;
    if (raw is String) {
      try {
        j = jsonDecode(raw);
      } catch (_) {
        return;
      }
    }
    if (j is! List) return;
    customAssetTypes
      ..clear()
      ..addAll(j.map(AssetType.fromJson).whereType<AssetType>());
  }

  /// Returns the type's id.
  String saveAssetType({String? id, required String label, required String icon, required Hue hue}) {
    final t = AssetType(id: id ?? _next('atype'), label: label, icon: icon, hue: hue);
    final i = customAssetTypes.indexWhere((x) => x.id == t.id);
    if (i < 0) {
      customAssetTypes.add(t);
    } else {
      customAssetTypes[i] = t;
    }
    notifyListeners();
    _save();
    return t.id;
  }

  /// Its assets move to "Other".
  void deleteAssetType(String id) {
    customAssetTypes.removeWhere((t) => t.id == id);
    for (var i = 0; i < assets.length; i++) {
      final a = assets[i];
      if (a.kind == id) assets[i] = Asset(id: a.id, name: a.name, kind: AssetKind.other.name, value: a.value, updated: a.updated);
    }
    notifyListeners();
    _save();
  }

  /// Returns the asset's id.
  String saveAsset({String? id, required String name, required String kind, required double value}) {
    final a = Asset(id: id ?? _next('asset'), name: name, kind: kind, value: value, updated: DateTime.now());
    final i = assets.indexWhere((x) => x.id == a.id);
    if (i < 0) {
      assets.add(a);
    } else {
      assets[i] = a;
    }
    notifyListeners();
    _save();
    return a.id;
  }

  void deleteAsset(String id) {
    assets.removeWhere((a) => a.id == id);
    notifyListeners();
    _save();
  }

  void _readReminders(Object? raw) {
    Object? j = raw;
    if (raw is String) {
      try {
        j = jsonDecode(raw);
      } catch (_) {
        return;
      }
    }
    if (j is! Map) return;
    for (final k in ReminderKind.values) {
      final r = j[k.name];
      if (r is Map) reminders[k] = Reminder.fromJson(r, k.defaults);
    }
  }

  /// [replace] (a restore) replaces loan names instead of merging them.
  void applySharedSettings(Map<String, Object?> s, {bool replace = false}) {
    final code = s['currency'];
    if (code is String && currencies.any((c) => c.code == code)) currencyCode = code;
    if (s['use24h'] is bool) use24h = s['use24h'] as bool;
    if (s['weekStart'] is num) weekStart = (s['weekStart'] as num).toInt().clamp(1, 7);
    if (s['savingsGoal'] is num) savingsGoal = (s['savingsGoal'] as num).toDouble();
    if (s['essentials'] case final List list) essentialCategories = list.whereType<String>().toSet();
    if (s['payday'] is num) payday = (s['payday'] as num).toInt().clamp(-1, 31);
    if (s['safetyBuffer'] is num) safetyBuffer = (s['safetyBuffer'] as num).toDouble();
    if (s['morningCheck'] is bool) morningCheck = s['morningCheck'] as bool;
    if (s.containsKey('checkedOn') && s['checkedOn'] is String?) checkedOn = s['checkedOn'] as String?;
    if (s['wallpaperColors'] is bool) wallpaperColors = s['wallpaperColors'] as bool;
    if (s['reminders'] != null) _readReminders(s['reminders']);
    if (s['assets'] is List) _readAssets(s['assets']);
    if (s['assetTypes'] is List) _readAssetTypes(s['assetTypes']);
    if (s['templates'] is List) _readTemplates(s['templates']);
    if (s['accountLinks'] is List) _readLinks(s['accountLinks']);
    if (s['rules'] is List) _readRules(s['rules']);
    if (s['subscriptions'] is List) _readSubscriptions(s['subscriptions']);
    if (s['goals'] is List) _readGoals(s['goals']);
    if (s['mutedApps'] is List) {
      mutedApps
        ..clear()
        ..addAll((s['mutedApps'] as List).whereType<String>());
    }
    if (s['loanPeople'] is List) {
      final theirs = (s['loanPeople'] as List).whereType<String>().toList();
      final both = replace ? theirs : [...theirs, ...loanPeople.where((n) => !theirs.any((t) => t.toLowerCase() == n.toLowerCase()))];
      loanPeople
        ..clear()
        ..addAll(both.take(50));
    }
    _save(push: false);
    notifyListeners();
  }

  Future<void> _save({bool push = true}) async {
    if (push) pushSettings?.call(sharedSettings);
    onSettingsSaved?.call(sharedSettings);
    final p = await SharedPreferences.getInstance();
    await p.setInt('themeMode', themeMode.index);
    await p.setString('currency', currencyCode);
    await p.setBool('use24h', use24h);
    await p.setBool('hideAmounts', hideAmounts);
    await p.setBool('seenSumTip', seenSumTip);
    await p.setBool('wallpaperColors', wallpaperColors);
    await p.setInt('weekStart', weekStart);
    await p.setDouble('savingsGoal', savingsGoal);
    await p.setStringList('essentials', essentialCategories.toList());
    await p.setInt('payday', payday);
    await p.setDouble('safetyBuffer', safetyBuffer);
    await p.setBool('appLock', appLock);
    await p.setBool('morningCheck', morningCheck);
    if (checkedOn == null) {
      await p.remove('checkedOn');
    } else {
      await p.setString('checkedOn', checkedOn!);
    }
    await p.setString('reminders', jsonEncode({for (final e in reminders.entries) e.key.name: e.value.toJson()}));
    await p.setStringList('mutedApps', mutedApps.toList());
    await p.setStringList('loanPeople', loanPeople);
    await p.setString('assets', jsonEncode([for (final a in assets) a.toJson()]));
    await p.setString('assetTypes', jsonEncode([for (final t in customAssetTypes) t.toJson()]));
    await p.setString('templates', jsonEncode([for (final t in templates) t.toJson()]));
    await p.setString('accountLinks', jsonEncode([for (final l in accountLinks) l.toJson()]));
    await p.setString('rules', jsonEncode([for (final r in rules) r.toJson()]));
    await p.setString('subscriptions', jsonEncode([for (final x in subscriptions) x.toJson()]));
    await p.setString('goals', jsonEncode([for (final g in goals) g.toJson()]));
  }

  void setThemeMode(ThemeMode m) {
    themeMode = m;
    notifyListeners();
    _save();
  }

  void setCurrency(String code) {
    currencyCode = code;
    notifyListeners();
    _save();
  }

  void setUse24h(bool v) {
    use24h = v;
    notifyListeners();
    _save();
  }

  void setWallpaperColors(bool v) {
    wallpaperColors = v;
    notifyListeners();
    _save();
  }

  void setAppLock(bool on) {
    appLock = on;
    notifyListeners();
    _save();
  }

  /// Spendable's settings, saved together.
  void setSpendable({required int payday, required double savingsGoal, required double buffer, required Set<String> essentials}) {
    this.payday = payday.clamp(-1, 31);
    this.savingsGoal = savingsGoal < 0 ? 0 : savingsGoal;
    safetyBuffer = buffer < 0 ? 0 : buffer;
    essentialCategories = {...essentials};
    notifyListeners();
    _save();
  }

  void setWeekStart(int day) {
    weekStart = day.clamp(1, 7);
    notifyListeners();
    _save();
  }

  void setMorningCheck(bool v) {
    morningCheck = v;
    notifyListeners();
    _save();
  }

  void setReminder(ReminderKind k, {bool? on, int? minutes}) {
    final r = reminders[k]!;
    reminders[k] = Reminder(on: on ?? r.on, minutes: minutes ?? r.minutes);
    notifyListeners();
    _save();
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// [forceCheck] shows it even when turned off.
  bool get needsMorningCheck => (morningCheck || forceCheck) && checkedOn != _dayKey(DateTime.now()) && moneyAccounts.isNotEmpty;

  /// Set when the balance reminder opened the app.
  bool forceCheck = false;

  void showMorningCheck() {
    forceCheck = true;
    if (checkedOn == _dayKey(DateTime.now())) checkedOn = null;
    notifyListeners();
  }

  void confirmBalances() {
    checkedOn = _dayKey(DateTime.now());
    forceCheck = false;
    notifyListeners();
    _save();
  }

  void toggleHideAmounts() {
    hideAmounts = !hideAmounts;
    notifyListeners();
    _save();
  }

  final _formats = <int, NumberFormat>{};
  NumberFormat get _num => _formats[currency.decimals] ??= NumberFormat('#,##0${currency.decimals > 0 ? '.${'0' * currency.decimals}' : ''}', 'en_US');
  final _whole = NumberFormat('#,##0', 'en_US');

  String money(double v, {bool sign = false}) {
    final body = '${currency.symbol} ${_num.format(v.abs())}';
    if (v < 0) return '−$body';
    if (sign && v > 0) return '+$body';
    return body;
  }

  String number(double v) => _num.format(v);

  /// Whole units, for estimates where cents would be false precision.
  String moneyRound(double v) => '${v < 0 ? '−' : ''}${currency.symbol} ${_whole.format(v.abs().round())}';

  String time(DateTime d) => use24h ? DateFormat('HH:mm').format(d) : DateFormat('h:mm a').format(d);

  final List<Account> accounts = [];
  final List<Entry> entries = [];
  final List<Detection> detections = [];

  final List<Category> customCategories = [];

  // Also holds overrides: a built-in's id here replaces that built-in.
  static final _builtInIds = {
    for (final c in [...expenseCategories, ...incomeCategories, ...builtInSubcategories]) c.id,
  };

  /// Can be renamed but not archived.
  static const lockedCategories = {'other', 'other_in', 'fees'};

  Category _resolved(Category builtIn) => customCategories.where((c) => c.id == builtIn.id).firstOrNull ?? builtIn;
  Iterable<Category> get _ownCategories => customCategories.where((c) => !_builtInIds.contains(c.id));

  List<Category> get allCategories => [
    for (final c in [...expenseCategories, ...incomeCategories, ...builtInSubcategories]) _resolved(c),
    ..._ownCategories,
  ].where((c) => !c.deleted).toList();

  List<Category> categoriesFor({required bool income}) {
    final builtIn = [for (final c in income ? incomeCategories : expenseCategories) _resolved(c)].where((c) => !c.deleted);
    final other = builtIn.where((c) => c.id == 'other' || c.id == 'other_in');
    return [
      ...builtIn.where((c) => !other.contains(c) && !c.archived),
      ..._ownCategories.where((c) => c.isIncome == income && !c.isSub && !c.archived && !c.deleted),
      ...other,
    ];
  }

  List<Category> subcategoriesOf(String parentId, {bool archived = false}) => [
    ...builtInSubcategories.where((c) => c.parentId == parentId).map(_resolved),
    ..._ownCategories.where((c) => c.parentId == parentId),
  ].where((c) => !c.deleted && (archived || !c.archived)).toList();

  List<Category> get archivedCategories => allCategories.where((c) => c.archived).toList();

  void updateCategory(String id, {required String name, required String iconName, required Hue hue}) {
    final c = category(id)!;
    _putCategory(c.copyWith(name: name.trim(), icon: ms(iconName), hue: c.isSub ? null : hue));
    if (!c.isSub) {
      for (final s in subcategoriesOf(id, archived: true)) {
        _putCategory(s.copyWith(hue: hue));
      }
    }
    notifyListeners();
    _saveCategories();
  }

  void setCategoryArchived(String id, bool archived) {
    if (archived && lockedCategories.contains(id)) return;
    _putCategory(category(id)!.copyWith(archived: archived));
    notifyListeners();
    _saveCategories();
  }

  /// Why [id] can't be deleted, or null when nothing uses it.
  String? categoryDeleteProblem(String id) {
    final c = category(id);
    if (c == null) return 'It is already gone.';
    if (lockedCategories.contains(id)) return 'The app uses ${c.name}, so it stays.';
    final ids = {id, if (!c.isSub) ...subcategoriesOf(id, archived: true).map((s) => s.id)};
    if (entries.any((e) => ids.contains(e.categoryId))) {
      return c.isSub ? 'Entries use ${c.name}. Archive it instead.' : 'Entries use ${c.name} or its sub-categories. Archive it instead.';
    }
    return null;
  }

  /// Also deletes its sub-categories.
  void deleteCategory(String id) {
    if (categoryDeleteProblem(id) != null) return;
    final c = category(id)!;
    for (final x in [c, if (!c.isSub) ...subcategoriesOf(id, archived: true)]) {
      _putCategory(x.copyWith(deleted: true));
    }
    notifyListeners();
    _saveCategories();
  }

  void _putCategory(Category c) {
    final i = customCategories.indexWhere((x) => x.id == c.id);
    i < 0 ? customCategories.add(c) : customCategories[i] = c;
  }

  Category? mainCategory(String? id) {
    final c = category(id);
    return c?.isSub == true ? category(c!.parentId) : c;
  }

  String? categoryNameProblem(String name, {required bool income, String? parentId, String? exceptId}) {
    final n = name.trim();
    if (n.isEmpty) return 'Give it a name.';
    if (n.length > 20) return 'Keep it to 20 characters.';
    final siblings = parentId == null ? categoriesFor(income: income) : subcategoriesOf(parentId);
    final clash = siblings.where((c) => c.id != exceptId && c.name.toLowerCase() == n.toLowerCase()).firstOrNull;
    if (clash != null) {
      return parentId == null ? 'You already have a category called ${clash.name}.' : '${category(parentId)!.name} already has ${clash.name}.';
    }
    return null;
  }

  Category addCategory({required String name, required String iconName, required Hue hue, required bool income, String? parentId}) {
    final parent = category(parentId);
    final cat = Category(
      id: 'c${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      icon: ms(iconName),
      hue: parent?.hue ?? hue,
      isIncome: parent?.isIncome ?? income,
      parentId: parent?.id,
    );
    customCategories.add(cat);
    notifyListeners();
    _saveCategories();
    return cat;
  }

  Category? category(String? id) {
    for (final c in allCategories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Account account(String id) => accounts.firstWhere((a) => a.id == id);

  List<Account> get moneyAccounts => accounts.where((a) => !a.isLoan && !a.archived).toList();

  /// The line under an account's name: what's due, or what it is.
  String accountLine(Account a) => dueLine(a) ?? (a.savings && !a.subtitle.toLowerCase().contains('saving') ? 'Savings · ${a.subtitle}' : a.subtitle);

  List<Account> get archivedAccounts => accounts.where((a) => a.archived && !a.isLoan).toList();

  String defaultAccountId([int n = 0]) {
    final list = moneyAccounts;
    return list.length > n ? list[n].id : list.first.id;
  }

  double get totalBalance => moneyAccounts.fold(0, (s, a) => s + a.balance);

  /// Assets count as something you have.
  double get youHave => accounts.where((a) => a.balance > 0).fold<double>(0, (s, a) => s + a.balance) + assetsTotal + goalsHeld;
  double get youOwe => accounts.where((a) => a.balance < 0).fold(0, (s, a) => s - a.balance);
  double get netWorth => youHave - youOwe;

  DateTime get now => DateTime.now();

  bool _sameMonth(DateTime a, DateTime b) => a.year == b.year && a.month == b.month;
  bool _sameDay(DateTime a, DateTime b) => _sameMonth(a, b) && a.day == b.day;

  double incomeIn(DateTime month) => entries.where((e) => e.kind == EntryKind.income && _sameMonth(e.date, month)).fold(0, (s, e) => s + e.amount);

  double spentIn(DateTime month) => entries.where((e) => e.kind == EntryKind.expense && _sameMonth(e.date, month)).fold(0, (s, e) => s + e.amount);

  List<MapEntry<Category, double>> spendingByCategory(DateTime month) {
    final totals = <String, double>{};
    for (final e in entries) {
      if (e.kind == EntryKind.expense && _sameMonth(e.date, month)) {
        for (final p in e.shares) {
          final main = mainCategory(p.categoryId)?.id;
          if (main != null) totals[main] = (totals[main] ?? 0) + p.amount;
        }
      }
    }
    final list = totals.entries.map((t) => MapEntry(category(t.key)!, t.value)).toList()..sort((a, b) => b.value.compareTo(a.value));
    return list;
  }

  /// Commas are ignored, so 1,500 finds 1500.
  bool matchesSearch(Entry e, String query) {
    final q = query.trim();
    if (q.isEmpty) return true;
    final cat = category(e.categoryId);
    String? acct(String? id) => accounts.where((a) => a.id == id).firstOrNull?.name;
    final text = [
      e.title,
      e.note,
      cat?.name,
      category(cat?.parentId)?.name,
      acct(e.accountId),
      transferTarget(e) ?? acct(e.toAccountId),
      plainAmount(e.amount),
    ].whereType<String>().join(' ').toLowerCase();
    return q.toLowerCase().replaceAll(',', '').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).every(text.contains);
  }

  List<Entry> entriesOn(DateTime day) {
    final list = entries.where((e) => _sameDay(e.date, day)).toList()..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  // Unique across launches.
  int _id = 0;
  String _next(String p) => '$p${DateTime.now().microsecondsSinceEpoch}_${_id++}';

  /// The parts if they make a real split of [amount] (two or more known categories adding up to it); otherwise none.
  List<CategoryShare> _validSplits(EntryKind kind, double amount, List<CategoryShare> splits) {
    if (kind == EntryKind.transfer || kind == EntryKind.balanceFix) return const [];
    final parts = tidyShares(splits.where((p) => category(p.categoryId) != null));
    final sum = parts.fold<double>(0, (t, p) => t + p.amount);
    return parts.length > 1 && (sum - amount).abs() < 0.005 ? parts : const [];
  }

  /// The new ids, for [undoAdd].
  List<String> addEntry({
    required EntryKind kind,
    required double amount,
    required String accountId,
    String? toAccountId,
    String? toGoalId,
    String? categoryId,
    String title = '',
    String note = '',
    DateTime? date,
    bool auto = false,
    double fee = 0,
    List<CategoryShare> splits = const [],
  }) {
    final parts = _validSplits(kind, amount, splits);
    final goal = kind == EntryKind.transfer && goals.any((g) => g.id == toGoalId) ? toGoalId : null;
    final e = Entry(
      id: _next('e'),
      kind: kind,
      amount: amount,
      date: date ?? now,
      accountId: accountId,
      toAccountId: goal == null ? toAccountId : null,
      toGoalId: goal,
      categoryId: parts.isEmpty ? categoryId : parts.first.categoryId,
      splits: parts,
      title: title.isEmpty ? (category(parts.isEmpty ? categoryId : parts.first.categoryId)?.name ?? (kind == EntryKind.transfer ? 'Transfer' : '')) : title,
      note: note,
      auto: auto,
    );
    entries.add(e);
    _applyBalance(e, 1);
    // A charge is its own Fees expense from the same account.
    final added = [e];
    if (fee > 0) {
      final charge = Entry(
        id: _next('e'),
        kind: EntryKind.expense,
        amount: fee,
        date: e.date,
        accountId: accountId,
        categoryId: 'fees',
        title: 'Charge · ${e.title}',
      );
      entries.add(charge);
      added.add(charge);
      account(accountId).balance -= fee;
    }
    _write(newEntries: added);
    notifyListeners();
    return [for (final x in added) x.id];
  }

  /// Balances go back too.
  void undoAdd(List<String> ids) {
    final gone = entries.where((e) => ids.contains(e.id)).toList();
    if (gone.isEmpty) return;
    for (final e in gone) {
      _applyBalance(e, -1);
      entries.remove(e);
    }
    _write(deletedEntries: [for (final e in gone) e.id]);
    notifyListeners();
  }

  /// Per account. [replacing]: an entry being edited.
  Map<String, double> balanceChanges({
    required EntryKind kind,
    required double amount,
    required String accountId,
    String? toAccountId,
    double fee = 0,
    Entry? replacing,
  }) {
    final out = <String, double>{};
    void add(String id, double v) => out[id] = (out[id] ?? 0) + v;
    void apply(EntryKind k, double v, String from, String? to, int sign) {
      switch (k) {
        case EntryKind.expense:
          add(from, -v * sign);
        case EntryKind.income:
          add(from, v * sign);
        case EntryKind.transfer:
          add(from, -v * sign);
          if (to != null) add(to, v * sign);
        case EntryKind.balanceFix:
          break;
      }
    }

    final r = replacing;
    if (r != null) apply(r.kind, r.amount, r.accountId, r.toAccountId, -1);
    apply(kind, amount, accountId, toAccountId, 1);
    if (fee > 0) add(accountId, -fee);
    return out;
  }

  /// Accounts [changes] would take below zero; not credit cards or loans.
  List<(Account, double)> overdraws(Map<String, double> changes) => [
    for (final MapEntry(key: id, value: d) in changes.entries)
      if (d < 0)
        if (accounts.where((a) => a.id == id).firstOrNull case final a? when !a.isLoan && a.group != AccountGroup.credit && a.balance + d < -0.004)
          (a, a.balance + d),
  ];

  /// Best guess: the shop's earlier category, the person's own words, then built-in words.
  String? suggestCategoryForBill(String? merchant, List<String> lines, {bool income = false}) {
    bool usable(String? id) => id != null && category(id) != null && !category(id)!.archived;
    if (merchant != null) {
      final m = merchant.toLowerCase();
      final past =
          entries.where((e) => e.title.toLowerCase() == m && usable(e.categoryId) && e.kind == (income ? EntryKind.income : EntryKind.expense)).toList()
            ..sort((a, b) => b.date.compareTo(a.date));
      if (past.isNotEmpty) return past.first.categoryId;
    }
    final learned = learnedCategory([?merchant, ...lines].join(' '), income: income);
    if (usable(learned)) return learned;
    final w = income ? null : categoryFromWords(lines);
    return usable(w) ? w : null;
  }

  static final _stopWords = {
    'the',
    'and',
    'for',
    'your',
    'you',
    'from',
    'with',
    'has',
    'have',
    'was',
    'were',
    'been',
    'are',
    'this',
    'that',
    'not',
    'our',
    'any',
    'all',
    'payment',
    'paid',
    'purchase',
    'debited',
    'credited',
    'account',
    'card',
    'transaction',
    'txn',
    'total',
    'amount',
    'balance',
    'bank',
    'thank',
    'thanks',
    'dear',
    'customer',
    'ref',
    'date',
    'time',
    'via',
    'using',
    'ending',
    'successful',
    'successfully',
  };

  static Set<String> _words(String s) =>
      RegExp(r'\p{L}{3,}', unicode: true).allMatches(s.toLowerCase()).map((m) => m[0]!).where((w) => !_stopWords.contains(w)).toSet();

  /// Words vote for the categories they were filed under; common words count less.
  String? learnedCategory(String text, {bool income = false}) {
    final words = _words(text);
    if (words.isEmpty) return null;
    final kind = income ? EntryKind.income : EntryKind.expense;
    final seen = <String, Map<String, int>>{};
    for (final e in entries) {
      if (e.kind != kind || e.categoryId == null) continue;
      for (final w in _words('${e.title} ${e.note}')) {
        if (!words.contains(w)) continue;
        final m = seen.putIfAbsent(w, () => {});
        m[e.categoryId!] = (m[e.categoryId!] ?? 0) + 1;
      }
    }
    final score = <String, double>{};
    seen.forEach((w, cats) {
      final spread = cats.length;
      cats.forEach((cat, n) => score[cat] = (score[cat] ?? 0) + n / spread);
    });
    if (score.isEmpty) return null;
    return (score.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }

  /// A balance fix stores no direction, so it is never reversed.
  void _applyBalance(Entry e, int sign) {
    final v = e.amount * sign;
    switch (e.kind) {
      case EntryKind.expense:
        account(e.accountId).balance -= v;
      case EntryKind.income:
        account(e.accountId).balance += v;
      case EntryKind.transfer:
        account(e.accountId).balance -= v;
        if (e.toAccountId != null) account(e.toAccountId!).balance += v;
      case EntryKind.balanceFix:
        break;
    }
  }

  bool canEdit(Entry e) => e.kind != EntryKind.balanceFix;

  void updateEntry(
    String id, {
    required EntryKind kind,
    required double amount,
    required String accountId,
    String? toAccountId,
    String? toGoalId,
    String? categoryId,
    String note = '',
    required DateTime date,
    String? title,
    List<CategoryShare> splits = const [],
  }) {
    final i = entries.indexWhere((e) => e.id == id);
    final old = entries[i];
    if (!canEdit(old)) return;
    final parts = _validSplits(kind, amount, splits);
    if (parts.isNotEmpty) categoryId = parts.first.categoryId;
    _applyBalance(old, -1);
    final toGoal = kind == EntryKind.transfer && goals.any((g) => g.id == toGoalId);
    // A title that was only the old category's name follows the new category.
    final titleWasCategory = old.title == (category(old.categoryId)?.name ?? (old.kind == EntryKind.transfer ? 'Transfer' : ''));
    final follow = category(categoryId)?.name ?? (kind == EntryKind.transfer ? 'Transfer' : '');
    final newTitle = title == null ? (titleWasCategory ? follow : old.title) : (title.trim().isEmpty ? follow : title.trim());
    final e = Entry(
      id: id,
      kind: kind,
      amount: amount,
      date: date,
      accountId: accountId,
      toAccountId: kind == EntryKind.transfer && !toGoal ? toAccountId : null,
      toGoalId: toGoal ? toGoalId : null,
      categoryId: kind == EntryKind.transfer ? null : categoryId,
      splits: parts,
      title: newTitle,
      note: note,
      auto: old.auto,
    );
    entries[i] = e;
    _applyBalance(e, 1);
    _write(newEntries: [e]);
    notifyListeners();
  }

  void deleteEntry(String id) {
    final e = entries.firstWhere((x) => x.id == id);
    if (!canEdit(e)) return;
    _applyBalance(e, -1);
    entries.remove(e);
    _write(deletedEntries: [id]);
    notifyListeners();
  }

  void fixBalance(String accountId, double actual, {required bool asEntry}) {
    final a = account(accountId);
    final diff = actual - a.balance;
    if (diff == 0) return;
    if (asEntry) {
      addEntry(
        kind: diff < 0 ? EntryKind.expense : EntryKind.income,
        amount: diff.abs(),
        accountId: accountId,
        categoryId: diff < 0 ? 'other' : 'other_in',
        title: 'Balance difference',
      );
    } else {
      final fix = Entry(id: _next('e'), kind: EntryKind.balanceFix, amount: diff.abs(), date: now, accountId: accountId, title: 'Balance fix');
      entries.add(fix);
      a.balance = actual;
      a.subtitle = 'Balance fixed today';
      _write(newEntries: [fix]);
      notifyListeners();
    }
  }

  String? dueLine(Account a, {DateTime? today}) {
    final d = a.dueDay;
    if (a.group != AccountGroup.credit || d == null) return null;
    final t = today ?? DateTime.now();
    DateTime on(int y, int m) {
      final month = DateTime(y, m);
      return DateTime(month.year, month.month, d.clamp(1, DateUtils.getDaysInMonth(month.year, month.month)));
    }

    var due = on(t.year, t.month);
    if (due.isBefore(DateTime(t.year, t.month, t.day))) due = on(t.year, t.month + 1);
    return 'Due ${DateFormat('d MMM').format(due)}';
  }

  String? accountNameProblem(String name, {String? exceptId}) {
    final n = name.trim();
    if (n.isEmpty) return 'Give it a name.';
    if (n.length > 24) return 'Keep it to 24 characters.';
    final clash = accounts.where((a) => a.id != exceptId && a.name.toLowerCase() == n.toLowerCase()).firstOrNull;
    return clash == null ? null : 'You already have ${clash.name}.';
  }

  /// For credit, [balance] is the amount owed, stored negative.
  Account addAccount({
    required String name,
    required AccountGroup group,
    required String iconName,
    required Hue hue,
    double balance = 0,
    int? dueDay,
    bool savings = false,
  }) {
    final a = Account(
      id: _next('acct'),
      name: name.trim(),
      subtitle: switch (group) {
        AccountGroup.bank => 'Bank account',
        AccountGroup.credit => 'Credit card',
        _ => 'Cash or wallet',
      },
      icon: ms(iconName),
      hue: hue,
      group: group,
      balance: group == AccountGroup.credit ? -balance.abs() : balance,
      dueDay: group == AccountGroup.credit ? dueDay : null,
    )..savings = savings && group != AccountGroup.credit;
    accounts.add(a);
    _write();
    notifyListeners();
    return a;
  }

  void updateAccount(String id, {required String name, required String iconName, required Hue hue, int? dueDay, bool savings = false}) {
    final a = account(id);
    a
      ..name = name.trim()
      ..icon = ms(iconName)
      ..hue = hue
      ..dueDay = a.group == AccountGroup.credit ? dueDay : null
      ..savings = savings && a.group != AccountGroup.credit;
    _write();
    notifyListeners();
  }

  /// Only empty accounts, and one must stay in use.
  String? archiveProblem(String id) {
    final a = account(id);
    if (a.balance.abs() >= 0.005) {
      return 'It still has ${money(a.balance)}. Move it to another account or fix the balance to 0 first.';
    }
    if (moneyAccounts.length <= 1) return 'Keep at least one account in use.';
    return null;
  }

  void archiveAccount(String id) {
    if (archiveProblem(id) != null) return;
    account(id).archived = true;
    _write();
    notifyListeners();
  }

  /// Only accounts no entry uses, and one must stay in use.
  String? deleteProblem(String id) {
    final n = entries.where((e) => e.accountId == id || e.toAccountId == id).length;
    if (n > 0) return '${n == 1 ? '1 entry uses' : '$n entries use'} it, so it can only be archived.';
    if (detections.any((d) => d.accountId == id)) return 'A payment waiting in Review uses it. Add or ignore that first.';
    final a = account(id);
    if (!a.archived && !a.isLoan && moneyAccounts.length <= 1) return 'Keep at least one account in use.';
    return null;
  }

  void deleteAccount(String id) {
    if (deleteProblem(id) != null) return;
    accounts.removeWhere((a) => a.id == id);
    _write(removedAccounts: [id]);
    notifyListeners();
  }

  void unarchiveAccount(String id) {
    account(id).archived = false;
    _write();
    notifyListeners();
  }

  static String loanLine(Account loan) {
    final who = loan.balance > 0 ? 'Owes you' : 'You owe';
    String day(DateTime d) => DateFormat(d.year == DateTime.now().year ? 'd MMM' : 'd MMM yyyy').format(d);
    if (loan.dueDate != null) return '$who · due ${day(loan.dueDate!)}';
    if (loan.note.isNotEmpty) return '$who · ${loan.note}';
    if (loan.lastPaid != null) return '$who · last paid ${day(loan.lastPaid!)}';
    if (loan.since != null) return '$who · since ${day(loan.since!)}';
    return who;
  }

  void addLoan({required String person, required double amount, required bool lent, required String accountId, DateTime? date, DateTime? dueDate}) {
    final loan =
        Account(
            id: _next('loan'),
            name: person,
            subtitle: '',
            icon: ms('person'),
            hue: lent ? Hue.green : Hue.pink,
            group: AccountGroup.loans,
            balance: lent ? amount : -amount,
            isLoan: true,
          )
          ..since = date ?? DateTime.now()
          ..dueDate = dueDate;
    loan.subtitle = loanLine(loan);
    accounts.add(loan);
    account(accountId).balance += lent ? -amount : amount;
    loanPeople
      ..removeWhere((n) => n.toLowerCase() == person.toLowerCase())
      ..insert(0, person);
    if (loanPeople.length > 50) loanPeople.removeRange(50, loanPeople.length);
    _save();
    _write();
    notifyListeners();
  }

  /// [due] null clears it.
  void setLoanDue(String loanId, DateTime? due) {
    final loan = account(loanId);
    loan.dueDate = due;
    loan.subtitle = loanLine(loan);
    _write();
    notifyListeners();
  }

  /// Removed once nothing is left.
  void repayLoan(String loanId, double amount, {String accountId = 'cash', DateTime? date}) {
    final loan = account(loanId);
    final paid = amount.clamp(0, loan.balance.abs()).toDouble();
    if (paid <= 0) return;
    final owedToYou = loan.balance > 0;
    account(accountId).balance += owedToYou ? paid : -paid;
    loan.balance += owedToYou ? -paid : paid;
    loan.lastPaid = date ?? DateTime.now();
    loan.subtitle = loanLine(loan);
    final done = loan.balance.abs() < 0.005;
    // A split's expense points at the loan, so a settled one is kept out of sight instead.
    final used = entries.any((e) => e.accountId == loan.id || e.toAccountId == loan.id);
    if (done && used) loan.archived = true;
    if (done && !used) accounts.remove(loan);
    _write(removedAccounts: [if (done && !used) loan.id]);
    notifyListeners();
  }

  /// A person's open loan one way round, made if there isn't one: [toYou] when they owe you.
  Account _loanWith(String person, {required bool toYou}) {
    final name = person.trim();
    final open = accounts
        .where((a) => a.isLoan && !a.archived && a.name.toLowerCase() == name.toLowerCase() && (toYou ? a.balance > 0 : a.balance < 0))
        .firstOrNull;
    if (open != null) return open;
    final loan = Account(
      id: _next('loan'),
      name: name,
      subtitle: '',
      icon: ms('person'),
      hue: toYou ? Hue.green : Hue.pink,
      group: AccountGroup.loans,
      balance: 0,
      isLoan: true,
    )..since = now;
    accounts.add(loan);
    loanPeople
      ..removeWhere((n) => n.toLowerCase() == name.toLowerCase())
      ..insert(0, name);
    if (loanPeople.length > 50) loanPeople.removeRange(50, loanPeople.length);
    return loan;
  }

  /// Records a split bill and returns how to undo it.
  ///
  /// You paid ([payer] null): only [myShare] is your expense, from [accountId]; each of [others] owes you their
  /// share, which also leaves [accountId]. Splitting an [entry] or a Review [detection] reuses that payment instead
  /// of adding another. Someone else paid: your share is an expense you owe them, and no account moves until you
  /// pay them back.
  VoidCallback saveSplit({
    required double myShare,
    required Map<String, double> others,
    required String accountId,
    String? payer,
    String title = '',
    String? categoryId,
    DateTime? date,
    Entry? entry,
    Detection? detection,
  }) {
    final undo = <VoidCallback>[];
    if (payer != null) {
      final loan = _loanWith(payer, toYou: false);
      final made = loan.balance == 0;
      final ids = addEntry(kind: EntryKind.expense, amount: myShare, accountId: loan.id, categoryId: categoryId, title: title, date: date);
      final oldNote = loan.note;
      loan.note = _splitNote(oldNote, title);
      loan.subtitle = loanLine(loan);
      undo.add(() {
        undoAdd(ids);
        loan.note = oldNote;
        if (made && loan.balance.abs() < 0.005) {
          accounts.remove(loan);
          _write(removedAccounts: [loan.id]);
        } else {
          loan.subtitle = loanLine(loan);
        }
      });
    } else {
      if (entry != null) {
        final old = entry;
        if (myShare > 0) {
          updateEntry(
            old.id,
            kind: old.kind,
            amount: myShare,
            accountId: old.accountId,
            categoryId: old.categoryId,
            splits: old.splits,
            note: old.note,
            date: old.date,
            title: old.title,
          );
          undo.add(
            () => updateEntry(
              old.id,
              kind: old.kind,
              amount: old.amount,
              accountId: old.accountId,
              categoryId: old.categoryId,
              splits: old.splits,
              note: old.note,
              date: old.date,
              title: old.title,
            ),
          );
        } else {
          deleteEntry(old.id);
          undo.add(
            () => addEntry(
              kind: old.kind,
              amount: old.amount,
              accountId: old.accountId,
              categoryId: old.categoryId,
              title: old.title,
              note: old.note,
              date: old.date,
              auto: old.auto,
            ),
          );
        }
      } else if (detection != null) {
        final ids = myShare > 0 ? acceptDetection(detection, amount: myShare, categoryId: categoryId, accountId: accountId, title: title) : const <String>[];
        if (myShare <= 0) ignoreDetection(detection);
        undo.add(() => undoAccept(detection, ids));
      } else if (myShare > 0) {
        final ids = addEntry(kind: EntryKind.expense, amount: myShare, accountId: accountId, categoryId: categoryId, title: title, date: date);
        undo.add(() => undoAdd(ids));
      }
      for (final o in others.entries) {
        if (o.value <= 0) continue;
        final loan = _loanWith(o.key, toYou: true);
        final made = loan.balance == 0;
        final oldNote = loan.note;
        loan.balance += o.value;
        account(accountId).balance -= o.value;
        loan.note = _splitNote(oldNote, title.isEmpty ? (entry?.title ?? detection?.merchant ?? '') : title);
        loan.subtitle = loanLine(loan);
        undo.add(() {
          loan.note = oldNote;
          loan.balance -= o.value;
          account(accountId).balance += o.value;
          if (made && loan.balance.abs() < 0.005) {
            accounts.remove(loan);
            _write(removedAccounts: [loan.id]);
          } else {
            loan.subtitle = loanLine(loan);
          }
        });
      }
    }
    _save();
    _write();
    notifyListeners();
    return () {
      for (final u in undo.reversed) {
        u();
      }
      _write();
      notifyListeners();
    };
  }

  /// "Dinner split", or the splits a loan came from, newest first, at most two named.
  static String _splitNote(String old, String title) {
    final name = title.trim().isEmpty ? 'Split' : '${title.trim()} split';
    if (old.isEmpty) return name;
    final parts = old.split(', ').where((p) => !p.startsWith('+')).toList();
    final more = old.split(', ').where((p) => p.startsWith('+')).map((p) => int.tryParse(p.substring(1).split(' ').first) ?? 0).fold(0, (t, n) => t + n);
    final all = [name, ...parts];
    if (all.length <= 2) return all.join(', ');
    return '${all.take(2).join(', ')}, +${all.length - 2 + more} more';
  }

  /// A Review payment that is someone settling up, or you paying someone back: moves the loan, not income or spending.
  void settleWithDetection(Detection d, String loanId) {
    repayLoan(loanId, d.amount, accountId: d.accountId, date: d.at);
    detections.remove(d);
    _queue(() async => db?.save(deleteDetections: [d.id]));
    notifyListeners();
  }

  /// [title] and [amount] replace what the message said.
  /// With [splits], the payment is divided between those categories (they must add up to the amount).
  List<String> acceptDetection(
    Detection d, {
    String? categoryId,
    String? accountId,
    bool? isIncome,
    double fee = 0,
    String? title,
    double? amount,
    List<CategoryShare> splits = const [],
  }) {
    final ids = addEntry(
      kind: (isIncome ?? d.isIncome) ? EntryKind.income : EntryKind.expense,
      splits: splits,
      amount: amount ?? d.amount,
      accountId: accountId ?? d.accountId,
      categoryId: categoryId ?? d.suggestedCategoryId,
      title: (title ?? '').trim().isEmpty ? d.merchant : title!.trim(),
      date: d.at,
      auto: true,
      fee: fee,
    );
    detections.remove(d);
    _queue(() async => db?.save(deleteDetections: [d.id]));
    notifyListeners();
    return ids;
  }

  List<String> acceptTransfer(Detection d, {required String fromId, required String toId, double fee = 0, double? amount}) {
    final ids = addEntry(kind: EntryKind.transfer, amount: amount ?? d.amount, accountId: fromId, toAccountId: toId, date: d.at, auto: true, fee: fee);
    detections.remove(d);
    _queue(() async => db?.save(deleteDetections: [d.id]));
    notifyListeners();
    return ids;
  }

  /// The payment goes back to Review.
  void undoAccept(Detection d, List<String> ids) {
    undoAdd(ids);
    if (detections.any((x) => x.id == d.id)) return;
    detections
      ..add(d)
      ..sort((a, b) => b.at.compareTo(a.at));
    _queue(() async => db?.save(detections: [d]));
    notifyListeners();
  }

  int importNotices(List<Map<String, Object?>> raw) {
    final added = <Detection>[];
    for (final n in raw) {
      final id = n['id'] as String;
      if (detections.any((d) => d.id == id) || added.any((d) => d.id == id)) continue;
      if (mutedApps.contains(n['app'])) continue;
      final d = readCaptured(
        id,
        (n['app'] as String?) ?? 'Notification',
        (n['title'] as String?) ?? '',
        (n['text'] as String?) ?? '',
        DateTime.fromMillisecondsSinceEpoch(n['time'] as int),
      );
      if (d != null) added.add(d);
    }
    if (added.isEmpty) return 0;
    detections
      ..addAll(added)
      ..sort((a, b) => b.at.compareTo(a.at));
    _queue(() async => db?.save(detections: added));
    notifyListeners();
    return added.length;
  }

  /// What Review would get from a captured message: a template's reading first, then the usual one. Null when ignored.
  Detection? readCaptured(String id, String app, String title, String text, DateTime at) {
    if (_ignoredByRule(app, title, text)) return null;
    final d = _fromTemplate(id, app, title, text, at) ?? _usualReading(id, app, title, text, at);
    return d == null ? null : _applyRules(d, fromTemplate: d.reason?.startsWith('From your template') ?? false);
  }

  Detection? _usualReading(String id, String app, String title, String text, DateTime at) {
    final notice = readNotice(title, text);
    if (notice == null) return null;
    final learned = notice.party != null && entries.any((e) => e.title.toLowerCase() == notice.party!.toLowerCase() && e.categoryId != null);
    final cat = suggestCategoryForBill(notice.party, [text], income: notice.isIncome);
    return Detection(
      id: id,
      merchant: notice.party ?? (notice.isIncome ? 'Money received' : 'Payment'),
      amount: notice.amount,
      isIncome: notice.isIncome,
      source: app,
      accountId: linkedAccount('$title\n$text') ?? _likelyAccount(),
      at: at,
      text: text,
      suggestedCategoryId: cat,
      reason: cat == null ? null : (learned ? 'You chose this for this shop before' : 'From the words in the message'),
    );
  }

  bool _ignoredByRule(String app, String title, String text) => rules.any((r) => r.ignores(app: app, title: title, text: text));

  /// Apps seen in Review, for picking a sender to ignore.
  List<String> capturedApps() => {for (final d in detections) d.source}.where((s) => s.isNotEmpty).toList()..sort();

  /// The first matching rule renames the shop and, unless a template chose one, sets the category.
  Detection _applyRules(Detection d, {required bool fromTemplate}) {
    if (d.toAccountId != null) return d;
    final r = rules.where((r) => !r.ignore && r.matches(d.merchant, d.text)).firstOrNull;
    if (r == null) return d;
    final name = (r.rename ?? '').trim();
    // Several categories: Review offers the ones that fit this direction.
    final offered = [
      for (final id in r.categoryIds)
        if (category(id) != null && !category(id)!.archived && category(id)!.isIncome == d.isIncome) id,
    ];
    final many = offered.length > 1 && !(fromTemplate && d.suggestedCategoryId != null) ? offered : const <String>[];
    final cat = category(offered.isNotEmpty ? offered.first : r.categoryId);
    final useCat = cat != null && !cat.archived && cat.isIncome == d.isIncome && !(fromTemplate && d.suggestedCategoryId != null);
    return Detection(
      id: d.id,
      merchant: name.isEmpty ? d.merchant : name,
      amount: d.amount,
      isIncome: d.isIncome,
      source: d.source,
      accountId: d.accountId,
      at: d.at,
      text: d.text,
      suggestedCategoryId: useCat ? cat.id : d.suggestedCategoryId,
      suggestedCategoryIds: many,
      reason: useCat ? 'From your rule for "${r.contains}"' : d.reason,
    );
  }

  /// The first template that reads [text].
  MessageTemplate? templateFor(String title, String text) =>
      templates.where((t) => t.match(text) != null || (title.isNotEmpty && t.match('$title\n$text') != null)).firstOrNull;

  String _likelyAccount() => moneyAccounts.where((a) => a.group == AccountGroup.bank).firstOrNull?.id ?? defaultAccountId();

  void ignoreDetection(Detection d) {
    detections.remove(d);
    _queue(() async => db?.save(deleteDetections: [d.id]));
    notifyListeners();
  }

  void _seed() {
    currencyCode = 'LKR';
    accounts.addAll([
      Account(
        id: 'main',
        name: 'Main bank',
        subtitle: 'Auto-capture on · ••4821',
        icon: ms('account_balance'),
        hue: Hue.blue,
        group: AccountGroup.bank,
        balance: 184500,
      ),
      Account(id: 'savings', name: 'Savings', subtitle: 'Savings account', icon: ms('savings'), hue: Hue.teal, group: AccountGroup.bank, balance: 62340.5)
        ..savings = true,
      Account(id: 'cash', name: 'Cash', subtitle: 'In your pocket', icon: ms('payments'), hue: Hue.gray, group: AccountGroup.cash, balance: 8200),
      Account(
        id: 'wallet',
        name: 'Mobile wallet',
        subtitle: 'Auto-capture on',
        icon: ms('contactless'),
        hue: Hue.orange,
        group: AccountGroup.cash,
        balance: 3150,
      ),
      Account(
        id: 'card',
        name: 'Credit card',
        subtitle: 'Credit card',
        dueDay: 15,
        icon: ms('credit_card'),
        hue: Hue.purple,
        group: AccountGroup.credit,
        balance: -23450,
      ),
      Account(
        id: 'ravi',
        name: 'Ravi',
        subtitle: 'Owes you · due 20 Dec',
        icon: ms('person'),
        hue: Hue.green,
        group: AccountGroup.loans,
        balance: 5000,
        isLoan: true,
      ),
      Account(
        id: 'kasun',
        name: 'Kasun',
        subtitle: 'You owe · due 5 Jan',
        icon: ms('person'),
        hue: Hue.pink,
        group: AccountGroup.loans,
        balance: -10000,
        isLoan: true,
      ),
    ]);

    final today = DateTime(now.year, now.month, now.day);
    Entry e(EntryKind k, double amt, DateTime date, String acct, String cat, String title, {bool auto = false}) =>
        Entry(id: _next('e'), kind: k, amount: amt, date: date, accountId: acct, categoryId: cat, title: title, auto: auto);

    entries.addAll([
      e(EntryKind.expense, 4860, today.add(const Duration(hours: 10, minutes: 31)), 'main', 'groceries', 'Supermarket', auto: true),
      e(EntryKind.expense, 1250, today.add(const Duration(hours: 13, minutes: 5)), 'cash', 'food', 'Lunch'),
      e(EntryKind.expense, 780, today.add(const Duration(hours: 8, minutes: 40)), 'wallet', 'transport', 'Ride'),
      e(EntryKind.income, 185000, today.subtract(const Duration(hours: 15)), 'main', 'salary', 'Monthly salary'),
      e(EntryKind.expense, 6420, today.subtract(const Duration(hours: 14)), 'main', 'bills_power', 'Electricity bill'),
    ]);

    final last = DateTime(today.year, today.month - 1, 12);
    for (final (cat, amt) in [
      ('groceries', 21580.0),
      ('food', 14200.0),
      ('bills_power', 6420.0),
      ('bills_water', 1830.0),
      ('bills_net', 4400.0),
      ('transport', 9340.0),
      ('shopping', 5900.0),
      ('other', 3750.0),
    ]) {
      entries.add(e(EntryKind.expense, amt, last, 'main', cat, category(cat)!.name));
    }
    entries.add(e(EntryKind.income, 185000, DateTime(last.year, last.month, 1, 9), 'main', 'salary', 'Monthly salary'));

    const history = [(185000.0, 71000.0), (192000.0, 64000.0), (185000.0, 78000.0), (200000.0, 69000.0), (185000.0, 76610.0)];
    for (var i = 0; i < history.length; i++) {
      final m = DateTime(today.year, today.month - 6 + i, 10);
      entries.add(e(EntryKind.income, history[i].$1, DateTime(m.year, m.month, 1, 9), 'main', 'salary', 'Monthly salary'));
      entries.add(e(EntryKind.expense, history[i].$2, m, 'main', 'other', 'Spending'));
    }

    detections.addAll([
      Detection(
        id: 'd1',
        merchant: 'PHARMACY PLUS',
        amount: 2350,
        isIncome: false,
        source: 'Bank SMS · Main bank',
        accountId: 'main',
        at: today.add(const Duration(hours: 10, minutes: 42)),
        suggestedCategoryId: 'health',
        reason: 'You chose this for this shop before',
      ),
      Detection(
        id: 'd2',
        merchant: 'Incoming transfer',
        amount: 15000,
        isIncome: true,
        source: 'Bank SMS · Main bank',
        accountId: 'main',
        at: today.add(const Duration(hours: 9, minutes: 15)),
      ),
      Detection(
        id: 'd3',
        merchant: 'FUEL STATION 21',
        amount: 1200,
        isIncome: false,
        source: 'Card app · Credit card',
        accountId: 'card',
        at: today.subtract(const Duration(hours: 6)),
        suggestedCategoryId: 'transport',
        reason: 'From the words in the message',
      ),
    ]);
  }
}
