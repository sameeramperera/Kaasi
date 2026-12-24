import 'package:flutter/foundation.dart' show immutable;

import '../theme/kaasi_theme.dart';

enum BillingCycle {
  weekly('Weekly', 'week', 0, 7),
  monthly('Monthly', 'month', 1, 0),
  quarterly('Every 3 months', '3 months', 3, 0),
  halfYearly('Every 6 months', '6 months', 6, 0),
  yearly('Yearly', 'year', 12, 0);

  const BillingCycle(this.label, this.per, this.months, this.days);
  final String label;

  /// For "Rs 942 / month".
  final String per;
  final int months;
  final int days;

  /// How many times it is paid in an average month.
  double get perMonth => days > 0 ? 365.25 / 12 / days : 1 / months;
}

/// When to be reminded, in days before a renewal.
const remindChoices = {0: 'On the day', 1: '1 day before', 3: '3 days before', 7: '1 week before'};

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// The key a payment is saved under in [Subscription.paid].
String payKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// [n] cycles after [from]; month ends stay at month ends (31 Jan, 28 Feb, 31 Mar).
DateTime addCycles(DateTime from, BillingCycle c, int n) {
  if (c.days > 0) return DateTime(from.year, from.month, from.day + c.days * n);
  final m = from.month - 1 + c.months * n;
  final y = from.year + m ~/ 12, month = m % 12 + 1;
  final last = DateTime(y, month + 1, 0).day;
  return DateTime(y, month, from.day > last ? last : from.day);
}

/// A service paid again and again.
@immutable
class Subscription {
  const Subscription({
    required this.id,
    required this.name,
    required this.icon,
    required this.hue,
    required this.price,
    required this.cycle,
    required this.start,
    this.end,
    this.trialEnd,
    this.categoryId,
    this.accountId,
    this.note = '',
    this.remind = false,
    this.remindDays = 1,
    this.service,
    this.paid = const {},
    this.skipped = const {},
    this.recurring = false,
  });

  final String id;
  final String name;

  /// A symbol name, `emoji:…` or `img:…`.
  final String icon;
  final Hue hue;
  final double price;
  final BillingCycle cycle;
  final DateTime start;

  /// The last day it is paid for; no renewals after it.
  final DateTime? end;

  /// Free until then; the first payment is on this day.
  final DateTime? trialEnd;
  final String? categoryId;

  /// Paid from.
  final String? accountId;
  final String note;
  final bool remind;
  final int remindDays;

  /// A [subCatalog] id; its logo and colour replace [icon] and [hue].
  final String? service;

  /// Payment day (yyyy-mm-dd) to the expense written for it.
  final Map<String, String> paid;

  /// Payment days ([payKey]) the person is not paying: no due date, reminder or spend for them.
  final Set<String> skipped;

  /// A regular obligation (rent, insurance, a bill) rather than a service you could cancel. Listed under Bills.
  final bool recurring;

  Subscription copyWith({Map<String, String>? paid, Set<String>? skipped}) => Subscription(
    id: id,
    name: name,
    icon: icon,
    hue: hue,
    price: price,
    cycle: cycle,
    start: start,
    end: end,
    trialEnd: trialEnd,
    categoryId: categoryId,
    accountId: accountId,
    note: note,
    remind: remind,
    remindDays: remindDays,
    service: service,
    paid: paid ?? this.paid,
    skipped: skipped ?? this.skipped,
    recurring: recurring,
  );

  DateTime get firstPayment => _day(trialEnd ?? start);

  double get monthlyCost => price * cycle.perMonth;

  bool isEnded(DateTime today) => end != null && _day(end!).isBefore(_day(today));

  /// Payment days from [from] up to and including [to].
  Iterable<DateTime> paymentsBetween(DateTime from, DateTime to) sync* {
    final a = _day(from), b = _day(to);
    final first = firstPayment;
    // Skip whole cycles quickly before [from].
    var n = 0;
    if (first.isBefore(a)) {
      final approxDays = cycle.days > 0 ? cycle.days : cycle.months * 28;
      n = (a.difference(first).inDays ~/ approxDays - 1).clamp(0, 1 << 30);
    }
    while (true) {
      final d = addCycles(first, cycle, n++);
      if (d.isAfter(b) || (end != null && d.isAfter(_day(end!)))) return;
      if (!d.isBefore(a)) yield d;
    }
  }

  /// Payments in [today]'s month.
  List<DateTime> paymentsInMonth(DateTime today) => paymentsBetween(DateTime(today.year, today.month), DateTime(today.year, today.month + 1, 0)).toList();

  /// The next payment on or after [today]; null once ended.
  DateTime? nextPayment(DateTime today) => paymentsBetween(today, DateTime(today.year + 2, today.month, today.day)).firstOrNull;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'hue': hue.name,
    'price': price,
    'cycle': cycle.name,
    'start': start.millisecondsSinceEpoch,
    if (end != null) 'end': end!.millisecondsSinceEpoch,
    if (trialEnd != null) 'trialEnd': trialEnd!.millisecondsSinceEpoch,
    if (categoryId != null) 'category': categoryId,
    if (accountId != null) 'account': accountId,
    if (note.isNotEmpty) 'note': note,
    'remind': remind,
    'remindDays': remindDays,
    if (service != null) 'service': service,
    if (paid.isNotEmpty) 'paid': paid,
    if (skipped.isNotEmpty) 'skipped': skipped.toList(),
    if (recurring) 'recurring': true,
  };

  static DateTime? _date(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;

  static Subscription? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String || j['price'] is! num || _date(j['start']) == null) return null;
    return Subscription(
      id: j['id'] as String,
      name: j['name'] as String,
      icon: j['icon'] as String? ?? 'subscriptions',
      hue: Hue.parse(j['hue']),
      price: (j['price'] as num).toDouble(),
      cycle: BillingCycle.values.firstWhere((c) => c.name == j['cycle'], orElse: () => BillingCycle.monthly),
      start: _date(j['start'])!,
      end: _date(j['end']),
      trialEnd: _date(j['trialEnd']),
      categoryId: j['category'] as String?,
      accountId: j['account'] as String?,
      note: j['note'] as String? ?? '',
      remind: j['remind'] == true,
      remindDays: remindChoices.containsKey(j['remindDays']) ? j['remindDays'] as int : 1,
      service: j['service'] as String?,
      paid: j['paid'] is Map
          ? {
              for (final e in (j['paid'] as Map).entries)
                if (e.key is String && e.value is String) e.key as String: e.value as String,
            }
          : const {},
      recurring: j['recurring'] == true,
      skipped: j['skipped'] is List
          ? {
              for (final k in j['skipped'] as List)
                if (k is String) k,
            }
          : const {},
    );
  }
}
