import 'package:flutter/foundation.dart' show immutable;
import 'package:kaasi/widgets/app_icon.dart';

import '../theme/kaasi_theme.dart';

export 'currency_list.dart';

enum EntryKind { expense, income, transfer, balanceFix }

enum AccountGroup { bank, cash, loans, credit }

extension AccountGroupLabel on AccountGroup {
  String get label => switch (this) {
    AccountGroup.bank => 'Bank',
    AccountGroup.cash => 'Cash & wallets',
    AccountGroup.loans => 'Loans',
    AccountGroup.credit => 'Credit',
  };
}

/// Things owned that are not money in an account.
enum AssetKind {
  property('Property', 'home', Hue.orange),
  vehicle('Vehicle', 'directions_car', Hue.blue),
  gold('Gold & jewellery', 'diamond', Hue.pink),
  investment('Investments', 'trending_up', Hue.green),
  other('Other', 'category', Hue.gray);

  const AssetKind(this.label, this._icon, this.hue);
  final String label;
  final String _icon;
  final Hue hue;

  String get icon => ms(_icon);

  AssetType get type => AssetType(id: name, label: label, icon: _icon, hue: hue, builtIn: true);
}

/// A kind of asset: one of [AssetKind] or one the user made.
@immutable
class AssetType {
  const AssetType({required this.id, required this.label, required this.icon, required this.hue, this.builtIn = false});

  static AssetType? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['label'] is! String) return null;
    return AssetType(id: j['id'] as String, label: j['label'] as String, icon: j['icon'] as String? ?? 'category', hue: Hue.parse(j['hue']));
  }

  final String id;
  final String label;

  /// A symbol name, `emoji:…` or `img:…`.
  final String icon;
  final Hue hue;
  final bool builtIn;

  Map<String, Object?> toJson() => {'id': id, 'label': label, 'icon': icon, 'hue': hue.name};
}

@immutable
class Asset {
  const Asset({required this.id, required this.name, required this.kind, required this.value, required this.updated});

  /// Null when the map is not an asset.
  static Asset? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String || j['value'] is! num) return null;
    return Asset(
      id: j['id'] as String,
      name: j['name'] as String,
      kind: j['kind'] as String? ?? AssetKind.other.name,
      value: (j['value'] as num).toDouble(),
      updated: DateTime.fromMillisecondsSinceEpoch((j['updated'] as num? ?? 0).toInt()),
    );
  }

  final String id;
  final String name;

  /// An [AssetType] id.
  final String kind;
  final double value;

  /// When the value was last set.
  final DateTime updated;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'kind': kind, 'value': value, 'updated': updated.millisecondsSinceEpoch};
}

/// Phone notifications, each at its own time.
enum ReminderKind {
  nudge('Evening nudge', 'If nothing was written that day', 20 * 60 + 30),
  balance('Balance check', 'Your balances, to compare with your bank', 9 * 60),
  loans('Loan due dates', 'On the day a loan is due', 9 * 60),
  review('Payments to review', 'Every 2 hours while found payments wait, not between 10 PM and 8 AM', 0, timed: false, onByDefault: true);

  const ReminderKind(this.label, this.note, this._at, {this.timed = true, this.onByDefault = false});
  final String label;
  final String note;
  final int _at;

  /// False when it has no time of day to pick.
  final bool timed;
  final bool onByDefault;

  Reminder get defaults => Reminder(on: onByDefault, minutes: _at);
}

@immutable
class Reminder {
  const Reminder({required this.on, required this.minutes});

  factory Reminder.fromJson(Map<Object?, Object?> j, Reminder fallback) => Reminder(
    on: j['on'] is bool ? j['on'] as bool : fallback.on,
    minutes: j['minutes'] is num ? (j['minutes'] as num).toInt().clamp(0, 24 * 60 - 1) : fallback.minutes,
  );

  final bool on;

  /// Minutes after midnight.
  final int minutes;

  int get hour => minutes ~/ 60;
  int get minute => minutes % 60;

  Map<String, Object?> toJson() => {'on': on, 'minutes': minutes};

  @override
  bool operator ==(Object other) => other is Reminder && other.on == on && other.minutes == minutes;

  @override
  int get hashCode => Object.hash(on, minutes);
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.hue,
    this.isIncome = false,
    this.parentId,
    this.archived = false,
    this.deleted = false,
  });
  final String id;
  final String name;
  final String icon;
  final Hue hue;
  final bool isIncome;

  final String? parentId;

  bool get isSub => parentId != null;

  final bool archived;

  /// Kept as a marker so a deleted built-in stays gone.
  final bool deleted;

  Category copyWith({String? name, String? icon, Hue? hue, bool? archived, bool? deleted}) => Category(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    hue: hue ?? this.hue,
    isIncome: isIncome,
    parentId: parentId,
    archived: archived ?? this.archived,
    deleted: deleted ?? this.deleted,
  );
}

class Account {
  Account({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.hue,
    required this.group,
    required this.balance,
    this.dueDay,
    this.isLoan = false,
  });

  final String id;
  String name;
  String subtitle;
  String icon;
  Hue hue;
  final AccountGroup group;
  double balance;

  /// Day of the month the card is due (1–31).
  int? dueDay;

  /// Positive when lent, negative when borrowed.
  final bool isLoan;

  DateTime? since;
  DateTime? lastPaid;

  /// Loans only: the day it should be paid back.
  DateTime? dueDate;

  bool archived = false;

  /// Money kept aside. Still spendable; Spendable just doesn't count it as everyday money.
  bool savings = false;

  /// Loans only: what it was for, such as the bills it was split from.
  String note = '';
}

/// How much of a split payment went to one category.
class CategoryShare {
  const CategoryShare(this.categoryId, this.amount);
  final String categoryId;
  final double amount;

  Map<String, Object?> toJson() => {'c': categoryId, 'a': amount};

  static CategoryShare? fromJson(Object? j) {
    if (j is! Map || j['c'] is! String || j['a'] is! num) return null;
    return CategoryShare(j['c'] as String, (j['a'] as num).toDouble());
  }
}

class Entry {
  Entry({
    required this.id,
    required this.kind,
    required this.amount,
    required this.date,
    required this.accountId,
    this.toAccountId,
    this.toGoalId,
    this.categoryId,
    this.title = '',
    this.note = '',
    this.auto = false,
    this.splits = const [],
  });

  final String id;
  final EntryKind kind;

  /// Always positive; [kind] gives the direction.
  final double amount;
  final DateTime date;
  final String accountId;
  final String? toAccountId;

  /// A transfer into a goal instead of an account: the money leaves [accountId] and counts towards that goal.
  final String? toGoalId;
  final String? categoryId;
  final String title;
  final String note;

  /// From a notification or a scanned bill.
  final bool auto;

  /// Two or more parts that add up to [amount]. Empty for a payment in one category, and then [categoryId] holds it.
  /// With parts, [categoryId] is the biggest, so anything that only knows one category still works.
  final List<CategoryShare> splits;

  bool get isSplit => splits.length > 1;

  /// Where the money went: the parts, or the whole amount in [categoryId]. Empty when it has no category.
  List<CategoryShare> get shares => isSplit ? splits : [if (categoryId != null) CategoryShare(categoryId!, amount)];

  /// What this payment put in [categoryId]; 0 if none.
  double amountIn(String categoryId) => shares.where((s) => s.categoryId == categoryId).fold(0.0, (t, s) => t + s.amount);
}

/// Parts for a split, biggest first, merged per category and with empty parts dropped. Fewer than two means no split.
List<CategoryShare> tidyShares(Iterable<CategoryShare> parts) {
  final m = <String, double>{};
  for (final p in parts) {
    if (p.amount > 0) m[p.categoryId] = (m[p.categoryId] ?? 0) + p.amount;
  }
  final list = [for (final e in m.entries) CategoryShare(e.key, e.value)]..sort((a, b) => b.amount.compareTo(a.amount));
  return list.length > 1 ? list : const [];
}

/// A payment found in a notification, waiting in Review.
class Detection {
  Detection({
    required this.id,
    required this.merchant,
    required this.amount,
    required this.isIncome,
    required this.source,
    required this.accountId,
    required this.at,
    this.text = '',
    this.suggestedCategoryId,
    this.reason,
    this.toAccountId,
    this.suggestedCategoryIds = const [],
  });

  final String id;
  final String merchant;
  final double amount;
  final bool isIncome;

  final String source;
  final String accountId;
  final DateTime at;

  final String text;
  final String? suggestedCategoryId;

  /// From a rule with several categories: all of them, for Review to pick one or split between.
  final List<String> suggestedCategoryIds;

  final String? reason;

  /// Set when it's a move to this account from [accountId].
  final String? toAccountId;
}

class Currency {
  const Currency(this.code, this.name, this.symbol, this.country, {this.decimals = 2, this.countries = const []});
  final String code;
  final String name;
  final String symbol;

  /// Country code of the flag in assets/flags/; null for one shared by many countries.
  final String? country;

  /// Digits after the decimal point: 0 for yen, 3 for dinars.
  final int decimals;

  /// English names of the countries that use it, for search.
  final List<String> countries;

  String? get flag => country == null ? null : 'assets/flags/$country.svg';

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return code.toLowerCase().contains(q) || name.toLowerCase().contains(q) || symbol.toLowerCase() == q || countries.any((c) => c.toLowerCase().contains(q));
  }
}

final expenseCategories = [
  Category(id: 'groceries', name: 'Groceries', icon: ms('shopping_cart'), hue: Hue.blue),
  Category(id: 'food', name: 'Food', icon: ms('restaurant'), hue: Hue.orange),
  Category(id: 'transport', name: 'Transport', icon: ms('directions_bus'), hue: Hue.teal),
  Category(id: 'bills', name: 'Bills', icon: ms('bolt'), hue: Hue.purple),
  Category(id: 'shopping', name: 'Shopping', icon: ms('shopping_bag'), hue: Hue.pink),
  Category(id: 'health', name: 'Health', icon: ms('medical_services'), hue: Hue.cyan),
  Category(id: 'fun', name: 'Fun', icon: ms('music_note'), hue: Hue.purple),
  Category(id: 'rent', name: 'Rent', icon: ms('house'), hue: Hue.blue),
  Category(id: 'recurring', name: 'Recurring', icon: ms('autorenew'), hue: Hue.teal),
  Category(id: 'education', name: 'Education', icon: ms('school'), hue: Hue.green),
  Category(id: 'travel', name: 'Travel', icon: ms('luggage'), hue: Hue.orange),
  Category(id: 'gifts', name: 'Gifts', icon: ms('redeem'), hue: Hue.pink),
  Category(id: 'fees', name: 'Fees', icon: ms('receipt_long'), hue: Hue.orange),
  Category(id: 'other', name: 'Other', icon: ms('more_horiz'), hue: Hue.gray),
];

final builtInSubcategories = [
  Category(id: 'bills_power', name: 'Electricity', icon: ms('bolt'), hue: Hue.purple, parentId: 'bills'),
  Category(id: 'bills_water', name: 'Water', icon: ms('water_drop'), hue: Hue.purple, parentId: 'bills'),
  Category(id: 'bills_net', name: 'Internet', icon: ms('wifi'), hue: Hue.purple, parentId: 'bills'),
  Category(id: 'bills_phone', name: 'Phone', icon: ms('mobile'), hue: Hue.purple, parentId: 'bills'),
];

final incomeCategories = [
  Category(id: 'salary', name: 'Salary', icon: ms('work'), hue: Hue.green, isIncome: true),
  Category(id: 'freelance', name: 'Freelance', icon: ms('laptop_mac'), hue: Hue.blue, isIncome: true),
  Category(id: 'gift_in', name: 'Gift', icon: ms('redeem'), hue: Hue.pink, isIncome: true),
  Category(id: 'refund', name: 'Refund', icon: ms('undo'), hue: Hue.teal, isIncome: true),
  Category(id: 'other_in', name: 'Other income', icon: ms('more_horiz'), hue: Hue.gray, isIncome: true),
];
