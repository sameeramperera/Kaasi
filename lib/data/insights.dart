import 'dart:math' as math;

import 'kaasi_store.dart';
import 'models.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

double _median(List<double> xs) {
  final s = [...xs]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// Money expected on a day: + in, − out.
class MoneyEvent {
  const MoneyEvent(this.day, this.label, this.amount);
  final DateTime day;
  final String label;
  final double amount;
}

/// Income that came in at least twice in the last 4 months, on about the same day.
class RecurringIncome {
  const RecurringIncome(this.label, this.amount, this.dayOfMonth);
  final String label;
  final double amount;
  final int dayOfMonth;

  DateTime nextAfter(DateTime today) => _nextOnDay(dayOfMonth, today);
}

/// The next [day] of a month after [today], moved back in short months.
DateTime _nextOnDay(int day, DateTime today) {
  DateTime on(int y, int m) => DateTime(y, m, math.min(day, DateTime(y, m + 1, 0).day));
  final here = on(today.year, today.month);
  return here.isAfter(_day(today)) ? here : on(today.year, today.month + 1);
}

List<RecurringIncome> recurringIncome(KaasiStore s, DateTime today) {
  final from = DateTime(today.year, today.month - 4, today.day);
  final groups = <String, List<Entry>>{};
  for (final e in s.entries) {
    if (e.kind != EntryKind.income || e.date.isBefore(from) || e.date.isAfter(today)) continue;
    final key = e.categoryId == 'salary' ? 'salary' : e.title.trim().toLowerCase();
    if (key.isEmpty) continue;
    groups.putIfAbsent(key, () => []).add(e);
  }
  final out = <RecurringIncome>[];
  for (final g in groups.values) {
    final months = {for (final e in g) e.date.year * 12 + e.date.month};
    if (months.length < 2) continue;
    final days = [for (final e in g) e.date.day.toDouble()];
    // Paid on scattered days: not something to count on.
    if (days.reduce(math.max) - days.reduce(math.min) > 10) continue;
    final perMonth = <int, double>{};
    for (final e in g) {
      final k = e.date.year * 12 + e.date.month;
      perMonth[k] = (perMonth[k] ?? 0) + e.amount;
    }
    out.add(RecurringIncome(g.first.title.isEmpty ? 'Income' : g.first.title, _median(perMonth.values.toList()), _median(days).round()));
  }
  return out..sort((a, b) => b.amount.compareTo(a.amount));
}

/// Unpaid subscriptions, credit card dues and loans you owe, due from today until the day before [to].
List<MoneyEvent> billsDue(KaasiStore s, DateTime today, DateTime to) {
  final from = _day(today), last = _day(to).subtract(const Duration(days: 1));
  final out = <MoneyEvent>[];
  for (final x in s.subscriptions) {
    for (final d in x.paymentsBetween(from, last)) {
      if (!s.subscriptionPaid(x, d) && !s.subscriptionSkipped(x, d)) out.add(MoneyEvent(d, x.name, -x.price));
    }
  }
  for (final a in s.accounts) {
    if (a.archived || a.balance >= 0) continue;
    // A card's whole balance falls due on its due day.
    if (a.group == AccountGroup.credit && a.dueDay != null) {
      final due = _nextOnDay(a.dueDay!, from.subtract(const Duration(days: 1)));
      if (!due.isAfter(last)) out.add(MoneyEvent(due, '${a.name} due', a.balance));
    } else if (a.isLoan && a.dueDate != null) {
      final d = a.dueDate!.isBefore(from) ? from : _day(a.dueDate!);
      if (!d.isAfter(last)) out.add(MoneyEvent(d, 'Pay back ${a.name}', a.balance));
    }
  }
  return out..sort((a, b) => a.day.compareTo(b.day));
}

/// Main categories Spendable treats as must-pay by default.
const defaultEssentials = {'groceries', 'bills', 'rent', 'health', 'transport'};

class Spendable {
  const Spendable({
    required this.cash,
    required this.bills,
    required this.essentials,
    required this.savings,
    required this.buffer,
    required this.until,
    required this.days,
    required this.toPayday,
    required this.essentialsPending,
    required this.savedThisMonth,
  });
  final double cash;
  final List<MoneyEvent> bills;
  final double essentials;
  final double savings;
  final double buffer;
  final DateTime until;
  final int days;

  /// False when it runs to the end of the month.
  final bool toPayday;

  /// Under 3 weeks of entries: too little to estimate essentials, so they're left at 0.
  final bool essentialsPending;

  /// Net money into savings accounts since the 1st.
  final double savedThisMonth;

  double get billTotal => -bills.fold<double>(0, (t, e) => t + e.amount);
  double get amount => math.max(0, cash - billTotal - essentials - savings - buffer);
  double get perDay => amount / days;

  /// Money short of covering everything, or 0.
  double get short => math.max(0, billTotal + essentials + savings + buffer - cash);
}

/// The payday Spendable runs to: the set day, the next regular income, or null for the end of the month.
DateTime? nextPayday(KaasiStore s, DateTime today) {
  if (s.payday > 0) return _nextOnDay(s.payday, today);
  if (s.payday < 0) return null;
  return foundPayday(s, today);
}

/// The next day regular income is expected, whatever the payday setting says.
DateTime? foundPayday(KaasiStore s, DateTime today) {
  final income = recurringIncome(s, today);
  if (income.isEmpty) return null;
  return income.map((r) => r.nextAfter(today)).reduce((a, b) => a.isBefore(b) ? a : b);
}

Spendable spendable(KaasiStore s, DateTime today) {
  final payday = nextPayday(s, today);
  final until = payday ?? DateTime(today.year, today.month + 1);
  final days = math.max(1, until.difference(_day(today)).inDays);
  final everyday = s.moneyAccounts.where((a) => a.group != AccountGroup.credit && !a.savings);
  final saving = {for (final a in s.moneyAccounts.where((a) => a.savings)) a.id};
  // Subscriptions are bills, so they don't count again as essentials.
  final subNames = {for (final x in s.subscriptions) x.name.toLowerCase()};
  final pending = !_hasWeeks(s, today, 3);
  final perDay = _dailySpend(s, today, (e) => s.essentialCategories.contains(s.mainCategory(e.categoryId)?.id) && !subNames.contains(e.title.toLowerCase()));
  // Saved means moved into savings, less anything taken out of them.
  final monthStart = DateTime(today.year, today.month);
  var saved = 0.0;
  for (final e in s.entries) {
    if (e.date.isBefore(monthStart) || e.date.isAfter(today)) continue;
    final from = saving.contains(e.accountId), to = saving.contains(e.toAccountId) || e.toGoalId != null;
    saved += switch (e.kind) {
      EntryKind.income when from => e.amount,
      EntryKind.expense when from => -e.amount,
      EntryKind.transfer when to && !from => e.amount,
      EntryKind.transfer when from && !to => -e.amount,
      _ => 0,
    };
  }
  return Spendable(
    cash: everyday.fold<double>(0, (t, a) => t + a.balance),
    essentialsPending: pending,
    savedThisMonth: saved,
    bills: billsDue(s, today, until),
    essentials: pending ? 0 : perDay * days,
    savings: math.max(0.0, s.savingsGoal - math.max(0.0, saved)),
    buffer: s.safetyBuffer,
    until: until,
    days: days,
    toPayday: payday != null,
  );
}

/// True once the first entry is at least [weeks] weeks old.
bool _hasWeeks(KaasiStore s, DateTime today, int weeks) {
  final first = s.entries.fold<DateTime?>(null, (m, e) => m == null || e.date.isBefore(m) ? e.date : m);
  return first != null && _day(today).difference(_day(first)).inDays >= weeks * 7;
}

/// Spending a day over the last 90 days (or since the first entry, at least 14 days) on entries [only] picks.
double _dailySpend(KaasiStore s, DateTime today, bool Function(Entry) only) {
  final from = _day(today).subtract(const Duration(days: 90));
  DateTime? first;
  var total = 0.0;
  for (final e in s.entries) {
    if (e.kind != EntryKind.expense || e.date.isAfter(today)) continue;
    if (first == null || e.date.isBefore(first)) first = e.date;
    if (!e.date.isBefore(from) && only(e)) total += e.amount;
  }
  if (first == null) return 0;
  final start = first.isAfter(from) ? _day(first) : from;
  return total / math.max(14, _day(today).difference(start).inDays + 1);
}

enum SpenderType {
  saver('Saver'),
  routine('Routine spender'),
  bigSpender('Occasional big spender'),
  smallSpender('Frequent small spender'),
  essentials('Essentials first'),
  balanced('Balanced spender');

  const SpenderType(this.label);
  final String label;
}

class Fingerprint {
  const Fingerprint({
    required this.count,
    required this.type,
    required this.why,
    required this.smallBelow,
    required this.largeAbove,
    required this.mix,
    required this.average,
    required this.typical,
    required this.recurring,
    required this.payment,
    required this.paymentShare,
    required this.places,
    required this.notes,
  });

  final int count;
  final SpenderType type;
  final String why;

  /// Small purchases are under this, large ones over [largeAbove].
  final double smallBelow, largeAbove;

  /// Share of purchases that are small, medium and large.
  final (double, double, double) mix;
  final double average, typical;

  /// Share of spending on subscriptions and the Recurring category.
  final double recurring;

  /// The account type paid from most, by amount.
  final AccountGroup? payment;
  final double paymentShare;

  /// Name, visits, total; most visited first.
  final List<(String, int, double)> places;

  /// At most two true, notable sentences.
  final List<String> notes;
}

/// Two significant figures, so thresholds read as plain amounts.
double _nice(double v) {
  if (v <= 0) return 0;
  final p = math.pow(10, (math.log(v) / math.ln10).floor() - 1).toDouble();
  return (v / p).round() * p;
}

/// Null when there are fewer than 5 purchases in the last [days] days.
Fingerprint? spendingFingerprint(KaasiStore s, DateTime today, {int days = 30, required String Function(double) money}) {
  final end = _day(today).add(const Duration(days: 1));
  final from = end.subtract(Duration(days: days));
  bool within(Entry e, DateTime a, DateTime b) => !e.date.isBefore(a) && e.date.isBefore(b);
  final buys = [
    for (final e in s.entries)
      if (e.kind == EntryKind.expense && within(e, from, end)) e,
  ];
  if (buys.length < 5) return null;
  final total = buys.fold<double>(0, (t, e) => t + e.amount);
  final amounts = [for (final e in buys) e.amount];

  // Sizes against the person's own usual month, so they work in any currency.
  final last90 = s.entries.where((e) => e.kind == EntryKind.expense && within(e, end.subtract(const Duration(days: 90)), end)).fold<double>(0, (t, e) => t + e.amount);
  final monthly = math.max(total / days * 30, last90 / 3);
  final small = _nice(monthly * 0.01), large = _nice(monthly * 0.10);
  final nSmall = amounts.where((a) => a < small).length, nLarge = amounts.where((a) => a > large).length;
  final mix = (nSmall / buys.length, (buys.length - nSmall - nLarge) / buys.length, nLarge / buys.length);
  final largeTotal = amounts.where((a) => a > large).fold<double>(0, (t, a) => t + a);

  final subNames = {for (final x in s.subscriptions) x.name.toLowerCase()};
  double share(bool Function(Entry) f) => buys.where(f).fold<double>(0, (t, e) => t + e.amount) / total;
  final recurring = share((e) => subNames.contains(e.title.toLowerCase()) || s.mainCategory(e.categoryId)?.id == 'recurring');
  final essential = share((e) => s.essentialCategories.contains(s.mainCategory(e.categoryId)?.id));

  final byGroup = <AccountGroup, double>{};
  for (final e in buys) {
    final g = s.accounts.where((a) => a.id == e.accountId).firstOrNull?.group;
    if (g != null) byGroup[g] = (byGroup[g] ?? 0) + e.amount;
  }
  final top = byGroup.entries.fold<MapEntry<AccountGroup, double>?>(null, (m, e) => m == null || e.value > m.value ? e : m);

  final placeMap = <String, (String, int, double)>{};
  for (final e in buys) {
    final key = e.title.trim().toLowerCase();
    if (key.isEmpty) continue;
    final m = placeMap[key];
    placeMap[key] = (m?.$1 ?? e.title.trim(), (m?.$2 ?? 0) + 1, (m?.$3 ?? 0) + e.amount);
  }
  final places = (placeMap.values.where((p) => p.$2 >= 2).toList()..sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : b.$3.compareTo(a.$3))).take(3).toList();

  // Kept a fifth or more of income in each of the last 3 whole months.
  bool saver() {
    for (var i = 1; i <= 3; i++) {
      final a = DateTime(today.year, today.month - i), b = DateTime(today.year, today.month - i + 1);
      double sum(EntryKind k) => s.entries.where((e) => e.kind == k && within(e, a, b)).fold(0, (t, e) => t + e.amount);
      final inc = sum(EntryKind.income);
      if (inc <= 0 || (inc - sum(EntryKind.expense)) / inc < 0.2) return false;
    }
    return true;
  }

  String pct(double v) => '${(v * 100).round()}%';
  final (type, why) = saver()
      ? (SpenderType.saver, 'You kept at least a fifth of your income in each of the last 3 months.')
      : recurring >= 0.4
      ? (SpenderType.routine, '${pct(recurring)} of your spending goes to regular bills and subscriptions.')
      : nLarge > 0 && largeTotal / total > 0.5
      ? (SpenderType.bigSpender, '$nLarge large ${nLarge == 1 ? 'purchase' : 'purchases'} made up ${pct(largeTotal / total)} of your spending.')
      : mix.$1 > 0.6
      ? (SpenderType.smallSpender, '${pct(mix.$1)} of your purchases were under ${money(small)}.')
      : essential > 0.6
      ? (SpenderType.essentials, '${pct(essential)} of your spending went on essentials.')
      : (SpenderType.balanced, 'Your spending is spread across several categories.');

  // Each note only when it's true and worth saying.
  final notes = <String>[];
  final byCat = <String, double>{}, before = <String, double>{};
  final prevFrom = from.subtract(Duration(days: days));
  for (final e in s.entries) {
    if (e.kind != EntryKind.expense) continue;
    final id = s.mainCategory(e.categoryId)?.id;
    if (id == null) continue;
    if (within(e, from, end)) byCat[id] = (byCat[id] ?? 0) + e.amount;
    if (within(e, prevFrom, from)) before[id] = (before[id] ?? 0) + e.amount;
  }
  final rises = [
    for (final c in byCat.entries)
      if ((before[c.key] ?? 0) > 0 && c.value >= before[c.key]! * 1.2 && c.value - before[c.key]! >= monthly * 0.05) (c.key, c.value / before[c.key]! - 1),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  if (rises.isNotEmpty) notes.add('${s.category(rises.first.$1)?.name ?? 'One category'} is up ${pct(rises.first.$2)} on the $days days before.');
  if (nSmall >= 5) notes.add('Small purchases added up to ${money(amounts.where((a) => a < small).fold<double>(0, (t, a) => t + a))}.');
  final top3 = (byCat.values.toList()..sort((a, b) => b.compareTo(a))).take(3).fold<double>(0, (t, v) => t + v);
  if (byCat.length > 3 && top3 / total >= 0.7) notes.add('Your top 3 categories took ${pct(top3 / total)} of your spending.');

  return Fingerprint(
    count: buys.length,
    type: type,
    why: why,
    smallBelow: small,
    largeAbove: large,
    mix: mix,
    average: total / buys.length,
    typical: _median(amounts),
    recurring: recurring,
    payment: top?.key,
    paymentShare: top == null ? 0 : top.value / total,
    places: places,
    notes: notes.take(2).toList(),
  );
}
